import SwiftUI
import UIKit

struct CoverFlowPhoto: Identifiable {
    let asset: ImmichAsset
    let image: UIImage

    var id: String { asset.id }
}

/// A passive Cover Flow carousel. Stable asset IDs let SwiftUI animate each
/// cover from its old slot to its new one as the slideshow advances.
struct CoverFlowSlideshowView: View {
    let previous: [CoverFlowPhoto]
    let current: CoverFlowPhoto
    let upcoming: [CoverFlowPhoto]
    let slideInterval: TimeInterval
    let isFirstSlide: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var coverMotion: CoverMotion?

    private struct CoverMotion {
        let photoID: String
        let motion: SlideshowMotion
        let startedAt: Date
        let duration: TimeInterval
    }

    private struct PositionedPhoto: Identifiable {
        let photo: CoverFlowPhoto
        let position: Int

        var id: String { photo.id }
    }

    private var positionedPhotos: [PositionedPhoto] {
        var photos: [PositionedPhoto] = []
        photos.append(contentsOf: previous.prefix(3).enumerated().map {
            PositionedPhoto(photo: $0.element, position: -($0.offset + 1))
        })
        photos.append(PositionedPhoto(photo: current, position: 0))
        photos.append(contentsOf: upcoming.prefix(3).enumerated().map {
            PositionedPhoto(photo: $0.element, position: $0.offset + 1)
        })
        return photos
    }

    var body: some View {
        GeometryReader { geometry in
            let coverSide = min(geometry.size.width * 0.39, geometry.size.height * 0.66)

            ZStack {
                ambientBackground

                ZStack {
                    ForEach(positionedPhotos) { item in
                        cover(item.photo, side: coverSide, isCurrent: item.position == 0)
                            .scaleEffect(scale(for: item.position))
                            .rotation3DEffect(
                                .degrees(rotation(for: item.position)),
                                axis: (x: 0, y: 1, z: 0),
                                perspective: 0.62
                            )
                            .offset(
                                x: horizontalOffset(for: item.position),
                                // Reflections add visual weight below the covers,
                                // so keep the artwork slightly above true center.
                                y: coverSide * 0.05
                            )
                            .opacity(opacity(for: item.position))
                            .zIndex(zIndex(for: item.position))
                            .transition(.opacity.combined(with: .scale(scale: 0.78)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Color.clear
                    .frame(width: coverSide, height: coverSide * 1.2)
                    .overlay(alignment: .top) {
                        SlideshowPhotoDetails(asset: current.asset)
                            .fixedSize(horizontal: true, vertical: false)
                            .alignmentGuide(.top) { $0[.bottom] + 12 }
                    }
                    .offset(y: coverSide * 0.05)
                    .zIndex(50)

            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .transaction { transaction in
            if reduceMotion { transaction.animation = nil }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.6), value: current.id)
        .task(id: "\(current.id)-\(isFirstSlide)-\(reduceMotion)") {
            await animateCurrentCover()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityDescription)
    }

    private var ambientBackground: some View {
        ZStack {
            Image(uiImage: current.image)
                .resizable()
                .scaledToFill()
                .blur(radius: 82)
                .scaleEffect(1.18)
                .opacity(0.42)
                .id(current.id)
                .transition(.opacity)

            LinearGradient(
                colors: [
                    .black.opacity(0.42),
                    .black.opacity(0.78),
                    .black.opacity(0.98)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .clipped()
        .ignoresSafeArea()
    }

    private func cover(_ photo: CoverFlowPhoto, side: CGFloat, isCurrent: Bool) -> some View {
        VStack(spacing: 0) {
            artwork(photo.image, side: side, isCurrent: isCurrent)

            artwork(photo.image, side: side, isCurrent: isCurrent)
                .scaleEffect(y: -1)
                .frame(height: side * 0.2, alignment: .top)
                .clipped()
                .mask(
                    LinearGradient(
                        colors: [.white.opacity(0.3), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .opacity(isCurrent ? 0.58 : 0.3)
        }
        .frame(width: side)
    }

    private func artwork(_ image: UIImage, side: CGFloat, isCurrent: Bool) -> some View {
        ZStack {
            // A flat backing avoids re-rendering several live blurs while the
            // cards rotate and slide across the carousel.
            Color(white: 0.12)

            Color.black.opacity(0.18)

            if isCurrent, !reduceMotion, let coverMotion, coverMotion.photoID == current.id {
                SwiftUI.TimelineView(.animation(paused: reduceMotion)) { context in
                    let progress = min(max(context.date.timeIntervalSince(coverMotion.startedAt) / max(coverMotion.duration, 0.1), 0), 1)
                    let motion = coverMotion.motion
                    let scale = motion.startScale + (motion.endScale - motion.startScale) * progress
                    let baseScale: CGFloat = motion.startOffset == motion.endOffset ? 1.03 : 1.2
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: side, height: side)
                        .clipped()
                        .scaleEffect(scale * baseScale)
                        .offset(motion.offset(at: progress, in: CGSize(width: side, height: side)))
                        .frame(width: side, height: side)
                        .clipped()
                }
            } else {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: side, height: side)
                    .clipped()
            }

            LinearGradient(
                colors: [.white.opacity(0.22), .clear, .black.opacity(0.1)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.screen)
        }
        .frame(width: side, height: side)
        .clipped()
        .compositingGroup()
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.white.opacity(isCurrent ? 0.55 : 0.2), lineWidth: isCurrent ? 4 : 2)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(
            color: .black.opacity(isCurrent ? 0.82 : 0.55),
            radius: isCurrent ? 38 : 22,
            y: isCurrent ? 24 : 14
        )
    }

    private func horizontalOffset(for position: Int) -> CGFloat {
        guard position != 0 else { return 0 }
        let direction: CGFloat = position < 0 ? -1 : 1
        return direction * (520 + CGFloat(abs(position) - 1) * 230)
    }

    private func rotation(for position: Int) -> Double {
        guard position != 0 else { return 0 }
        return position < 0 ? 56 : -56
    }

    private func scale(for position: Int) -> CGFloat {
        switch abs(position) {
        case 0: return 1
        case 1: return 0.78
        case 2: return 0.64
        default: return 0.52
        }
    }

    private func opacity(for position: Int) -> Double {
        switch abs(position) {
        case 0, 1: return 1
        case 2: return 0.72
        default: return 0.4
        }
    }

    private func zIndex(for position: Int) -> Double {
        10 - Double(abs(position))
    }

    @MainActor
    private func animateCurrentCover() async {
        coverMotion = nil
        guard !reduceMotion else { return }

        // Keep the cards still inside their frames during the transition.
        let delay: TimeInterval = isFirstSlide ? 0 : 1.6
        try? await Task.sleep(for: .seconds(delay))
        guard !Task.isCancelled else { return }
        coverMotion = CoverMotion(
            photoID: current.id,
            motion: SlideshowMotion.random(for: current.image.size),
            startedAt: .now,
            duration: max(1, slideInterval - delay)
        )
    }

    private func displayDate(for asset: ImmichAsset) -> String {
        DateFormatter.formatSpecificISO8601(
            asset.exifInfo?.dateTimeOriginal ?? asset.fileCreatedAt,
            includeTime: false
        )
    }

    private func displayLocation(for asset: ImmichAsset) -> String? {
        let components = [asset.exifInfo?.city, asset.exifInfo?.state, asset.exifInfo?.country]
            .compactMap { value -> String? in
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !value.isEmpty else { return nil }
                return value
            }
        return components.isEmpty ? nil : components.joined(separator: ", ")
    }

    private var accessibilityDescription: String {
        [displayDate(for: current.asset), displayLocation(for: current.asset)]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

struct AlbumCoversClock: View {
    let scale: CGFloat
    @AppStorage(UserDefaultsKeys.use24HourClock) private var use24HourClock = false

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(alignment: .firstTextBaseline, spacing: 18 * scale) {
                Text(time(context.date))
                    .font(.system(size: 40 * scale, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 27 * scale, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.85), radius: 8 * scale, y: 3 * scale)
            .accessibilityElement(children: .combine)
        }
    }

    private func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }
}
