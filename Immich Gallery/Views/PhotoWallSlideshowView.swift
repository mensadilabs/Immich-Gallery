import SwiftUI
import UIKit

struct PhotoWallPhoto: Identifiable {
    let asset: ImmichAsset
    let image: UIImage

    var id: String { asset.id }
}

/// A passive gallery wall where a selected tile opens into the featured image.
/// Irregular frame layouts keep the arrangement organic. The selected tile
/// is replaced in place; the wall can reshuffle after the feature ends.
struct PhotoWallSlideshowView: View {
    let photos: [PhotoWallPhoto?]
    let current: PhotoWallPhoto
    let featuredImage: UIImage
    let selectedSlot: Int
    let slideInterval: TimeInterval
    let onFeaturedPresented: (String, Int) -> Void
    let onFeaturedFinished: () -> Void

    @Namespace private var photoTransition
    @State private var isFeatured = false
    @State private var hasFeaturedCurrent = false
    @State private var entrance: FeaturedEntrance = .expand

    private enum FeaturedEntrance: CaseIterable {
        case expand, slideLeft, slideRight, slideUp, slideDown, fade, zoom

        func transition(in size: CGSize) -> AnyTransition {
            let offset: CGSize
            switch self {
            case .slideLeft: offset = CGSize(width: -size.width, height: 0)
            case .slideRight: offset = CGSize(width: size.width, height: 0)
            case .slideUp: offset = CGSize(width: 0, height: -size.height)
            case .slideDown: offset = CGSize(width: 0, height: size.height)
            case .zoom: return .scale(scale: 0.55).combined(with: .opacity)
            case .expand, .fade: return .opacity
            }
            return .offset(offset).combined(with: .opacity)
        }
    }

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
                .scaleEffect(isFeatured ? 1.018 : 1)
                .opacity(isFeatured ? 0.28 : 1)
                .blur(radius: isFeatured ? 5 : 0)

                if isFeatured {
                    if entrance == .expand {
                        featuredPhoto(in: geometry.size)
                            .matchedGeometryEffect(id: current.id, in: photoTransition)
                            .zIndex(10)
                    } else {
                        featuredPhoto(in: geometry.size)
                            .transition(.asymmetric(
                                insertion: entrance.transition(in: geometry.size),
                                removal: .opacity
                            ))
                            .zIndex(10)
                    }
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
        // Show the selected tile until the feature opens. Hide its contents
        // behind the featured image while the parent installs the replacement.
        let photo = slot.index == selectedSlot && !hasFeaturedCurrent
            ? current
            : slot.photo
        if let photo {
            if slot.index == selectedSlot && isFeatured {
                Color.clear
                    .frame(width: layout.size.width, height: layout.size.height)
            } else {
                if entrance == .expand {
                    framedPhoto(photo, slot: slot.index, size: layout.size)
                        .matchedGeometryEffect(id: photo.id, in: photoTransition)
                } else {
                    framedPhoto(photo, slot: slot.index, size: layout.size)
                }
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
            Image(uiImage: featuredImage)
                .resizable()
                .scaledToFill()
                .blur(radius: 30)
                .opacity(0.48)

            Color.black.opacity(0.16)

            Image(uiImage: featuredImage)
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
        hasFeaturedCurrent = false
        entrance = FeaturedEntrance.allCases.randomElement() ?? .expand

        await Task.yield()
        guard !Task.isCancelled else { return }

        do {
            try await Task.sleep(nanoseconds: UInt64(initialWallDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: featuredEntranceDuration, dampingFraction: 0.86)) {
                isFeatured = true
                hasFeaturedCurrent = true
            }

            // Replace the hidden tile only after the featured image is in front.
            try await Task.sleep(nanoseconds: UInt64(featuredEntranceDuration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            onFeaturedPresented(current.id, selectedSlot)

            // Fade the featured photo away before the next slide; it must not
            // return to the wall and cover the replacement in its old tile.
            let featuredDuration = max(
                1,
                slideInterval - initialWallDuration - wallReturnDuration - wallPauseBeforeAdvance
            )
            try await Task.sleep(nanoseconds: UInt64(max(0, featuredDuration - featuredEntranceDuration) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: wallReturnDuration)) {
                isFeatured = false
            }
            try await Task.sleep(nanoseconds: UInt64(wallReturnDuration * 1_000_000_000))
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
