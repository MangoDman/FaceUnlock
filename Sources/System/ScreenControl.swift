import AppKit
import CoreGraphics
import IOKit
import LocalAuthentication
import IOKit.pwr_mgt
import IOKit.ps

enum Screen {
    static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    /// False when another user has switched in front of this one.
    static var isOnConsole: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["kCGSSessionOnConsoleKey"] as? Bool ?? false
    }

    /// False with the lid closed (clamshell mode): the camera can't see anyone.
    static var builtInDisplayIsActive: Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetActiveDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) != 0 && CGDisplayIsAsleep($0) == 0 }
    }

    /// True with the lid shut. Read from the power manager's own state; false on a Mac with no lid.
    static var lidIsClosed: Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let value = IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return (value?.takeRetainedValue() as? Bool) ?? false
    }

    private static func idle(_ type: CGEventType) -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: type)
    }

    /// Seconds since the user last touched the keyboard or trackpad.
    static var userIdleTime: TimeInterval {
        [CGEventType.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel, .flagsChanged].map(idle).min() ?? 0
    }

    static var keyboardIdleTime: TimeInterval { idle(.keyDown) }

    /// Key presses so far this session, for counting how many were typed between two moments.
    static var keyDownCount: Int {
        Int(CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown))
    }

    /// Whether Touch ID can be used right now (a Touch ID keyboard that is in reach, or the built-in
    /// sensor with the lid open).
    static var touchIDAvailable: Bool {
        var error: NSError?
        let context = LAContext()
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
            && context.biometryType == .touchID
    }

    static func lockNow() {
        typealias Lock = @convention(c) () -> Int32
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(handle, "SACLockScreenImmediate") else { return }
        _ = unsafeBitCast(symbol, to: Lock.self)()
    }

    /// The Mac's own "turn display off when inactive" setting, in minutes, for the power source it is
    /// on now. 0 is Never. Nil if it can't be read. Read from `pmset`, which reports the same values
    /// as the Lock Screen settings.
    static var displaySleepMinutes: Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? else { return nil }
        let pmset = Process()
        pmset.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        pmset.arguments = ["-g", "custom"]
        let pipe = Pipe()
        pmset.standardOutput = pipe
        pmset.standardError = Pipe()
        guard (try? pmset.run()) != nil else { return nil }
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        pmset.waitUntilExit()
        // "Battery Power:" and "AC Power:" each start a block of settings.
        var inBlock = false
        for line in output.split(separator: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasSuffix(":") { inBlock = text.dropLast() == source; continue }
            if inBlock, text.hasPrefix("displaysleep") {
                return Int(text.split(whereSeparator: \.isWhitespace).last ?? "")
            }
        }
        return nil
    }

    static func declareUserActivity() {
        var id: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("FaceUnlock: you're looking at the screen" as CFString,
                                         kIOPMUserActiveLocal, &id)
    }
}

/// Keeps the display on while you're trying to get in, so it doesn't go black part way through a
/// head turn or before you can try again. Always lets go by itself.
@MainActor
final class DisplayHold {
    private var assertion = IOPMAssertionID(0)

    var isHolding: Bool { assertion != 0 }

    /// Keeps the display on for at most `seconds` from now.
    func hold(for seconds: TimeInterval) {
        release()
        // Restarts the lock screen's own countdown to turning the display off.
        Screen.declareUserActivity()
        IOPMAssertionCreateWithDescription(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, "FaceUnlock is looking for you" as CFString,
            nil, nil, nil, seconds, kIOPMAssertionTimeoutActionRelease as CFString, &assertion)
    }

    func release() {
        if assertion != 0 { IOPMAssertionRelease(assertion) }
        assertion = 0
    }
}

/// Types the saved password into the lock screen. This is the one place the password leaves the
/// keychain; every event is preceded by a check that the screen is still locked, so it can't
/// land in an app.
enum PasswordTyper {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestTrust() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    private enum Key {
        static let `return`: CGKeyCode = 0x24, delete: CGKeyCode = 0x33
        static let command: CGKeyCode = 0x37, rightArrow: CGKeyCode = 0x7C
    }

    /// The lock screen's field drops events that arrive back to back. Command keys need longer.
    private static let gap: useconds_t = 12_000
    private static let characterGap: useconds_t = 4_000

    /// One key going down or up. Refuses as soon as the screen is no longer locked.
    private static func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags, characters: [UniChar],
                             from source: CGEventSource?) -> Bool {
        guard Screen.isLocked, Screen.isOnConsole,
              let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return false }
        event.flags = flags
        if !characters.isEmpty {
            event.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters)
        }
        event.post(tap: .cghidEventTap)
        usleep(characters.isEmpty ? gap : characterGap)
        return true
    }

    private static func tap(_ key: CGKeyCode, flags: CGEventFlags = [], characters: [UniChar] = [],
                            from source: CGEventSource?) -> Bool {
        post(key, down: true, flags: flags, characters: characters, from: source)
            && post(key, down: false, flags: flags, characters: characters, from: source)
    }

    /// Empties the password field. Uses only keys that are the same on every keyboard layout,
    /// with Command really held down, because some fields ignore a flag on its own.
    private static func clearField(from source: CGEventSource?) -> Bool {
        let held = post(Key.command, down: true, flags: .maskCommand, characters: [], from: source)
        let cleared = held
            && tap(Key.rightArrow, flags: .maskCommand, from: source)
            && tap(Key.delete, flags: .maskCommand, from: source)
        // Always let go, so Command can't be left stuck down.
        return post(Key.command, down: false, flags: [], characters: [], from: source) && cleared
    }

    /// Clears the field, types the password one character at a time and presses Return.
    static func type(_ password: String) -> Bool {
        guard isTrusted, Screen.isLocked, Screen.isOnConsole else { return false }
        let source = CGEventSource(stateID: .hidSystemState)
        guard clearField(from: source) else { return false }
        for character in password {
            guard tap(0, characters: Array(String(character).utf16), from: source) else { return false }
        }
        return tap(Key.return, from: source)
    }
}
