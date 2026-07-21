/// Complete game state. A value type: copy = snapshot (used for replay and
/// for the AI's simulations). Codable so online matches can ship it (or be
/// rebuilt from move history) and tests can compare against JSON fixtures.
public struct GameState: Equatable, Codable, Sendable {
    public var config: GameConfig
    public var cells: [Cell]
    /// Index of the player to move.
    public var current: Int
    /// Remaining special-move charges, per player.
    public var charges: [[MoveKind: Int]]
    /// Whether each player has made at least one move (drives turn-skip logic).
    public var hasMoved: [Bool]
    /// Whether each player has ever had orbs on the board. A player is only
    /// eliminated after being *established and then wiped* — never for playing
    /// a non-placing move like Bulwark on turn one (the v1.6 fix).
    public var everOwned: [Bool]
    public var alive: [Bool]
    public var gameOver: Bool
    public var winner: Int?

    /// Adjacency is derived from config, cached here for engine calls.
    /// Not part of equality or coding — rebuilt on decode.
    public private(set) var adjacency: [[Int]]

    enum CodingKeys: String, CodingKey {
        case config, cells, current, charges, hasMoved, everOwned, alive, gameOver, winner
    }

    public static func == (lhs: GameState, rhs: GameState) -> Bool {
        lhs.config == rhs.config && lhs.cells == rhs.cells && lhs.current == rhs.current
            && lhs.charges == rhs.charges && lhs.hasMoved == rhs.hasMoved
            && lhs.everOwned == rhs.everOwned && lhs.alive == rhs.alive
            && lhs.gameOver == rhs.gameOver && lhs.winner == rhs.winner
    }

    public init(config: GameConfig) {
        let coords = genCoords(radius: config.radius)
        self.config = config
        self.cells = coords.map { _ in Cell() }
        self.current = 0
        self.charges = (0..<config.players).map { _ in GameConfig.defaultCharges }
        self.hasMoved = Array(repeating: false, count: config.players)
        self.everOwned = Array(repeating: false, count: config.players)
        self.alive = Array(repeating: true, count: config.players)
        self.gameOver = false
        self.winner = nil
        self.adjacency = buildAdjacency(coords)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let config = try c.decode(GameConfig.self, forKey: .config)
        self.config = config
        self.cells = try c.decode([Cell].self, forKey: .cells)
        self.current = try c.decode(Int.self, forKey: .current)
        self.charges = try c.decode([[MoveKind: Int]].self, forKey: .charges)
        self.hasMoved = try c.decode([Bool].self, forKey: .hasMoved)
        self.everOwned = try c.decode([Bool].self, forKey: .everOwned)
        self.alive = try c.decode([Bool].self, forKey: .alive)
        self.gameOver = try c.decode(Bool.self, forKey: .gameOver)
        self.winner = try c.decodeIfPresent(Int.self, forKey: .winner)
        self.adjacency = buildAdjacency(genCoords(radius: config.radius))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(config, forKey: .config)
        try c.encode(cells, forKey: .cells)
        try c.encode(current, forKey: .current)
        try c.encode(charges, forKey: .charges)
        try c.encode(hasMoved, forKey: .hasMoved)
        try c.encode(everOwned, forKey: .everOwned)
        try c.encode(alive, forKey: .alive)
        try c.encode(gameOver, forKey: .gameOver)
        try c.encodeIfPresent(winner, forKey: .winner)
    }

    /// Total orbs owned by player `p`. Mirrors JS `ownsCount(p)`.
    public func orbCount(of p: Int) -> Int {
        var s = 0
        for cell in cells where cell.owner == p && cell.count > 0 { s += cell.count }
        return s
    }

    /// Whether any opponent of `me` has orbs on the board. Mirrors JS `enemyPresent`.
    public func enemyPresent(for me: Int) -> Bool {
        cells.contains { $0.count > 0 && $0.owner != nil && $0.owner != me }
    }
}
