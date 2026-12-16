//
//  AssetService.swift
//  Immich Gallery
//

import Foundation
import UIKit

enum SearchSuggestionType: String, CaseIterable {
    static let nullValue = "__immich_gallery_null_suggestion__"

    case country
    case state
    case city
    case cameraMake = "camera-make"
    case cameraModel = "camera-model"
    case cameraLensModel = "camera-lens-model"
}

enum AssetImageQuality {
    case thumbnail, preview, original
}

struct RandomAssetSearchOptions {
    var albumIds: [String]? = nil
    var personIds: [String]? = nil
    var tagIds: [String]? = nil
    var folderPath: String? = nil
    var city: String? = nil
    var isFavorite = false
    var assetType: AssetType? = nil
    var filters: PhotoFilterSelection? = nil
    var isAllPhotos = false
    var limit = 50
}

/// Service responsible for asset fetching, searching, and image loading
class AssetService: ObservableObject {
    private let networkService: NetworkService

    init(networkService: NetworkService) {
        self.networkService = networkService
    }

    func fetchAssets(cursor: String? = nil, limit: Int? = nil, albumId: String? = nil, personId: String? = nil, tagId: String? = nil, city: String? = nil, isAllPhotos: Bool = false, isFavorite: Bool = false, folderPath: String? = nil, assetType: AssetType? = nil, filters: PhotoFilterSelection? = nil, sortOrder explicitSortOrder: String? = nil) async throws -> SearchResult {
        // A slideshow passes an explicit All Photos query so its source cannot
        // drift if settings change after Play/Pause is pressed.
        let sortOrder = explicitSortOrder ?? (isAllPhotos
            ? UserDefaults.standard.allPhotosSortOrder
            : UserDefaults.standard.assetSortOrder)
        let selectedCity = filters.map { $0.city } ?? (isAllPhotos ? UserDefaults.standard.allPhotosFilterCity : city)
        let selectedState = filters.map { $0.state } ?? (isAllPhotos ? UserDefaults.standard.allPhotosFilterState : nil)
        let selectedCountry = filters.map { $0.country } ?? (isAllPhotos ? UserDefaults.standard.allPhotosFilterCountry : nil)
        let selectedCameraMake = filters.map { $0.cameraMake } ?? (isAllPhotos ? UserDefaults.standard.allPhotosFilterCameraMake : nil)
        let selectedCameraModel = filters.map { $0.cameraModel } ?? (isAllPhotos ? UserDefaults.standard.allPhotosFilterCameraModel : nil)
        let selectedLensModel = filters.map { $0.lensModel } ?? (isAllPhotos ? UserDefaults.standard.allPhotosFilterLensModel : nil)
        let selectedYear = filters.map { $0.year } ?? (isAllPhotos ? UserDefaults.standard.allPhotosFilterYear : nil)
        var filter: [String: Any] = ["visibility": ["eq": "timeline"]]
        if let albumId { filter["albumIds"] = ["any": [albumId]] }
        if let personId { filter["personIds"] = ["any": [personId]] }
        if let tagId { filter["tagIds"] = ["any": [tagId]] }
        if isFavorite { filter["isFavorite"] = ["eq": true] }
        if let assetType { filter["type"] = ["eq": assetType.rawValue] }
        if let value = Self.metadataFilterValue(selectedCity) { filter["city"] = ["eq": value] }
        if let value = Self.metadataFilterValue(selectedState) { filter["state"] = ["eq": value] }
        if let value = Self.metadataFilterValue(selectedCountry) { filter["country"] = ["eq": value] }
        if let value = Self.metadataFilterValue(selectedCameraMake) { filter["make"] = ["eq": value] }
        if let value = Self.metadataFilterValue(selectedCameraModel) { filter["model"] = ["eq": value] }
        if let value = Self.metadataFilterValue(selectedLensModel) { filter["lensModel"] = ["eq": value] }
        if let selectedYear, let range = makeYearRange(year: selectedYear) {
            filter["takenAt"] = ["gte": range.start, "lt": range.end]
        }
        if let folderPath, !folderPath.isEmpty { filter["originalPath"] = ["startsWith": folderPath] }
        return try await fetchMetadataSearch(filter: filter, cursor: cursor, limit: limit, order: sortOrder, withPeople: true)
    }

    /// Recent local-memory candidates, independent of the user's timeline filters.
    func fetchRecentMemoryAssets(from start: Date, to end: Date, cursor: String? = nil, limit: Int = 200) async throws -> SearchResult {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let filter = Self.recentMemoryFilter(from: formatter.string(from: start), to: formatter.string(from: end))
        return try await fetchMetadataSearch(filter: filter, cursor: cursor, limit: limit, order: "desc", withPeople: true)
    }

    /// Current-year review candidates, independent of the user's timeline filters.
    func fetchYearReviewAssets(from start: Date, to end: Date, cursor: String? = nil, limit: Int = 200) async throws -> SearchResult {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let filter = Self.yearReviewFilter(from: formatter.string(from: start), to: formatter.string(from: end))
        return try await fetchMetadataSearch(filter: filter, cursor: cursor, limit: limit, order: "desc", withPeople: true)
    }

    static func yearReviewFilter(from start: String, to end: String) -> [String: Any] {
        ["visibility": ["eq": "timeline"], "takenAt": ["gte": start, "lt": end]]
    }

    static func recentMemoryFilter(from start: String, to end: String) -> [String: Any] {
        ["visibility": ["eq": "timeline"], "type": ["eq": AssetType.image.rawValue],
         "takenAt": ["gte": start, "lt": end]]
    }

    static func metadataSearchRequest(filter: [String: Any], cursor: String?, limit: Int?, order: String, withPeople: Bool = false) -> [String: Any] {
        var request: [String: Any] = [
            "filter": filter,
            "orderBy": ["field": "fileCreatedAt", "direction": order],
            "withExif": true,
            "withPeople": withPeople,
        ]
        if let cursor { request["cursor"] = cursor }
        if let limit { request["size"] = limit }
        return request
    }

    private func fetchMetadataSearch(filter: [String: Any], cursor: String?, limit: Int?, order: String, withPeople: Bool = false) async throws -> SearchResult {
        let request = Self.metadataSearchRequest(filter: filter, cursor: cursor, limit: limit, order: order, withPeople: withPeople)
        let response: SearchResponse = try await networkService.makeRequest(
            endpoint: "/api/search/metadata", method: .POST, body: request, responseType: SearchResponse.self
        )
        return SearchResult(assets: response.assets.items, total: response.assets.total, nextPage: response.assets.nextCursor)
    }

    func fetchAllCities() async throws -> [String] {
        let assets: [ImmichAsset] = try await networkService.makeRequest(
            endpoint: "/api/search/cities",
            method: .GET,
            responseType: [ImmichAsset].self
        )

        let cities = assets.compactMap { asset in
            if let city = asset.exifInfo?.city, !city.isEmpty {
                return city
            }
            return nil
        }
        
        return Array(Set(cities)).sorted()
    }

    func fetchSearchSuggestions(
        type: SearchSuggestionType,
        country: String? = nil,
        state: String? = nil,
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil
    ) async throws -> [String] {
        var components = URLComponents()
        components.path = "/api/search/suggestions"
        var queryItems = [
            URLQueryItem(name: "includeNull", value: "true"),
            URLQueryItem(name: "type", value: type.rawValue),
        ]
        if let country = Self.queryFilterValue(country) { queryItems.append(URLQueryItem(name: "country", value: country)) }
        if let state = Self.queryFilterValue(state) { queryItems.append(URLQueryItem(name: "state", value: state)) }
        if let cameraMake = Self.queryFilterValue(cameraMake) { queryItems.append(URLQueryItem(name: "make", value: cameraMake)) }
        if let cameraModel = Self.queryFilterValue(cameraModel) { queryItems.append(URLQueryItem(name: "model", value: cameraModel)) }
        if let lensModel = Self.queryFilterValue(lensModel) { queryItems.append(URLQueryItem(name: "lensModel", value: lensModel)) }
        components.queryItems = queryItems

        let suggestions: [String?] = try await networkService.makeRequest(
            endpoint: components.string ?? "/api/search/suggestions?includeNull=true&type=\(type.rawValue)",
            method: .GET,
            responseType: [String?].self
        )
        let values = suggestions.compactMap { value -> String? in
            guard let value else { return SearchSuggestionType.nullValue }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return Array(Set(values)).sorted { left, right in
            if left == SearchSuggestionType.nullValue { return false }
            if right == SearchSuggestionType.nullValue { return true }
            return left.localizedCaseInsensitiveCompare(right) == .orderedAscending
        }
    }

    func fetchAllYears() async throws -> [Int] {
        let endpoint = Self.timelineBucketsEndpoint()

        struct Bucket: Codable {
            let timeBucket: String
        }

        let response: [Bucket] = try await networkService.makeRequest(
            endpoint: endpoint,
            method: .GET,
            responseType: [Bucket].self
        )

        let years = response.compactMap { bucket in
            let yearString = bucket.timeBucket.prefix(4)
            return Int(yearString)
        }

        return Array(Set(years)).sorted(by: >)
    }

    // MARK: - Timeline (sectioned-by-month view)

    /// Fetches the list of monthly buckets (month + asset count) for the whole
    /// library in a single lightweight request. Used to build the timeline's
    /// section spine without loading any assets.
    func fetchTimelineBuckets(
        order requestedOrder: String? = nil,
        isFavorite: Bool = false
    ) async throws -> [TimelineBucket] {
        let order = requestedOrder ?? UserDefaults.standard.allPhotosSortOrder
        let endpoint = Self.timelineBucketsEndpoint(
            order: order,
            withStacked: true,
            isFavorite: isFavorite
        )
        return try await networkService.makeRequest(
            endpoint: endpoint,
            method: .GET,
            responseType: [TimelineBucket].self
        )
    }

    /// Fetches the assets for a single month bucket. The server returns a
    /// compact columnar payload which is mapped into ImmichAsset values so the
    /// existing thumbnail/fullscreen views can render them.
    func fetchBucketAssets(
        timeBucket: String,
        order requestedOrder: String? = nil,
        isFavorite: Bool = false
    ) async throws -> [ImmichAsset] {
        let order = requestedOrder ?? UserDefaults.standard.allPhotosSortOrder
        let endpoint = Self.timelineBucketEndpoint(
            timeBucket: timeBucket,
            order: order,
            isFavorite: isFavorite
        )
        let response: TimeBucketAssetResponse = try await networkService.makeRequest(
            endpoint: endpoint,
            method: .GET,
            responseType: TimeBucketAssetResponse.self
        )
        return response.toAssets()
    }

    static func timelineBucketsEndpoint(
        order: String? = nil,
        withStacked: Bool = false,
        isFavorite: Bool = false
    ) -> String {
        var queryItems = isFavorite
            ? []
            : ["visibility=timeline", "withPartners=true"]
        if let order {
            queryItems.append("order=\(order)")
        }
        if withStacked {
            queryItems.append("withStacked=true")
        }
        if isFavorite {
            queryItems.append("isFavorite=true")
        }
        return "/api/timeline/buckets?\(queryItems.joined(separator: "&"))"
    }

    static func timelineBucketEndpoint(
        timeBucket: String,
        order: String,
        isFavorite: Bool = false
    ) -> String {
        let encoded = timeBucket.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? timeBucket
        var queryItems = ["timeBucket=\(encoded)"]
        if !isFavorite {
            queryItems.append(contentsOf: ["visibility=timeline", "withPartners=true"])
        }
        queryItems.append(contentsOf: ["order=\(order)", "withStacked=true"])
        if isFavorite {
            queryItems.append("isFavorite=true")
        }
        return "/api/timeline/bucket?\(queryItems.joined(separator: "&"))"
    }

    /// Filtered Timeline requests use the stable metadata search endpoint,
    /// because the bucket API cannot filter by media type, capture date, or EXIF.
    func fetchFilteredTimelineAssets(
        cursor: String?,
        size: Int,
        order: String,
        city: String?,
        state: String? = nil,
        country: String? = nil,
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil,
        year: Int?,
        isFavorite: Bool = false,
        assetType: AssetType? = nil
    ) async throws -> SearchResult {
        let request = Self.timelineSearchRequest(cursor: cursor, size: size, order: order, city: city, state: state, country: country, cameraMake: cameraMake, cameraModel: cameraModel, lensModel: lensModel, year: year, isFavorite: isFavorite, assetType: assetType)
        let response: SearchResponse = try await networkService.makeRequest(endpoint: "/api/search/metadata", method: .POST, body: request, responseType: SearchResponse.self)
        return SearchResult(assets: response.assets.items, total: response.assets.total, nextPage: response.assets.nextCursor)
    }

    static func timelineSearchRequest(
        cursor: String?,
        size: Int,
        order: String,
        city: String?,
        state: String? = nil,
        country: String? = nil,
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil,
        year: Int?,
        isFavorite: Bool = false,
        assetType: AssetType? = nil
    ) -> [String: Any] {
        var filter: [String: Any] = ["visibility": ["eq": "timeline"]]
        if let value = metadataFilterValue(city) { filter["city"] = ["eq": value] }
        if let value = metadataFilterValue(state) { filter["state"] = ["eq": value] }
        if let value = metadataFilterValue(country) { filter["country"] = ["eq": value] }
        if let value = metadataFilterValue(cameraMake) { filter["make"] = ["eq": value] }
        if let value = metadataFilterValue(cameraModel) { filter["model"] = ["eq": value] }
        if let value = metadataFilterValue(lensModel) { filter["lensModel"] = ["eq": value] }
        if isFavorite { filter["isFavorite"] = ["eq": true] }
        if let assetType { filter["type"] = ["eq": assetType.rawValue] }
        if let year, let range = makeYearRange(year: year) {
            filter["takenAt"] = ["gte": range.start, "lt": range.end]
        }
        return metadataSearchRequest(filter: filter, cursor: cursor, limit: size, order: order)
    }

    private static func metadataFilterValue(_ value: String?) -> Any? {
        guard let value else { return nil }
        return value == SearchSuggestionType.nullValue ? NSNull() : value
    }

    private static func queryFilterValue(_ value: String?) -> String? {
        guard value != SearchSuggestionType.nullValue else { return nil }
        return value
    }

    /// Fetches one full asset record, including EXIF, on demand. Timeline tiles
    /// intentionally use the compact bucket payload, so fullscreen can hydrate
    /// only the selected asset instead of loading metadata for every tile.
    func fetchAssetDetails(assetId: String) async throws -> ImmichAsset {
        try await networkService.makeRequest(
            endpoint: "/api/assets/\(assetId)",
            method: .GET,
            responseType: ImmichAsset.self
        )
    }

    func fetchStack(stackId: String) async throws -> StackResponse {
        try await networkService.makeRequest(
            endpoint: "/api/stacks/\(stackId)",
            method: .GET,
            responseType: StackResponse.self
        )
    }

    func fetchLockedAssets(page: Int = 1, limit: Int? = nil) async throws -> SearchResult {
        let order = UserDefaults.standard.assetSortOrder
        let buckets = try await fetchLockedTimelineBuckets(order: order)
        let total = buckets.reduce(0) { $0 + $1.count }
        guard total > 0 else {
            return SearchResult(assets: [], total: 0, nextPage: nil)
        }

        let bucketAssets = try await fetchLockedBucketAssets(for: buckets, order: order)
        let assets = bucketAssets.flatMap { $0 }
        let pageSize = max(limit ?? assets.count, 1)
        let startIndex = max((page - 1) * pageSize, 0)
        let endIndex = min(startIndex + pageSize, assets.count)

        let pageAssets: [ImmichAsset]
        if startIndex < endIndex {
            pageAssets = Array(assets[startIndex..<endIndex])
        } else {
            pageAssets = []
        }

        let nextPage = endIndex < assets.count ? String(page + 1) : nil
        return SearchResult(assets: pageAssets, total: total, nextPage: nextPage)
    }

    private func fetchLockedTimelineBuckets(order: String) async throws -> [TimelineBucket] {
        let endpoint = "/api/timeline/buckets?visibility=locked&order=\(order)&withStacked=true"
        return try await networkService.makeRequest(
            endpoint: endpoint,
            method: .GET,
            responseType: [TimelineBucket].self
        )
    }

    private func fetchLockedBucketAssets(for buckets: [TimelineBucket], order: String) async throws -> [[ImmichAsset]] {
        var result: [[ImmichAsset]] = []
        result.reserveCapacity(buckets.count)

        for bucket in buckets {
            result.append(try await fetchLockedBucketAssets(timeBucket: bucket.timeBucket, order: order))
        }

        return result
    }

    private func fetchLockedBucketAssets(timeBucket: String, order: String) async throws -> [ImmichAsset] {
        let encoded = timeBucket.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? timeBucket
        let endpoint = "/api/timeline/bucket?timeBucket=\(encoded)&visibility=locked&order=\(order)&withStacked=true"
        let response: TimeBucketAssetResponse = try await networkService.makeRequest(
            endpoint: endpoint,
            method: .GET,
            responseType: TimeBucketAssetResponse.self
        )
        return response.toAssets()
    }

    /// Fetches assets using slideshow configuration
    func fetchAssets(
        config: SlideshowConfig,
        cursor: String? = nil,
        limit: Int = 50,
        assetType: AssetType? = nil
    ) async throws -> SearchResult {
        let sortOrder = UserDefaults.standard.assetSortOrder
        var filter: [String: Any] = ["visibility": ["eq": "timeline"]]
        if !config.albumIds.isEmpty { filter["albumIds"] = ["any": config.albumIds] }
        if !config.personIds.isEmpty { filter["personIds"] = ["any": config.personIds] }
        if let assetType { filter["type"] = ["eq": assetType.rawValue] }
        else if !config.albumIds.isEmpty || !config.personIds.isEmpty { filter["type"] = ["eq": "IMAGE"] }
        return try await fetchMetadataSearch(filter: filter, cursor: cursor, limit: limit, order: sortOrder, withPeople: true)
    }

    func loadImage(assetId: String, size: String = "thumbnail") async throws -> UIImage? {
        let endpoint = "/api/assets/\(assetId)/thumbnail?format=webp&size=\(size)&edited=true"
        let data = try await networkService.makeDataRequest(endpoint: endpoint)
        return UIImage(data: data)
    }

    /// Unified cached image entry point. Originals are memory-only; smaller
    /// server-generated variants share the thumbnail memory and disk cache.
    func image(for asset: ImmichAsset, quality: AssetImageQuality) async throws -> UIImage? {
        switch quality {
        case .original:
            return try await ThumbnailCache.shared.getOriginal(for: asset.id) {
                try await self.loadFullImage(asset: asset)
            }
        case .thumbnail, .preview:
            let size = quality == .thumbnail ? "thumbnail" : "preview"
            return try await ThumbnailCache.shared.getThumbnail(for: asset.id, size: size) {
                try await self.loadImage(assetId: asset.id, size: size)
            }
        }
    }

    /// Fetch the unedited original bytes for formats whose animation must be preserved.
    func loadOriginalData(assetId: String) async throws -> Data {
        try await networkService.makeDataRequest(endpoint: "/api/assets/\(assetId)/original")
    }

    func loadFullImage(asset: ImmichAsset) async throws -> UIImage? {
        guard asset.type == .image else {
            print("AssetService: Skipping full image load for non-image asset \(asset.id)")
            return nil
        }

        // Check if it's a RAW format before loading
        if let mimeType = asset.originalMimeType, isRawFormat(mimeType) {
            print("AssetService: Detected RAW format (\(mimeType)), using server-converted version")
            if let convertedImage = try await loadConvertedImage(asset: asset) {
                return convertedImage
            }
        }
        
        // Standard processing for non-RAW formats
        let originalEndpoint = "/api/assets/\(asset.id)/original?edited=true"
        let originalData = try await networkService.makeDataRequest(endpoint: originalEndpoint)
        
        if let image = UIImage(data: originalData) {
            print("AssetService: Successfully loaded image for asset \(asset.id)")
            return image
        }
        
        print("AssetService: Failed to load image for asset \(asset.id)")
        return nil
    }
    
    private func isRawFormat(_ mimeType: String) -> Bool {
        let rawMimeTypes = [
            // Standard MIME types
            "image/x-adobe-dng",
            "image/x-canon-cr2",
            "image/x-canon-crw", 
            "image/x-nikon-nef",
            "image/x-sony-arw",
            "image/x-panasonic-raw",
            "image/x-olympus-orf",
            "image/x-fuji-raf",
            
            // Simplified types (what your logs show)
            "image/nef",
            "image/dng",
            "image/cr2",
            "image/arw",
            "image/orf",
            "image/raf",
            
            // Alternative formats
            "image/x-panasonic-rw2",
            "image/x-kodak-dcr",
            "image/x-sigma-x3f"
        ]
        return rawMimeTypes.contains(mimeType.lowercased())
    }
    
    private func loadConvertedImage(asset: ImmichAsset) async throws -> UIImage? {
        // Use preview size for best quality RAW conversion
        let endpoint = "/api/assets/\(asset.id)/thumbnail?format=webp&size=preview"
        
        do {
            let data = try await networkService.makeDataRequest(endpoint: endpoint)
            if let image = UIImage(data: data) {
                print("AssetService: Loaded converted RAW image: \(image.size)")
                return image
            }
        } catch {
            print("AssetService: Failed to load converted RAW image: \(error)")
        }
        
        return nil
    }

    private static func makeYearRange(year: Int) -> (start: String, end: String)? {
        guard (1...9999).contains(year) else { return nil }
        return (
            "\(year)-01-01T00:00:00.000Z",
            "\(year)-12-31T23:59:59.999Z"
        )
    }

    private func makeYearRange(year: Int) -> (start: String, end: String)? {
        Self.makeYearRange(year: year)
    }

    func loadVideoURL(asset: ImmichAsset) async throws -> URL {
        guard asset.type == .video else { throw ImmichError.clientError(400) }
        let endpoint: String
        switch UserDefaults.standard.videoPlaybackMode {
        case .preferTranscoded:
            endpoint = "/api/assets/\(asset.id)/video/playback"
        case .originalOnly:
            endpoint = "/api/assets/\(asset.id)/original"
        }
        guard let url = URL(string: "\(networkService.baseURL)\(endpoint)") else {
            throw ImmichError.invalidURL
        }
        // Optionally: check HEAD request for video availability
        return url
    }
    
    func fetchRandomPuzzlePhoto() async throws -> ImmichAsset? {
        let request: [String: Any] = [
            "size": 1,
            "withExif": true,
            "withPeople": true,
            "filter": ["type": ["eq": "IMAGE"], "visibility": ["eq": "timeline"]],
        ]
        let assets: [ImmichAsset] = try await networkService.makeRequest(
            endpoint: "/api/search/random", method: .POST, body: request, responseType: [ImmichAsset].self
        )
        return assets.first
    }

    func fetchRandomAssets(options: RandomAssetSearchOptions) async throws -> SearchResult {
        let searchRequest = Self.randomSearchRequest(options: options)
        
        let assets: [ImmichAsset] = try await networkService.makeRequest(
            endpoint: "/api/search/random",
            method: .POST,
            body: searchRequest,
            responseType: [ImmichAsset].self
        )
        
        return SearchResult(
            assets: assets,
            total: assets.count,
            nextPage: nil // Random endpoint doesn't have pagination
        )
    }
    
    static func randomSearchRequest(options: RandomAssetSearchOptions) -> [String: Any] {
        var request: [String: Any] = [
            "size": options.limit,
            "withPeople": true,
            "withExif": true,
        ]
        var filter: [String: Any] = [:]
        if let albumIds = options.albumIds { filter["albumIds"] = ["any": albumIds] }
        if let personIds = options.personIds { filter["personIds"] = ["any": personIds] }
        if let tagIds = options.tagIds { filter["tagIds"] = ["any": tagIds] }
        if options.isAllPhotos { filter["visibility"] = ["eq": "timeline"] }
        if let value = metadataFilterValue(options.filters?.city ?? options.city) { filter["city"] = ["eq": value] }
        if let value = metadataFilterValue(options.filters?.state) { filter["state"] = ["eq": value] }
        if let value = metadataFilterValue(options.filters?.country) { filter["country"] = ["eq": value] }
        if let value = metadataFilterValue(options.filters?.cameraMake) { filter["make"] = ["eq": value] }
        if let value = metadataFilterValue(options.filters?.cameraModel) { filter["model"] = ["eq": value] }
        if let value = metadataFilterValue(options.filters?.lensModel) { filter["lensModel"] = ["eq": value] }
        if let year = options.filters?.year, let range = makeYearRange(year: year) {
            filter["takenAt"] = ["gte": range.start, "lt": range.end]
        }
        if options.isFavorite { filter["isFavorite"] = ["eq": true] }
        if let assetType = options.assetType { filter["type"] = ["eq": assetType.rawValue] }
        if let folderPath = options.folderPath, !folderPath.isEmpty {
            filter["originalPath"] = ["startsWith": folderPath]
        }
        if !filter.isEmpty {
            request["filter"] = filter
        }
        return request
    }

} 
