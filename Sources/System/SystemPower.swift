import Foundation

/// Reads and changes the Mac's own display-off time. Reading needs nothing special. Changing it
/// is protected by macOS (it needs administrator rights), so the change is made by `pmset` run
/// through the standard macOS administrator prompt: macOS shows its own dialog, and FaceUnlock
/// never sees the password.
enum SystemPower {
    static func read() -> PowerSettings { PowerSettings.parse(run("/usr/bin/pmset", ["-g", "custom"])) }

    static func lockDelay() -> String? { LockDelay.describe(run("/usr/sbin/sysadminctl", ["-screenLock", "status"])) }

    /// True if macOS accepted the change. False if the prompt was cancelled or the change failed.
    static func setDisplayOff(_ minutes: Int, onBattery: Bool) -> Bool {
        // Only a whole number from our own list ever reaches the command.
        guard PowerSettings.displayOffChoices.contains(minutes) || (0...1440).contains(minutes) else { return false }
        let command = "/usr/bin/pmset \(onBattery ? "-b" : "-c") displaysleep \(minutes)"
        let script = "do shell script \"\(command)\" with prompt \"FaceUnlock wants to change when your display turns off.\" with administrator privileges"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    private static func run(_ path: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        guard (try? process.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
