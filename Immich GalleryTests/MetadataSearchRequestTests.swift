import Foundation
import Testing
@testable import Immich_Gallery

struct MetadataSearchRequestTests {
    @Test func sendsStructuredFiltersAndOpaqueCursor() throws {
        let filter: [String: Any] = ["visibility": ["eq": "timeline"], "city": ["eq": "Paris"]]
        let request = AssetService.metadataSearchRequest(filter: filter, cursor: "opaque-cursor", limit: 50, order: "asc", withPeople: true)
        let actual = try #require(request["filter"] as? [String: [String: String]])
        #expect(actual["visibility"]?["eq"] == "timeline")
        #expect(actual["city"]?["eq"] == "Paris")
        #expect(request["cursor"] as? String == "opaque-cursor")
        #expect(request["page"] == nil)
        #expect(request["city"] == nil)
        #expect(request["order"] == nil)
        #expect((request["orderBy"] as? [String: String])?["direction"] == "asc")
    }

    @Test func firstRequestOmitsCursor() {
        let request = AssetService.metadataSearchRequest(filter: [:], cursor: nil, limit: nil, order: "desc")
        #expect(request["cursor"] == nil)
        #expect(request["page"] == nil)
    }

    @Test func decodesStructuredResponseWithoutDeprecatedTotal() throws {
        let json = """
        {"albums":{"total":0,"count":0,"items":[],"facets":[]},
         "assets":{"count":0,"items":[],"facets":[],"nextCursor":"opaque-token","nextPage":null}}
        """
        let response = try JSONDecoder().decode(SearchResponse.self, from: Data(json.utf8))
        #expect(response.assets.nextCursor == "opaque-token")
        #expect(response.assets.total == 0)
    }
}
