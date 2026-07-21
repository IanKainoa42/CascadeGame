import SwiftUI
import CascadeEngine

/// Who controls a seat.
enum SeatKind: String, Codable, CaseIterable { case human, ai }

/// One flying orb during wave playback.
struct FlightAnim: Identifiable {
    let id: Int
    let from: CGPoint
    let to: CGPoint
    let color: Color
    let blockedByWall: Bool
    let duration: Double
}

/// A floating callout rising off a cell (move casts, ❄ BLOCKED, …).
struct FloatingLabel: Identifiable, Equatable {
    let id: Int
    let cell: Int
    let text: String
    let color: Color
}

/// Owns the authoritative GameState and plays ResolutionTraces back as
/// animation. The engine mutates instantly; `displayCells` is what the board
/// renders and lags behind during playback — the same separation the web
/// version approximates, made explicit.
@MainActor @Observable
final class GameViewModel {
    // configuration chosen in the menu
    var config = GameConfig()
    var seats: [SeatKind] = [.human, .ai, .ai, .ai]
    var waveDelay: Double = 0.185 // seconds; mirrors SPEED.normal

    // authoritative engine state
    private(set) var state: GameState
    // what the board shows (lags during playback)
    private(set) var displayCells: [Cell]
    private(set) var isResolving = false

    // transient animation state
    private(set) var boomCells: Set<Int> = []
    private(set) var flights: [FlightAnim] = []
    private(set) var labels: [FloatingLabel] = []
    private var nextAnimID = 0

    // move bar
    var selectedMove: MoveKind = .seed
    var statusText: String = ""
    var lastError: MoveError?

    // winning-move replay material
    private var lastPreCells: [Cell]?
    private var lastTrace: ResolutionTrace?
    private var lastMoveCell: Int?
    private var lastMover: Int?
    private var replayTask: Task<Void, Never>?

    // normalized board geometry (unit hex radius; view scales via GeometryReader)
    private(set) var centers: [CGPoint] = []
    private(set) var boardSize: CGSize = .zero

    private var aiRNG = SeededRNG(seed: 0xC45C4DE)

    init() {
        state = GameState(config: GameConfig())
        displayCells = state.cells
        rebuildGeometry()
    }

    var activeSeatIsHuman: Bool {
        !state.gameOver && seats[state.current] == .human
    }

    /// Adjacency of the current board (for near-critical rendering).
    var adjacency: [[Int]] { state.adjacency }

    func charges(_ kind: MoveKind) -> Int? {
        kind == .seed ? nil : state.charges[state.current][kind]
    }

    // MARK: game lifecycle

    func newGame() {
        replayTask?.cancel()
        replayTask = nil
        state = GameState(config: config)
        displayCells = state.cells
        boomCells = []
        flights = []
        labels = []
        selectedMove = .seed
        lastPreCells = nil
        lastTrace = nil
        lastMoveCell = nil
        lastMover = nil
        isResolving = false
        rebuildGeometry()
        statusText = "\(Theme.playerName(0)) to move."
        runAIIfNeeded()
    }

    private func rebuildGeometry() {
        let coords = genCoords(radius: config.radius)
        // pointy-top axial layout, unit radius — same shape as the web board
        let raw = coords.map { c in
            CGPoint(x: 3.0.squareRoot() * (Double(c.q) + Double(c.r) / 2), y: 1.5 * Double(c.r))
        }
        let minX = raw.map(\.x).min()! - 1, maxX = raw.map(\.x).max()! + 1
        let minY = raw.map(\.y).min()! - 1, maxY = raw.map(\.y).max()! + 1
        centers = raw.map { CGPoint(x: $0.x - minX, y: $0.y - minY) }
        boardSize = CGSize(width: maxX - minX, height: maxY - minY)
    }

    // MARK: input

    func tap(cell: Int) {
        guard activeSeatIsHuman, !isResolving else { return }
        let move = Move(kind: selectedMove, cell: cell)
        if let err = state.validate(move, by: state.current) {
            lastError = err
            Haptics.invalid()
            statusText = errorText(err)
            return
        }
        lastError = nil
        perform(move)
    }

    private func perform(_ move: Move) {
        let mover = state.current
        let preCells = state.cells
        guard let trace = try? state.applyMove(move) else { return }
        lastPreCells = preCells
        lastTrace = trace
        lastMoveCell = move.cell
        lastMover = mover
        castLabel(for: move, by: mover)
        Haptics.place()
        Task { await playOut(trace: trace, mover: mover, moveKind: move.kind) }
    }

    private func playOut(trace: ResolutionTrace, mover: Int, moveKind: MoveKind) async {
        isResolving = true
        // show the immediate effect of the move itself (pre-cascade)
        displayCells = trace.waves.first.map { _ in displayApplyingMove() } ?? state.cells
        await play(trace: trace, speed: 1)
        displayCells = state.cells
        isResolving = false
        finishStatus(trace: trace, mover: mover, moveKind: moveKind)
        if state.gameOver {
            Haptics.win()
            startWinningReplayLoop()
        } else {
            runAIIfNeeded()
        }
    }

    /// The board immediately after the move lands but before its cascade:
    /// the first wave's pre-state is the authoritative cells rewound past all
    /// waves — easiest correct source is the stored pre-move cells with the
    /// move's direct effect, which the engine already captured as wave 0's
    /// input. We approximate with the first wave's exploding highlight; the
    /// full-fidelity path uses lastPreCells during replay.
    private func displayApplyingMove() -> [Cell] {
        guard let pre = lastPreCells, let cell = lastMoveCell, let mover = lastMover,
              let trace = lastTrace, !trace.waves.isEmpty else { return state.cells }
        var cells = pre
        applyMoveEffectForDisplay(&cells, cell: cell, mover: mover)
        return cells
    }

    /// Mirrors the move-effect part of applyMove for display rewind only.
    private func applyMoveEffectForDisplay(_ cells: inout [Cell], cell: Int, mover: Int) {
        guard let trace = lastTrace else { return }
        _ = trace
        // the display-only effect: reproduce what the first render showed.
        // seed/catalyst/dampen/siphon/bulwark all mutate just the target cell;
        // read it out of wave 0's input implied state: pre + effect. We re-run
        // the effect based on the selected kind at cast time.
        switch lastCastKind {
        case .seed:
            cells[cell].count += 1
            cells[cell].owner = mover
        case .catalyst:
            let adj = state.adjacency
            let cm = critMass(cells, adj, cell)
            cells[cell].owner = mover
            cells[cell].count = max(cells[cell].count + 1, cm)
            cells[cell].frozen = 0
        case .dampen:
            cells[cell].frozen = config.players
        case .siphon:
            cells[cell].count -= 1
            if cells[cell].count <= 0 { cells[cell].count = 0; cells[cell].owner = nil }
        case .bulwark:
            cells[cell].wall = config.players
            cells[cell].owner = nil
            cells[cell].count = 0
        case nil:
            break
        }
    }
    private var lastCastKind: MoveKind?

    private func castLabel(for move: Move, by mover: Int) {
        lastCastKind = move.kind
        let (text, color): (String, Color) = switch move.kind {
        case .seed: ("", Theme.playerColor(mover))
        case .catalyst: ("⚡ CATALYST", Color(hex: 0xFFCE55))
        case .dampen: ("❄ FROZEN", Color(hex: 0xBFEFFF))
        case .siphon: ("◇ −1 SIPHON", Color(hex: 0x8AFFC1))
        case .bulwark: ("▦ WALL UP", Theme.wallAccent)
        }
        if !text.isEmpty { pushLabel(text: text, cell: move.cell, color: color) }
    }

    private func pushLabel(text: String, cell: Int, color: Color) {
        nextAnimID += 1
        let label = FloatingLabel(id: nextAnimID, cell: cell, text: text, color: color)
        labels.append(label)
        Task { [id = label.id] in
            try? await Task.sleep(for: .seconds(1.25))
            labels.removeAll { $0.id == id }
        }
    }

    // MARK: wave playback

    /// Plays a trace onto `displayCells`. `speed` multiplies delays (replay
    /// uses ~2.6 for slow motion). Cancellable via task cancellation.
    func play(trace: ResolutionTrace, speed: Double) async {
        for wave in trace.waves {
            if Task.isCancelled { return }
            boomCells = Set(wave.exploding)
            Haptics.wave(size: wave.exploding.count)
            try? await Task.sleep(for: .seconds(waveDelay * 0.5 * speed))
            if Task.isCancelled { return }

            let dur = max(0.09, waveDelay * 0.6) * speed
            flights = wave.flights.map { f in
                nextAnimID += 1
                return FlightAnim(id: nextAnimID,
                                  from: centers[f.from], to: centers[f.to],
                                  color: Theme.playerColor(f.owner),
                                  blockedByWall: f.blockedByWall,
                                  duration: dur)
            }
            if wave.flights.contains(where: { $0.blockedByWall }) { Haptics.deflect() }
            try? await Task.sleep(for: .seconds(dur + 0.04))
            if Task.isCancelled { return }
            flights = []

            displayCells = wave.cellsAfter
            boomCells = []
            for (cell, events) in wave.events {
                for event in events {
                    switch event {
                    case .frozenAbsorbed:
                        pushLabel(text: "❄ BLOCKED", cell: cell, color: Color(hex: 0xCDEEFF))
                        Haptics.absorb()
                    case .collapsed:
                        Haptics.collapse()
                    default:
                        break
                    }
                }
            }
            try? await Task.sleep(for: .seconds(waveDelay * 0.34 * speed))
        }
    }

    // MARK: AI

    private func runAIIfNeeded() {
        guard !state.gameOver, seats[state.current] == .ai, !isResolving else { return }
        statusText = "\(Theme.playerName(state.current)) is thinking…"
        Task {
            try? await Task.sleep(for: .seconds(0.36))
            guard !state.gameOver, seats[state.current] == .ai, !isResolving else { return }
            if let cell = chooseAIMove(state: state, rng: &aiRNG) {
                perform(Move(kind: .seed, cell: cell))
            } else {
                state.advanceTurn()
                displayCells = state.cells
                runAIIfNeeded()
            }
        }
    }

    // MARK: end of game

    private func finishStatus(trace: ResolutionTrace, mover: Int, moveKind: MoveKind) {
        let name = Theme.playerName(mover)
        if state.gameOver, let w = state.winner {
            statusText = "\(Theme.playerName(w)) wins — last color with orbs."
        } else if trace.chain > 0 {
            statusText = "\(name) triggered a \(trace.chain)-burst chain."
                + (trace.collapses > 0 ? " \(trace.collapses) hex\(trace.collapses > 1 ? "es" : "") collapsed." : "")
        } else {
            statusText = "\(name) \(actionLabel(moveKind))."
        }
        if !state.gameOver {
            statusText += " \(Theme.playerName(state.current)) to move."
        }
    }

    private func actionLabel(_ kind: MoveKind) -> String {
        switch kind {
        case .seed: return "placed an orb"
        case .catalyst: return "catalyzed a hex to critical"
        case .dampen: return "froze a hex"
        case .siphon: return "siphoned an orb"
        case .bulwark: return "raised a bulwark"
        }
    }

    private func errorText(_ err: MoveError) -> String {
        switch err {
        case .catalystNeedsEnemy:
            return "⚡ Catalyst needs an enemy on the board — seed a hex first."
        case .noCharges: return "No charges left for that move."
        case .cellIsWall: return "That hex is walled."
        case .cellIsVoid: return "That hex collapsed."
        case .notYourCell: return "You can only play your own or empty hexes."
        case .cellEmpty: return "That move needs a loaded hex."
        case .cellOccupied: return "Bulwark needs an empty hex."
        case .gameOver: return "The game is over."
        }
    }

    /// Loop the winning move's cascade in slow motion behind the game-over card.
    private func startWinningReplayLoop() {
        guard let pre = lastPreCells, let trace = lastTrace, lastMoveCell != nil else { return }
        replayTask?.cancel()
        replayTask = Task {
            while !Task.isCancelled && state.gameOver {
                var cells = pre
                if let cell = lastMoveCell, let mover = lastMover {
                    applyMoveEffectForDisplay(&cells, cell: cell, mover: mover)
                    pushLabel(text: "↻ \(Theme.playerName(mover))'s move",
                              cell: cell, color: Theme.hint)
                }
                displayCells = cells
                try? await Task.sleep(for: .seconds(0.68))
                if Task.isCancelled { return }
                await play(trace: trace, speed: 2.6)
                displayCells = state.cells
                try? await Task.sleep(for: .seconds(1.15))
            }
        }
    }
}
