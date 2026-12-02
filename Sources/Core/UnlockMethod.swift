import Foundation

/// How the Mac was opened, as far as can be told from outside the lock screen.
enum UnlockMethod: Equatable {
    case face, touchID, password

    /// A password is several key presses ending just before the screen opens. Touch ID has none, or
    /// a single press from waking the screen earlier. An unlock by Apple Watch looks the same as
    /// Touch ID, which is close enough to show the same tick.
    /// - Parameters:
    ///   - keysTyped: key presses since the screen was locked.
    ///   - keyboardIdle: how long ago the last one was.
    static func guess(byFace: Bool, keyboardIdle: TimeInterval, keysTyped: Int) -> UnlockMethod {
        if byFace { return .face }
        return keysTyped >= 3 && keyboardIdle < 3 ? .password : .touchID
    }
}
