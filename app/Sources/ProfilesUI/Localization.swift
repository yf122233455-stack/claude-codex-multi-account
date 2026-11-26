// Simplified Chinese localization for Claude Profiles.
import Foundation
import Observation
import ProfilesCore

enum DisplayLanguage: String, CaseIterable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var optionTitle: String {
        switch self {
        case .simplifiedChinese: return "简体中文"
        case .english: return "English"
        }
    }
}

@Observable
final class LanguageSettings {
    private static let preferenceKey = "ClaudeProfilesLanguage"
    static let shared = LanguageSettings(defaults: .standard)

    private let defaults: UserDefaults
    var language: DisplayLanguage {
        didSet { defaults.set(language.rawValue, forKey: Self.preferenceKey) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let saved = defaults.string(forKey: Self.preferenceKey)
        language = saved.flatMap(DisplayLanguage.init(rawValue:)) ?? .simplifiedChinese
    }
}

public enum L10n {
    private static let chineseBundle: Bundle? = {
        // The installed app ships the SwiftPM bundle in Contents/Resources.
        // Package executables, such as the snapshot runner, use Bundle.module.
        let bundledResources = Bundle.main.resourceURL?
            .appendingPathComponent("Profiles_ProfilesUI.bundle")
        let resources = bundledResources.flatMap(Bundle.init(url:)) ?? Bundle.module
        // Some versions of SwiftPM lowercase the packaged localization name.
        guard let name = resources.localizations.first(where: {
            $0.caseInsensitiveCompare(DisplayLanguage.simplifiedChinese.rawValue) == .orderedSame
        }) else { return nil }
        return resources.url(forResource: name, withExtension: "lproj").flatMap(Bundle.init(url:))
    }()

    public static func text(_ key: String) -> String {
        switch LanguageSettings.shared.language {
        case .simplifiedChinese:
            return chineseBundle?.localizedString(forKey: key, value: key, table: nil) ?? key
        case .english:
            return key
        }
    }

    public static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), arguments: arguments)
    }
}

public extension ProfileStat {
    var displayName: String { isDefault ? L10n.text("Claude (default)") : name }
}
