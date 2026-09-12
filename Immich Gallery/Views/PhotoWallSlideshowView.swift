import SwiftUI
import UIKit

struct PhotoWallPhoto: Identifiable {
    let asset: ImmichAsset
    let image: UIImage

    var id: String { asset.id }
}

/// A passive gallery wall whose center photo opens into the featured image.
/// Stable, irregular frame layouts keep the arrangement organic without making
/// the wall jump around while a slide is on screen.
struct PhotoWallSlideshowView: View {
    let previous: [PhotoWallPhoto]
    let current: PhotoWallPhoto
    let upcoming: [PhotoWallPhoto]
    let slideInterval: TimeInterval

    @Namespace private var photoTransition
    @State private var isFeatured = false
    @State private var wallOffset: CGSize = .zero

    private let columnCount = 5
    private let rowCount = 3
    private let centerIndex = 7
    private let initialWallDuration: TimeInterval = 0.55
    private let wallReturnDuration: TimeInterval = 0.65
    private let wallPauseBeforeAdvance: TimeInterval = 2

    private struct WallSlot: Identifiable {
        let index: Int
        let photo: PhotoWallPhoto?

        var id: Int { index }
    }

    private struct FrameLayout {
        let size: CGSize
        let position: CGPoint
        let rotation: Double
        let depth: Double
    }

    private var slots: [WallSlot] {
        let olderPhotos = Array(previous.prefix(centerIndex).reversed())
        let leadingEmptyCount = centerIndex - olderPhotos.count
        let wallPhotos: [PhotoWallPhoto?] =
            Array(repeating: nil, count: leadingEmptyCount) +
            olderPhotos.map(Optional.some) +
            [current] +
            upcoming.prefix(rowCount * columnCount - centerIndex - 1).map(Optional.some)

        return (0..<(rowCount * columnCount)).map { index in
            WallSlot(index: index, photo: index < wallPhotos.count ? wallPhotos[index] : nil)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                wallBackground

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
                .offset(wallOffset)
                .scaleEffect(isFeatured ? 1.018 : 1)
                .opacity(isFeatured ? 0.28 : 1)
                .blur(radius: isFeatured ? 5 : 0)

                if isFeatured {
                    featuredPhoto(in: geometry.size)
                        .zIndex(10)
                }

                if isFeatured {
                    currentDetails
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.horizontal, 68)
                        .padding(.bottom, 52)
                        .zIndex(20)
                        .transition(.opacity)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .task(id: current.id) {
            await runCurrentPhotoAnimation()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    @ViewBuilder
    private func wallSlot(_ slot: WallSlot, layout: FrameLayout) -> some View {
        if let photo = slot.photo {
            if photo.id == current.id && isFeatured {
                Color.clear
                    .frame(width: layout.size.width, height: layout.size.height)
            } else {
                framedPhoto(photo, slot: slot.index, size: layout.size)
                    .matchedGeometryEffect(id: photo.id, in: photoTransition)
            }
        }
    }

    private func framedPhoto(_ photo: PhotoWallPhoto, slot: Int, size: CGSize) -> some View {
        let frameInset = frameInset(for: slot)

        return Image(uiImage: photo.image)
            .resizable()
            .scaledToFill()
            .frame(
                width: max(1, size.width - frameInset * 2),
                height: max(1, size.height - frameInset * 2)
            )
            .clipped()
            .padding(frameInset)
            .background(frameColor(for: slot))
            .overlay(
                Rectangle()
                    .stroke(.black.opacity(0.5), lineWidth: 2)
            )
            .overlay(
                Rectangle()
                    .stroke(
                        .white.opacity(photo.id == current.id ? 0.72 : 0.16),
                        lineWidth: photo.id == current.id ? 4 : 1
                    )
                    .padding(frameInset * 0.45)
            )
            .frame(width: size.width, height: size.height)
            .shadow(color: .black.opacity(0.78), radius: 18, x: 8, y: 15)
    }

    private func featuredPhoto(in size: CGSize) -> some View {
        ZStack {
            Image(uiImage: current.image)
                .resizable()
                .scaledToFill()
                .blur(radius: 30)
                .opacity(0.48)

            Color.black.opacity(0.16)

            Image(uiImage: current.image)
                .resizable()
                .aspectRatio(contentMode: .fit)
        }
        .frame(width: size.width * 0.78, height: size.height * 0.76)
        .clipped()
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.white.opacity(0.52), lineWidth: 4)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.9), radius: 48, y: 26)
        .matchedGeometryEffect(id: current.id, in: photoTransition)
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
        let aspectRatio = min(1.6, max(0.68, photo.image.size.width / max(photo.image.size.height, 1)))
        let scale = 0.82 + seededValue(index, salt: 3) * 0.2

        let frameSize: CGSize
        if aspectRatio >= 1 {
            let width = cellWidth * scale
            frameSize = CGSize(width: width, height: min(cellHeight * 0.88, width / aspectRatio))
        } else {
            let height = cellHeight * (0.8 + seededValue(index, salt: 7) * 0.12)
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

    private func frameInset(for slot: Int) -> CGFloat {
        switch slot % 3 {
        case 0: 14
        case 1: 10
        default: 18
        }
    }

    private func frameColor(for slot: Int) -> Color {
        switch slot % 4 {
        case 0: Color(red: 0.88, green: 0.84, blue: 0.74)
        case 1: Color(red: 0.08, green: 0.075, blue: 0.07)
        case 2: Color(red: 0.34, green: 0.22, blue: 0.13)
        default: Color(white: 0.82)
        }
    }

    private var currentDetails: some View {
        HStack(spacing: 18) {
            Text(displayDate(for: current.asset))
            if let location = displayLocation(for: current.asset) {
                Text("•")
                Text(location).lineLimit(1)
            }
        }
        .font(.system(size: 31, weight: .medium, design: .rounded))
        .foregroundStyle(.white.opacity(0.8))
    }

    @MainActor
    private func runCurrentPhotoAnimation() async {
        isFeatured = false
        let startsLeft = Bool.random()
        wallOffset = CGSize(width: startsLeft ? -28 : 28, height: -8)

        await Task.yield()
        guard !Task.isCancelled else { return }

        withAnimation(.linear(duration: max(1, slideInterval))) {
            wallOffset = CGSize(width: startsLeft ? 28 : -28, height: 8)
        }

        do {
            try await Task.sleep(nanoseconds: UInt64(initialWallDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.86)) {
                isFeatured = true
            }

            // Finish returning the photo to its tile with two seconds left in
            // the slide interval, giving the complete wall its own visual beat.
            let featuredDuration = max(
                1,
                slideInterval - initialWallDuration - wallReturnDuration - wallPauseBeforeAdvance
            )
            try await Task.sleep(nanoseconds: UInt64(featuredDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: wallReturnDuration)) {
                isFeatured = false
            }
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
