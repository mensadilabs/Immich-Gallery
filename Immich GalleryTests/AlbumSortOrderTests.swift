import Foundation
import Testing
@testable import Immich_Gallery

struct AlbumSortOrderTests {
    private func album(_ id: String, _ name: String, created: String, updated: String, shared: Bool = false) -> ImmichAlbum {
        ImmichAlbum(id: id, albumName: name, description: nil, albumThumbnailAssetId: nil,
                    createdAt: created, updatedAt: updated, albumUsers: [], assets: [], assetCount: 0,
                    ownerId: nil, owner: nil, shared: shared, hasSharedLink: false, isActivityEnabled: false,
                    lastModifiedAssetTimestamp: nil, order: nil, startDate: nil, endDate: nil)
    }

    @Test func sortsNamesAndDatesIncludingSharedAlbums() {
        let albums = [
            album("b", "Beta", created: "2024-01-01T00:00:00.000Z", updated: "2025-01-01T00:00:00Z", shared: true),
            album("a", "alpha", created: "2025-01-01T00:00:00Z", updated: "2023-01-01T00:00:00.000Z")
        ]
        #expect(AlbumSortOrder.nameAscending.sorted(albums).map(\.id) == ["a", "b"])
        #expect(AlbumSortOrder.nameDescending.sorted(albums).map(\.id) == ["b", "a"])
        #expect(AlbumSortOrder.createdNewest.sorted(albums).map(\.id) == ["a", "b"])
        #expect(AlbumSortOrder.createdOldest.sorted(albums).map(\.id) == ["b", "a"])
        #expect(AlbumSortOrder.updatedNewest.sorted(albums).map(\.id) == ["b", "a"])
        #expect(AlbumSortOrder.updatedOldest.sorted(albums).map(\.id) == ["a", "b"])
    }

    @Test func invalidDatesSortLastAndTiesKeepOriginalOrder() {
        let albums = [
            album("invalid", "One", created: "invalid", updated: "invalid"),
            album("first", "Two", created: "2024-01-01T00:00:00Z", updated: "2024-01-01T00:00:00Z"),
            album("second", "Three", created: "2024-01-01T00:00:00Z", updated: "2024-01-01T00:00:00Z")
        ]
        #expect(AlbumSortOrder.createdNewest.sorted(albums).map(\.id) == ["first", "second", "invalid"])
        #expect(AlbumSortOrder.createdOldest.sorted(albums).map(\.id) == ["first", "second", "invalid"])
    }
}
