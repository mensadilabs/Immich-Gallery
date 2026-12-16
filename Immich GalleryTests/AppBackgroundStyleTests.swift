import Testing
@testable import Immich_Gallery

struct AppBackgroundStyleTests {
    @Test func metallicIsAvailableAndPersistsAsAStyle() {
        #expect(AppBackgroundStyle.allCases.contains(.metallic))
        #expect(AppBackgroundStyle(rawValue: "metallic") == .metallic)
        #expect(AppBackgroundStyle.metallic.displayName == "Metallic")
    }
}
