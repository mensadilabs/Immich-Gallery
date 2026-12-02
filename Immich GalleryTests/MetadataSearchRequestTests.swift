import Foundation
import Testing
@testable import Immich_Gallery

struct MetadataSearchRequestTests {
    @Test func convertsFiltersAndRemovesDeprecatedFields() throws {
        let request = AssetService.structuredMetadataRequest([
            "page": 2, "size": 50, "order": "asc", "city": "Paris",
            "albumIds": ["album-id"], "isFavorite": true, "type": "VIDEO",
            "originalPath": "/photos/", "withExif": true,
            "takenAfter": "2024-01-01T00:00:00.000Z",
            "takenBefore": "2025-01-01T00:00:00.000Z"
        ])
        let filter = try #require(request["filter"] as? [String: [String: Any]])
        #expect(filter["visibility"]?["eq"] as? String == "timeline")
        #expect(filter["city"]?["eq"] as? String == "Paris")
        #expect(filter["albumIds"]?["any"] as? [String] == ["album-id"])
        #expect(filter["isFavorite"]?["eq"] as? Bool == true)
        #expect(filter["type"]?["eq"] as? String == "VIDEO")
        #expect(filter["originalPath"]?["startsWith"] as? String == "/photos/")
        #expect(filter["takenAt"]?["gte"] as? String == "2024-01-01T00:00:00.000Z")
        #expect(filter["takenAt"]?["lt"] as? String == "2025-01-01T00:00:00.000Z")
        #expect((request["orderBy"] as? [String: String])?["direction"] == "asc")
        #expect(request["page"] == nil)
        #expect(request["city"] == nil)
        #expect(request["order"] == nil)
    }

    @Test func preservesNullMetadataFilter() throws {
        let request = AssetService.structuredMetadataRequest(["city": NSNull()])
        let filter = try #require(request["filter"] as? [String: [String: Any]])
        #expect(filter["city"]?["eq"] is NSNull)
    }
}
