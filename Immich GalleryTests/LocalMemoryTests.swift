import Foundation
import Testing
@testable import Immich_Gallery

struct LocalMemoryTests {
    private let now = ISO8601DateFormatter().date(from: "2026-06-15T12:00:00Z")!

    private func asset(_ id: String, date: String = "2026-06-12T14:00:00Z", local: String? = nil,
                       city: String? = "Paris", people: [(String, String, Bool)] = [("p", "Alex", false)],
                       type: String = "IMAGE") throws -> ImmichAsset {
        var json: [String: Any] = [
            "id": id, "ownerId": "user", "type": type, "originalPath": "/\(id)", "originalFileName": id,
            "fileModifiedAt": date, "fileCreatedAt": date, "localDateTime": local ?? date, "updatedAt": date,
            "isFavorite": false, "isArchived": false, "isOffline": false, "isTrashed": false,
            "checksum": id, "hasMetadata": true,
            "people": people.map { ["id": $0.0, "name": $0.1, "isHidden": $0.2, "thumbnailPath": ""] as [String: Any] }
        ]
        if let city { json["exifInfo"] = ["city": city] }
        return try JSONDecoder().decode(ImmichAsset.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    @Test func queryUsesOnlyRecentImagesWithPeopleAndExif() {
        let filter = AssetService.recentMemoryFilter(from: "start", to: "end")
        let request = AssetService.metadataSearchRequest(filter: filter, cursor: "next", limit: 200, order: "desc", withPeople: true)
        #expect((filter["takenAt"] as? [String: String]) == ["gte": "start", "lt": "end"])
        #expect((filter["type"] as? [String: String])?["eq"] == "IMAGE")
        #expect((filter["visibility"] as? [String: String])?["eq"] == "timeline")
        #expect(request["withPeople"] as? Bool == true)
        #expect(request["withExif"] as? Bool == true)
        #expect(request["cursor"] as? String == "next")
    }

    @Test func requiresFivePhotosOfSamePersonPlaceAndAfternoon() throws {
        let photos = try (0..<5).map { try asset("\($0)", date: "2026-06-12T14:0\($0):00Z") }
        #expect(LocalMemoryBuilder.build(assets: Array(photos.prefix(4)), now: now, calendar: calendar).isEmpty)
        let memories = LocalMemoryBuilder.build(assets: photos.reversed(), now: now, calendar: calendar)
        #expect(memories.count == 1)
        #expect(memories[0].title == "Friday afternoon with Alex in Paris")
        #expect(memories[0].assets.map(\.id) == ["0", "1", "2", "3", "4"])
    }

    @Test func excludesOutsideRangeAndIncompleteMetadata() throws {
        var photos = try (0..<4).map { try asset("valid-\($0)") }
        photos += [try asset("old", date: "2026-05-15T11:59:59Z"),
                   try asset("future", date: "2026-06-16T14:00:00Z"),
                   try asset("no-place", city: nil), try asset("no-person", people: []),
                   try asset("hidden", people: [("p", "Alex", true)]),
                   try asset("video", type: "VIDEO"), try asset("other-city", city: "Rome"),
                   try asset("morning", date: "2026-06-12T10:00:00Z")]
        #expect(LocalMemoryBuilder.build(assets: photos, now: now, calendar: calendar).isEmpty)
    }

    @Test func createsLocationlessMomentWithoutInventingAPlace() throws {
        let photos = try (0..<5).map { try asset("\($0)", city: nil) }
        let memories = LocalMemoryBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(memories.count == 1)
        #expect(memories[0].title == "Friday afternoon with Alex")
        #expect(memories[0].assets.count == 5)
    }

    @Test func oneMonthBoundaryIsInclusive() throws {
        let inside = try (0..<5).map { try asset("inside-\($0)", date: "2026-05-15T12:00:00Z", city: nil) }
        let outside = try (0..<5).map { try asset("outside-\($0)", date: "2026-05-15T11:59:59Z", city: nil) }
        let memories = LocalMemoryBuilder.build(assets: inside + outside, now: now, calendar: calendar)
        #expect(memories.count == 1)
        #expect(Set(memories[0].assets.map(\.id)) == Set(inside.map(\.id)))
    }

    @Test func localTimeDeterminesDayAndPeriodAndCommonPeopleAreDeduplicated() throws {
        let photos = try (0..<5).map { try asset("\($0)", date: "2026-06-13T00:00:00Z", local: "2026-06-12T16:00:00Z", people: [("a", "Alex", false), ("b", "Sam", false)]) }
        let memories = LocalMemoryBuilder.build(assets: photos + photos, now: now, calendar: calendar)
        #expect(memories.count == 1)
        #expect(memories[0].title == "Friday afternoon with Alex and Sam in Paris")
        #expect(memories[0].assets.count == 5)
    }

    @Test func includesPeopleAcrossDifferentPhotosOnlyWhenEachAppearsFiveTimes() throws {
        let photos = try (0..<10).map { index in
            try asset("\(index)", people: [("a", "Alex", false)]
                + (index < 5 ? [("b", "Sam", false)] : [])
                + (index >= 5 ? [("c", "Taylor", false)] : [])
                + (index < 4 ? [("d", "Jordan", false)] : []))
        }
        let memories = LocalMemoryBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(memories.count == 1)
        #expect(memories[0].title == "Friday afternoon with Alex, Sam and Taylor in Paris")
        #expect(memories[0].assets.count == 10)
    }

    @Test func includesAllCommonPeopleInMomentTitle() throws {
        let people = [("a", "Alex", false), ("b", "Sam", false), ("c", "Taylor", false)]
        let photos = try (0..<5).map { try asset("\($0)", people: people) }
        let memories = LocalMemoryBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(memories.count == 1)
        #expect(memories[0].title == "Friday afternoon with Alex, Sam and Taylor in Paris")
        #expect(memories[0].assets.count == 5)
    }
}
