import SwiftUI
import UIKit

struct ImmersiveSlide: Identifiable {
    let id = UUID()
    let primary: UIImage
    let companion: UIImage?
    let motion: SlideshowMotion
    let motionStartedAt = Date()

    init(primary: UIImage, companion: UIImage?) {
        self.primary = primary
        self.companion = companion
        self.motion = SlideshowMotion.random(for: primary.size)
    }
}

/// A full-bleed landscape or framed portraits over a photo backdrop.
struct ImmersiveSlideshowView: View {
    let slide: ImmersiveSlide
    let outgoingSlide: ImmersiveSlide?
    let incomingOpacity: Double
    let motionDuration: TimeInterval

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

            ZStack {
                if let outgoingSlide {
                    animatedComposition(outgoingSlide, size: size)
                }
                animatedComposition(slide, size: size)
                    .opacity(outgoingSlide == nil ? 1 : incomingOpacity)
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
            composition(
                scale: reduceMotion ? 1 : scale,
                progress: reduceMotion ? 0.5 : progress
            )
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func composition(scale: CGFloat, progress: CGFloat) -> some View {
        if ImmersiveSlideshowView.isPortrait(slide.primary.size) {
            portraitComposition(scale: scale, progress: progress)
        } else {
            // Only pan needs extra overscan to avoid revealing an edge.
            let isPan = slide.motion.startOffset != slide.motion.endOffset
            let baseScale: CGFloat = reduceMotion ? 1 : (isPan ? 1.2 : 1.03)
            Image(uiImage: slide.primary)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .clipped()
                .scaleEffect(scale * baseScale)
                .offset(reduceMotion ? .zero : slide.motion.offset(at: progress, in: size))
        }
    }

    private func portraitComposition(scale: CGFloat, progress: CGFloat) -> some View {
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
                    let imageSize = CGSize(width: height * image.size.width / image.size.height, height: height)
                    let isPan = slide.motion.startOffset != slide.motion.endOffset
                    // A fixed overscan gives panning room inside the stationary frame.
                    let baseScale: CGFloat = !reduceMotion && isPan ? 1.2 : 1

                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: imageSize.width, height: imageSize.height)
                        .scaleEffect(scale * baseScale)
                        .offset(reduceMotion ? .zero : slide.motion.offset(at: progress, in: imageSize))
                        .frame(width: imageSize.width, height: imageSize.height)
                        .clipShape(RoundedRectangle(cornerRadius: 10 * size.width / 1920, style: .continuous))
                        .shadow(color: .black.opacity(0.38), radius: 22 * size.width / 1920, y: 8 * size.width / 1920)
                }
            }
        }
    }
}

struct ImmersiveClock: View {
    let scale: CGFloat
    var style: ImmersiveClockStyle = .immersive
    @AppStorage(UserDefaultsKeys.use24HourClock) private var use24HourClock = false

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .trailing, spacing: (style == .handwritten ? -4 : 4) * scale) {
                Text(time(context.date))
                    .font(style == .handwritten
                          ? .custom("DancingScript-Bold", size: 104 * scale)
                          : .system(size: 104 * scale, weight: .medium, design: .rounded))
                    .monospacedDigit()
                Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(style == .handwritten
                          ? .custom("DancingScript-Bold", size: 36 * scale)
                          : .system(size: 30 * scale, weight: .semibold))
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.8), radius: 9 * scale, y: 3 * scale)
            .shadow(color: .black.opacity(0.45), radius: 20 * scale, y: 5 * scale)
            .padding(.horizontal, style == .glass ? 32 * scale : 0)
            .padding(.vertical, style == .glass ? 20 * scale : 0)
            .background {
                if style == .glass {
                    let shape = RoundedRectangle(cornerRadius: 24 * scale, style: .continuous)
                    if #available(tvOS 26.0, *) {
                        Color.clear.glassEffect(.clear.tint(.black.opacity(0.25)), in: shape)
                    } else {
                        shape.fill(.ultraThinMaterial)
                            .overlay(shape.fill(.black.opacity(0.2)))
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }
}
