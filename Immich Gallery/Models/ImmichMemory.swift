import Foundation

/// The current Immich MemoryResponseDto. Saved memories are Immich's favorites.
struct ImmichMemory: Codable, Identifiable {
    struct MemoryData: Codable {
        let year: Int
        let personId: String?
        let personName: String?
    }

    let id: String
    let type: String
    let data: MemoryData
    let memoryAt: String
    let isSaved: Bool
    let assets: [ImmichAsset]

    var title: String {
        if type == "birthday", let name = data.personName, !name.isEmpty {
            return "\(name)'s Birthday"
        }
        return type == "on_this_day" ? displayDate : "Memory"
    }

    var subtitle: String? { type == "on_this_day" ? nil : displayDate }

    func yearsAgoTitle(asOf date: Date = Date(), calendar: Calendar = .current) -> String {
        let years = calendar.component(.year, from: date) - data.year
        guard years > 0 else { return title }
        return years == 1 ? "1 year ago" : "\(years) years ago"
    }

    private var displayDate: String {
        // memoryAt is a calendar date; preserve its date regardless of the TV's time zone.
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.timeZone = TimeZone(secondsFromGMT: 0)
        input.dateFormat = "yyyy-MM-dd"
        guard let date = input.date(from: String(memoryAt.prefix(10))) else { return String(data.year) }
        let output = DateFormatter()
        output.locale = Locale(identifier: "en_US")
        output.dateFormat = "MMMM d, yyyy"
        output.timeZone = TimeZone(secondsFromGMT: 0)
        return output.string(from: date)
    }
    var coverAsset: ImmichAsset? { assets.first(where: { $0.type == .image }) ?? assets.first }
}
