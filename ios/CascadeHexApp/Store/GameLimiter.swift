import Foundation
import Observation

/// Free-tier gate: 3 games per calendar day. Counts games *started*.
/// UserDefaults is the source of truth, mirrored to iCloud key-value storage
/// so a reinstall doesn't trivially reset the counter.
@MainActor @Observable
final class GameLimiter {
    static let freeGamesPerDay = 3
    private static let countKey = "cascadehex.dailyGames.count"
    private static let dayKey = "cascadehex.dailyGames.day"

    private(set) var gamesStartedToday: Int = 0

    init() { reload() }

    /// Day stamp like "2026-07-16" in the user's current calendar/timezone.
    private static func todayStamp() -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    func reload() {
        let defaults = UserDefaults.standard
        let cloud = NSUbiquitousKeyValueStore.default
        cloud.synchronize()
        let today = Self.todayStamp()
        // take the max of local and cloud counters for today (anti-reinstall)
        var count = 0
        if defaults.string(forKey: Self.dayKey) == today {
            count = max(count, defaults.integer(forKey: Self.countKey))
        }
        if cloud.string(forKey: Self.dayKey) == today {
            count = max(count, Int(cloud.longLong(forKey: Self.countKey)))
        }
        gamesStartedToday = count
    }

    var remainingToday: Int { max(0, Self.freeGamesPerDay - gamesStartedToday) }

    func canStartGame(unlocked: Bool) -> Bool {
        if unlocked { return true }
        reload()
        return gamesStartedToday < Self.freeGamesPerDay
    }

    func recordGameStart(unlocked: Bool) {
        guard !unlocked else { return } // unlimited: don't bother counting
        reload()
        gamesStartedToday += 1
        let today = Self.todayStamp()
        let defaults = UserDefaults.standard
        defaults.set(today, forKey: Self.dayKey)
        defaults.set(gamesStartedToday, forKey: Self.countKey)
        let cloud = NSUbiquitousKeyValueStore.default
        cloud.set(today, forKey: Self.dayKey)
        cloud.set(Int64(gamesStartedToday), forKey: Self.countKey)
        cloud.synchronize()
    }
}
