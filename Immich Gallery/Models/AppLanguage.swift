import Foundation

/// An explicit choice overrides the Apple TV language only within the app.
enum AppLanguage: String, CaseIterable {
    case system
    case english = "en"
    case german = "de"

    /// Existing installs using a non-English system language receive the one-time choice.
    static func shouldPrompt(
        existingInstall: Bool,
        completed: Bool,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> Bool {
        guard existingInstall, !completed, let primaryLanguage = preferredLanguages.first else {
            return false
        }
        return Locale(identifier: primaryLanguage).language.languageCode?.identifier.lowercased() != "en"
    }

    var locale: Locale {
        switch self {
        case .system: .autoupdatingCurrent
        case .english, .german: Locale(identifier: rawValue)
        }
    }
}
