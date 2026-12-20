//
//  Immich_GalleryTests.swift
//  Immich GalleryTests
//
//  Created by mensadi-labs on 2025-06-29.
//

import Testing
import Foundation
@testable import Immich_Gallery

struct Immich_GalleryTests {

    @Test func automaticDimmingRespectsDayNightBoundariesAndMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        func date(_ hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: hour)))
        }

        #expect(ArtModeOverlay.automaticOpacity(at: try date(6), dayStart: 7, nightStart: 20, dayPercentage: 25, nightPercentage: 65, calendar: calendar) == 0.65)
        #expect(ArtModeOverlay.automaticOpacity(at: try date(7), dayStart: 7, nightStart: 20, dayPercentage: 25, nightPercentage: 65, calendar: calendar) == 0.25)
        #expect(ArtModeOverlay.automaticOpacity(at: try date(20), dayStart: 7, nightStart: 20, dayPercentage: 25, nightPercentage: 65, calendar: calendar) == 0.65)
        #expect(ArtModeOverlay.automaticOpacity(at: try date(23), dayStart: 22, nightStart: 6, dayPercentage: 25, nightPercentage: 65, calendar: calendar) == 0.25)
        #expect(ArtModeOverlay.automaticOpacity(at: try date(6), dayStart: 22, nightStart: 6, dayPercentage: 25, nightPercentage: 65, calendar: calendar) == 0.65)
        #expect(ArtModeOverlay.automaticOpacity(at: try date(7), dayStart: 7, nightStart: 20, dayPercentage: 120, nightPercentage: 0, calendar: calendar) == 1.0)
    }

    @Test func artModeScheduleSupportsMidnight() throws {
        let suiteName = "ArtModeScheduleTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(defaults.artModeDayStart == 7)
        #expect(defaults.artModeNightStart == 20)
        #expect(defaults.artModeDimPercentage == 35)
        #expect(defaults.artModeDayDimPercentage == 15)
        #expect(defaults.artModeNightDimPercentage == 35)
        defaults.artModeDimPercentage = 40
        defaults.artModeDayDimPercentage = 0
        defaults.artModeNightDimPercentage = 110
        #expect(defaults.artModeDimPercentage == 40)
        #expect(defaults.artModeDayDimPercentage == 0)
        #expect(defaults.artModeNightDimPercentage == 100)
        defaults.artModeDayStart = 0
        defaults.artModeNightStart = 0
        #expect(defaults.artModeDayStart == 0)
        #expect(defaults.artModeNightStart == 0)
    }

    @Test func birthdayProximityIncludesTwoDaysAcrossYearBoundary() throws {
        let calendar = birthdayTestCalendar
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31)))

        #expect(BirthdayProximity.details(for: makePerson(id: "today", birthDate: "1990-12-31"), on: today, calendar: calendar)?.dayOffset == 0)
        #expect(BirthdayProximity.details(for: makePerson(id: "tomorrow", birthDate: "1990-01-01"), on: today, calendar: calendar)?.dayOffset == 1)
        #expect(BirthdayProximity.details(for: makePerson(id: "two-days", birthDate: "1990-01-02"), on: today, calendar: calendar)?.dayOffset == 2)
        #expect(BirthdayProximity.details(for: makePerson(id: "outside", birthDate: "1990-01-03"), on: today, calendar: calendar) == nil)
    }

    @Test func invalidBirthdayIsIgnored() throws {
        let calendar = birthdayTestCalendar
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 20)))

        #expect(BirthdayProximity.details(for: makePerson(id: "invalid", birthDate: "not-a-date"), on: today, calendar: calendar) == nil)
    }

    @Test func assetResponseDecodesV3PayloadWithMissingDeviceFieldsAndPeople() async throws {
        let json = """
        {
          "id": "asset-1",
          "ownerId": "user-1",
          "libraryId": null,
          "type": "VIDEO",
          "originalPath": "/library/video.mov",
          "originalFileName": "video.mov",
          "originalMimeType": "video/quicktime",
          "resized": true,
          "thumbhash": null,
          "fileModifiedAt": "2026-07-02T10:00:00.000Z",
          "fileCreatedAt": "2026-07-02T10:00:00.000Z",
          "localDateTime": "2026-07-02T10:00:00.000Z",
          "updatedAt": "2026-07-02T10:00:00.000Z",
          "isFavorite": false,
          "isArchived": false,
          "isOffline": false,
          "isTrashed": false,
          "checksum": "abc",
          "duration": 12,
          "hasMetadata": true,
          "livePhotoVideoId": null,
          "visibility": "timeline",
          "duplicateId": null,
          "exifInfo": null
        }
        """.data(using: .utf8)!

        let asset = try JSONDecoder().decode(ImmichAsset.self, from: json)

        #expect(asset.duration == "12")
        #expect(asset.people.isEmpty)
    }

    @Test func assetResponseDecodesV4PayloadWithNullablePersonFields() throws {
        let json = """
        {"id":"asset-1","ownerId":"user-1","type":"IMAGE",
         "originalPath":"/library/photo.jpg","originalFileName":"photo.jpg",
         "fileModifiedAt":"2026-07-02T10:00:00.000Z","fileCreatedAt":"2026-07-02T10:00:00.000Z",
         "localDateTime":"2026-07-02T10:00:00.000Z","updatedAt":"2026-07-02T10:00:00.000Z",
         "isFavorite":true,"isArchived":false,"isOffline":false,"isTrashed":false,
         "checksum":"abc","hasMetadata":true,
         "people":[{"id":"person-1","name":null,"thumbnailPath":null,"isHidden":false}]}
        """
        let asset = try JSONDecoder().decode(ImmichAsset.self, from: Data(json.utf8))
        #expect(asset.isFavorite)
        #expect(asset.people.count == 1)
        #expect(asset.people.first?.name == nil)
        #expect(asset.people.first?.thumbnailPath == nil)
    }

    @Test func assetResponseDecodesV2StringDurationAndNullDuration() async throws {
        let stringDuration = try decodeAsset(durationJSON: "\"00:00:12.000\"")
        let nullDuration = try decodeAsset(durationJSON: "null")

        #expect(stringDuration.duration == "00:00:12.000")
        #expect(nullDuration.duration == nil)
    }

    @Test func assetResponseDecodesStackSummary() async throws {
        let json = """
        {
          "id": "asset-1",
          "ownerId": "user-1",
          "type": "IMAGE",
          "originalPath": "/library/photo.jpg",
          "originalFileName": "photo.jpg",
          "fileModifiedAt": "2026-07-02T10:00:00.000Z",
          "fileCreatedAt": "2026-07-02T10:00:00.000Z",
          "localDateTime": "2026-07-02T10:00:00.000Z",
          "updatedAt": "2026-07-02T10:00:00.000Z",
          "isFavorite": false,
          "isArchived": false,
          "isOffline": false,
          "isTrashed": false,
          "checksum": "abc",
          "hasMetadata": true,
          "visibility": "timeline",
          "stack": {
            "id": "stack-1",
            "primaryAssetId": "asset-1",
            "assetCount": 3
          }
        }
        """.data(using: .utf8)!

        let asset = try JSONDecoder().decode(ImmichAsset.self, from: json)

        #expect(asset.stack?.id == "stack-1")
        #expect(asset.stack?.primaryAssetId == "asset-1")
        #expect(asset.stack?.assetCount == 3)
    }

    @Test func timelineResponseMapsStackTupleToAssetSummary() throws {
        let json = """
        {
          "id": ["asset-1", "asset-2"],
          "isImage": [true, true],
          "stack": [["stack-1", "3"], null]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(TimeBucketAssetResponse.self, from: json)
        let assets = response.toAssets()

        #expect(assets[0].stack?.id == "stack-1")
        #expect(assets[0].stack?.primaryAssetId == "asset-1")
        #expect(assets[0].stack?.assetCount == 3)
        #expect(assets[1].stack == nil)
    }

    @Test func timelineResponseCarriesVideoDuration() throws {
        let json = """
        {
          "id": ["photo-1", "video-1", "video-2"],
          "isImage": [true, false, false],
          "duration": [null, "0:01:05.480000", 13204]
        }
        """.data(using: .utf8)!

        let assets = try JSONDecoder().decode(TimeBucketAssetResponse.self, from: json).toAssets()

        #expect(assets[0].displayDuration == nil)
        #expect(assets[1].displayDuration == "1:05")
        #expect(assets[2].displayDuration == "0:13")
    }

    @Test func videoDurationFormatting() {
        #expect(ImmichAsset.formatDuration("0:00:12.345000") == "0:12")
        #expect(ImmichAsset.formatDuration("00:00:12") == "0:12")
        #expect(ImmichAsset.formatDuration("0:00:00.400000") == "0:01")
        #expect(ImmichAsset.formatDuration("0:59:59.400000") == "59:59")
        #expect(ImmichAsset.formatDuration("0:59:59.600000") == "1:00:00")
        #expect(ImmichAsset.formatDuration("1:02:03.000000") == "1:02:03")
        #expect(ImmichAsset.formatDuration("0:00:00.000000") == nil)
        #expect(ImmichAsset.formatDuration("13204") == "0:13")
        #expect(ImmichAsset.formatDuration("12") == "0:01")
        #expect(ImmichAsset.formatDuration("0") == nil)
        #expect(ImmichAsset.formatDuration("-1000") == nil)
        #expect(ImmichAsset.formatDuration("0:00:12:bad") == nil)
        #expect(ImmichAsset.formatDuration("0::12:34") == nil)
        #expect(ImmichAsset.formatDuration("-0:01:00") == nil)
        #expect(ImmichAsset.formatDuration("-1:00:00") == nil)
        #expect(ImmichAsset.formatDuration("0:00:inf") == nil)
        #expect(ImmichAsset.formatDuration("0:00:nan") == nil)
    }

    @Test func albumResponseDecodesV3PayloadWithoutOwnerOrAssets() async throws {
        let json = """
        {
          "id": "album-1",
          "albumName": "Summer",
          "description": null,
          "albumThumbnailAssetId": "asset-1",
          "createdAt": "2026-07-02T10:00:00.000Z",
          "updatedAt": "2026-07-02T10:00:00.000Z",
          "albumUsers": [
            {
              "role": "editor",
              "user": {
                "id": "user-1",
                "email": "user@example.com",
                "name": "Demo User",
                "profileImagePath": "",
                "profileChangedAt": "2026-07-02T10:00:00.000Z",
                "avatarColor": "primary"
              }
            }
          ],
          "assetCount": 3,
          "shared": true,
          "hasSharedLink": false,
          "isActivityEnabled": true,
          "lastModifiedAssetTimestamp": null,
          "order": null,
          "startDate": null,
          "endDate": null
        }
        """.data(using: .utf8)!

        let album = try JSONDecoder().decode(ImmichAlbum.self, from: json)

        #expect(album.assets.isEmpty)
        #expect(album.ownerId == "user-1")
        #expect(album.owner?.name == "Demo User")
    }

    @Test func searchResponseDecodesLegacyExtraFields() async throws {
        let json = """
        {
          "albums": { "total": 0, "count": 0, "items": [], "facets": [] },
          "assets": { "total": 25, "count": 0, "items": [], "facets": [], "nextPage": "2" }
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(SearchResponse.self, from: json)

        #expect(response.assets.count == 0)
        #expect(response.assets.nextPage == "2")
    }

    @Test func nullableV4UserOwnerAndAuthFieldsDecode() throws {
        let ownerJSON = """
        {"id":"user-1","email":"user@example.com","name":null,"profileImagePath":null,
         "profileChangedAt":"2026-01-01T00:00:00Z","avatarColor":"primary"}
        """
        let owner = try JSONDecoder().decode(Owner.self, from: Data(ownerJSON.utf8))
        #expect(owner.name == nil)
        #expect(owner.profileImagePath == nil)
        let albumJSON = """
        {"id":"album-1","albumName":"Shared","createdAt":"2026-01-01T00:00:00Z",
         "updatedAt":"2026-01-01T00:00:00Z","assetCount":1,"albumUsers":[{"role":"editor","user":\(ownerJSON)}]}
        """
        let album = try JSONDecoder().decode(ImmichAlbum.self, from: Data(albumJSON.utf8))
        #expect(album.owner?.id == "user-1")
        #expect(album.owner?.name == nil)

        let userJSON = """
        {"id":"user-1","email":"user@example.com","name":null,"profileImagePath":null,
         "profileChangedAt":"2026-01-01T00:00:00Z","avatarColor":"primary",
         "createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-01T00:00:00Z",
         "isAdmin":false,"shouldChangePassword":false,"status":"active"}
        """
        let user = try JSONDecoder().decode(User.self, from: Data(userJSON.utf8))
        #expect(user.name == nil)
        #expect(user.profileImagePath == nil)

        let authJSON = """
        {"accessToken":"token","userId":"user-1","userEmail":"user@example.com",
         "name":null,"profileImagePath":null,"isAdmin":false,
         "shouldChangePassword":false,"isOnboarded":true}
        """
        let auth = try JSONDecoder().decode(AuthResponse.self, from: Data(authJSON.utf8))
        #expect(auth.name == nil)
        #expect(auth.profileImagePath == nil)

        let legacyAuth = authJSON.replacingOccurrences(of: "\"name\":null", with: "\"name\":\"Demo\"")
            .replacingOccurrences(of: "\"profileImagePath\":null", with: "\"profileImagePath\":\"/avatar\"")
        let legacy = try JSONDecoder().decode(AuthResponse.self, from: Data(legacyAuth.utf8))
        #expect(legacy.name == "Demo")
        #expect(legacy.profileImagePath == "/avatar")
    }

    @Test func nullableV4PersonFieldsDecodeAndUseSafeLabels() throws {
        let json = """
        {"id":"person-1","name":null,"thumbnailPath":null,"isHidden":false}
        """
        let person = try JSONDecoder().decode(Person.self, from: Data(json.utf8))
        #expect(person.name == nil)
        #expect(person.thumbnailPath == nil)
        #expect(person.primaryTitle == "Unknown Person")
        #expect(PhotoWallSlideshowView.wallPeople(in: [person]).isEmpty)

        let legacyJSON = """
        {"id":"person-2","name":"Alex","thumbnailPath":"/face.jpg","isHidden":false}
        """
        let legacy = try JSONDecoder().decode(Person.self, from: Data(legacyJSON.utf8))
        #expect(legacy.name == "Alex")
        #expect(legacy.thumbnailPath == "/face.jpg")
    }

    @Test func validationErrorsSupportStringAndArrayMessages() {
        func message(_ json: String) -> String? {
            NetworkService.makeResponseMessage(from: Data(json.utf8))
        }
        #expect(message(#"{"message":"Validation failed","errors":[{"code":"invalid_type","path":["size"],"message":"Invalid input: expected number, received string"}]}"#) == "Validation failed\nsize: Invalid input: expected number, received string")
        #expect(message(#"{"errors":[{"path":["filter","tags",0],"message":"Invalid value"}]}"#) == "filter.tags.0: Invalid value")
        #expect(message(#"{"message":["email must be an email","password is required"],"error":"Bad Request"}"#) == "email must be an email\npassword is required")
        #expect(message(#"{"message":"Invalid credentials","error":"Unauthorized"}"#) == "Invalid credentials")
        #expect(message(#"{"message":[],"error":"Bad Request"}"#) == "Bad Request")
        #expect(message(#"{"statusCode":400}"#) == nil)
        #expect(message("  server unavailable  ") == "server unavailable")
    }

    @Test func collectionAssetSortOrderDefaultsToNewestFirst() throws {
        let suiteName = "CollectionAssetSortOrderTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.removePersistentDomain(forName: suiteName)
        #expect(defaults.assetSortOrder == "desc")

        defaults.assetSortOrder = "asc"
        #expect(defaults.assetSortOrder == "asc")
    }

    @Test func albumAssetProviderUsesBackendMetadataPaginationForRequestedPages() async throws {
        let assetService = PaginatedAlbumAssetService()
        let provider = AlbumAssetProvider(assetService: assetService, albumId: "album-1")

        let firstPage = try await provider.fetchAssets(cursor: nil, limit: 200)
        let thirdPage = try await provider.fetchAssets(cursor: "opaque-page-3", limit: 200)

        #expect(assetService.requestedPages == [1, 3])
        #expect(assetService.requestedAssetTypes.allSatisfy { $0 == nil })
        #expect(firstPage.assets.count == 200)
        #expect(firstPage.total == 500)
        #expect(firstPage.nextPage == "opaque-page-2")
        #expect(thirdPage.assets.count == 100)
        #expect(thirdPage.total == 500)
        #expect(thirdPage.nextPage == nil)
    }

    @Test func albumAssetProviderPassesVideoFilterToMetadataSearch() async throws {
        let assetService = PaginatedAlbumAssetService()
        let provider = AlbumAssetProvider(assetService: assetService, albumId: "album-1")

        _ = try await provider.fetchAssets(cursor: nil, limit: 200, assetType: .video)

        #expect(assetService.requestedAssetTypes.count == 1)
        #expect(assetService.requestedAssetTypes[0] == .video)
    }

    @Test func albumAssetProviderLoadsAllMetadataPagesForAggregateAlbumOperations() async throws {
        let assetService = PaginatedAlbumAssetService()
        let provider = AlbumAssetProvider(assetService: assetService, albumId: "album-1")

        let years = try await provider.fetchAllYears()

        #expect(assetService.requestedPages == [1, 2, 3])
        #expect(years == [2026])
    }

    @Test func timelineMonthLabelUsesServerBucketWithoutTimezoneConversion() {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)

        #expect(TimelineView.monthLabel(for: "2024-01-01T00:00:00.000Z") == "\(formatter.monthSymbols[0]) 2024")
        #expect(TimelineView.monthLabel(for: "2024-12-01T00:00:00.000Z") == "\(formatter.monthSymbols[11]) 2024")
    }

    @Test func timelineMonthLabelPreservesInvalidServerBucketPrefix() {
        #expect(TimelineView.monthLabel(for: "2024-13-01T00:00:00.000Z") == "2024-13")
        #expect(TimelineView.monthLabel(for: "invalid") == "invalid")
    }

    @Test func timelineBucketsApplyYearAndDateOrderLocally() {
        let buckets = [
            TimelineBucket(timeBucket: "2025-12-01T00:00:00.000Z", count: 1),
            TimelineBucket(timeBucket: "2026-01-01T00:00:00.000Z", count: 1),
            TimelineBucket(timeBucket: "2026-07-01T00:00:00.000Z", count: 1)
        ]

        let ascending = TimelineView.filteredAndSortedBuckets(buckets, order: "asc", year: 2026)
        let descending = TimelineView.filteredAndSortedBuckets(buckets, order: "desc", year: 2026)

        #expect(ascending.map(\.timeBucket) == ["2026-01-01T00:00:00.000Z", "2026-07-01T00:00:00.000Z"])
        #expect(descending.map(\.timeBucket) == ["2026-07-01T00:00:00.000Z", "2026-01-01T00:00:00.000Z"])
    }

    @Test func timelineAssetPagesCapActualCellsAcrossUnevenMonths() {
        let monthCounts = [100, 200, 3_000, 15_000]

        #expect(TimelineView.visibleCounts(availableCounts: monthCounts, limit: 120) == [100, 20])
        #expect(TimelineView.visibleCounts(availableCounts: monthCounts, limit: 240) == [100, 140])
        #expect(TimelineView.visibleCounts(availableCounts: monthCounts, limit: 360) == [100, 200, 60])
        #expect(TimelineView.visibleCounts(availableCounts: monthCounts, limit: 3_301) == [100, 200, 3_000, 1])
    }

    @Test func timelineAssetPagesNeverExceedTheirCellLimit() {
        let monthCounts = [0, 100, 200, 3_000, 15_000]

        for limit in stride(from: 120, through: 18_360, by: 120) {
            let visibleCounts = TimelineView.visibleCounts(availableCounts: monthCounts, limit: limit)
            #expect(visibleCounts.reduce(0, +) <= limit)
            #expect(zip(visibleCounts, monthCounts).allSatisfy { visible, available in
                visible >= 0 && visible <= available
            })
        }
    }

    @Test func timelineBucketRequestsIncludePartnerAssets() {
        let bucketsEndpoint = AssetService.timelineBucketsEndpoint(order: "desc", withStacked: true)
        let assetsEndpoint = AssetService.timelineBucketEndpoint(
            timeBucket: "2026-07-01T00:00:00.000Z",
            order: "desc"
        )
        let favoritesEndpoint = AssetService.timelineBucketsEndpoint(
            order: "desc",
            withStacked: true,
            isFavorite: true
        )
        let favoriteAssetsEndpoint = AssetService.timelineBucketEndpoint(
            timeBucket: "2026-07-01T00:00:00.000Z",
            order: "desc",
            isFavorite: true
        )
        let yearsEndpoint = AssetService.timelineBucketsEndpoint()

        #expect(bucketsEndpoint == "/api/timeline/buckets?visibility=timeline&withPartners=true&order=desc&withStacked=true")
        #expect(assetsEndpoint == "/api/timeline/bucket?timeBucket=2026-07-01T00:00:00.000Z&visibility=timeline&withPartners=true&order=desc&withStacked=true")
        #expect(favoritesEndpoint == "/api/timeline/buckets?order=desc&withStacked=true&isFavorite=true")
        #expect(favoriteAssetsEndpoint == "/api/timeline/bucket?timeBucket=2026-07-01T00:00:00.000Z&order=desc&withStacked=true&isFavorite=true")
        #expect(yearsEndpoint == "/api/timeline/buckets?visibility=timeline&withPartners=true")
    }

    @Test func timelineMetadataFilterUsesServerSideDateAndLocationFields() {
        let request = AssetService.timelineSearchRequest(
            cursor: "opaque-cursor",
            size: 120,
            order: "desc",
            city: "Wavre",
            state: "Wallonia",
            country: "Belgium",
            cameraMake: "Apple",
            cameraModel: "iPhone 17 Pro",
            lensModel: "iPhone 17 Pro back triple camera",
            year: 2026,
            assetType: .video
        )

        let filter = request["filter"] as? [String: [String: Any]]
        #expect(request["cursor"] as? String == "opaque-cursor")
        #expect(request["page"] == nil)
        #expect(filter?["visibility"]?["eq"] as? String == "timeline")
        #expect(request["withExif"] as? Bool == true)
        #expect(filter?["city"]?["eq"] as? String == "Wavre")
        #expect(filter?["state"]?["eq"] as? String == "Wallonia")
        #expect(filter?["country"]?["eq"] as? String == "Belgium")
        #expect(filter?["make"]?["eq"] as? String == "Apple")
        #expect(filter?["model"]?["eq"] as? String == "iPhone 17 Pro")
        #expect(filter?["lensModel"]?["eq"] as? String == "iPhone 17 Pro back triple camera")
        #expect(filter?["type"]?["eq"] as? String == AssetType.video.rawValue)
        #expect(filter?["takenAt"]?["gte"] as? String == "2026-01-01T00:00:00.000Z")
        #expect(filter?["takenAt"]?["lt"] as? String == "2026-12-31T23:59:59.999Z")
    }

    @Test func timelineAllMediaFilterOmitsAssetType() {
        let request = AssetService.timelineSearchRequest(
            cursor: nil,
            size: 120,
            order: "desc",
            city: nil,
            year: nil
        )

        #expect((request["filter"] as? [String: Any])?["type"] == nil)
    }

    @Test func timelineMetadataFilterPreservesUnknownSuggestionsAsNull() {
        let request = AssetService.timelineSearchRequest(
            cursor: nil,
            size: 120,
            order: "desc",
            city: SearchSuggestionType.nullValue,
            year: nil
        )

        #expect((request["filter"] as? [String: [String: Any]])?["city"]?["eq"] is NSNull)
    }

    private func decodeAsset(durationJSON: String) throws -> ImmichAsset {
        let json = """
        {
          "id": "asset-1",
          "deviceAssetId": "device-asset-1",
          "deviceId": "device-1",
          "ownerId": "user-1",
          "libraryId": null,
          "type": "VIDEO",
          "originalPath": "/library/video.mov",
          "originalFileName": "video.mov",
          "originalMimeType": "video/quicktime",
          "resized": true,
          "thumbhash": null,
          "fileModifiedAt": "2026-07-02T10:00:00.000Z",
          "fileCreatedAt": "2026-07-02T10:00:00.000Z",
          "localDateTime": "2026-07-02T10:00:00.000Z",
          "updatedAt": "2026-07-02T10:00:00.000Z",
          "isFavorite": false,
          "isArchived": false,
          "isOffline": false,
          "isTrashed": false,
          "checksum": "abc",
          "duration": \(durationJSON),
          "hasMetadata": true,
          "livePhotoVideoId": null,
          "people": [],
          "visibility": "timeline",
          "duplicateId": null,
          "exifInfo": null
        }
        """.data(using: .utf8)!

        return try JSONDecoder().decode(ImmichAsset.self, from: json)
    }

    private var birthdayTestCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func makePerson(id: String, birthDate: String?) -> Person {
        Person(
            id: id,
            name: id,
            birthDate: birthDate,
            thumbnailPath: "thumbnail.jpg",
            isHidden: false,
            isFavorite: false,
            updatedAt: nil,
            color: nil
        )
    }

}

private final class PaginatedAlbumAssetService: AssetService {
    private(set) var requestedPages: [Int] = []
    private(set) var requestedAssetTypes: [AssetType?] = []

    init() {
        super.init(networkService: NetworkService(userManager: UserManager()))
    }

    override func fetchAssets(
        cursor: String? = nil,
        limit: Int? = nil,
        albumId: String? = nil,
        personId: String? = nil,
        tagId: String? = nil,
        city: String? = nil,
        isAllPhotos: Bool = false,
        isFavorite: Bool = false,
        folderPath: String? = nil,
        assetType: AssetType? = nil,
        filters: PhotoFilterSelection? = nil,
        sortOrder explicitSortOrder: String? = nil
    ) async throws -> SearchResult {
        let page = cursor.flatMap { Int($0.replacingOccurrences(of: "opaque-page-", with: "")) } ?? 1
        requestedPages.append(page)
        requestedAssetTypes.append(assetType)
        #expect(limit == 200)
        #expect(albumId == "album-1")

        let start = (page - 1) * 200
        let count = page < 3 ? 200 : 100
        let assets = (start..<(start + count)).map { makeAsset(index: $0) }
        let nextPage = page < 3 ? "opaque-page-\(page + 1)" : nil

        return SearchResult(assets: assets, total: 500, nextPage: nextPage)
    }

    private func makeAsset(index: Int) -> ImmichAsset {
        ImmichAsset(
            id: "asset-\(index)",
            ownerId: "user-1",
            libraryId: nil,
            type: .image,
            originalPath: "/library/asset-\(index).jpg",
            originalFileName: "asset-\(index).jpg",
            originalMimeType: "image/jpeg",
            thumbhash: nil,
            fileModifiedAt: "2026-07-02T10:00:00.000Z",
            fileCreatedAt: "2026-07-02T10:00:00.000Z",
            localDateTime: "2026-07-02T10:00:00.000Z",
            updatedAt: "2026-07-02T10:00:00.000Z",
            isFavorite: false,
            isArchived: false,
            isOffline: false,
            isTrashed: false,
            checksum: "checksum-\(index)",
            duration: nil,
            hasMetadata: true,
            livePhotoVideoId: nil,
            people: [],
            visibility: "timeline",
            duplicateId: nil,
            exifInfo: nil
        )
    }
}
