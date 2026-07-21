/// Turn flow: move validation/application, end-of-move bookkeeping, and turn
/// advancement. Ports the JS `onClick` switch + `runAction` + `finishMove` +
/// `advanceTurn` from prototypes/cascade-hex.html, minus all rendering.

extension GameState {

    /// Why `validate` mirrors `onClick`: the UI treats invalid clicks as
    /// no-ops (flash), so `applyMove` throws and leaves state untouched.
    public func validate(_ move: Move, by player: Int) -> MoveError? {
        if gameOver { return .gameOver }
        let cell = cells[move.cell]
        if cell.isVoid { return .cellIsVoid }
        if cell.wall > 0 { return .cellIsWall }
        switch move.kind {
        case .seed:
            if let o = cell.owner, o != player { return .notYourCell }
        case .catalyst:
            if let o = cell.owner, o != player { return .notYourCell }
            if (charges[player][.catalyst] ?? 0) <= 0 { return .noCharges }
            // v1.5 fix: with no opposing orb the cascade is suppressed and the
            // over-critical cell would linger as a turn-2 landmine.
            if !enemyPresent(for: player) { return .catalystNeedsEnemy }
        case .dampen:
            if cell.count <= 0 { return .cellEmpty }
            if (charges[player][.dampen] ?? 0) <= 0 { return .noCharges }
        case .siphon:
            if cell.count <= 0 { return .cellEmpty }
            if (charges[player][.siphon] ?? 0) <= 0 { return .noCharges }
        case .bulwark:
            if cell.count > 0 { return .cellOccupied }
            if (charges[player][.bulwark] ?? 0) <= 0 { return .noCharges }
        }
        return nil
    }

    /// Apply a move for the current player, resolve the cascade, run
    /// end-of-move bookkeeping, and advance the turn (unless the game ended).
    /// Returns the trace for animation playback. Throws (state untouched) on
    /// an invalid move.
    @discardableResult
    public mutating func applyMove(_ move: Move) throws -> ResolutionTrace {
        let me = current
        if let err = validate(move, by: me) { throw err }

        // spend the charge, apply the effect (mirrors onClick's switch)
        switch move.kind {
        case .seed:
            cells[move.cell].count += 1
            cells[move.cell].owner = me
        case .catalyst:
            charges[me][.catalyst]! -= 1
            let cm = critMass(cells, adjacency, move.cell)
            cells[move.cell].owner = me
            cells[move.cell].count = max(cells[move.cell].count + 1, cm)
            cells[move.cell].frozen = 0
        case .dampen:
            charges[me][.dampen]! -= 1
            cells[move.cell].frozen = config.players
        case .siphon:
            charges[me][.siphon]! -= 1
            cells[move.cell].count -= 1
            if cells[move.cell].count <= 0 {
                cells[move.cell].count = 0
                cells[move.cell].owner = nil
            }
        case .bulwark:
            charges[me][.bulwark]! -= 1
            cells[move.cell].wall = config.players
            cells[move.cell].owner = nil
            cells[move.cell].count = 0
        }
        hasMoved[me] = true

        // cascade
        let trace = resolve(&cells, adjacency, crackLimit: config.crackLimit,
                            mode: config.captureMode)

        finishMove(mover: me)
        return trace
    }

    /// End-of-move bookkeeping (mirrors JS `finishMove`, minus rendering):
    /// establishment, elimination, win check, turn advancement.
    public mutating func finishMove(mover: Int) {
        // a player counts as established once they have orbs on the board
        for p in 0..<config.players where orbCount(of: p) > 0 { everOwned[p] = true }
        // only established-then-wiped players are eliminated (v1.6 fix)
        for p in 0..<config.players where everOwned[p] && orbCount(of: p) == 0 { alive[p] = false }

        var established: [Int] = []
        var withOrbs: [Int] = []
        for p in 0..<config.players {
            if everOwned[p] { established.append(p) }
            if orbCount(of: p) > 0 { withOrbs.append(p) }
        }
        // game ends only once the contest has begun (>=2 established) and at
        // most one player still holds orbs
        if established.count >= 2 && withOrbs.count <= 1 {
            gameOver = true
            winner = withOrbs.first ?? mover
            return
        }
        advanceTurn()
    }

    /// Tick momentum-move timers and pass the turn, skipping players who
    /// have moved and hold no orbs. Mirrors JS `advanceTurn` exactly —
    /// including that the move that PLACED a freeze/wall ticks it once
    /// immediately (so frozen=players protects for exactly one full round).
    public mutating func advanceTurn() {
        for i in cells.indices {
            if cells[i].frozen > 0 { cells[i].frozen -= 1 }
            if cells[i].wall > 0 {
                cells[i].wall -= 1
                if cells[i].wall == 0 {
                    cells[i].owner = nil
                    cells[i].count = 0
                }
            }
        }
        var g = 0
        while g < config.players * 2 {
            current = (current + 1) % config.players
            g += 1
            let skip = hasMoved[current] && orbCount(of: current) == 0
            if !skip { break }
        }
    }
}
