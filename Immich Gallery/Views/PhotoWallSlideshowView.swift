import SwiftUI
import UIKit

struct PhotoWallPhoto: Identifiable {
    let asset: ImmichAsset
    let image: UIImage

    var id: String { asset.id }
}

/// A passive gallery wall where a selected tile opens into the featured image.
/// Irregular layouts keep the arrangement organic. The selected photo returns
/// to its wall position before the wall can reshuffle.
struct PhotoWallSlideshowView: View {
    // Fill a compact cross around the center before extending to the edges.
    static let slotOrder = [7, 6, 8, 2, 12, 1, 3, 11, 13, 5, 9, 0, 4, 10, 14]

    let photos: [PhotoWallPhoto?]
    let current: PhotoWallPhoto
    let featuredImage: UIImage
    let selectedSlot: Int
    var sourceTitle = "All Photos"
    let slideInterval: TimeInterval
    let onFeaturedFinished: () -> Void

    @Namespace private var photoTransition
    @State private var isFeatured = false
    @State private var featuredSourceLayout: FrameLayout?
    @State private var wallCanvasSize: CGSize?
    @State private var isFeaturedVisible = false
    @State private var isWallDimmed = false
    @State private var captionProgress: CGFloat = 0
    @State private var highlightedLayout: FrameLayout?
    private let columnCount = 5
    private let rowCount = 3
    private let initialWallDuration: TimeInterval = 0.55
    private let featuredEntranceDuration: TimeInterval = 0.9
    private let wallReturnDuration: TimeInterval = 0.65
    private let wallPauseBeforeAdvance: TimeInterval = 2

    private struct WallSlot: Identifiable {
        let index: Int
        let photo: PhotoWallPhoto?

        // Preserve image identity across a shuffle so photos animate to their
        // new wall positions instead of simply swapping images in each slot.
        var id: String { photo?.id ?? "empty-\(index)" }
    }

    private struct FrameLayout {
        let size: CGSize
        let position: CGPoint
        let rotation: Double
        let depth: Double
    }

    private var slots: [WallSlot] {
        (0..<(rowCount * columnCount)).map { index in
            WallSlot(index: index, photo: index < photos.count ? photos[index] : nil)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let featuredSize = featuredPhotoSize(in: geometry.size)
            let captionHeight = featuredCaptionHeight(in: geometry.size)
            ZStack {
                wallArt(in: geometry.size)
                    .opacity(isWallDimmed ? 0.28 : 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                ZStack {
                    ForEach(slots) { slot in
                        if let photo = slot.photo {
                            let layout = frameLayout(for: slot.index, photo: photo, in: geometry.size)
                            wallSlot(slot, layout: layout)
                                .rotationEffect(.degrees(layout.rotation))
                                .position(layout.position)
                                .zIndex(layout.depth)
                        }
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .scaleEffect(1.018)
                .opacity(isWallDimmed ? 0.28 : 1)

                if let highlight = highlightedLayout {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.white, lineWidth: 5)
                        .frame(width: highlight.size.width * 1.018 + 12, height: highlight.size.height * 1.018 + 12)
                        .rotationEffect(.degrees(highlight.rotation))
                        .position(
                            x: geometry.size.width / 2 + (highlight.position.x - geometry.size.width / 2) * 1.018,
                            y: geometry.size.height / 2 + (highlight.position.y - geometry.size.height / 2) * 1.018
                        )
                        .opacity(isWallDimmed ? 0 : 1)
                        .zIndex(7)
                        .allowsHitTesting(false)
                }

                sourceLabel(in: geometry.size)
                    .opacity(isWallDimmed ? 0.28 : 1)
                    .zIndex(6)
                    .allowsHitTesting(false)

                if let source = featuredSourceLayout {
                    featuredPhoto(size: featuredSize, captionHeight: captionHeight)
                        .scaleEffect(
                            x: isFeatured ? 1 : source.size.width * 1.018 / max(1, featuredSize.width),
                            y: isFeatured ? 1 : source.size.height * 1.018 / max(1, featuredSize.height)
                        )
                        .rotationEffect(.degrees(isFeatured ? 0 : source.rotation))
                        .position(
                            x: isFeatured ? geometry.size.width / 2 : geometry.size.width / 2 + (source.position.x - geometry.size.width / 2) * 1.018,
                            y: isFeatured ? (geometry.size.height - captionHeight * captionProgress) / 2 : geometry.size.height / 2 + (source.position.y - geometry.size.height / 2) * 1.018
                        )
                        .opacity(isFeaturedVisible ? 1 : 0)
                        .zIndex(10)
                        .allowsHitTesting(false)
                }

            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .onAppear {
                wallCanvasSize = geometry.size
                updateHighlight(in: geometry.size)
            }
            .onChange(of: geometry.size) { _, size in
                wallCanvasSize = size
                updateHighlight(in: size)
            }
            .onChange(of: selectedSlot) { _, _ in updateHighlight(in: geometry.size) }
        }
        .background(wallBackground)
        .task(id: current.id) {
            await runCurrentPhotoAnimation()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    @ViewBuilder
    private func wallSlot(_ slot: WallSlot, layout: FrameLayout) -> some View {
        // Keep the selected tile hidden only while its animated copy is visible.
        if let photo = slot.photo {
            if slot.index == selectedSlot && featuredSourceLayout != nil {
                Color.clear
                    .frame(width: layout.size.width, height: layout.size.height)
            } else {
                wallPhoto(photo, size: layout.size)
                    .matchedGeometryEffect(id: photo.id, in: photoTransition)
            }
        }
    }

    private func wallPhoto(_ photo: PhotoWallPhoto, size: CGSize) -> some View {
        Image(uiImage: photo.image)
            .resizable()
            .scaledToFill()
            .frame(width: max(1, size.width), height: max(1, size.height))
            .clipped()
    }

    private func featuredPhotoSize(in canvas: CGSize) -> CGSize {
        let imageSize = current.image.size
        guard imageSize.width > 0, imageSize.height > 0, canvas.width > 0, canvas.height > 0 else { return .zero }
        let maxHeight = max(1, canvas.height * 0.76 - featuredCaptionHeight(in: canvas))
        let scale = min(canvas.width * 0.78 / imageSize.width, maxHeight / imageSize.height)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    private func featuredCaptionHeight(in canvas: CGSize) -> CGFloat {
        max(1, 78 * min(canvas.width / 1920, canvas.height / 1080, 1))
    }

    private func featuredPhoto(size: CGSize, captionHeight: CGFloat) -> some View {
        let stripHeight = captionHeight * captionProgress
        return Image(uiImage: featuredImage)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size.width, height: size.height)
            .clipped()
            .overlay(alignment: .bottom) {
                featuredCaption(width: size.width, height: captionHeight)
                    .frame(width: size.width, height: stripHeight, alignment: .top)
                    .clipped()
                    .offset(y: stripHeight)
            }
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.52), lineWidth: 4)
                    .frame(width: size.width, height: size.height + stripHeight)
                    .opacity(captionProgress)
                    .allowsHitTesting(false)
            }
            .mask(alignment: .top) {
                RoundedRectangle(cornerRadius: 18 * captionProgress, style: .continuous)
                    .frame(width: size.width, height: size.height + stripHeight)
            }
    }

    private func featuredCaption(width: CGFloat, height: CGFloat) -> some View {
        Text([displayDate(for: current.asset), displayLocation(for: current.asset)]
            .compactMap { $0 }
            .joined(separator: "  •  "))
            .font(.custom("DancingScript-Bold", size: height * 0.42))
            .foregroundStyle(Color.black.opacity(0.85))
            .lineLimit(2)
            .minimumScaleFactor(0.65)
            .multilineTextAlignment(.center)
            .padding(.horizontal, height * 0.18)
            .frame(width: width, height: height)
            .background(.white)
    }

    private func sourceLabel(in size: CGSize) -> some View {
        let scale = min(size.width / 1920, size.height / 1080, 1)
        return Text(sourceTitle)
            .font(.custom("DancingScript-Bold", size: 32 * scale))
            .foregroundStyle(.white)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: size.width * 0.32, alignment: .trailing)
            .padding(.trailing, 8 * scale)
            .padding(.bottom, 6 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .accessibilityHidden(true)
    }

    private func wallArt(in size: CGSize) -> some View {
        let scale = min(size.width / 1920, size.height / 1080, 1)
        return ZStack {
            Text("♡")
                .font(.system(size: 76 * scale))
                .rotationEffect(.degrees(-12))
                .position(x: size.width * 0.025, y: size.height * 0.38)
            Text("♡")
                .font(.system(size: 80 * scale))
                .rotationEffect(.degrees(14))
                .position(x: size.width * 0.39, y: size.height * 0.34)
            Text("♡")
                .font(.system(size: 23 * scale))
                .rotationEffect(.degrees(-16))
                .position(x: size.width * 0.79, y: size.height * 0.68)
            Text("♡")
                .font(.system(size: 34 * scale))
                .rotationEffect(.degrees(9))
                .position(x: size.width * 0.62, y: size.height * 0.025)
            Text("♡")
                .font(.system(size: 20 * scale))
                .rotationEffect(.degrees(-8))
                .position(x: size.width * 0.645, y: size.height * 0.025)
            Text("♡")
                .font(.system(size: 38 * scale))
                .rotationEffect(.degrees(-6))
                .position(x: size.width * 0.41, y: size.height * 0.975)
            Text("♡")
                .font(.system(size: 20 * scale))
                .rotationEffect(.degrees(12))
                .position(x: size.width * 0.435, y: size.height * 0.975)
        }
        .foregroundStyle(.white.opacity(0.42))
        .frame(width: size.width, height: size.height)
    }

    private var wallBackground: some View {
        ZStack {
            Color(red: 0.105, green: 0.11, blue: 0.105)

            LinearGradient(
                colors: [
                    .white.opacity(0.08),
                    .clear,
                    .black.opacity(0.38)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [.white.opacity(0.045), .clear, .black.opacity(0.26)],
                center: .center,
                startRadius: 80,
                endRadius: 1_150
            )
        }
        .ignoresSafeArea()
    }

    private func frameLayout(for index: Int, photo: PhotoWallPhoto, in canvas: CGSize) -> FrameLayout {
        let column = index % columnCount
        let row = index / columnCount
        let horizontalMargin: CGFloat = 78
        let verticalMargin: CGFloat = 54
        let cellWidth = (canvas.width - horizontalMargin * 2) / CGFloat(columnCount)
        let cellHeight = (canvas.height - verticalMargin * 2) / CGFloat(rowCount)
        let aspectRatio = max(0.01, photo.image.size.width / max(photo.image.size.height, 1))
        let scale = 0.82 + seededValue(index, salt: 3) * 0.2

        let frameSize: CGSize
        if aspectRatio >= 1 {
            let width = min(cellWidth * scale, cellHeight * 0.88 * aspectRatio)
            frameSize = CGSize(width: width, height: width / aspectRatio)
        } else {
            let height = min(cellHeight * (0.8 + seededValue(index, salt: 7) * 0.12), cellWidth * scale / aspectRatio)
            frameSize = CGSize(width: height * aspectRatio, height: height)
        }

        let jitterX = (seededValue(index, salt: 11) - 0.5) * cellWidth * 0.24
        let jitterY = (seededValue(index, salt: 17) - 0.5) * cellHeight * 0.2
        let rotation = Double((seededValue(index, salt: 23) - 0.5) * 10)

        return FrameLayout(
            size: frameSize,
            position: CGPoint(
                x: horizontalMargin + (CGFloat(column) + 0.5) * cellWidth + jitterX,
                y: verticalMargin + (CGFloat(row) + 0.5) * cellHeight + jitterY
            ),
            rotation: rotation,
            depth: 1 + Double(seededValue(index, salt: 29) * 4)
        )
    }

    /// A deterministic pseudo-random value keeps each wall slot casually placed
    /// while preserving stable matched-geometry transitions between slides.
    private func seededValue(_ index: Int, salt: Int) -> CGFloat {
        let mixed = abs((index + 1) * 73 + salt * 41 + index * salt * 13)
        return CGFloat(mixed % 101) / 100
    }

    private func updateHighlight(in size: CGSize) {
        guard photos.indices.contains(selectedSlot), let photo = photos[selectedSlot] else { return }
        let target = frameLayout(for: selectedSlot, photo: photo, in: size)
        if highlightedLayout == nil {
            highlightedLayout = target
        } else {
            withAnimation(.easeInOut(duration: 0.4)) {
                highlightedLayout = target
            }
        }
    }

    @MainActor
    private func runCurrentPhotoAnimation() async {
        isFeatured = false
        featuredSourceLayout = nil
        isFeaturedVisible = false
        isWallDimmed = false
        captionProgress = 0
        if let size = wallCanvasSize { updateHighlight(in: size) }

        await Task.yield()
        guard !Task.isCancelled else { return }

        do {
            try await Task.sleep(nanoseconds: UInt64(initialWallDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            // Capture the tile's current geometry before the wall replaces it.
            // The featured image starts at this exact position and size.
            guard let canvasSize = wallCanvasSize, canvasSize.width > 0, canvasSize.height > 0 else { return }
            featuredSourceLayout = frameLayout(for: selectedSlot, photo: current, in: canvasSize)
            isFeaturedVisible = true
            await Task.yield()
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: featuredEntranceDuration)) {
                isFeatured = true
                isWallDimmed = true
                captionProgress = 1
            }

            try await Task.sleep(nanoseconds: UInt64(featuredEntranceDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            // Return the featured photo to its original tile before reshuffling.
            let featuredDuration = max(
                1,
                slideInterval - initialWallDuration - wallReturnDuration - wallPauseBeforeAdvance
            )
            try await Task.sleep(nanoseconds: UInt64(max(0, featuredDuration - featuredEntranceDuration) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: wallReturnDuration)) {
                isFeatured = false
                isWallDimmed = false
                captionProgress = 0
            }
            try await Task.sleep(nanoseconds: UInt64(wallReturnDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            isFeaturedVisible = false
            featuredSourceLayout = nil
            await Task.yield()
            guard !Task.isCancelled else { return }
            onFeaturedFinished()
        } catch {
            return
        }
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
