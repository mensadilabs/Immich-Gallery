import SwiftUI
import UIKit

struct ImmersiveSlide: Identifiable {
    let id = UUID()
    let primary: UIImage
    let companion: UIImage?
    let motion = KenBurnsMotion.random()
    let motionStartedAt = Date()
}

/// A full-bleed landscape or a pair of uncropped portraits over a photo backdrop.
struct ImmersiveSlideshowView: View {
    let slide: ImmersiveSlide
    let outgoingSlide: ImmersiveSlide?
    let incomingOpacity: Double
    let motionDuration: TimeInterval
    let showsClock: Bool
    let artModeLevel: ArtModeLevel

    static func isPortrait(_ size: CGSize) -> Bool {
        size.width > 0 && size.height > 0 && size.width < size.height
    }

    static func canPair(_ first: CGSize, _ second: CGSize?) -> Bool {
        guard let second else { return false }
        return isPortrait(first) && isPortrait(second)
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let scale = min(size.width / 1920, size.height / 1080, 1)

            ZStack {
                if let outgoingSlide {
                    animatedComposition(outgoingSlide, size: size)
                }
                animatedComposition(slide, size: size)
                    .opacity(outgoingSlide == nil ? 1 : incomingOpacity)

                ArtModeOverlay(level: artModeLevel)

                if showsClock {
                    ImmersiveClock(scale: scale)
                        .padding(.top, 66 * scale)
                        .padding(.trailing, 80 * scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    private func animatedComposition(_ slide: ImmersiveSlide, size: CGSize) -> some View {
        ImmersiveMovingSlide(slide: slide, size: size, duration: motionDuration)
            .id(slide.id)
    }
}

private struct ImmersiveMovingSlide: View {
    let slide: ImmersiveSlide
    let size: CGSize
    let duration: TimeInterval
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SwiftUI.TimelineView(.animation(paused: reduceMotion)) { context in
            let progress = reduceMotion ? 0 : min(max(context.date.timeIntervalSince(slide.motionStartedAt) / max(duration, 0.1), 0), 1)
            let scale = slide.motion.startScale + (slide.motion.endScale - slide.motion.startScale) * progress
            let offset = CGSize(
                width: slide.motion.startOffset.width + (slide.motion.endOffset.width - slide.motion.startOffset.width) * progress,
                height: slide.motion.startOffset.height + (slide.motion.endOffset.height - slide.motion.startOffset.height) * progress
            )
            let displayScale = min(size.width / 1920, size.height / 1080, 1)

            composition
                // Extra overscan prevents the pan from exposing empty edges.
                .scaleEffect(reduceMotion ? 1 : scale + 0.03)
                .offset(reduceMotion ? .zero : CGSize(width: offset.width * displayScale, height: offset.height * displayScale))
                .frame(width: size.width, height: size.height)
                .clipped()
        }
    }

    @ViewBuilder
    private var composition: some View {
        if ImmersiveSlideshowView.isPortrait(slide.primary.size) {
            portraitComposition
        } else {
            Image(uiImage: slide.primary)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .clipped()
        }
    }

    private var portraitComposition: some View {
        let images = [slide.primary] + (slide.companion.map { [$0] } ?? [])
        let spacing = size.width * 0.012
        let availableWidth = size.width * 0.9 - spacing * CGFloat(images.count - 1)
        let totalAspect = images.reduce(CGFloat.zero) { $0 + $1.size.width / $1.size.height }
        let height = min(size.height * 0.92, availableWidth / max(totalAspect, 0.01))

        return ZStack {
            Image(uiImage: slide.primary)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .scaleEffect(1.12)
                .blur(radius: max(1, size.width * 0.025))
                .clipped()

            LinearGradient(
                colors: [.black.opacity(0.35), .clear, .black.opacity(0.42)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: spacing) {
                ForEach(Array(images.enumerated()), id: \.offset) { _, image in
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: height * image.size.width / image.size.height, height: height)
                        .clipShape(RoundedRectangle(cornerRadius: 10 * size.width / 1920, style: .continuous))
                        .shadow(color: .black.opacity(0.38), radius: 22 * size.width / 1920, y: 8 * size.width / 1920)
                }
            }
        }
    }
}

private struct ImmersiveClock: View {
    let scale: CGFloat
    @AppStorage(UserDefaultsKeys.use24HourClock) private var use24HourClock = false

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .trailing, spacing: 4 * scale) {
                Text(time(context.date))
                    .font(.system(size: 104 * scale, weight: .medium, design: .rounded))
                    .monospacedDigit()
                Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 30 * scale, weight: .semibold))
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.8), radius: 9 * scale, y: 3 * scale)
            .shadow(color: .black.opacity(0.45), radius: 20 * scale, y: 5 * scale)
            .accessibilityElement(children: .combine)
        }
    }

    private func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }
}
