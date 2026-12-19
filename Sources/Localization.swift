import Foundation

// Language selection is an app preference, independent of Codex configuration.
enum InterfaceLanguage: String, CaseIterable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    var title: String {
        switch self {
        case .system: return L10n.text("跟随系统")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }
}

enum L10n {
    private static let preferenceKey = "InterfaceLanguage"

    static var selection: InterfaceLanguage {
        get { InterfaceLanguage(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .system }
        set {
            if newValue == .system { UserDefaults.standard.removeObject(forKey: preferenceKey) }
            else { UserDefaults.standard.set(newValue.rawValue, forKey: preferenceKey) }
        }
    }

    private static var bundle: Bundle {
        let language = selection
        guard language != .system,
              let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
              let localized = Bundle(path: path) else { return .main }
        return localized
    }

    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let translation = bundle.localizedString(forKey: key, value: key, table: nil)
        return arguments.isEmpty ? translation : String(format: translation, arguments: arguments)
    }

    static func core(_ key: String, _ arguments: CVarArg...) -> String {
        let resources = bundle
        let translation = resources.localizedString(forKey: key, value: key, table: "Core")
        let result = translation == key ? resources.localizedString(forKey: key, value: key, table: nil) : translation
        return arguments.isEmpty ? result : String(format: result, arguments: arguments)
    }
}
