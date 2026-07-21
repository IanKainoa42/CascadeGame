import XCTest
@testable import CascadeEngine

/// Golden-fixture parity tests. The fixtures in Fixtures/ are generated from
/// the LIVE JS engine (prototypes/cascade-hex.html) by tools/gen-fixtures.mjs.
/// A failure here means the Swift engine diverges from the JS ground truth —
/// the assertion messages name the fixture, wave, cell and field, so paste
/// them back verbatim for a targeted fix.

// MARK: - fixture schemas

private struct ResolutionFixture: Decodable {
    let name: String
    let radius: Int
    let mode: String
    let crackLimit: Int
    let pre: [[Int]]
    let waves: [[Int]]
    let post: [[Int]]
    let chain: Int
    let collapses: Int
    let waveCells: [[[Int]]]? // resolution-deep.json only
}

private struct Snapshot: Decodable {
    let cells: [[Int]]
    let current: Int
    let alive: [Bool]
    let everOwned: [Bool]
    let hasMoved: [Bool]
    let charges: [[String: Int]]
    let gameOver: Bool
    let winner: Int?
}

private struct MoveFixture: Decodable {
    struct Act: Decodable { let kind: String; let cell: Int; let player: Int }
    let name: String
    let players: Int
    let radius: Int
    let capture: String
    let decay: String
    let act: Act
    let pre: Snapshot
    let post: Snapshot
}

private struct AIGameFixture: Decodable {
    let name: String
    let players: Int
    let radius: Int
    let capture: String
    let decay: String
    let seed: UInt32
    let moves: [[Int]] // [player, cell]
    let final: Snapshot
}

// MARK: - helpers

private func fixtureData(_ name: String) throws -> Data {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json",
                                      subdirectory: "Fixtures") else {
        throw XCTSkip("fixture \(name).json not found — run tools/gen-fixtures.mjs")
    }
    return try Data(contentsOf: url)
}

private func crackLimit(forDecay decay: String) -> Int {
    switch decay {
    case "stable": return 99
    case "brittle": return 2
    default: return 3
    }
}

private func cellsFromWire(_ wire: [[Int]]) -> [Cell] { wire.map(Cell.init(wire:)) }

private func assertCellsEqual(_ got: [Cell], _ want: [[Int]], context: @autoclosure () -> String,
                              file: StaticString = #filePath, line: UInt = #line) {
    for i in got.indices {
        let g = got[i].wire, w = want[i]
        if g != w {
            let fields = ["owner", "count", "cracks", "isVoid", "frozen", "wall"]
            var diffs: [String] = []
            for f in 0..<6 where g[f] != w[f] {
                diffs.append("\(fields[f]): got \(g[f]) want \(w[f])")
            }
            XCTFail("\(context()) cell[\(i)] diverges — \(diffs.joined(separator: ", ")) (got \(g), want \(w))",
                    file: file, line: line)
        }
    }
}

private func applySnapshot(_ s: Snapshot, to state: inout GameState) {
    state.cells = cellsFromWire(s.cells)
    state.current = s.current
    state.alive = s.alive
    state.everOwned = s.everOwned
    state.hasMoved = s.hasMoved
    state.charges = s.charges.map { dict in
        var out: [MoveKind: Int] = [:]
        for (k, v) in dict { out[MoveKind(rawValue: k)!] = v }
        return out
    }
    state.gameOver = s.gameOver
    state.winner = s.winner
}

private func assertMatchesSnapshot(_ state: GameState, _ s: Snapshot, context: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
    assertCellsEqual(state.cells, s.cells, context: context, file: file, line: line)
    XCTAssertEqual(state.current, s.current, "\(context) current", file: file, line: line)
    XCTAssertEqual(state.alive, s.alive, "\(context) alive", file: file, line: line)
    XCTAssertEqual(state.everOwned, s.everOwned, "\(context) everOwned", file: file, line: line)
    XCTAssertEqual(state.hasMoved, s.hasMoved, "\(context) hasMoved", file: file, line: line)
    XCTAssertEqual(state.gameOver, s.gameOver, "\(context) gameOver", file: file, line: line)
    XCTAssertEqual(state.winner, s.winner, "\(context) winner", file: file, line: line)
    for (p, dict) in s.charges.enumerated() {
        for (k, v) in dict {
            XCTAssertEqual(state.charges[p][MoveKind(rawValue: k)!], v,
                           "\(context) charges[\(p)].\(k)", file: file, line: line)
        }
    }
}

// MARK: - tests

final class GoldenFixtureTests: XCTestCase {

    func testResolutionFixtures() throws {
        try runResolution(file: "resolution")
    }

    func testResolutionDeepFixtures() throws {
        try runResolution(file: "resolution-deep")
    }

    private func runResolution(file: String) throws {
        let fixtures = try JSONDecoder().decode([ResolutionFixture].self, from: fixtureData(file))
        XCTAssertFalse(fixtures.isEmpty)
        for fx in fixtures {
            let coords = genCoords(radius: fx.radius)
            let adj = buildAdjacency(coords)
            var cells = cellsFromWire(fx.pre)
            let mode = CaptureMode(rawValue: fx.mode)!
            let trace = resolve(&cells, adj, crackLimit: fx.crackLimit, mode: mode)

            XCTAssertEqual(trace.waves.count, fx.waves.count, "[\(fx.name)] wave count")
            for (w, wave) in trace.waves.enumerated() where w < fx.waves.count {
                XCTAssertEqual(wave.exploding, fx.waves[w], "[\(fx.name)] wave \(w) exploding set")
                if let deep = fx.waveCells, w < deep.count {
                    assertCellsEqual(wave.cellsAfter, deep[w], context: "[\(fx.name)] wave \(w)")
                }
            }
            assertCellsEqual(cells, fx.post, context: "[\(fx.name)] final")
            XCTAssertEqual(trace.chain, fx.chain, "[\(fx.name)] chain")
            XCTAssertEqual(trace.collapses, fx.collapses, "[\(fx.name)] collapses")
        }
    }

    func testMoveFixtures() throws {
        let fixtures = try JSONDecoder().decode([MoveFixture].self, from: fixtureData("moves"))
        XCTAssertFalse(fixtures.isEmpty)
        for fx in fixtures {
            let config = GameConfig(players: fx.players, radius: fx.radius,
                                    captureMode: CaptureMode(rawValue: fx.capture)!,
                                    crackLimit: crackLimit(forDecay: fx.decay))
            var state = GameState(config: config)
            applySnapshot(fx.pre, to: &state)
            let move = Move(kind: MoveKind(rawValue: fx.act.kind)!, cell: fx.act.cell)
            XCTAssertEqual(state.current, fx.act.player, "[\(fx.name)] acting player")
            // The JS UI treats invalid moves as no-ops; applyMove throws and
            // leaves state untouched, which reproduces exactly that.
            _ = try? state.applyMove(move)
            assertMatchesSnapshot(state, fx.post, context: "[\(fx.name)]")
        }
    }

    func testAIGameParity() throws {
        let fixtures = try JSONDecoder().decode([AIGameFixture].self, from: fixtureData("ai-games"))
        XCTAssertFalse(fixtures.isEmpty)
        for fx in fixtures {
            let config = GameConfig(players: fx.players, radius: fx.radius,
                                    captureMode: CaptureMode(rawValue: fx.capture)!,
                                    crackLimit: crackLimit(forDecay: fx.decay))
            var state = GameState(config: config)
            var rng = SeededRNG(seed: fx.seed)
            var moveIdx = 0
            // mirrors the generator's loop: 400 total iterations, a nil choice
            // consumes an iteration and advances the turn without recording
            for _ in 0..<400 {
                if state.gameOver { break }
                guard let cell = chooseAIMove(state: state, rng: &rng) else {
                    state.advanceTurn()
                    continue
                }
                guard moveIdx < fx.moves.count else {
                    XCTFail("[\(fx.name)] Swift AI produced extra move \(state.current):\(cell) beyond the \(fx.moves.count) recorded")
                    return
                }
                let want = fx.moves[moveIdx]
                XCTAssertEqual(state.current, want[0],
                               "[\(fx.name)] move \(moveIdx): player diverged (RNG stream desync?)")
                XCTAssertEqual(cell, want[1],
                               "[\(fx.name)] move \(moveIdx): player \(state.current) chose cell \(cell), JS chose \(want[1])")
                if cell != want[1] || state.current != want[0] { return } // stop at first divergence: later moves are noise
                do { try state.applyMove(Move(kind: .seed, cell: cell)) } catch {
                    XCTFail("[\(fx.name)] move \(moveIdx): applyMove threw \(error)")
                    return
                }
                moveIdx += 1
            }
            XCTAssertEqual(moveIdx, fx.moves.count, "[\(fx.name)] move count")
            assertMatchesSnapshot(state, fx.final, context: "[\(fx.name)] final")
        }
    }
}
