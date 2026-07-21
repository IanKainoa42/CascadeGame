/// mulberry32 — the cross-language deterministic RNG contract.
///
/// Must remain bit-identical to the JS implementation in tools/gen-fixtures.mjs:
/// ```js
/// a = (a + 0x6D2B79F5) >>> 0;
/// let t = a;
/// t = Math.imul(t ^ (t >>> 15), t | 1);
/// t = (t ^ (t + Math.imul(t ^ (t >>> 7), t | 61))) >>> 0;
/// return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
/// ```
/// JS bitwise ops coerce to 32-bit; UInt32 wrapping arithmetic reproduces them
/// exactly (`>>>` == `>>` on UInt32, `Math.imul` == `&*`).
public struct SeededRNG: Sendable {
    private var a: UInt32

    public init(seed: UInt32) { self.a = seed }

    /// Uniform Double in [0, 1) — same sequence as the JS generator.
    public mutating func next() -> Double {
        a = a &+ 0x6D2B_79F5
        var t = a
        t = (t ^ (t >> 15)) &* (t | 1)
        t = t ^ (t &+ ((t ^ (t >> 7)) &* (t | 61)))
        return Double(t ^ (t >> 14)) / 4_294_967_296.0
    }
}
