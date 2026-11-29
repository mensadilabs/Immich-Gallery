import SwiftUI

/// Date and location displayed alongside the featured slideshow photo.
struct SlideshowPhotoDetails: View {
    let asset: ImmichAsset

    private var location: String? {
        let parts = [asset.exifInfo?.city, asset.exifInfo?.state, asset.exifInfo?.country]
            .compactMap { value -> String? in
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
                return value
            }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 18) {
            Text(DateFormatter.formatSpecificISO8601(
                asset.exifInfo?.dateTimeOriginal ?? asset.fileCreatedAt,
                includeTime: false
            ))
            if let location {
                Text("•")
                Text(location).lineLimit(1)
            }
        }
        .font(.system(size: 31, weight: .medium, design: .rounded))
        .multilineTextAlignment(.center)
        .foregroundStyle(.white.opacity(0.8))
        .shadow(color: .black.opacity(0.9), radius: 5, y: 2)
    }
}
