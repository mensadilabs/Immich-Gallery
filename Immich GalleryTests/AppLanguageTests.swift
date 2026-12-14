import Foundation
import Testing
@testable import Immich_Gallery

struct AppLanguageTests {
    @Test func systemIsDefaultAndExplicitLanguagesResolve() {
        #expect(AppLanguage.system.rawValue == "system")
        #expect(AppLanguage.english.locale.identifier == "en")
        #expect(AppLanguage.german.locale.identifier == "de")
        #expect(AppLanguage.system.locale == .autoupdatingCurrent)
    }

    @Test func onlyExistingNonEnglishInstallsArePromptedOnce() {
        #expect(AppLanguage.shouldPrompt(existingInstall: true, completed: false, preferredLanguages: ["de-DE", "en-US"]))
        #expect(AppLanguage.shouldPrompt(existingInstall: true, completed: false, preferredLanguages: ["fr-FR"]))
        #expect(!AppLanguage.shouldPrompt(existingInstall: true, completed: false, preferredLanguages: ["en"]))
        #expect(!AppLanguage.shouldPrompt(existingInstall: true, completed: false, preferredLanguages: ["en-GB", "de-DE"]))
        #expect(!AppLanguage.shouldPrompt(existingInstall: true, completed: false, preferredLanguages: []))
        #expect(!AppLanguage.shouldPrompt(existingInstall: true, completed: true, preferredLanguages: ["de-DE"]))
        #expect(!AppLanguage.shouldPrompt(existingInstall: false, completed: false, preferredLanguages: ["de-DE"]))
    }

    @Test func timelineMonthsFollowTheSelectedLocale() {
        #expect(TimelineView.monthLabel(for: "2024-03-01", locale: Locale(identifier: "de")) == "März 2024")
        #expect(TimelineView.monthLabel(for: "2024-03-01", locale: Locale(identifier: "en")) == "March 2024")
    }

    @Test func germanCatalogContainsCoreTranslations() throws {
        let url = try #require(Bundle.main.url(forResource: "de", withExtension: "lproj"))
        let bundle = try #require(Bundle(url: url))
        #expect(bundle.localizedString(forKey: "Language", value: nil, table: nil) == "Sprache")
        #expect(bundle.localizedString(forKey: "Settings", value: nil, table: nil) == "Einstellungen")
        #expect(bundle.localizedString(forKey: "missing.translation.key", value: nil, table: nil) == "missing.translation.key")
    }
}
