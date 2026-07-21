/// The cascade resolution engine — a line-faithful port of the ENGINE block in
/// prototypes/cascade-hex.html. Every ordering choice below is part of the
/// cross-language contract verified by the golden fixtures; do not "clean up"
/// an ordering without regenerating and re-passing the fixtures.

/// A cell's burst threshold: its count of non-void neighbours (min 1).
public func critMass(_ cells: [Cell], _ adj: [[Int]], _ i: Int) -> Int {
    var n = 0
    for k in adj[i] where !cells[k].isVoid { n += 1 }
    return max(1, n)
}

/// All cells at/over critical mass, ascending index. Frozen and wall cells
/// never burst.
public func findExploding(_ cells: [Cell], _ adj: [[Int]]) -> [Int] {
    var out: [Int] = []
    for i in cells.indices {
        let x = cells[i]
        if !x.isVoid && x.frozen == 0 && x.wall == 0 && x.count >= critMass(cells, adj, i) {
            out.append(i)
        }
    }
    return out
}

/// Distinct owners with orbs on the board.
public func distinctOwners(_ cells: [Cell]) -> Set<Int> {
    var s = Set<Int>()
    for x in cells where x.count > 0 {
        if let o = x.owner { s.insert(o) }
    }
    return s
}

/// What happened to one cell during one wave (for animation playback).
public enum CellEvent: Equatable, Codable, Sendable {
    case captured(from: Int?, by: Int?)
    case chipped
    case annihilated
    case frozenAbsorbed(added: Int)
    case collapsed
}

/// One orb flight for animation: source burst cell -> destination.
/// `blockedByWall` orbs fly to the wall face and splat.
public struct OrbFlight: Equatable, Codable, Sendable {
    public var from: Int
    public var to: Int
    public var owner: Int?
    public var blockedByWall: Bool
}

/// One simultaneous wave of the cascade, as observed facts for playback.
public struct Wave: Equatable, Codable, Sendable {
    public var exploding: [Int]
    public var flights: [OrbFlight]
    public var events: [Int: [CellEvent]]
    public var cellsAfter: [Cell]
}

/// The full resolution of one move: waves in order plus totals.
public struct ResolutionTrace: Equatable, Codable, Sendable {
    public var waves: [Wave]
    public var chain: Int
    public var collapses: Int
    public init(waves: [Wave] = [], chain: Int = 0, collapses: Int = 0) {
        self.waves = waves
        self.chain = chain
        self.collapses = collapses
    }
}

/// One simultaneous wave. Mirrors JS `applyWave` exactly:
///  phase (a) every exploding cell vents (owner captured BEFORE the vent may
///            zero the cell; incoming is recorded per neighbour, skipping only
///            cells that are void at record time — walls and frozen cells DO
///            get incoming recorded, they are handled at delivery);
///  phase (b) exploding cells at/over crackLimit collapse to voids;
///  phase (c) delivery per target: void/wall discard; frozen soaks the total
///            keeping its owner; otherwise instant/clash resolution.
@discardableResult
public func applyWave(_ cells: inout [Cell], _ adj: [[Int]], crackLimit: Int,
                      mode: CaptureMode, exploding ex: [Int],
                      wave: inout Wave) -> Int {
    // incoming: target -> ordered (owner, orbs) pairs.
    // ORDER IS CONTRACT: JS uses Map (insertion order). First-arrival order =
    // ascending exploding index (then DIRS order). The instant-mode tie-break
    // (strict >) makes the FIRST-inserted owner win ties, so this must be an
    // ordered array, never a Dictionary.
    var incoming: [Int: [(owner: Int?, orbs: Int)]] = [:]
    var targetOrder: [Int] = []

    // (a) vent
    for i in ex {
        let cm = critMass(cells, adj, i)
        let owner = cells[i].owner // captured before the vent may clear it
        cells[i].count -= cm
        cells[i].cracks += 1
        if cells[i].count <= 0 { cells[i].count = 0; cells[i].owner = nil }
        for k in adj[i] {
            if cells[k].isVoid { continue }
            if incoming[k] == nil { incoming[k] = []; targetOrder.append(k) }
            if let idx = incoming[k]!.firstIndex(where: { $0.owner == owner }) {
                incoming[k]![idx].orbs += 1
            } else {
                incoming[k]!.append((owner: owner, orbs: 1))
            }
            wave.flights.append(OrbFlight(from: i, to: k, owner: owner,
                                          blockedByWall: cells[k].wall > 0))
        }
    }

    // (b) collapse
    var collapses = 0
    for i in ex {
        if !cells[i].isVoid && cells[i].cracks >= crackLimit {
            cells[i].isVoid = true
            cells[i].owner = nil
            cells[i].count = 0
            cells[i].cracks = 0
            collapses += 1
            wave.events[i, default: []].append(.collapsed)
        }
    }

    // (c) delivery — per-target, targets independent (each only mutates itself)
    for k in targetOrder {
        guard let m = incoming[k] else { continue }
        if cells[k].isVoid || cells[k].wall > 0 { continue } // walls block the front
        if cells[k].frozen > 0 {
            // frozen ice: soak all orbs, keep owner, no capture
            var add = 0
            for pair in m { add += pair.orbs }
            cells[k].count += add
            wave.events[k, default: []].append(.frozenAbsorbed(added: add))
            continue
        }
        switch mode {
        case .instant:
            // single orb hijacks + absorbs; strict > means first-inserted wins ties
            var add = 0
            var bestO: Int?
            var bestC = -1
            for pair in m {
                add += pair.orbs
                if pair.orbs > bestC { bestC = pair.orbs; bestO = pair.owner }
            }
            let prev = cells[k].owner
            cells[k].count += add
            cells[k].owner = bestO
            if prev != bestO { wave.events[k, default: []].append(.captured(from: prev, by: bestO)) }
        case .clash:
            var occC = cells[k].count
            var occO = cells[k].owner
            let prevO = occO
            let prevC = occC
            // JS: [...m.keys()].sort((a,b)=>a-b) — numeric ascending; a null key
            // (possible only via the exotic ownerless-explosion edge) coerces to 0
            // in the comparator, and V8's sort is stable. Sorting by (owner ?? 0)
            // with a stable sort reproduces that.
            let owners = m.map { $0.owner }
                .enumerated()
                .sorted { a, b in
                    let ka = a.element ?? 0, kb = b.element ?? 0
                    return ka != kb ? ka < kb : a.offset < b.offset
                }
                .map { $0.element }
            for o in owners {
                let f = m.first(where: { $0.owner == o })!.orbs
                if occC == 0 || occO == nil {
                    occO = o; occC = f                      // claim empty
                } else if o == occO {
                    occC += f                               // reinforce
                } else if f > occC {
                    occO = o; occC = f - occC               // overpower -> keep surplus
                } else if f == occC {
                    occO = nil; occC = 0                    // mutual annihilation
                } else {
                    occC -= f                               // chip; defender holds
                }
            }
            cells[k].count = occC
            cells[k].owner = occC > 0 ? occO : nil
            if prevO != nil && cells[k].owner != nil && prevO != cells[k].owner {
                wave.events[k, default: []].append(.captured(from: prevO, by: cells[k].owner))
            } else if prevO != nil && cells[k].owner == nil && occC == 0 {
                wave.events[k, default: []].append(.annihilated)
            } else if prevO != nil && cells[k].owner == prevO && cells[k].count < prevC {
                wave.events[k, default: []].append(.chipped)
            }
        }
    }
    return collapses
}

/// Run the cascade to its fixed point. Mirrors JS `resolvePure` (same loop
/// conditions, same order, same guard) but records a playback trace.
public func resolve(_ cells: inout [Cell], _ adj: [[Int]], crackLimit: Int,
                    mode: CaptureMode) -> ResolutionTrace {
    var trace = ResolutionTrace()
    var guardCount = 0
    while guardCount < 200_000 {
        guardCount += 1
        if distinctOwners(cells).count <= 1 { break }
        let ex = findExploding(cells, adj)
        if ex.isEmpty { break }
        trace.chain += ex.count
        var wave = Wave(exploding: ex, flights: [], events: [:], cellsAfter: [])
        trace.collapses += applyWave(&cells, adj, crackLimit: crackLimit,
                                     mode: mode, exploding: ex, wave: &wave)
        wave.cellsAfter = cells
        trace.waves.append(wave)
    }
    return trace
}
