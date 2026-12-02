import Foundation

/// Decides whether a wake notice means "someone may be about to use this Mac".
///
/// Waking arrives as several notices a few hundred milliseconds apart (the system wakes, the
/// display wakes, the screen saver stops), and some wakes never light the display at all: a
/// maintenance wake, or a USB plug. A face scan starts the camera, so only a real wake counts,
/// and one real wake counts once.
struct WakeGate {
    /// Notices closer together than this are the same wake.
    var window: TimeInterval = 2
    private var lastAccepted: TimeInterval?

    enum Verdict: Equatable {
        case accepted
        case displayOff, lidClosed, repeatOfLastWake
    }

    mutating func check(displayIsOn: Bool, lidIsClosed: Bool, at now: TimeInterval) -> Verdict {
        guard displayIsOn else { return .displayOff }
        guard !lidIsClosed else { return .lidClosed }
        if let lastAccepted, now - lastAccepted < window { return .repeatOfLastWake }
        lastAccepted = now
        return .accepted
    }
}
