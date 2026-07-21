/// Axial hex coordinate. Mirrors the `[q, r]` pairs of the JS `genCoords`.
public struct Hex: Equatable, Hashable, Codable, Sendable {
    public var q: Int
    public var r: Int
    public init(q: Int, r: Int) { self.q = q; self.r = r }
}

/// The six axial neighbour directions, in the exact order of the JS `DIRS`.
/// Order matters: adjacency lists are built in this order, and the instant-mode
/// tie-break follows first-arrival order which flows from it.
public let hexDirections: [(dq: Int, dr: Int)] = [
    (1, 0), (1, -1), (0, -1), (-1, 0), (-1, 1), (0, 1),
]

/// All axial coords within `radius` of the origin, in the exact iteration
/// order of the JS `genCoords(N)`: q outer loop ascending, r inner ascending.
public func genCoords(radius: Int) -> [Hex] {
    var out: [Hex] = []
    for q in -radius...radius {
        for r in -radius...radius where max(abs(q), abs(r), abs(q + r)) <= radius {
            out.append(Hex(q: q, r: r))
        }
    }
    return out
}

/// Neighbour index lists per cell, in `hexDirections` order (mirrors `buildAdj`).
public func buildAdjacency(_ coords: [Hex]) -> [[Int]] {
    var index: [Hex: Int] = [:]
    for (i, c) in coords.enumerated() { index[c] = i }
    return coords.map { c in
        var out: [Int] = []
        for d in hexDirections {
            if let j = index[Hex(q: c.q + d.dq, r: c.r + d.dr)] { out.append(j) }
        }
        return out
    }
}

/// Total cell count of a hexagonal board: 3r(r+1)+1 (61 at radius 4).
public func cellCount(radius: Int) -> Int { 3 * radius * (radius + 1) + 1 }
