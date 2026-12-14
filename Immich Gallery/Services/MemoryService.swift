import Foundation

/// Uses the current Immich GET /api/memories API, which returns paginated arrays.
final class MemoryService {
    private let networkService: NetworkService
    private let pageSize = 100

    init(networkService: NetworkService) {
        self.networkService = networkService
    }

    static func todayQuery(for date: Date = Date(), timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "for=\(formatter.string(from: date))&type=on_this_day"
    }

    func fetchTodayMemories(query: String) async throws -> [ImmichMemory] {
        try await fetchMemories(query: query)
    }

    func fetchSavedMemories() async throws -> [ImmichMemory] {
        try await fetchMemories(query: "isSaved=true")
    }

    private func fetchMemories(query: String) async throws -> [ImmichMemory] {
        var memories: [ImmichMemory] = []
        var page = 1
        while true {
            try Task.checkCancellation()
            let result: [ImmichMemory] = try await networkService.makeRequest(
                endpoint: "/api/memories?\(query)&page=\(page)&size=\(pageSize)",
                responseType: [ImmichMemory].self
            )
            memories.append(contentsOf: result)
            if result.count < pageSize { return memories }
            page += 1
        }
    }
}

/// Keeps slideshow paging and shuffle restricted to the selected memory.
struct MemoryAssetProvider: AssetProvider {
    let assets: [ImmichAsset]

    func fetchAssets(cursor: String?, limit: Int, assetType: AssetType?) async throws -> SearchResult {
        let filtered = assetType.map { type in assets.filter { $0.type == type } } ?? assets
        let start = min(max(Int(cursor ?? "0") ?? 0, 0), filtered.count)
        let end = min(start + max(limit, 1), filtered.count)
        return SearchResult(assets: Array(filtered[start..<end]), total: filtered.count,
                            nextPage: end < filtered.count ? String(end) : nil)
    }

    func fetchRandomAssets(limit: Int, assetType: AssetType?) async throws -> SearchResult {
        let filtered = assetType.map { type in assets.filter { $0.type == type } } ?? assets
        return SearchResult(assets: Array(filtered.shuffled().prefix(max(limit, 0))), total: filtered.count, nextPage: nil)
    }

    func fetchAllCities() async throws -> [String] {
        Array(Set(assets.compactMap(\.exifInfo?.city).filter { !$0.isEmpty })).sorted()
    }

    func fetchAllYears() async throws -> [Int] {
        Array(Set(assets.compactMap { Int($0.localDateTime.prefix(4)) })).sorted(by: >)
    }
}
