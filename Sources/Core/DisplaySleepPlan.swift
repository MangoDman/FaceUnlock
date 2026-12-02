import Foundation

/// After FaceUnlock locks the Mac itself (you stepped away), macOS turns the display off a few
/// seconds later whatever the Lock Screen settings say; that is how a forced lock works since
/// Sonoma. This works out how long to keep the display on instead, so it goes off when the Mac's
/// own "turn display off when inactive" setting says it should.
enum DisplaySleepPlan {
    /// With the setting at Never, keep it up for this long, not for ever.
    static let neverLimit: TimeInterval = 30 * 60

    /// - Parameters:
    ///   - minutes: the Mac's setting for the power source in use; 0 means Never.
    ///   - idle: how long the Mac has already been idle, which macOS counts too.
    /// - Returns: how long to keep the display on, or nil if the setting would already have turned it
    ///   off (or is unknown), so nothing should be held.
    static func hold(settingMinutes minutes: Int?, idle: TimeInterval) -> TimeInterval? {
        guard let minutes, minutes >= 0 else { return nil }
        if minutes == 0 { return neverLimit }
        let remaining = TimeInterval(minutes * 60) - idle
        return remaining >= 5 ? remaining : nil
    }
}
