/// One hex cell. Mirrors the JS cell object
/// `{owner, count, cracks, isVoid, frozen, wall}` in prototypes/cascade-hex.html.
public struct Cell: Equatable, Hashable, Codable, Sendable {
    /// Owning player index, or nil for a neutral cell.
    public var owner: Int?
    /// Orbs on the cell.
    public var count: Int
    /// Burst damage accrued; at `crackLimit` the cell collapses to a void.
    public var cracks: Int
    /// Collapsed cells leave the board permanently.
    public var isVoid: Bool
    /// Turns of Dampen ice remaining. A frozen cell cannot burst and soaks
    /// incoming orbs without changing owner.
    public var frozen: Int
    /// Turns of Bulwark wall remaining. A wall cell cannot burst, blocks all
    /// incoming orbs, and cannot be played on.
    public var wall: Int

    public init(owner: Int? = nil, count: Int = 0, cracks: Int = 0,
                isVoid: Bool = false, frozen: Int = 0, wall: Int = 0) {
        self.owner = owner
        self.count = count
        self.cracks = cracks
        self.isVoid = isVoid
        self.frozen = frozen
        self.wall = wall
    }

    /// Decode from the fixtures' compact wire format `[o, c, k, v, f, w]`
    /// where `o == -1` means no owner.
    public init(wire: [Int]) {
        self.init(owner: wire[0] == -1 ? nil : wire[0],
                  count: wire[1], cracks: wire[2],
                  isVoid: wire[3] != 0, frozen: wire[4], wall: wire[5])
    }

    /// Encode to the compact wire format (for test-failure diffs).
    public var wire: [Int] {
        [owner ?? -1, count, cracks, isVoid ? 1 : 0, frozen, wall]
    }
}
