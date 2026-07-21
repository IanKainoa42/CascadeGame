/// The five per-turn actions. Mirrors the JS `MOVES` table / `onClick` switch.
public enum MoveKind: String, Codable, CaseIterable, Sendable {
    case seed       // drop one orb on an empty or own cell (unlimited)
    case catalyst   // BUILD: force own/empty cell straight to critical mass
    case dampen     // EBB: freeze a loaded cell for one full round
    case siphon     // EBB: pull one orb off any loaded cell
    case bulwark    // REDIRECT: wall an empty cell for one full round
}

public struct Move: Equatable, Codable, Sendable {
    public var kind: MoveKind
    public var cell: Int
    public init(kind: MoveKind, cell: Int) { self.kind = kind; self.cell = cell }
}

/// Why a move is illegal. Mirrors the guard conditions in the JS `onClick`.
public enum MoveError: Error, Equatable, Sendable {
    case gameOver
    case cellIsVoid
    case cellIsWall
    case notYourCell           // seed/catalyst on an enemy-owned cell
    case cellEmpty             // dampen/siphon need a loaded cell
    case cellOccupied          // bulwark needs an empty cell
    case noCharges
    /// Catalyst requires an opposing orb on the board (the v1.5 turn-1 auto-win fix):
    /// with a single owner the cascade is suppressed, so the over-critical cell
    /// would linger as a landmine.
    case catalystNeedsEnemy
}
