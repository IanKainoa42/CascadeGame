import SwiftUI

/// The game's palette, lifted from the CSS custom properties of
/// prototypes/cascade-hex.html. Dark-only by design.
enum Theme {
    static let background = Color(hex: 0x080C18)
    static let panel = Color(hex: 0x0E1426)
    static let panel2 = Color(hex: 0x131B30)
    static let boardFill = Color(hex: 0x0B1122)
    static let cellEmpty = Color(hex: 0x18213C)
    static let cellVoid = Color(hex: 0x05080F)
    static let ink = Color(hex: 0xE8EDF9)
    static let muted = Color(hex: 0x8E9AB8)
    static let line = Color.white.opacity(0.07)

    /// Player orb colors, in seat order: Cyan, Rose, Amber, Violet.
    static let players: [Color] = [
        Color(hex: 0x22D3EE), Color(hex: 0xFB7185),
        Color(hex: 0xF5B53D), Color(hex: 0xA78BFA),
    ]
    static let playerNames = ["Cyan", "Rose", "Amber", "Violet"]

    static let neutralOrb = Color(hex: 0x6B7AA0)
    static let hint = Color(hex: 0xFFD56A)
    static let frost = Color(hex: 0xA0E6FF)
    static let wallStripeA = Color(hex: 0x3C4270)
    static let wallStripeB = Color(hex: 0x2A2F52)
    static let wallAccent = Color(hex: 0xC9B6FF)

    static func playerColor(_ p: Int?) -> Color {
        guard let p, p >= 0, p < players.count else { return neutralOrb }
        return players[p]
    }
    static func playerName(_ p: Int) -> String {
        p >= 0 && p < playerNames.count ? playerNames[p] : "P\(p + 1)"
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}
