import Foundation

/// The choices that decide how hard the Mac is to open. They are kept in the keychain rather
/// than the preferences file, so another program (or a launch option) can't quietly turn them
/// down, and lowering any of them asks for Touch ID or the password.
struct SecuritySettings: Codable, Equatable {
    var protection = AppModel.Protection.high
    var strictness = AppModel.Strictness.balanced
    var requiresAttention = true
    var requiresSolitude = false
    var usesSpoofModel = false
    /// Minutes before the password is needed again.
    var timeLimit = UnlockPolicy.defaultTimeLimit
    var failureLimit = 5
    var window = UnlockPolicy.Window.inactivity
    var adaptsToFace = true
    /// Days after which the password is needed even if the face works every day. 0 for never.
    var passwordDays = 0

    static let passwordDayChoices = [0, 1, 2, 3, 7, 14, 30]

    init() {}

    /// Settings saved by an earlier version have no `passwordDays`.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let fresh = SecuritySettings()
        protection = try values.decodeIfPresent(AppModel.Protection.self, forKey: .protection) ?? fresh.protection
        strictness = try values.decodeIfPresent(AppModel.Strictness.self, forKey: .strictness) ?? fresh.strictness
        requiresAttention = try values.decodeIfPresent(Bool.self, forKey: .requiresAttention) ?? fresh.requiresAttention
        requiresSolitude = try values.decodeIfPresent(Bool.self, forKey: .requiresSolitude) ?? fresh.requiresSolitude
        usesSpoofModel = try values.decodeIfPresent(Bool.self, forKey: .usesSpoofModel) ?? fresh.usesSpoofModel
        timeLimit = try values.decodeIfPresent(Int.self, forKey: .timeLimit) ?? fresh.timeLimit
        failureLimit = try values.decodeIfPresent(Int.self, forKey: .failureLimit) ?? fresh.failureLimit
        window = try values.decodeIfPresent(UnlockPolicy.Window.self, forKey: .window) ?? fresh.window
        adaptsToFace = try values.decodeIfPresent(Bool.self, forKey: .adaptsToFace) ?? fresh.adaptsToFace
        passwordDays = try values.decodeIfPresent(Int.self, forKey: .passwordDays) ?? 0
    }

    /// Zero means no limit, which is the longest.
    private static func span(_ days: Int) -> Int { days <= 0 ? .max : days }

    private static func rank(_ protection: AppModel.Protection) -> Int {
        AppModel.Protection.allCases.firstIndex(of: protection) ?? 0
    }

    /// True if any one choice here makes the Mac easier to open than in `other`.
    func isWeaker(than other: SecuritySettings) -> Bool {
        Self.rank(protection) < Self.rank(other.protection)
            || (strictness == .balanced && other.strictness == .strict)
            || (!requiresAttention && other.requiresAttention)
            || (!requiresSolitude && other.requiresSolitude)
            || (!usesSpoofModel && other.usesSpoofModel)
            || timeLimit > other.timeLimit
            || failureLimit > other.failureLimit
            || Self.span(passwordDays) > Self.span(other.passwordDays)
            || (window == .inactivity && other.window == .strict)
            // Learning adds ways of looking that will be accepted.
            || (adaptsToFace && !other.adaptsToFace)
    }

    /// Each choice from whichever of the two is harder to get past.
    func tightened(with other: SecuritySettings) -> SecuritySettings {
        var result = self
        if Self.rank(other.protection) > Self.rank(protection) { result.protection = other.protection }
        if other.strictness == .strict { result.strictness = .strict }
        result.requiresAttention = requiresAttention || other.requiresAttention
        result.requiresSolitude = requiresSolitude || other.requiresSolitude
        result.usesSpoofModel = usesSpoofModel || other.usesSpoofModel
        result.timeLimit = min(timeLimit, other.timeLimit)
        result.failureLimit = min(failureLimit, other.failureLimit)
        let days = min(Self.span(passwordDays), Self.span(other.passwordDays))
        result.passwordDays = days == .max ? 0 : days
        if other.window == .strict { result.window = .strict }
        result.adaptsToFace = adaptsToFace && other.adaptsToFace
        return result
    }
}

enum SecurityStore {
    private static let account = "security-settings"

    static var needsPermission: Bool { Keychain.needsPermission(account) }

    static func load() -> SecuritySettings {
        if let data = Keychain.read(account), let saved = try? JSONDecoder().decode(SecuritySettings.self, from: data) {
            return saved
        }
        // First run of this version, or the item is gone. Earlier choices in the preferences
        // file are honoured only where they are no weaker than the standard ones, since anything
        // can write that file. The domain is read directly so launch options are ignored.
        let old = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        var earlier = SecuritySettings()
        if let value = (old["protection"] as? String).flatMap(AppModel.Protection.init) { earlier.protection = value }
        if let value = (old["strictness"] as? String).flatMap(AppModel.Strictness.init) { earlier.strictness = value }
        if let value = old["attention"] as? Bool { earlier.requiresAttention = value }
        if let value = old["solitude"] as? Bool { earlier.requiresSolitude = value }
        if let value = old["spoofModel"] as? Bool { earlier.usesSpoofModel = value }
        if let value = old["timeLimit"] as? Int { earlier.timeLimit = max(value, 5) }
        if let value = old["failureLimit"] as? Int { earlier.failureLimit = max(value, 1) }
        if let value = (old["window"] as? String).flatMap(UnlockPolicy.Window.init) { earlier.window = value }
        if let value = old["adapts"] as? Bool { earlier.adaptsToFace = value }
        return SecuritySettings().tightened(with: earlier)
    }

    static func save(_ settings: SecuritySettings) {
        // Unit tests run inside the app; they must not change the user's own choices.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              let data = try? JSONEncoder().encode(settings) else { return }
        Keychain.write(data, account: account)
    }
}
