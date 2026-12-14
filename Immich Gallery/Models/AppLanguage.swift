import Foundation

/// An explicit choice overrides the Apple TV language only within the app.
enum AppLanguage: String, CaseIterable {
    case system
    case english = "en"
    case german = "de"

    /// Existing installs receive the one-time choice; new installs follow the system.
    static func shouldPrompt(existingInstall: Bool, completed: Bool) -> Bool {
        existingInstall && !completed
    }

    var locale: Locale {
        switch self {
        case .system: .autoupdatingCurrent
        case .english, .german: Locale(identifier: rawValue)
        }
    }
}
