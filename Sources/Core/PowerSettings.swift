import Foundation

/// The Mac's own "turn display off when inactive" times, as macOS keeps them (System Settings,
/// Lock Screen). Read from `pmset`; changing them takes administrator rights (see `SystemPower`).
struct PowerSettings: Equatable {
    /// Minutes; 0 is Never. Nil where this Mac has no such setting (no battery, for instance).
    var batteryDisplayOff: Int?
    var adapterDisplayOff: Int?

    /// The choices offered, in minutes. What System Settings offers can differ a little by Mac;
    /// a value set some other way is added to the list when it is shown.
    static let displayOffChoices = [0, 1, 2, 5, 10, 15, 30, 60, 120, 180]

    /// Reads the output of `pmset -g custom`: "Battery Power:" and "AC Power:" each start a block.
    static func parse(_ output: String) -> PowerSettings {
        var result = PowerSettings()
        var block: String?
        for line in output.split(separator: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasSuffix(":") { block = String(text.dropLast()); continue }
            guard text.hasPrefix("displaysleep"), let minutes = Int(text.split(whereSeparator: \.isWhitespace).last ?? "") else { continue }
            switch block {
            case "Battery Power": result.batteryDisplayOff = minutes
            case "AC Power": result.adapterDisplayOff = minutes
            default: break
            }
        }
        return result
    }

    static func title(_ minutes: Int) -> String {
        switch minutes {
        case 0: "Never"
        case 1: "1 minute"
        case ..<60: "\(minutes) minutes"
        case 60: "1 hour"
        default: minutes % 60 == 0 ? "\(minutes / 60) hours" : "\(minutes) minutes"
        }
    }

    /// The choices to show, with the current value included even if it is not one of ours.
    static func choices(including current: Int?) -> [Int] {
        guard let current, !displayOffChoices.contains(current) else { return displayOffChoices }
        return (displayOffChoices + [current]).sorted()
    }
}

/// How soon the password is needed after the display turns off or the screen saver starts,
/// from the output of `sysadminctl -screenLock status`.
enum LockDelay {
    static func describe(_ output: String) -> String? {
        let text = output.lowercased()
        guard text.contains("screenlock delay is") else { return nil }
        if text.contains("immediate") { return "Immediately" }
        if text.contains("off") { return "Never" }
        let digits = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard let seconds = digits.last else { return nil }
        return seconds < 60 ? "After \(seconds) seconds" : "After " + PowerSettings.title(seconds / 60)
    }
}
