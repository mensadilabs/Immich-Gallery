import Foundation
import Testing
@testable import Immich_Gallery

struct MemoryTests {
    private func asset(_ id: String, type: String = "IMAGE") throws -> ImmichAsset {
        let date = "2024-01-01T00:00:00.000Z"
        let json: [String: Any] = [
            "id": id, "ownerId": "user", "type": type, "originalPath": "/\(id)", "originalFileName": id,
            "fileModifiedAt": date, "fileCreatedAt": date, "localDateTime": date, "updatedAt": date,
            "isFavorite": false, "isArchived": false, "isOffline": false, "isTrashed": false,
            "checksum": id, "hasMetadata": true
        ]
        return try JSONDecoder().decode(ImmichAsset.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func decodesCurrentMemoryResponse() throws {
        let json = """
        {"id":"memory-1","type":"birthday","data":{"year":2020,"personName":"Alex"},
         "memoryAt":"2020-01-01T00:00:00.000Z","isSaved":true,"assets":[]}
        """
        let memory = try JSONDecoder().decode(ImmichMemory.self, from: Data(json.utf8))
        #expect(memory.title == "Alex's Birthday")
        #expect(memory.subtitle == "January 1, 2020")
        #expect(memory.isSaved)
    }

    @Test func onThisDayUsesActualDateAsTitle() throws {
        let json = """
        {"id":"memory-2","type":"on_this_day","data":{"year":2010},
         "memoryAt":"2010-12-11T00:00:00.000Z","isSaved":false,"assets":[]}
        """
        let memory = try JSONDecoder().decode(ImmichMemory.self, from: Data(json.utf8))
        #expect(memory.title == "December 11, 2010")
        #expect(memory.subtitle == nil)
    }

    @Test func memoryDatePreservesCalendarDateAndFallsBackToYear() {
        #expect(DateFormatter.formatMemoryDate("2020-01-01T00:00:00+14:00", fallbackYear: 2020) == "January 1, 2020")
        #expect(DateFormatter.formatMemoryDate("invalid", fallbackYear: 2020) == "2020")
    }

    @Test func onThisDayCardShowsYearsAgo() throws {
        let json = """
        {"id":"memory-2","type":"on_this_day","data":{"year":2010},
         "memoryAt":"2010-12-11T00:00:00.000Z","isSaved":false,"assets":[]}
        """
        let memory = try JSONDecoder().decode(ImmichMemory.self, from: Data(json.utf8))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let oneYearLater = calendar.date(from: DateComponents(year: 2011, month: 12, day: 11))!
        let manyYearsLater = calendar.date(from: DateComponents(year: 2025, month: 12, day: 11))!
        let sameYear = calendar.date(from: DateComponents(year: 2010, month: 12, day: 11))!
        #expect(memory.yearsAgoTitle(asOf: oneYearLater, calendar: calendar) == "1 year ago")
        #expect(memory.yearsAgoTitle(asOf: manyYearsLater, calendar: calendar) == "15 years ago")
        #expect(memory.yearsAgoTitle(asOf: sameYear, calendar: calendar) == memory.title)
    }

    @Test func todayQueryUsesDeviceCalendarDate() {
        let date = Date(timeIntervalSince1970: 1_765_497_600) // December 12, 2025, 00:00 UTC
        #expect(MemoryService.todayQuery(for: date, timeZone: TimeZone(secondsFromGMT: 0)!) == "for=2025-12-12&type=on_this_day")
        #expect(MemoryService.todayQuery(for: date, timeZone: TimeZone(secondsFromGMT: -8 * 3600)!) == "for=2025-12-11&type=on_this_day")
    }

    @Test func selectedMemoryProviderPagesAndShufflesOnlyItsOwnImages() async throws {
        let images = try [asset("a"), asset("b"), asset("c")]
        let provider = MemoryAssetProvider(assets: images + [try asset("video", type: "VIDEO")])
        let first = try await provider.fetchAssets(cursor: nil, limit: 2, assetType: .image)
        let second = try await provider.fetchAssets(cursor: first.nextPage, limit: 2, assetType: .image)
        #expect(first.assets.map(\.id) == ["a", "b"])
        #expect(second.assets.map(\.id) == ["c"])
        #expect(second.nextPage == nil)
        let random = try await provider.fetchRandomAssets(limit: 10, assetType: .image)
        #expect(Set(random.assets.map(\.id)) == Set(["a", "b", "c"]))
    }
}
