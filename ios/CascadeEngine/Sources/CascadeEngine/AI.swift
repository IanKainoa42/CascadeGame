/// The greedy 1-ply AI — a line-faithful port of JS `aiChoose`.
///
/// RNG-consumption contract: `rng.next()` is called exactly once per surviving
/// candidate cell, in ascending cell order, AFTER the skip checks. The AI-game
/// parity fixtures replay (seed, move sequence) — any divergence in the
/// candidate set or call order desynchronizes the stream and fails the fixture.
public func chooseAIMove(state: GameState, rng: inout SeededRNG) -> Int? {
    let me = state.current
    var best: Int? = nil
    var bestScore = -1e9
    for i in state.cells.indices {
        let cell = state.cells[i]
        if cell.isVoid || cell.wall > 0 { continue }
        if let o = cell.owner, o != me { continue }
        var sim = state.cells
        sim[i].count += 1
        sim[i].owner = me
        var scratch = Wave(exploding: [], flights: [], events: [:], cellsAfter: [])
        // resolvePure equivalent: run waves to fixed point (trace discarded)
        var guardCount = 0
        while guardCount < 200_000 {
            guardCount += 1
            if distinctOwners(sim).count <= 1 { break }
            let ex = findExploding(sim, state.adjacency)
            if ex.isEmpty { break }
            scratch.flights.removeAll(keepingCapacity: true)
            scratch.events.removeAll(keepingCapacity: true)
            applyWave(&sim, state.adjacency, crackLimit: state.config.crackLimit,
                      mode: state.config.captureMode, exploding: ex, wave: &scratch)
        }
        var mine = 0, others = 0, enemyCells = 0
        for c in sim where c.count > 0 {
            if c.owner == me {
                mine += c.count
            } else {
                others += c.count
                enemyCells += 1
            }
        }
        var score = Double(mine - others) * 2 - Double(enemyCells) * 0.5 + rng.next() * 0.8
        if others == 0 { score += 1000 }
        if score > bestScore { bestScore = score; best = i }
    }
    return best
}
