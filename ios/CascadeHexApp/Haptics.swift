import UIKit

/// Haptic event points for the cascade choreography. Kept tiny and stateless;
/// generators are re-created lazily and prepared before play.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let notice = UINotificationFeedbackGenerator()

    /// An orb placed (seed) or a special move cast.
    static func place() { light.impactOccurred() }
    /// One cascade wave landed. Intensity scales gently with wave size.
    static func wave(size: Int) {
        medium.impactOccurred(intensity: min(1.0, 0.5 + Double(size) * 0.08))
    }
    /// Orbs splatting off a Bulwark wall.
    static func deflect() { rigid.impactOccurred() }
    /// A frozen cell soaked a hit.
    static func absorb() { rigid.impactOccurred(intensity: 0.7) }
    /// A cell collapsed to a void.
    static func collapse() { medium.impactOccurred(intensity: 1.0) }
    static func win() { notice.notificationOccurred(.success) }
    static func lose() { notice.notificationOccurred(.error) }
    static func invalid() { notice.notificationOccurred(.warning) }
}
