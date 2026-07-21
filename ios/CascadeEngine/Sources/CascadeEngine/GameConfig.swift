public enum CaptureMode: String, Codable, Sendable {
    /// Arriving force must out-number the defender; equal annihilates; fewer chips.
    case clash
    /// Classic rule: any arriving orb hijacks the cell and stacks on top.
    case instant
}

/// Terrain decay presets. Mirrors JS `DECAY={stable:99,normal:3,brittle:2}`.
public enum Terrain: String, Codable, Sendable {
    case stable, normal, brittle
    public var crackLimit: Int {
        switch self {
        case .stable: return 99
        case .normal: return 3
        case .brittle: return 2
        }
    }
}

/// Per-game configuration. Mirrors the JS `settings` + `MOVES` charge table.
public struct GameConfig: Equatable, Codable, Sendable {
    public var players: Int
    /// Board radius: 2 (19 hexes), 3 (37), 4 (61).
    public var radius: Int
    public var captureMode: CaptureMode
    public var crackLimit: Int

    /// Starting charges per player. Mirrors the JS `MOVES` table
    /// (seed unlimited; catalyst 2, dampen 3, siphon 3, bulwark 2).
    public static let defaultCharges: [MoveKind: Int] = [
        .catalyst: 2, .dampen: 3, .siphon: 3, .bulwark: 2,
    ]

    public init(players: Int = 2, radius: Int = 4,
                captureMode: CaptureMode = .clash, crackLimit: Int = 3) {
        self.players = players
        self.radius = radius
        self.captureMode = captureMode
        self.crackLimit = crackLimit
    }
}
