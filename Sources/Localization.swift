import Foundation

enum AppLanguage: String, CaseIterable {
    case english = "en"
    case russian = "ru"

    static let preferenceKey = "appLanguage"
    static let systemDefault = preferred(in: Locale.preferredLanguages)

    static func preferred(in languages: [String]) -> AppLanguage {
        for language in languages {
            if let code = Locale(identifier: language).language.languageCode?.identifier,
               let supported = AppLanguage(rawValue: code) {
                return supported
            }
        }
        return .english
    }

    static var current: AppLanguage {
        let saved = UserDefaults.standard.string(forKey: preferenceKey)
        return saved.flatMap(AppLanguage.init(rawValue:)) ?? systemDefault
    }

    var name: String { self == .english ? "English" : "Русский" }
    var locale: Locale { Locale(identifier: self == .english ? "en_US" : "ru_RU") }

    private static let bundles = Dictionary(uniqueKeysWithValues: allCases.map { language in
        let url = Bundle.main.url(forResource: language.rawValue, withExtension: "lproj")
        return (language, url.flatMap(Bundle.init(url:)) ?? .main)
    })

    var bundle: Bundle { Self.bundles[self] ?? .main }
}

func localized(_ key: String, _ arguments: String...) -> String {
    let language = AppLanguage.current
    let text = language.bundle.localizedString(forKey: key, value: nil, table: nil)
    guard !arguments.isEmpty else { return text }
    return String(format: text, locale: language.locale, arguments: arguments)
}
