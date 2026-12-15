import Foundation

/// Experimental, in-memory moments built from metadata already returned by search.
struct LocalMemory: Identifiable {
    let id: String
    let title: String
    let date: Date
    let assets: [ImmichAsset]

    var coverAsset: ImmichAsset? { assets.first }
    var subtitle: String {
        guard let local = assets.first?.localDateTime else { return date.formatted(date: .abbreviated, time: .omitted) }
        return DateFormatter.formatMemoryDate(local, fallbackYear: Int(local.prefix(4)) ?? 0)
    }
}

enum LocalMemoryBuilder {
    private struct GroupKey: Hashable {
        let day: String
        let period: String
        let location: String
        let personID: String
    }

    private struct Candidate {
        let asset: ImmichAsset
        let date: Date
        let localDate: Date
        let period: String
        let location: String?
        let people: [Person]
    }

    static func build(assets: [ImmichAsset], now: Date = Date(), calendar: Calendar = .current) -> [LocalMemory] {
        guard let start = calendar.date(byAdding: .month, value: -1, to: now) else { return [] }
        let iso = ISO8601DateFormatter()
        let localFormatter = DateFormatter()
        localFormatter.locale = Locale(identifier: "en_US_POSIX")
        localFormatter.calendar = Calendar(identifier: .gregorian)
        localFormatter.timeZone = TimeZone(secondsFromGMT: 0)!
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = TimeZone(secondsFromGMT: 0)!

        func parseInstant(_ value: String) -> Date? {
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let fractional = iso.date(from: value)
            iso.formatOptions = [.withInternetDateTime]
            return fractional ?? iso.date(from: value)
        }
        func parseLocal(_ value: String) -> Date? {
            // Immich's localDateTime encodes wall-clock components, often with Z.
            let prefix = String(value.prefix(19))
            guard prefix.count == 19 else { return nil }
            localFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            return localFormatter.date(from: prefix)
        }
        func clean(_ value: String?) -> String? {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return value
        }
        func period(_ hour: Int) -> String {
            switch hour {
            case 5..<12: return "morning"
            case 12..<17: return "afternoon"
            case 17..<21: return "evening"
            default: return "night"
            }
        }

        var groups: [GroupKey: [Candidate]] = [:]
        var seen = Set<String>()
        for asset in assets {
            guard asset.type == .image, !asset.isTrashed, seen.insert(asset.id).inserted,
                  let date = parseInstant(asset.fileCreatedAt), date >= start, date <= now,
                  let localDate = parseLocal(asset.localDateTime) else { continue }
            let location = clean(asset.exifInfo?.city) ?? clean(asset.exifInfo?.state) ?? clean(asset.exifInfo?.country)
            let people = asset.people.filter { !$0.isHidden && clean($0.name) != nil }
                .sorted { $0.id < $1.id }
            guard !people.isEmpty else { continue }
            let timeOfDay = period(localCalendar.component(.hour, from: localDate))
            let day = String(asset.localDateTime.prefix(10))
            let candidate = Candidate(asset: asset, date: date, localDate: localDate, period: timeOfDay, location: location, people: people)
            for person in people {
                let key = GroupKey(day: day, period: timeOfDay, location: location?.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) ?? "", personID: person.id)
                groups[key, default: []].append(candidate)
            }
        }

        // If several people appear together, surface a single moment rather than
        // overlapping cards for the same set of photos.
        let sortedGroups = groups.filter { $0.value.count >= 5 }.sorted {
            if $0.value.count != $1.value.count { return $0.value.count > $1.value.count }
            let left = $0.key, right = $1.key
            return [left.day, left.period, left.location, left.personID].lexicographicallyPrecedes([right.day, right.period, right.location, right.personID])
        }
        var used = Set<String>()
        var result: [LocalMemory] = []
        for (key, unsorted) in sortedGroups {
            let candidates = unsorted.filter { !used.contains($0.asset.id) }.sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return $0.asset.id < $1.asset.id
            }
            guard candidates.count >= 5, let first = candidates.first else { continue }
            // People can appear in different shots from the same moment. Name
            // each person independently only when at least five distinct photos
            // identify them; don't require everyone in every frame.
            var appearances: [String: (name: String, count: Int)] = [:]
            for candidate in candidates {
                var seenPeople = Set<String>()
                for person in candidate.people where seenPeople.insert(person.id).inserted {
                    let name = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let previous = appearances[person.id]
                    appearances[person.id] = (previous?.name ?? name, (previous?.count ?? 0) + 1)
                }
            }
            let names = appearances.values.filter { $0.count >= 5 }.map(\.name)
                .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            let person: String
            switch names.count {
            case 0: continue
            case 1: person = names[0]
            case 2: person = names.joined(separator: " and ")
            default: person = names.dropLast().joined(separator: ", ") + " and " + names.last!
            }
            localFormatter.dateFormat = "EEEE"
            let weekday = localFormatter.string(from: first.localDate)
            let locationSuffix = first.location.map { " in \($0)" } ?? ""
            let title = "\(weekday) \(first.period) with \(person)\(locationSuffix)"
            let identifier = [key.day, key.period, key.location, key.personID].joined(separator: "|")
            result.append(LocalMemory(id: "local|\(identifier)", title: title, date: first.date, assets: candidates.map(\.asset)))
            used.formUnion(candidates.map { $0.asset.id })
        }
        return result.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    }
}

struct LocalMemoryService {
    let assetService: AssetService

    func fetch(now: Date = Date(), calendar: Calendar = .current) async throws -> [LocalMemory] {
        guard let start = calendar.date(byAdding: .month, value: -1, to: now) else { return [] }
        var cursor: String?
        var seenCursors = Set<String>()
        var assets: [ImmichAsset] = []
        repeat {
            try Task.checkCancellation()
            // Include the current instant; the builder enforces the exact range.
            let page = try await assetService.fetchRecentMemoryAssets(from: start, to: now.addingTimeInterval(1), cursor: cursor)
            assets.append(contentsOf: page.assets)
            cursor = page.nextPage
            if let cursor, !seenCursors.insert(cursor).inserted { break }
        } while cursor != nil
        try Task.checkCancellation()
        return LocalMemoryBuilder.build(assets: assets, now: now, calendar: calendar)
    }
}
