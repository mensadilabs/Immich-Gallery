import Testing
import UIKit
@testable import Immich_Gallery

struct FolderThumbnailProviderTests {
    @Test func usesGeneratedThumbnailWhenFoldersFirstAssetIsVideo() async {
        let video = Self.makeAsset(id: "folder-video-\(UUID())", type: .video)
        let service = FolderThumbnailAssetService(defaultAsset: video)
        let provider = FolderThumbnailProvider(assetService: service)

        let thumbnail = await provider.loadCoverThumbnail(
            for: ImmichFolder(path: "/library/family"),
            mode: LockupThumbnailMode.current
        )

        #expect(thumbnail != nil)
        #expect(service.loadedAssetIDs == [video.id])
        #expect(service.requests.count == 1)
        #expect(service.requests.first?.folderPath == "/library/family")
    }

    @Test func randomFolderThumbnailUsesFolderScopedRandomSearch() async {
        let image = Self.makeAsset(id: "random-folder-image-\(UUID())", type: .image)
        let service = FolderThumbnailAssetService(defaultAsset: image)
        let provider = FolderThumbnailProvider(assetService: service)

        let thumbnail = await provider.loadCoverThumbnail(
            for: ImmichFolder(path: "/library/2025"),
            mode: LockupThumbnailMode.random
        )

        #expect(thumbnail != nil)
        #expect(service.requests.isEmpty)
        #expect(service.randomRequests.map(\.folderPath) == ["/library/2025"])
    }

    @Test func randomSearchUsesImmichV3FilterSyntax() {
        let request = AssetService.randomSearchRequest(options: RandomAssetSearchOptions(
            albumIds: ["album-id"],
            personIds: ["person-id"],
            tagIds: ["tag-id"],
            folderPath: "/library/2025",
            city: "Paris",
            isFavorite: true,
            assetType: .image,
            limit: 10
        ))
        let filter = request["filter"] as? [String: Any]
        let albumIds = filter?["albumIds"] as? [String: [String]]
        let personIds = filter?["personIds"] as? [String: [String]]
        let tagIds = filter?["tagIds"] as? [String: [String]]
        let originalPath = filter?["originalPath"] as? [String: String]

        #expect(request["albumIds"] == nil)
        #expect(request["personIds"] == nil)
        #expect(request["tagIds"] == nil)
        #expect(request["originalPath"] == nil)
        #expect(albumIds?["any"] == ["album-id"])
        #expect(personIds?["any"] == ["person-id"])
        #expect(tagIds?["any"] == ["tag-id"])
        #expect(originalPath?["startsWith"] == "/library/2025")
        #expect((filter?["city"] as? [String: String])?["eq"] == "Paris")
        #expect((filter?["isFavorite"] as? [String: Bool])?["eq"] == true)
        #expect((filter?["type"] as? [String: String])?["eq"] == "IMAGE")
        #expect(request["size"] as? Int == 10)
    }

    @Test func lockedProviderExplicitlyRejectsRandomSearch() async throws {
        let image = Self.makeAsset(id: "locked-image", type: .image)
        let provider: AssetProvider = LockedAssetProvider(assetService: FolderThumbnailAssetService(defaultAsset: image))

        do {
            _ = try await provider.fetchRandomAssets(limit: 2, assetType: .image)
            Issue.record("Locked assets should not support random search")
        } catch AssetProviderError.randomSearchUnsupported {
            // Expected: locked slideshows use their normal order.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func allPhotosRandomSearchPreservesAllTimelineFilters() throws {
        let filters = PhotoFilterSelection(year: 2024, country: "France", state: SearchSuggestionType.nullValue, city: "Paris", cameraMake: "Canon", cameraModel: "R5", lensModel: "RF 50mm")
        let request = AssetService.randomSearchRequest(options: RandomAssetSearchOptions(isFavorite: true, assetType: .image, filters: filters, isAllPhotos: true, limit: 3))
        let filter = try #require(request["filter"] as? [String: Any])
        #expect((filter["visibility"] as? [String: String])?["eq"] == "timeline")
        #expect((filter["country"] as? [String: String])?["eq"] == "France")
        #expect((filter["state"] as? [String: Any])?["eq"] is NSNull)
        #expect((filter["city"] as? [String: String])?["eq"] == "Paris")
        #expect((filter["make"] as? [String: String])?["eq"] == "Canon")
        #expect((filter["model"] as? [String: String])?["eq"] == "R5")
        #expect((filter["lensModel"] as? [String: String])?["eq"] == "RF 50mm")
        #expect((filter["takenAt"] as? [String: String])?["gte"]?.hasPrefix("2024-") == true)
        #expect((filter["takenAt"] as? [String: String])?["lt"] == "2024-12-31T23:59:59.999Z")
        #expect((filter["isFavorite"] as? [String: Bool])?["eq"] == true)
        #expect((filter["type"] as? [String: String])?["eq"] == "IMAGE")
    }

    @Test func albumShuffleUsesFilteredRandomSearchWithoutPagingAlbum() async throws {
        let image = Self.makeAsset(id: "album-image", type: .image)
        let service = FolderThumbnailAssetService(defaultAsset: image)
        let provider = AlbumAssetProvider(assetService: service, albumId: "album-1")

        let result = try await provider.fetchRandomAssets(limit: 3, assetType: .image)

        #expect(result.assets.map(\.id) == [image.id])
        #expect(service.requests.isEmpty)
        #expect(service.randomRequests.map(\.albumIds) == [["album-1"]])
        #expect(service.randomRequests.map(\.assetType) == [.image])
        #expect(service.randomRequests.map(\.limit) == [3])
    }

    @Test func allPhotosProviderPassesCapturedTimelineFiltersToRandomSearch() async throws {
        let image = Self.makeAsset(id: "focused-image", type: .image)
        let filters = PhotoFilterSelection(year: 2024, city: "Paris")
        let context = SlideshowLaunchContext(startingAsset: image, filters: filters, favoritesOnly: true, assetType: nil, sortOrder: "asc")
        let service = FolderThumbnailAssetService(defaultAsset: image)
        let provider = GeneralAssetProvider(assetService: service, slideshowContext: context)

        _ = try await provider.fetchRandomAssets(limit: 2, assetType: .image)

        #expect(service.randomRequests.map(\.filters) == [filters])
        #expect(service.randomRequests.map(\.isAllPhotos) == [true])
        #expect(service.randomRequests.map(\.isFavorite) == [true])
        #expect(service.randomRequests.map(\.assetType) == [.image])
        #expect(service.randomRequests.map(\.limit) == [2])
        #expect(service.requests.isEmpty)
    }

    @Test func generalShufflePreservesSourceFilters() async throws {
        let image = Self.makeAsset(id: "filtered-image", type: .image)
        let service = FolderThumbnailAssetService(defaultAsset: image)
        let provider = GeneralAssetProvider(assetService: service, personId: "person-1", tagId: "tag-1", city: "Paris", isFavorite: true)

        _ = try await provider.fetchRandomAssets(limit: 4, assetType: .image)

        #expect(service.randomRequests.map(\.personIds) == [["person-1"]])
        #expect(service.randomRequests.map(\.tagIds) == [["tag-1"]])
        #expect(service.randomRequests.map(\.city) == ["Paris"])
        #expect(service.randomRequests.map(\.isFavorite) == [true])
        #expect(service.randomRequests.map(\.assetType) == [.image])
        #expect(service.randomRequests.map(\.limit) == [4])
    }

    private static func makeAsset(id: String, type: AssetType) -> ImmichAsset {
        ImmichAsset(
            id: id,
            deviceAssetId: nil,
            deviceId: nil,
            ownerId: "user-1",
            libraryId: nil,
            type: type,
            originalPath: "/library/\(id)",
            originalFileName: id,
            originalMimeType: type == .video ? "video/mp4" : "image/jpeg",
            resized: true,
            thumbhash: nil,
            fileModifiedAt: "2026-01-01T00:00:00.000Z",
            fileCreatedAt: "2026-01-01T00:00:00.000Z",
            localDateTime: "2026-01-01T00:00:00.000Z",
            updatedAt: "2026-01-01T00:00:00.000Z",
            isFavorite: false,
            isArchived: false,
            isOffline: false,
            isTrashed: false,
            checksum: id,
            duration: type == .video ? "0:10:00.00000" : nil,
            hasMetadata: true,
            livePhotoVideoId: nil,
            people: [],
            visibility: "timeline",
            duplicateId: nil,
            exifInfo: nil
        )
    }
}

private final class FolderThumbnailAssetService: AssetService {
    struct Request {
        let page: Int
        let folderPath: String?
    }

    private let defaultAsset: ImmichAsset

    private(set) var requests: [Request] = []
    private(set) var loadedAssetIDs: [String] = []
    private(set) var randomRequests: [RandomAssetSearchOptions] = []

    init(defaultAsset: ImmichAsset) {
        self.defaultAsset = defaultAsset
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
        requests.append(Request(page: cursor.flatMap(Int.init) ?? 1, folderPath: folderPath))
        return SearchResult(assets: [defaultAsset], total: 1, nextPage: nil)
    }

    override func fetchRandomAssets(options: RandomAssetSearchOptions) async throws -> SearchResult {
        randomRequests.append(options)
        return SearchResult(assets: [defaultAsset], total: 1, nextPage: nil)
    }

    override func loadImage(assetId: String, size: String = "thumbnail") async throws -> UIImage? {
        loadedAssetIDs.append(assetId)
        return UIImage(systemName: "photo")
    }
}
