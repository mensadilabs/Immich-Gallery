import Foundation
import Testing

@testable import Immich_Gallery

struct YearReviewTests {
    private let now = ISO8601DateFormatter().date(from: "2026-06-15T12:00:00Z")!
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func asset(
        _ id: String, local: String = "2026-06-12T14:00:00Z", type: String = "IMAGE",
        favorite: Bool = false, archived: Bool = false, trashed: Bool = false,
        visibility: String = "timeline", people: [(String, String, Bool)] = [],
        city: String? = nil, state: String? = nil, country: String? = nil
    ) throws -> ImmichAsset {
        var json: [String: Any] = [
            "id": id, "ownerId": "user", "type": type, "originalPath": "/\(id)", "originalFileName": id,
            "fileModifiedAt": local, "fileCreatedAt": local, "localDateTime": local, "updatedAt": local,
            "isFavorite": favorite, "isArchived": archived, "isOffline": false, "isTrashed": trashed,
            "visibility": visibility, "checksum": id, "hasMetadata": true,
            "people": people.map {
                ["id": $0.0, "name": $0.1, "isHidden": $0.2, "thumbnailPath": ""] as [String: Any]
            },
        ]
        var exif: [String: String] = [:]
        if let city { exif["city"] = city }
        if let state { exif["state"] = state }
        if let country { exif["country"] = country }
        if !exif.isEmpty { json["exifInfo"] = exif }
        return try JSONDecoder().decode(
            ImmichAsset.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func placesCountDistinctCitiesWithLocationContextAndIgnoreMissingMetadata() throws {
        let photos = [
            try asset("paris-1", city: "Paris", country: "France"),
            try asset("paris-2", type: "VIDEO", city: " paris ", country: "FRANCE"),
            try asset("paris-texas", city: "Paris", state: "Texas", country: "United States"),
            try asset("london", city: "London", country: "United Kingdom"),
            try asset("unknown", country: "France"),
            try asset("archived", archived: true, city: "Rome", country: "Italy"),
        ]
        let review = YearReviewBuilder.build(assets: photos + [photos[0]], now: now, calendar: calendar)
        #expect(review.placeCount == 3)
        #expect(review.places.first?.city == "Paris")
        #expect(review.places.first?.assetCount == 2)
        #expect(review.places.contains { $0.city == "Paris" && $0.state == "Texas" })
        #expect(review.countryNames == ["France", "United Kingdom", "United States"])
        #expect(review.stateNames == ["Texas"])
        #expect(YearReviewBuilder.build(assets: [photos[4]], now: now, calendar: calendar).placeCount == 0)
    }

    @Test func placesSlideCanUseOneRepresentativePhotoFromFivePlaces() throws {
        let photos = try (1...5).map { index in
            try asset("city-\(index)", city: "City \(index)", state: "Region \(index)", country: "Country \(index)")
        }
        let review = YearReviewBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(review.places.count == 5)
        #expect(review.places.compactMap { $0.assets.first }.count == 5)
        #expect(review.countryNames.count == 5)
        #expect(review.stateNames.count == 5)
    }

    @Test func introAndPhotoPileUseBoundedUniquePhotosSpreadAcrossMonths() throws {
        let photos = try (0..<140).map { index in
            try asset("\(index)", local: index < 135 ? "2026-01-01T00:00:00Z" : "2026-05-01T00:00:00Z")
        }
        let review = YearReviewBuilder.build(assets: photos + [photos[0]], now: now, calendar: calendar)
        #expect(review.pilePhotos.count == 50)
        #expect(Set(review.pilePhotos.map(\.id)).count == 50)
        #expect(review.introPhotos.count == 100)
        #expect(Set(review.introPhotos.map(\.id)).count == 100)
        #expect(review.introPhotos.filter { $0.localDateTime.hasPrefix("2026-05") }.count == 5)
        let small = YearReviewBuilder.build(assets: Array(photos.prefix(3)), now: now, calendar: calendar)
        #expect(small.pilePhotos.count == 3)
        #expect(small.introPhotos.count == 3)
    }

    @Test func closingPhotosPreferFavoritesAndFillFromOtherPhotos() throws {
        let photos = try (0..<18).map { index in
            try asset("\(index)", favorite: index < 3)
        }
        let video = try asset("video", type: "VIDEO", favorite: true)
        let review = YearReviewBuilder.build(assets: photos + [video, photos[0]], now: now, calendar: calendar)
        #expect(review.closingPhotos.count == 12)
        #expect(Set(review.closingPhotos.prefix(3).map(\.id)) == ["0", "1", "2"])
        #expect(review.closingPhotos.allSatisfy { $0.type == .image })
        #expect(Set(review.closingPhotos.map(\.id)).count == 12)
        let noFavorites = YearReviewBuilder.build(assets: Array(photos.dropFirst(3)), now: now, calendar: calendar)
        #expect(noFavorites.closingPhotos.count == 12)
        let onlyVideo = YearReviewBuilder.build(assets: [video], now: now, calendar: calendar)
        #expect(onlyVideo.closingPhotos.isEmpty)
    }

    @Test func personPhotoPoolSamplesBeyondFirstTwelve() throws {
        let person = ("person", "Alex", false)
        let photos = try (0..<80).map { try asset("\($0)", people: [person]) }
        let review = YearReviewBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(review.topPerson?.photos.count == 12)
        #expect(review.topPerson?.photos.allSatisfy { photo in photos.contains { $0.id == photo.id } } == true)
        #expect(Set(review.topPerson?.photos.map(\.id) ?? []).count == 12)
    }

    @Test func queryRequestsVisibleAssetsOfAllTypesWithMetadata() {
        let filter = AssetService.yearReviewFilter(from: "start", to: "end")
        let request = AssetService.metadataSearchRequest(
            filter: filter, cursor: "next", limit: 200, order: "desc", withPeople: true)
        #expect((filter["visibility"] as? [String: String])?["eq"] == "timeline")
        #expect((filter["takenAt"] as? [String: String]) == ["gte": "start", "lt": "end"])
        #expect(filter["type"] == nil)
        #expect(request["withPeople"] as? Bool == true)
        #expect(request["withExif"] as? Bool == true)
        #expect(request["cursor"] as? String == "next")
    }

    @Test func totalsFavoritesAndDatesExcludeNonTimelineAndOutOfYear() throws {
        let photo = try asset("photo", favorite: true)
        let video = try asset("video", local: "2026-01-01T00:00:00Z", type: "VIDEO", favorite: true)
        let input = [
            photo, photo, video, try asset("audio", type: "AUDIO"),
            try asset("old", local: "2025-12-31T23:59:59Z"),
            try asset("future", local: "2026-06-16T00:00:00Z"),
            try asset("invalid", local: "2026-02-30T00:00:00Z"),
            try asset("archived", archived: true), try asset("trashed", trashed: true),
            try asset("locked", visibility: "locked"),
        ]
        let review = YearReviewBuilder.build(assets: input, now: now, calendar: calendar)
        #expect(review.year == 2026)
        #expect(review.photoCount == 1)
        #expect(review.videoCount == 1)
        #expect(review.total == 2)
        #expect(Set(review.favorites.map(\.id)) == ["photo", "video"])
        #expect(review.monthlyCounts[0] == 1)
        #expect(review.monthlyCounts[5] == 1)
        #expect(review.monthlyCounts.reduce(0, +) == 2)
    }

    @Test func mostPhotosAndMostDistinctDaysCanBeDifferentPeople() throws {
        let alex = ("a", "Alex", false)
        let sam = ("s", "Sam", false)
        let photos = [
            try asset("a1", local: "2026-02-01T10:00:00Z", people: [alex, alex]),
            try asset("a2", local: "2026-02-01T11:00:00Z", people: [alex]),
            try asset("a3", local: "2026-02-01T12:00:00Z", people: [alex]),
            try asset("s1", local: "2026-02-01T12:00:00Z", people: [sam]),
            try asset("s2", local: "2026-02-02T12:00:00Z", people: [sam]),
            try asset("video", local: "2026-02-03T12:00:00Z", type: "VIDEO", people: [sam]),
        ]
        let review = YearReviewBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(review.topPerson?.name == "Alex")
        #expect(review.topPerson?.photoCount == 3)
        #expect(review.topPerson?.dayCount == 1)
        #expect(review.mostDaysPerson?.name == "Sam")
        #expect(review.mostDaysPerson?.dayCount == 2)
        #expect(review.mostDaysPerson?.photoCount == 2)
        #expect(review.busiestDayCount == 4)
        #expect(review.busiestDay == ISO8601DateFormatter().date(from: "2026-02-01T00:00:00Z"))
        #expect(review.busiestDayPerson?.name == "Alex")
        #expect(review.busiestDayPerson?.photoCount == 3)
    }

    @Test func hiddenAndUnnamedPeopleAreNeverRanked() throws {
        let photos = try (0..<5).map {
            try asset("\($0)", people: [("hidden", "Secret", true), ("empty", " ", false)])
        }
        let review = YearReviewBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(review.topPerson == nil)
        #expect(review.mostDaysPerson == nil)
        #expect(review.busiestDayPerson == nil)
        #expect(review.photoCount == 5)
    }

    @Test func collageSelectionIsStableWithDuplicatesAndSmallCollections() throws {
        let photos = try (0..<7).map { try asset("\($0)") }
        #expect(YearReviewBuilder.collagePhotos(from: []).isEmpty)
        #expect(YearReviewBuilder.collagePhotos(from: [photos[0], photos[0]]).map(\.id) == ["0"])
        let input = [photos[0], photos[0], photos[1], photos[2], photos[2]] + Array(photos.dropFirst(3))
        #expect(YearReviewBuilder.collagePhotos(from: input).map(\.id) == ["0", "1", "2", "3", "4"])
        #expect(YearReviewBuilder.collagePhotos(from: input, limit: 0).isEmpty)
    }

    @Test func scenePhotosPreferFreshCandidatesAndReuseOnlyWhenNecessary() throws {
        let photos = try (0..<12).map { try asset("\($0)") }
        var used = Set<String>()
        let first = YearReviewBuilder.scenePhotos(from: photos, excluding: &used)
        let second = YearReviewBuilder.scenePhotos(from: photos, excluding: &used)
        let third = YearReviewBuilder.scenePhotos(from: photos, excluding: &used)
        #expect(first.map(\.id) == ["0", "1", "2", "3", "4"])
        #expect(second.map(\.id) == ["5", "6", "7", "8", "9"])
        #expect(third.map(\.id) == ["10", "11", "0", "1", "2"])
        #expect(used.count == 12)
    }

    @Test func scenePhotosKeepRelevantCandidatesAndDeduplicate() throws {
        let photos = try (0..<3).map { try asset("\($0)") }
        var used: Set<String> = ["0"]
        let selected = YearReviewBuilder.scenePhotos(from: [photos[0], photos[1], photos[1]], excluding: &used)
        #expect(selected.map(\.id) == ["1", "0"])
        #expect(!selected.contains(photos[2]))
        #expect(YearReviewBuilder.scenePhotos(from: photos, excluding: &used, limit: 0).isEmpty)
    }

    @Test func busiestDayPersonCountsOnlyVisibleNamedPeopleInDistinctPhotos() throws {
        let alex = ("a", "Alex", false), sam = ("s", "Sam", false)
        let hidden = ("h", "Hidden", true), unnamed = ("u", " ", false)
        let photos = [
            try asset("a1", local: "2026-02-01T10:00:00Z", people: [alex, alex, hidden, unnamed]),
            try asset("a2", local: "2026-02-01T11:00:00Z", people: [alex, hidden]),
            try asset("s1", local: "2026-02-01T12:00:00Z", people: [sam, hidden]),
            try asset("video", local: "2026-02-01T13:00:00Z", type: "VIDEO", people: [sam]),
            try asset("s2", local: "2026-02-02T12:00:00Z", people: [sam]),
            try asset("s3", local: "2026-02-03T12:00:00Z", people: [sam]),
            try asset("s4", local: "2026-02-04T12:00:00Z", people: [sam]),
        ]
        let review = YearReviewBuilder.build(assets: photos + [photos[0]], now: now, calendar: calendar)
        #expect(review.topPerson?.name == "Sam")
        #expect(review.busiestDayCount == 4)
        #expect(review.busiestDayPerson?.name == "Alex")
        #expect(review.busiestDayPerson?.photoCount == 2)
        #expect(Set(review.busiestDayPerson?.photos.map(\.id) ?? []) == ["a1", "a2"])
    }

    @Test func busiestDayPersonIsDeterministicForTiesAndNilForVideosOnly() throws {
        let photos = [
            try asset("b", people: [("b", "Bea", false)]),
            try asset("a", people: [("a", "Alex", false)]),
        ]
        let tied = YearReviewBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(tied.busiestDayPerson?.name == "Alex")
        let video = try asset("video", type: "VIDEO", people: [("a", "Alex", false)])
        let videoOnly = YearReviewBuilder.build(assets: [video], now: now, calendar: calendar)
        #expect(videoOnly.busiestDayPerson == nil)
    }

    @Test func fetchesEveryPageAndRejectsRepeatedCursors() async throws {
        let first = try asset("first")
        let second = try asset("second", type: "VIDEO")
        var requests: [String?] = []
        let review = try await YearReviewService.fetchPages(
            now: now, calendar: calendar, progress: { _ in }
        ) { _, _, cursor in
            requests.append(cursor)
            return cursor == nil
                ? SearchResult(assets: [first], total: 2, nextPage: "page-2")
                : SearchResult(assets: [second], total: 2, nextPage: nil)
        }
        #expect(requests.count == 2)
        #expect(requests[1] == "page-2")
        #expect(review.total == 2)

        do {
            _ = try await YearReviewService.fetchPages(now: now, calendar: calendar, progress: { _ in }) {
                _, _, _ in
                SearchResult(assets: [first], total: 2, nextPage: "same")
            }
            Issue.record("A repeated cursor must not produce an incomplete review")
        } catch YearReviewError.repeatedCursor {
            // Expected: silently returning partial totals would be misleading.
        }
    }

    @Test func usesGregorianYearEvenWithAnotherUserCalendar() throws {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(secondsFromGMT: 0)!
        let review = YearReviewBuilder.build(assets: [try asset("photo")], now: now, calendar: buddhist)
        #expect(review.year == 2026)
        #expect(review.total == 1)
    }

    @Test func monthlyHighlightsPreferFavoritesAndHandleSparseVideoOnlyLibraries() throws {
        let photos = [
            try asset("jan", local: "2026-01-01T00:00:00Z", favorite: true),
            try asset("jan-new", local: "2026-01-15T00:00:00Z"),
            try asset("mar", local: "2026-03-01T00:00:00Z"),
            try asset("vid", local: "2026-04-01T00:00:00Z", type: "VIDEO"),
        ]
        let review = YearReviewBuilder.build(assets: photos, now: now, calendar: calendar)
        #expect(review.monthlyHighlights.map(\.id) == ["jan", "mar", "vid"])
        let videoOnly = YearReviewBuilder.build(assets: [photos[3]], now: now, calendar: calendar)
        #expect(videoOnly.total == 1)
        #expect(videoOnly.highlights.map(\.id) == ["vid"])
        #expect(videoOnly.topPerson == nil)
    }
}
