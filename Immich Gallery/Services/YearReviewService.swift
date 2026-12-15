import Foundation

struct YearReviewPerson {
    let name: String
    let photoCount: Int
    let dayCount: Int
    let photos: [ImmichAsset]
}

struct YearReviewPlace {
    let city: String
    let state: String?
    let country: String?
    let assetCount: Int
    let assets: [ImmichAsset]

    var displayName: String {
        [city, state, country].compactMap { $0 }.joined(separator: ", ")
    }
}

struct YearReview {
    let year: Int
    let photoCount: Int
    let videoCount: Int
    let favorites: [ImmichAsset]
    let highlights: [ImmichAsset]
    let pilePhotos: [ImmichAsset]
    let introPhotos: [ImmichAsset]
    let closingPhotos: [ImmichAsset]
    let places: [YearReviewPlace]
    let placeCount: Int
    let countryNames: [String]
    let stateNames: [String]
    let topPerson: YearReviewPerson?
    let mostDaysPerson: YearReviewPerson?
    let busiestDay: Date?
    let busiestDayCount: Int
    let busiestDayPerson: YearReviewPerson?
    let busiestDayPhotos: [ImmichAsset]
    let monthlyCounts: [Int]
    let monthlyHighlights: [ImmichAsset]
    let monthlyPhotoHighlights: [ImmichAsset?]

    var total: Int { photoCount + videoCount }
}

enum YearReviewBuilder {
    private struct PersonAccumulator {
        var name: String
        var count = 0
        var days = Set<String>()
        var photos: [ImmichAsset] = []
    }

    private struct PlaceKey: Hashable {
        let city: String
        let state: String
        let country: String
    }

    private struct PlaceAccumulator {
        let city: String
        let state: String?
        let country: String?
        var count = 0
        var assets: [ImmichAsset] = []
    }

    private static func cleanPlace(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    private static func placeKey(city: String, state: String?, country: String?) -> PlaceKey {
        func normalized(_ value: String?) -> String {
            (value ?? "").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        }
        return PlaceKey(city: normalized(city), state: normalized(state), country: normalized(country))
    }

    /// Select a stable, unique set for the collage without a stateful lazy filter.
    static func collagePhotos(from assets: [ImmichAsset], limit: Int = 5) -> [ImmichAsset] {
        guard limit > 0 else { return [] }
        var seen = Set<String>()
        var result: [ImmichAsset] = []
        for asset in assets where seen.insert(asset.id).inserted {
            result.append(asset)
            if result.count == limit { break }
        }
        return result
    }

    /// Prefer photos not shown in earlier scenes, while keeping each scene's own candidates.
    static func scenePhotos(from assets: [ImmichAsset], excluding used: inout Set<String>, limit: Int = 5) -> [ImmichAsset] {
        guard limit > 0 else { return [] }
        var seen = Set<String>()
        var fresh: [ImmichAsset] = []
        var repeated: [ImmichAsset] = []
        for asset in assets where seen.insert(asset.id).inserted {
            if used.contains(asset.id) {
                if repeated.count < limit { repeated.append(asset) }
            } else if fresh.count < limit {
                fresh.append(asset)
            }
            if fresh.count == limit { break }
        }
        let selected = Array((fresh + repeated).prefix(limit))
        used.formUnion(selected.map(\.id))
        return selected
    }

    /// The review follows local capture dates in the Gregorian calendar.
    static func reviewCalendar(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    static func build(assets: [ImmichAsset], now: Date = Date(), calendar: Calendar = .current)
        -> YearReview
    {
        let calendar = reviewCalendar(timeZone: calendar.timeZone)
        let year = calendar.component(.year, from: now)
        let yearPrefix = String(format: "%04d-", year)
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        let todayKey = String(
            format: "%04d-%02d-%02d", today.year ?? year, today.month ?? 1, today.day ?? 1)
        var seen = Set<String>()
        var items: [ImmichAsset] = []
        var people: [String: PersonAccumulator] = [:]
        var places: [PlaceKey: PlaceAccumulator] = [:]
        var days: [String: [ImmichAsset]] = [:]
        var months = Array(repeating: [ImmichAsset](), count: 12)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)!
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        var validatedDays: [String: Int] = [:]

        for asset in assets {
            guard asset.type == .image || asset.type == .video, !asset.isTrashed, !asset.isArchived,
                asset.visibility == "timeline", seen.insert(asset.id).inserted
            else { continue }
            let day = String(asset.localDateTime.prefix(10))
            guard day.count == 10, day.hasPrefix(yearPrefix), day <= todayKey else { continue }
            let month: Int
            if let cached = validatedDays[day] {
                month = cached
            } else {
                guard let date = formatter.date(from: day), formatter.string(from: date) == day,
                    let parsed = Int(day.dropFirst(5).prefix(2)), (1...12).contains(parsed)
                else { continue }
                validatedDays[day] = parsed
                month = parsed
            }
            items.append(asset)
            days[day, default: []].append(asset)
            months[month - 1].append(asset)
            if let city = cleanPlace(asset.exifInfo?.city) {
                let state = cleanPlace(asset.exifInfo?.state)
                let country = cleanPlace(asset.exifInfo?.country)
                let key = placeKey(city: city, state: state, country: country)
                var place = places[key] ?? PlaceAccumulator(city: city, state: state, country: country)
                place.count += 1
                if place.assets.count < 15 { place.assets.append(asset) }
                places[key] = place
            }
            guard asset.type == .image else { continue }
            var seenPeople = Set<String>()
            for person in asset.people where !person.isHidden && seenPeople.insert(person.id).inserted {
                let name = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                var entry = people[person.id] ?? PersonAccumulator(name: name)
                entry.count += 1
                entry.days.insert(day)
                // Reservoir sampling keeps a random, bounded selection across the entire year.
                if entry.photos.count < 12 {
                    entry.photos.append(asset)
                } else {
                    let index = Int.random(in: 0..<entry.count)
                    if index < entry.photos.count { entry.photos[index] = asset }
                }
                people[person.id] = entry
            }
        }

        func person(sortedByDays: Bool) -> YearReviewPerson? {
            let winner = people.sorted { left, right in
                let a = sortedByDays ? left.value.days.count : left.value.count
                let b = sortedByDays ? right.value.days.count : right.value.count
                if a != b { return a > b }
                let secondaryA = sortedByDays ? left.value.count : left.value.days.count
                let secondaryB = sortedByDays ? right.value.count : right.value.days.count
                return secondaryA == secondaryB ? left.key < right.key : secondaryA > secondaryB
            }.first?.value
            return winner.map {
                YearReviewPerson(
                    name: $0.name, photoCount: $0.count, dayCount: $0.days.count, photos: $0.photos)
            }
        }
        let busiest = days.sorted {
            $0.value.count == $1.value.count ? $0.key < $1.key : $0.value.count > $1.value.count
        }.first
        // Count distinct photos, not face detections or videos, on the winning day.
        var busyDayPeople: [String: PersonAccumulator] = [:]
        for asset in busiest?.value ?? [] where asset.type == .image {
            var seenPeople = Set<String>()
            for person in asset.people where !person.isHidden && seenPeople.insert(person.id).inserted {
                let name = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { continue }
                var entry = busyDayPeople[person.id] ?? PersonAccumulator(name: name)
                entry.count += 1
                if entry.photos.count < 5 { entry.photos.append(asset) }
                busyDayPeople[person.id] = entry
            }
        }
        let busyDayWinner = busyDayPeople.sorted {
            $0.value.count == $1.value.count ? $0.key < $1.key : $0.value.count > $1.value.count
        }.first?.value
        let busiestDayPerson = busyDayWinner.map {
            YearReviewPerson(name: $0.name, photoCount: $0.count, dayCount: 1, photos: $0.photos)
        }
        func preferredImages(_ assets: [ImmichAsset]) -> [ImmichAsset] {
            assets.filter { $0.type == .image }.sorted {
                if $0.isFavorite != $1.isFavorite { return $0.isFavorite }
                if $0.localDateTime != $1.localDateTime { return $0.localDateTime > $1.localDateTime }
                return $0.id < $1.id
            }
        }
        let favorites = items.filter(\.isFavorite).sorted { $0.localDateTime > $1.localDateTime }
        let monthlyPhotoHighlights = months.map { month in
            preferredImages(month).first ?? month.first(where: { $0.type == .video })
        }
        let monthlyHighlights = monthlyPhotoHighlights.compactMap { $0 }
        let highlights = Array(
            (monthlyHighlights + preferredImages(items)).reduce(into: [ImmichAsset]()) { result, asset in
                if result.count < 24 && !result.contains(where: { $0.id == asset.id }) {
                    result.append(asset)
                }
            })
        let countryNames = Array(Set(places.values.compactMap(\.country))).sorted()
        let stateNames = Array(Set(places.values.compactMap(\.state))).sorted()
        let rankedPlaces = places.map { key, value in
            (key, YearReviewPlace(city: value.city, state: value.state, country: value.country,
                                  assetCount: value.count, assets: value.assets))
        }.sorted { left, right in
            if left.1.assetCount != right.1.assetCount { return left.1.assetCount > right.1.assetCount }
            return [left.0.city, left.0.state, left.0.country].lexicographicallyPrecedes([right.0.city, right.0.state, right.0.country])
        }.map(\.1)
        // Shuffle within each month and round-robin so one burst doesn't dominate.
        let monthlyPilePhotos = months.map { $0.filter { $0.type == .image }.shuffled() }
        var pilePhotos: [ImmichAsset] = []
        var pileIndex = 0
        while pilePhotos.count < 100 {
            var added = false
            for month in monthlyPilePhotos where pileIndex < month.count {
                pilePhotos.append(month[pileIndex])
                added = true
                if pilePhotos.count == 100 { break }
            }
            if !added { break }
            pileIndex += 1
        }
        let favoritePhotos = favorites.filter { $0.type == .image }.shuffled()
        let otherPhotos = items.filter { $0.type == .image && !$0.isFavorite }.shuffled()
        let closingPhotos = Array((favoritePhotos + otherPhotos).prefix(12))
        return YearReview(
            year: year, photoCount: items.filter { $0.type == .image }.count,
            videoCount: items.filter { $0.type == .video }.count,
            favorites: favorites, highlights: highlights, pilePhotos: Array(pilePhotos.prefix(50)),
            introPhotos: pilePhotos, closingPhotos: closingPhotos,
            places: Array(rankedPlaces.prefix(5)), placeCount: rankedPlaces.count,
            countryNames: countryNames, stateNames: stateNames,
            topPerson: person(sortedByDays: false),
            mostDaysPerson: person(sortedByDays: true),
            busiestDay: busiest.flatMap { formatter.date(from: $0.key) },
            busiestDayCount: busiest?.value.count ?? 0, busiestDayPerson: busiestDayPerson,
            busiestDayPhotos: preferredImages(busiest?.value ?? [])
                + (busiest?.value ?? []).filter { $0.type == .video },
            monthlyCounts: months.map(\.count), monthlyHighlights: monthlyHighlights,
            monthlyPhotoHighlights: monthlyPhotoHighlights
        )
    }
}

struct YearReviewService {
    let assetService: AssetService

    func fetch(
        now: Date = Date(), calendar: Calendar = .current, progress: @escaping @MainActor (Int) -> Void
    ) async throws -> YearReview {
        try await Self.fetchPages(now: now, calendar: calendar, progress: progress) {
            start, end, cursor in
            try await assetService.fetchYearReviewAssets(from: start, to: end, cursor: cursor)
        }
    }

    static func fetchPages(
        now: Date, calendar: Calendar, progress: @escaping @MainActor (Int) -> Void,
        pageLoader: (Date, Date, String?) async throws -> SearchResult
    ) async throws -> YearReview {
        let calendar = YearReviewBuilder.reviewCalendar(timeZone: calendar.timeZone)
        guard let interval = calendar.dateInterval(of: .year, for: now) else {
            throw YearReviewError.invalidDate
        }
        // Widen the server's instant range so local capture dates at timezone boundaries aren't missed.
        let start = interval.start.addingTimeInterval(-86400)
        let end = min(interval.end, now).addingTimeInterval(86400)
        var cursor: String?
        var seenCursors = Set<String>()
        var assets: [ImmichAsset] = []
        repeat {
            try Task.checkCancellation()
            let page = try await pageLoader(start, end, cursor)
            assets.append(contentsOf: page.assets)
            await progress(assets.count)
            cursor = page.nextPage
            if let cursor, !seenCursors.insert(cursor).inserted { throw YearReviewError.repeatedCursor }
        } while cursor != nil
        try Task.checkCancellation()
        return YearReviewBuilder.build(assets: assets, now: now, calendar: calendar)
    }
}

enum YearReviewError: LocalizedError {
    case invalidDate, repeatedCursor
    var errorDescription: String? {
        switch self {
        case .invalidDate: return "Could not determine the current year."
        case .repeatedCursor: return "The server returned an incomplete review. Please try again."
        }
    }
}
