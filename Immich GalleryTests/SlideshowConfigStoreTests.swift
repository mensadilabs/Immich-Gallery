import Foundation
import Testing
@testable import Immich_Gallery

struct SlideshowConfigStoreTests {
    @Test func savesPerAccountAndPreservesExplicitAllPhotos() throws {
        let suite = "SlideshowConfigStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = SlideshowConfigStore(userID: "first", defaults: defaults)
        let second = SlideshowConfigStore(userID: "second", defaults: defaults)
        let config = SlideshowConfig(albumIds: ["album"], personIds: ["person"])

        #expect(first.load() == nil)
        first.save(config, migratedFromServer: true)
        #expect(first.load() == .init(config: config, migratedFromServer: true))
        #expect(second.load() == nil)

        first.save(.empty, migratedFromServer: true)
        #expect(first.load() == .init(config: .empty, migratedFromServer: true))
        #expect(second.load() == nil)
    }
}
