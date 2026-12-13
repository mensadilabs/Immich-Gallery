import SwiftUI

struct BackgroundImageView: View {
    let selectedItem: ExploreAsset?
    let assetService: AssetService
    let navigationDirection: NavigationDirection
    var searchLocationAlternatives = true
    var portraitCompanionAssets: [ImmichAsset] = []
    var selectionID: String? = nil
    @State private var backgroundImage: UIImage?
    @State private var mosaicImages: [UIImage] = []
    @State private var outgoingBackgroundImage: UIImage?
    @State private var outgoingMosaicImages: [UIImage] = []
    @State private var incomingOpacity = 1.0
    @State private var pendingItem: ExploreAsset?
    @State private var animationTask: Task<Void, Never>?

    enum NavigationDirection {
        case none, forward, backward
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                SharedGradientBackground()

                if let outgoingBackgroundImage {
                    backgroundLayer(
                        image: outgoingBackgroundImage,
                        mosaicImages: outgoingMosaicImages,
                        geometry: geometry
                    )
                    .opacity(1 - incomingOpacity)
                }

                if let backgroundImage {
                    backgroundLayer(
                        image: backgroundImage,
                        mosaicImages: mosaicImages,
                        geometry: geometry
                    )
                    .opacity(incomingOpacity)
                }
            }
        }
        .ignoresSafeArea()
        .task(id: selectionID ?? selectedItem?.id) {
            await scheduleBackgroundImageUpdate()
        }
        .onDisappear {
            animationTask?.cancel()
        }
    }

    @ViewBuilder
    private func backgroundLayer(
        image: UIImage,
        mosaicImages: [UIImage],
        geometry: GeometryProxy
    ) -> some View {
        let imageAspectRatio = image.size.width / image.size.height
        let isPortrait = imageAspectRatio < 1.0

        if isPortrait {
            let images = [image] + mosaicImages.prefix(2)
            let spacing: CGFloat = 18
            let availableWidth = geometry.size.width - 120 - spacing * CGFloat(images.count - 1)
            let totalAspectRatio = images.reduce(CGFloat.zero) {
                $0 + ($1.size.width / $1.size.height)
            }
            let tileHeight = min(
                geometry.size.height * 0.9,
                availableWidth / max(totalAspectRatio, 0.01)
            )

            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .scaleEffect(1.08)
                    .blur(radius: 42)
                    .clipped()

                HStack(spacing: spacing) {
                    ForEach(Array(images.enumerated()), id: \.offset) { _, image in
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(
                                width: tileHeight * image.size.width / image.size.height,
                                height: tileHeight
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(.white.opacity(0.16), lineWidth: 2)
                            }
                            .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
                    }
                }
                .frame(maxWidth: geometry.size.width - 120)
            }
            .ignoresSafeArea()
        } else {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .ignoresSafeArea()
        }
    }

    private func scheduleBackgroundImageUpdate() async {
        // Cancel any existing animation task
        animationTask?.cancel()

        guard let selectedItem = selectedItem else {
            print("🖼️ BackgroundImageView: No selected item to load")
            return
        }

        // Store the pending item
        pendingItem = selectedItem

        // Create a new task with a half-second focus debounce.
        animationTask = Task {
            do {
                try await Task.sleep(nanoseconds: 500_000_000)

                // Check if this is still the current pending item and task wasn't cancelled
                guard !Task.isCancelled, pendingItem?.id == selectedItem.id else {
                    print("🖼️ BackgroundImageView: Animation cancelled or focus changed")
                    return
                }

                // Keep the current background visible until its replacement is ready.
                guard let loadedBackground = await loadBackgroundImage(for: selectedItem),
                      !Task.isCancelled,
                      pendingItem?.id == selectedItem.id else {
                    print("🖼️ BackgroundImageView: Animation cancelled after loading")
                    return
                }

                let hasCurrentBackground = await MainActor.run {
                    backgroundImage != nil
                }

                guard hasCurrentBackground else {
                    await MainActor.run {
                        backgroundImage = loadedBackground.image
                        mosaicImages = loadedBackground.mosaicImages
                        incomingOpacity = 1
                    }
                    return
                }

                await MainActor.run {
                    outgoingBackgroundImage = backgroundImage
                    outgoingMosaicImages = mosaicImages
                    backgroundImage = loadedBackground.image
                    mosaicImages = loadedBackground.mosaicImages
                    incomingOpacity = 0
                }

                // Give SwiftUI one render pass with both layers before crossfading.
                await Task.yield()
                try Task.checkCancellation()

                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        incomingOpacity = 1
                    }
                }

                try await Task.sleep(nanoseconds: 300_000_000)

                guard !Task.isCancelled, pendingItem?.id == selectedItem.id else {
                    return
                }

                await MainActor.run {
                    outgoingBackgroundImage = nil
                    outgoingMosaicImages = []
                }

            } catch is CancellationError {
                print("🖼️ BackgroundImageView: Animation task was cancelled")
                await MainActor.run {
                    incomingOpacity = 1
                    outgoingBackgroundImage = nil
                    outgoingMosaicImages = []
                }
            } catch {
                print("🖼️ BackgroundImageView: Unexpected error in animation task: \(error)")
                await MainActor.run {
                    incomingOpacity = 1
                    outgoingBackgroundImage = nil
                    outgoingMosaicImages = []
                }
            }
        }
    }

    private func loadBackgroundImage(
        for selectedItem: ExploreAsset
    ) async -> (image: UIImage, mosaicImages: [UIImage])? {

        print("🖼️ BackgroundImageView: Loading background for \(selectedItem.primaryTitle) (ID: \(selectedItem.id))")

        do {
            guard let image = try await assetService.loadImage(assetId: selectedItem.asset.id, size: "preview") else {
                print("🖼️ BackgroundImageView: No image returned for \(selectedItem.primaryTitle)")
                return nil
            }

            // Prefer a landscape alternative when the selected image is portrait.
            let imageAspectRatio = image.size.width / image.size.height
            let isPortrait = imageAspectRatio < 1.0

            var finalImage = image
            var additionalPortraitImages: [UIImage] = []
            if isPortrait && searchLocationAlternatives {
                print("🖼️ BackgroundImageView: Portrait detected, loading two alternatives from same location")

                do {
                    // Request three because the selected asset may be included,
                    // then load at most two other images.
                    let cityAssets = try await assetService.fetchAssets(
                        limit: 3,
                        city: selectedItem.primaryTitle
                    )
                    let candidateAssets = cityAssets.assets
                        .filter { $0.id != selectedItem.asset.id }
                        .prefix(2)
                    var loadedCandidates: [UIImage] = []

                    for asset in candidateAssets {
                        do {
                            if let candidate = try await assetService.loadImage(assetId: asset.id, size: "preview") {
                                loadedCandidates.append(candidate)
                            }
                        } catch {
                            print("🖼️ BackgroundImageView: Failed to load image from \(selectedItem.primaryTitle): \(error)")
                        }
                    }

                    if let landscapeImage = loadedCandidates.first(where: {
                        $0.size.width / $0.size.height >= 1.0
                    }) {
                        print("🖼️ BackgroundImageView: Found landscape alternative")
                        finalImage = landscapeImage
                    } else {
                        print("🖼️ BackgroundImageView: No landscape alternative found, building portrait mosaic")
                        additionalPortraitImages = loadedCandidates.filter {
                            $0.size.width / $0.size.height < 1.0
                        }
                        print("🖼️ BackgroundImageView: Added \(additionalPortraitImages.count) supporting portraits")
                    }

                } catch {
                    print("🖼️ BackgroundImageView: Failed to fetch additional assets for \(selectedItem.primaryTitle): \(error)")
                    print("🖼️ BackgroundImageView: Using single-image portrait mosaic")
                }
            } else if isPortrait {
                // Memories supply their own related photos instead of searching by location.
                let candidates = portraitCompanionAssets
                    .filter { $0.id != selectedItem.asset.id && $0.type == .image }
                var loadedIDs: Set<String> = [selectedItem.asset.id]
                for asset in candidates {
                    guard loadedIDs.insert(asset.id).inserted else { continue }
                    guard !Task.isCancelled else { return nil }
                    do {
                        if let candidate = try await assetService.loadImage(assetId: asset.id, size: "preview") {
                            if candidate.size.width / candidate.size.height >= 1.0 {
                                finalImage = candidate
                                break
                            }
                            if additionalPortraitImages.count < 2 {
                                additionalPortraitImages.append(candidate)
                            }
                        }
                    } catch {
                        print("🖼️ BackgroundImageView: Failed to load companion image \(asset.id): \(error)")
                    }
                }
            }

            print("🖼️ BackgroundImageView: Successfully loaded background for \(selectedItem.primaryTitle)")
            return (
                image: finalImage,
                mosaicImages: finalImage === image ? additionalPortraitImages : []
            )
        } catch {
            print("🖼️ BackgroundImageView: Failed to load background for \(selectedItem.primaryTitle): \(error)")
            return nil
        }
    }
}
