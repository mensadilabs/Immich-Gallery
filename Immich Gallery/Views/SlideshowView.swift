//
//  SlideshowView.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-06-29.
//

import SwiftUI
import UIKit

struct SlideshowView: View {
    let albumId: String?
    let personId: String?
    let tagId: String?
    let city: String?
    let startingIndex: Int
    let isFavorite: Bool
    let isLocked: Bool
    let folderPath: String?
    let launchContext: SlideshowLaunchContext?
    private let memoryAssets: [ImmichAsset]?
    private let sourceTitle: String?
    private let previewEffect: SlideshowImageEffect?
    private let previewOverlays: Bool?
    @Environment(\.dismiss) private var dismiss

    // Services created internally
    private let assetService: AssetService
    private let albumService: AlbumService?
    private let configStore: SlideshowConfigStore?
    
    // Asset provider created using factory - will be recreated with config if needed
    @State private var assetProvider: AssetProvider?
    @State private var slideshowConfig: SlideshowConfig?
    @State private var slideshowConfigurationError: String?

    init(albumId: String? = nil, personId: String? = nil, tagId: String? = nil, city: String? = nil, startingIndex: Int = 0, isFavorite: Bool = false, isLocked: Bool = false, folderPath: String? = nil, launchContext: SlideshowLaunchContext? = nil, memoryAssets: [ImmichAsset]? = nil, sourceTitle: String? = nil, previewEffect: SlideshowImageEffect? = nil, previewOverlays: Bool? = nil) {
        self.albumId = albumId
        self.personId = personId
        self.tagId = tagId
        self.city = city
        self.startingIndex = startingIndex
        self.isFavorite = isFavorite
        self.isLocked = isLocked
        self.folderPath = folderPath
        self.launchContext = launchContext
        self.memoryAssets = memoryAssets
        self.sourceTitle = sourceTitle
        self.previewEffect = previewEffect
        self.previewOverlays = previewOverlays

        // Create services internally
        let userManager = UserManager()
        let networkService = NetworkService(userManager: userManager)
        self.assetService = AssetService(networkService: networkService)
        self.albumService = AlbumService(networkService: networkService)
        self.configStore = userManager.currentUser.map { SlideshowConfigStore(userID: $0.id) }

        // Initial asset provider - will be replaced if config is fetched
        let initialProvider = AssetProviderFactory.createProvider(
            albumId: albumId,
            personId: personId,
            tagId: tagId,
            city: city,
            isFavorite: isFavorite,
            isLocked: isLocked,
            folderPath: folderPath,
            assetService: assetService,
            albumService: albumService,
            config: nil
        )
        _assetProvider = State(initialValue: initialProvider)
        // Keep effect previews stable even when normal playback is shuffled.
        _enableShuffle = State(initialValue: previewEffect == nil && !isLocked && UserDefaults.standard.enableSlideshowShuffle)
    }
    

    // Image Queue System
    @State private var imageQueue: [(asset: ImmichAsset, image: UIImage, dominantColor: Color?)] = []
    @State private var assetQueue: [ImmichAsset] = []
    @State private var currentImageData: (asset: ImmichAsset, image: UIImage, dominantColor: Color?)?
    @State private var outgoingBackdrop: UIImage?
    @State private var backdropIncomingOpacity = 1.0
    @State private var backdropTransitionTask: Task<Void, Never>?
    @State private var immersiveCompanion: (asset: ImmichAsset, image: UIImage, dominantColor: Color?)?
    @State private var immersiveSlide: ImmersiveSlide?
    @State private var immersiveOutgoingSlide: ImmersiveSlide?
    @State private var immersiveIncomingOpacity = 1.0
    @State private var immersiveTransitionTask: Task<Void, Never>?
    @State private var previousImageData: [(asset: ImmichAsset, image: UIImage)] = []
    @State private var photoWallPhotos: [PhotoWallPhoto?] = []
    @State private var photoWallDominantColors: [Color?] = []
    @State private var photoWallSelectedSlot = 7
    @State private var photoWallFeaturedCount = 0
    @State private var photoWallIntroFinished = false
    @State private var photoWallLastCompletedID: String?
    @State private var photoWallRecentIDs: Set<String> = []
    @State private var featuredPreview: UIImage?
    @State private var coverFlowAdvanceCount = 0
    @State private var isLoading = true
    @State private var initialImagesLoaded = 0
    @State private var initialImagesTarget: Int?
    @State private var slideInterval: TimeInterval = UserDefaults.standard.slideshowInterval
    @State private var autoAdvanceTimer: Timer?
    @State private var isTransitioning = false
    @State private var manualAdvanceID = 0
    @State private var lastManualAdvance = Date.distantPast
    @State private var showingAdvanceHint = false
    @State private var hasShownAdvanceHint = false
    @State private var slideDirection: SlideDirection = .right
    @State private var dominantColor: Color = getBackgroundColor(UserDefaults.standard.slideshowBackgroundColor)
    @State private var artModeLevel: ArtModeLevel = ArtModeLevel(rawValue: UserDefaults.standard.artModeLevel) ?? .off
    @State private var isLoadingAssets = false
    @State private var isLocatingStartingPosition = false
    @State private var hasMoreAssets = true
    @State private var nextCursor: String?
    @State private var loadAssetsTask: Task<Void, Never>?
    @State private var slideshowBackgroundColor: String = UserDefaults.standard.slideshowBackgroundColor
    @AppStorage(UserDefaultsKeys.showCurrentTimeWidget) private var showCurrentTimeWidget = true
    @AppStorage(UserDefaultsKeys.immersiveClockStyle) private var immersiveClockStyle = ImmersiveClockStyle.immersive.rawValue
    @State private var imageEffect: SlideshowImageEffect = .none
    @ObservedObject private var purchaseManager = SlideshowPurchaseManager.shared
    @State private var shiftingTileImages: [ShiftingTilePhoto] = []
    @State private var shiftingTileCount = 0
    @State private var origamiImages: [UIImage] = []
    @State private var origamiCompositionID = UUID()
    @State private var origamiReplenishmentTask: Task<Void, Never>?
    @State private var origamiReplenishmentID: UUID?
    @State private var floatingPhotos: [CoverFlowPhoto] = []
    @State private var floatingEntersFromRight = Bool.random()
    @State private var floatingReduceMotionTimer: Timer?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var kenBurnsScale: CGFloat = 1.0
    @State private var kenBurnsOffset: CGSize = .zero
    @State private var kenBurnsBaseScale: CGFloat = 1
    @State private var enableShuffle: Bool = UserDefaults.standard.enableSlideshowShuffle
    @State private var isSharedAlbum: Bool = false
    @State private var emptyQueueRetryCount = 0
    @State private var retriedAssetIDs: Set<String> = []
    @State private var isPreloadingImages = false
    @State private var isRestarting = false
    @FocusState private var isFocused: Bool
    
    private var photoWallSourceTitle: String {
        if let sourceTitle = sourceTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !sourceTitle.isEmpty {
            return sourceTitle
        }
        if let city = city?.trimmingCharacters(in: .whitespacesAndNewlines), !city.isEmpty { return city }
        if isFavorite || launchContext?.favoritesOnly == true { return "Favorites" }
        if isLocked { return "Locked Folder" }
        if folderPath != nil { return "Folder" }
        if memoryAssets != nil { return "Memories" }
        if albumId != nil { return "Album" }
        if personId != nil { return "People" }
        if tagId != nil { return "Tag" }
        if let slideshowConfig, !slideshowConfig.albumIds.isEmpty || !slideshowConfig.personIds.isEmpty {
            return "My Collection"
        }
        return "All Photos"
    }

    private var enableReflectionsInSlideshow: Bool { imageEffect == .reflections }
    private var enableKenBurnsEffect: Bool { imageEffect == .kenBurnsPlus }
    private var enableDynamicTransitions: Bool { imageEffect == .kenBurnsPlus }
    private var enableShiftingTiles: Bool { imageEffect == .shiftingTiles }
    private var dimensionMultiplier: Double { enableReflectionsInSlideshow ? 0.9 : 1.0 }
    private var showsSlideshowClock: Bool {
        (previewOverlays ?? (previewEffect == nil)) && showCurrentTimeWidget
    }

    static func shouldApplySlideshowDimming(hasImage: Bool, isLoading: Bool) -> Bool {
        hasImage && !isLoading
    }

    private var queuedImageQuality: AssetImageQuality {
        Self.queuedImageQuality(for: imageEffect, isEffectPreview: previewEffect != nil)
    }

    static func queuedImageQuality(for effect: SlideshowImageEffect, isEffectPreview: Bool) -> AssetImageQuality {
        if isEffectPreview { return .preview }
        switch effect {
        case .photoWall, .shiftingTiles: return .thumbnail
        case .none, .reflections, .kenBurnsPlus, .coverFlow, .floating, .origami, .immersive: return .preview
        }
    }

    private var keepsPreviousImages: Bool {
        imageEffect == .coverFlow || imageEffect == .photoWall
    }

    private var initialImageTarget: Int {
        switch imageEffect {
        case .shiftingTiles: ShiftingTilesView.tileLimit
        case .photoWall: 10 // Start with ten thumbnails; fill remaining wall slots progressively
        case .coverFlow, .origami: 4
        case .floating: 6
        default: 3
        }
    }

    /// Multi-photo compositions need their surrounding images before their
    /// first frame, even when launched from a focused All Photos asset.
    static func needsInitialCompositionQueue(_ effect: SlideshowImageEffect) -> Bool {
        switch effect {
        case .shiftingTiles, .coverFlow, .photoWall, .immersive, .origami, .floating: true
        default: false
        }
    }

    static func initialImageLoadTarget(for effect: SlideshowImageEffect, compositionTarget: Int) -> Int {
        needsInitialCompositionQueue(effect) ? compositionTarget : 1
    }

    /// A wall grows into empty slots without duplicating photos already visible.
    static func photoWallInsertionSlot(occupiedIDs: [String?], incomingID: String) -> Int? {
        guard !occupiedIDs.contains(where: { $0 == incomingID }) else { return nil }
        return PhotoWallSlideshowView.slotOrder.first { slot in
            occupiedIDs.indices.contains(slot) && occupiedIDs[slot] == nil
        }
    }

    private var minimumImageQueueDepth: Int {
        switch imageEffect {
        case .immersive, .origami: 4
        case .shiftingTiles: 6
        case .photoWall: 7
        case .coverFlow: 3
        default: 2
        }
    }

    private var imageLoadBatchSize: Int {
        switch imageEffect {
        case .immersive, .origami: 4
        case .shiftingTiles: 8
        case .photoWall: 8
        case .coverFlow: 3
        default: 2
        }
    }

    /// Number of random assets needed to fill the next image-loading batch.
    static func randomAssetRequestSize(target: Int, queuedImages: Int, queuedAssets: Int) -> Int {
        max(0, target - max(0, queuedImages) - max(0, queuedAssets))
    }

    enum SlideDirection: CaseIterable {
        case left, right, up, down, diagonal_up_left, diagonal_up_right, diagonal_down_left, diagonal_down_right, zoom_out
        case zoom_in, fade, rotate, flip_horizontal, flip_vertical

        func offset(for size: CGSize) -> CGSize {
            let w = size.width * 1.2
            let h = size.height * 1.2
            switch self {
            case .left: return CGSize(width: -w, height: 0)
            case .right: return CGSize(width: w, height: 0)
            case .up: return CGSize(width: 0, height: -h)
            case .down: return CGSize(width: 0, height: h)
            case .diagonal_up_left: return CGSize(width: -w, height: -h)
            case .diagonal_up_right: return CGSize(width: w, height: -h)
            case .diagonal_down_left: return CGSize(width: -w, height: h)
            case .diagonal_down_right: return CGSize(width: w, height: h)
            case .zoom_out, .zoom_in, .fade, .rotate, .flip_horizontal, .flip_vertical:
                return CGSize.zero // These transitions stay centered
            }
        }

        var scale: CGFloat {
            switch self {
            case .zoom_out: return 0.1 // Scale down to nearly invisible
            case .zoom_in: return 1.8  // Scale up past the frame
            default: return 1.0        // Normal scale
            }
        }

        var opacity: Double {
            switch self {
            // All in-place transitions fade so the swap is seamless
            case .zoom_out, .zoom_in, .fade, .rotate, .flip_horizontal, .flip_vertical:
                return 0.0
            default:
                return 1.0 // Sliding transitions stay fully opaque
            }
        }

        /// 2D rotation applied during the transition (for the spin effect).
        var rotation: Angle {
            switch self {
            case .rotate: return .degrees(90)
            default: return .zero
            }
        }

        /// 3D rotation (angle + axis) applied during the transition (for flip effects).
        var rotation3D: (angle: Double, axis: (x: CGFloat, y: CGFloat, z: CGFloat)) {
            switch self {
            case .flip_horizontal: return (90, (x: 0, y: 1, z: 0))
            case .flip_vertical:   return (90, (x: 1, y: 0, z: 0))
            default:               return (0, (x: 0, y: 1, z: 0))
            }
        }
    }

    // Global slide animation duration for both slide-in and slide-out
    private let slideAnimationDuration: Double = 1.5

    // Backoff used when the advance timer fires with nothing loaded yet. Retrying
    // keeps the slideshow moving once images arrive; backing off stops a slow or
    // down server from being hammered.
    private static let emptyQueueRetryDelays: [TimeInterval] = [2, 5, 15]

    // Transitions picked at random for each new image. Declared once as static
    // constants so they aren't reallocated on every slide advance.
    //
    // `basicTransitionPool` is the classic slide/zoom set used by the standard
    // effects — a flat list picked uniformly.
    private static let basicTransitionPool: [SlideDirection] = [
        .left, .right, .up, .down,
        .diagonal_up_left, .diagonal_up_right, .diagonal_down_left, .diagonal_down_right,
        .zoom_out
    ]

    // For the "Pan & Zoom+" effect, transitions are grouped into visual families.
    // We pick a family first (equal weight), then a variant within it — otherwise
    // the eight slide directions would dominate (~57%) and rotate/flip would
    // rarely appear. This gives each visual style roughly equal airtime.
    private static let transitionFamilies: [[SlideDirection]] = [
        [.left, .right, .up, .down,
         .diagonal_up_left, .diagonal_up_right, .diagonal_down_left, .diagonal_down_right], // slide
        [.zoom_out, .zoom_in],                                                              // zoom
        [.fade],                                                                            // fade
        [.rotate],                                                                          // spin
        [.flip_horizontal, .flip_vertical]                                                  // flip
    ]

    /// Picks the next transition, balancing visual families in dynamic mode.
    private func nextTransition() -> SlideDirection {
        guard enableDynamicTransitions else {
            return Self.basicTransitionPool.randomElement() ?? .right
        }
        let family = Self.transitionFamilies.randomElement() ?? Self.basicTransitionPool
        return family.randomElement() ?? .right
    }

    // Computed property to get current asset
    private var currentAsset: ImmichAsset? {
        currentImageData?.asset
    }

    var body: some View {
        ZStack {
            // Use dominant color if available, otherwise fall back to user setting, and animate changes
            (imageEffect == .immersive ? Color.black : (slideshowBackgroundColor == "auto" ? dominantColor : getBackgroundColor(slideshowBackgroundColor)))
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.6), value: dominantColor)

            if imageEffect.usesSelectedPhotoBlur(background: slideshowBackgroundColor),
               !isLoading, let imageData = currentImageData {
                GeometryReader { geometry in
                    ZStack {
                        if let outgoingBackdrop {
                            PhotoBlurBackdrop(image: outgoingBackdrop, size: geometry.size)
                        }
                        PhotoBlurBackdrop(image: imageData.image, size: geometry.size)
                            .opacity(outgoingBackdrop == nil ? 1 : backdropIncomingOpacity)
                    }
                }
                .ignoresSafeArea()
            }

            if currentImageData == nil && !isLoading {
                VStack(spacing: 16) {
                    Image(systemName: slideshowConfigurationError == nil ? "photo.on.rectangle.angled" : "exclamationmark.triangle")
                        .font(.system(size: 60))
                        .foregroundColor(slideshowConfigurationError == nil ? .gray : .orange)
                    Text(slideshowConfigurationError == nil ? "No images to display" : "Slideshow configuration error")
                        .font(.title)
                        .foregroundColor(.white)
                    if let slideshowConfigurationError {
                        Text(slideshowConfigurationError)
                            .font(.body)
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                    }
                }
            } else {
                // Main image display
                if isLoading {
                    SlideshowLoadingProgressView(
                        title: (enableShiftingTiles || imageEffect == .photoWall) && previewEffect == nil ? "Loading thumbnails…" : "Starting slideshow…",
                        loaded: initialImagesLoaded,
                        target: (enableShiftingTiles || imageEffect == .photoWall) ? initialImagesTarget : nil
                    )
                } else if enableShiftingTiles, currentImageData != nil {
                    ShiftingTilesView(
                        images: shiftingTileImages,
                        interval: slideInterval,
                        manualAdvanceID: manualAdvanceID,
                        nextImage: takeNextTileImage,
                        loadPreview: { asset in try await assetService.image(for: asset, quality: .preview) },
                        onTileCountChanged: { shiftingTileCount = $0 }
                    )
                } else if imageEffect == .coverFlow, let imageData = currentImageData {
                    CoverFlowSlideshowView(
                        previous: previousImageData.prefix(3).map { CoverFlowPhoto(asset: $0.asset, image: $0.image) },
                        current: CoverFlowPhoto(asset: imageData.asset, image: imageData.image),
                        upcoming: imageQueue.prefix(3).map { CoverFlowPhoto(asset: $0.asset, image: $0.image) },
                        slideInterval: slideInterval,
                        isFirstSlide: coverFlowAdvanceCount == 0
                    )
                } else if imageEffect == .photoWall, let imageData = currentImageData {
                    PhotoWallSlideshowView(
                        photos: photoWallPhotos,
                        current: PhotoWallPhoto(asset: imageData.asset, image: imageData.image),
                        featuredImage: featuredPreview ?? imageData.image,
                        selectedSlot: photoWallSelectedSlot,
                        sourceTitle: photoWallSourceTitle,
                        slideInterval: slideInterval,
                        onIntroFinished: {
                            photoWallIntroFinished = true
                            startAutoAdvance()
                        },
                        onFeaturedFinished: shufflePhotoWall
                    )
                    .ignoresSafeArea()
                } else if imageEffect == .floating, currentImageData != nil {
                    FloatingSlideshowView(photos: floatingPhotos, entersFromRight: floatingEntersFromRight, manualAdvanceID: manualAdvanceID, nextPhoto: takeNextFloatingPhoto)
                } else if imageEffect == .origami, currentImageData != nil {
                    OrigamiSlideshowView(
                        compositionID: origamiCompositionID.uuidString,
                        images: origamiImages,
                        onTransitionFinished: { startAutoAdvance() }
                    )
                    .ignoresSafeArea()
                } else if imageEffect == .immersive, let immersiveSlide {
                    ImmersiveSlideshowView(
                        slide: immersiveSlide,
                        outgoingSlide: immersiveOutgoingSlide,
                        incomingOpacity: immersiveIncomingOpacity,
                        motionDuration: slideInterval + 1.5
                    )
                } else if let imageData = currentImageData {
                    GeometryReader { geometry in
                        let imageWidth = geometry.size.width * dimensionMultiplier
                        let imageHeight = geometry.size.height * dimensionMultiplier
                        let photoSize = calculateActualImageSize(
                            imageSize: imageData.image.size,
                            containerSize: CGSize(width: imageWidth, height: imageHeight)
                        )

                        VStack(spacing: 0) {
                            // Main image with performance optimizations
                            Image(uiImage: imageData.image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: photoSize.width, height: photoSize.height)
                                .scaleEffect(kenBurnsScale * kenBurnsBaseScale)
                                .offset(x: kenBurnsOffset.width * photoSize.width, y: kenBurnsOffset.height * photoSize.height)
                                .animation(.linear(duration: slideInterval), value: kenBurnsScale)
                                .animation(.linear(duration: slideInterval), value: kenBurnsOffset)
                                .frame(width: photoSize.width, height: photoSize.height)
                                .clipped()
                                .frame(width: imageWidth, height: imageHeight)
                                .drawingGroup() // Enable hardware acceleration for smooth animations
                                .rotationEffect(isTransitioning ? slideDirection.rotation : .zero)
                                .rotation3DEffect(
                                    isTransitioning ? .degrees(slideDirection.rotation3D.angle) : .zero,
                                    axis: slideDirection.rotation3D.axis,
                                    perspective: 0.4
                                )
                                .offset(isTransitioning ? slideDirection.offset(for: geometry.size) : .zero)
                                .scaleEffect(isTransitioning ? slideDirection.scale : 1)
                                .opacity(isTransitioning ? slideDirection.opacity : 1.0)
                                .animation(.easeInOut(duration: slideAnimationDuration), value: isTransitioning)
                                .overlay(
                                    Group {
                                        if previewOverlays ?? (previewEffect == nil) {
                                            // Calculate actual image display size within the frame
                                            GeometryReader { imageGeometry in
                                                let actualImageSize = calculateActualImageSize(
                                                    imageSize: CGSize(width: imageData.image.size.width, height: imageData.image.size.height),
                                                    containerSize: CGSize(width: imageWidth, height: imageHeight)
                                                )
                                                let screenWidth = geometry.size.width
                                                let isSmallWidth = actualImageSize.width < (screenWidth / 2)

                                                if isSmallWidth {
                                                    // For small images, show overlay outside (original behavior)
                                                    VStack {
                                                        HStack {
                                                            Spacer()
                                                            LockScreenStyleOverlay(
                                                                asset: imageData.asset,
                                                                isSlideshowMode: true,
                                                                responsiveTo: previewEffect == nil ? nil : geometry.size
                                                            )
                                                                .opacity(isTransitioning ? 0.0 : 1.0)
                                                                .animation(.easeInOut(duration: slideAnimationDuration), value: isTransitioning)
                                                        }
                                                    }
                                                } else {
                                                    // For larger images, constrain overlay inside image
                                                    let xOffset = (imageWidth - actualImageSize.width) / 2
                                                    let yOffset = (imageHeight - actualImageSize.height) / 2

                                                    VStack {
                                                        Spacer()
                                                        HStack {
                                                            Spacer()
                                                            LockScreenStyleOverlay(
                                                                asset: imageData.asset,
                                                                isSlideshowMode: true,
                                                                responsiveTo: previewEffect == nil ? nil : actualImageSize
                                                            )
                                                                .opacity(isTransitioning ? 0.0 : 1.0)
                                                                .animation(.easeInOut(duration: slideAnimationDuration), value: isTransitioning)
                                                                .padding(.trailing, 20)
                                                                .padding(.bottom, 20)
                                                        }
                                                    }
                                                    .frame(width: actualImageSize.width, height: actualImageSize.height)
                                                    .offset(x: xOffset, y: yOffset)
                                                }
                                            }
                                        }
                                    }
                                )

                            // Reflection with performance optimizations
                            if enableReflectionsInSlideshow {
                                Image(uiImage: imageData.image)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .scaleEffect(y: -1)
                                    .frame(width: imageWidth, height: imageHeight)
                                    .clipped()
                                    .mask(
                                        LinearGradient(
                                            colors: [.black.opacity(0.9), .clear],
                                            startPoint: .top,
                                            endPoint: .center
                                        )
                                    )
                                    .opacity(0.4)
                                    .drawingGroup() // Enable hardware acceleration for reflection
                                    .rotationEffect(isTransitioning ? slideDirection.rotation : .zero)
                                    .rotation3DEffect(
                                        isTransitioning ? .degrees(slideDirection.rotation3D.angle) : .zero,
                                        axis: slideDirection.rotation3D.axis,
                                        perspective: 0.4
                                    )
                                    .offset(isTransitioning ? slideDirection.offset(for: geometry.size) : kenBurnsOffset)
                                    .scaleEffect(isTransitioning ? slideDirection.scale : kenBurnsScale)
                                    .opacity(isTransitioning ? slideDirection.opacity * 0.4 : 0.4)
                                    .animation(.easeInOut(duration: slideAnimationDuration), value: isTransitioning)
                                    .animation(.linear(duration: slideInterval), value: kenBurnsScale)
                                    .animation(.linear(duration: slideInterval), value: kenBurnsOffset)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack {
                        Image(systemName: "photo")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                        Text("Failed to load image")
                            .foregroundColor(.gray)
                    }
                }
            }

            if Self.shouldApplySlideshowDimming(hasImage: currentImageData != nil, isLoading: isLoading) {
                ArtModeOverlay(level: artModeLevel)

                if showsSlideshowClock {
                    switch imageEffect {
                    case .immersive, .origami:
                        GeometryReader { geometry in
                            let scale = min(geometry.size.width / 1920, geometry.size.height / 1080, 1)
                            ImmersiveClock(scale: scale, style: ImmersiveClockStyle(rawValue: immersiveClockStyle) ?? .immersive)
                                .padding(.top, 66 * scale)
                                .padding(.trailing, 80 * scale)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        }
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                    case .coverFlow:
                        GeometryReader { geometry in
                            let scale = min(geometry.size.width / 1920, geometry.size.height / 1080, 1)
                            AlbumCoversClock(scale: scale)
                                .padding(.bottom, 64 * scale)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        }
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                    case .floating:
                        FloatingClockOverlay(entersFromRight: floatingEntersFromRight)
                            .ignoresSafeArea()
                    default:
                        EmptyView()
                    }
                }
            }

            if showingAdvanceHint {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.right")
                            .font(.title2)
                        Text("Press right for next photo")
                            .font(.caption)
                    }
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.6))
                    .cornerRadius(20)
                    .padding(.bottom, 100)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .task(id: showingAdvanceHint) {
            guard showingAdvanceHint else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.5)) { showingAdvanceHint = false }
        }
        .task(id: currentAsset?.id) {
            guard imageEffect == .photoWall, let asset = currentAsset else { return }
            let assetID = asset.id
            let preview = try? await assetService.image(for: asset, quality: .preview)
            guard !Task.isCancelled, currentAsset?.id == assetID else { return }
            featuredPreview = preview
        }
        .diagnosticsOverlay(slideshow: previewEffect == nil ? SlideshowDiagnostics(
            effect: imageEffect.displayName,
            shuffle: enableShuffle && !isSharedAlbum,
            queuedImages: imageQueue.count,
            queuedAssets: assetQueue.count,
            minimumQueueDepth: minimumImageQueueDepth,
            batchSize: imageLoadBatchSize,
            isLoadingImages: isPreloadingImages || isLoading,
            isLoadingAssets: isLoadingAssets || isLocatingStartingPosition,
            hasMoreAssets: hasMoreAssets,
            visibleTiles: enableShiftingTiles ? shiftingTileCount : nil,
            tileLimit: enableShiftingTiles ? ShiftingTilesView.tileLimit : nil
        ) : nil, enabled: previewEffect == nil)
        .focusable(previewEffect == nil)
        .focused($isFocused)
        .onMoveCommand { direction in
            guard previewEffect == nil, direction == .right else { return }
            withAnimation(.easeOut(duration: 0.2)) { showingAdvanceHint = false }
            advanceFromRemote()
        }
        .onAppear {
            if previewEffect == nil { isFocused = true }

            // Full-screen playback pauses the root inactivity timer as well as display sleep.
            // Embedded effect previews do neither.
            if previewEffect == nil {
                NotificationCenter.default.post(name: NSNotification.Name(NotificationNames.pauseInactivityMonitoring), object: nil)
                UIApplication.shared.isIdleTimerDisabled = true
            }
            print("SlideshowView: Display sleep disabled")

            // Initialize slideshow (this will handle shared album detection)
            initializeSlideshow()
        }
        .onDisappear {
            cleanup()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            // Re-enable display sleep when app goes to background
            if previewEffect == nil { UIApplication.shared.isIdleTimerDisabled = false }
            print("SlideshowView: Display sleep re-enabled (app backgrounded)")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // Re-disable display sleep when app becomes active again (if slideshow is still running)
            if previewEffect == nil { UIApplication.shared.isIdleTimerDisabled = true }
            print("SlideshowView: Display sleep disabled (app foregrounded)")
        }
        .onChange(of: reduceMotion) { _, _ in
            configureFloatingReduceMotionTimer()
        }
        .onChange(of: UserDefaults.standard.enableSlideshowShuffle) { _, enabled in
            enableShuffle = enabled && previewEffect == nil && !isLocked
        }
        .onChange(of: purchaseManager.hasSlideshowPack) { _, hasPack in
            guard previewEffect == nil else { return }
            let selectedEffect = UserDefaults.standard.slideshowImageEffect
            imageEffect = selectedEffect.availableForPlayback(hasSlideshowPack: hasPack)
            configureFloatingReduceMotionTimer()
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            // Update all settings if they changed
            let updatedInterval = UserDefaults.standard.slideshowInterval
            if slideInterval != updatedInterval {
                slideInterval = updatedInterval
                configureFloatingReduceMotionTimer()
            }

            let newBackgroundColor = UserDefaults.standard.slideshowBackgroundColor
            let previousBackgroundColor = slideshowBackgroundColor
            slideshowBackgroundColor = newBackgroundColor
            if newBackgroundColor != previousBackgroundColor {
                resetBackdropTransition()
            }
            artModeLevel = ArtModeLevel(rawValue: UserDefaults.standard.artModeLevel) ?? .off
            let selectedEffect = previewEffect ?? UserDefaults.standard.slideshowImageEffect
            imageEffect = previewEffect ?? selectedEffect.availableForPlayback(hasSlideshowPack: purchaseManager.hasSlideshowPack)

            // Update dominant color if background color setting changed to/from auto
            if imageEffect != .immersive && newBackgroundColor != previousBackgroundColor {
                if newBackgroundColor == "auto", let imageData = currentImageData {
                    if let cachedColor = imageData.dominantColor {
                        dominantColor = cachedColor
                    } else {
                        Task {
                            let color = await ImageColorExtractor.extractDominantColorAsync(from: imageData.image)
                            await MainActor.run {
                                self.dominantColor = color
                            }
                        }
                    }
                } else if newBackgroundColor != "auto" {
                    dominantColor = getBackgroundColor(newBackgroundColor)
                }
            }
        }
        .onTapGesture {
            guard previewEffect == nil else { return }
            // Re-enable display sleep before dismissing
            UIApplication.shared.isIdleTimerDisabled = false
            print("SlideshowView: Display sleep re-enabled (tap dismiss)")
            dismiss()
        }
    }
    // MARK: - New Queue-Based Functions

    private func initializeSlideshow() {
        loadAssetsTask = Task {
            if previewEffect == nil { await purchaseManager.refreshEntitlements() }
            let selectedEffect = previewEffect ?? UserDefaults.standard.slideshowImageEffect
            imageEffect = previewEffect ?? selectedEffect.availableForPlayback(hasSlideshowPack: purchaseManager.hasSlideshowPack)
            initialImagesLoaded = 0
            initialImagesTarget = Self.initialImageLoadTarget(for: imageEffect, compositionTarget: initialImageTarget)
            guard !Task.isCancelled, await fetchConfigAndUpdateProvider() else { return }
            await checkIfAlbumIsShared()

            if let launchContext {
                // Show the exact focused asset first. Finding its page is only
                // needed to continue with the following assets, so do that after
                // the first frame is visible.
                await MainActor.run { self.isLocatingStartingPosition = true }
                let focusedImageLoaded = await loadImageIntoQueue(asset: launchContext.startingAsset)
                if focusedImageLoaded {
                    await MainActor.run { self.initialImagesLoaded = self.imageQueue.count }
                }

                if focusedImageLoaded {
                    if Self.needsInitialCompositionQueue(imageEffect) {
                        // Keep the focused image at the front, then populate the
                        // wall/pair/tiles before their initial composition.
                        await loadInitialAssets(startingAssetAlreadyDisplayed: true)
                        await MainActor.run { self.isLocatingStartingPosition = false }
                        await loadInitialImages(continueAcrossPages: true)
                        await showFirstImage()
                    } else {
                        await showFirstImage()
                        await loadInitialAssets(startingAssetAlreadyDisplayed: true)
                        await MainActor.run { self.isLocatingStartingPosition = false }
                        await maintainImageQueue()
                    }
                } else {
                    // If the focused original cannot be loaded, fall back to the
                    // normal path so another nearby image can start the slideshow.
                    await loadInitialAssets()
                    await loadInitialImages()
                    await MainActor.run { self.isLocatingStartingPosition = false }
                    await showFirstImage()
                }
            } else {
                await loadInitialAssets()
                await loadInitialImages()
                await showFirstImage()
            }
        }
    }
    
    /// An explicit target the slideshow was launched with (a specific album,
    /// person, tag, city, or favorites view).
    struct SlideshowSelection: Equatable {
        let albumId: String?
        let personId: String?
        let tagId: String?
        let city: String?
        let isFavorite: Bool
        let isAllPhotosContext: Bool
        let folderPath: String?

        init(
            albumId: String?,
            personId: String?,
            tagId: String?,
            city: String?,
            isFavorite: Bool,
            isAllPhotosContext: Bool = false,
            folderPath: String? = nil
        ) {
            self.albumId = albumId
            self.personId = personId
            self.tagId = tagId
            self.city = city
            self.isFavorite = isFavorite
            self.isAllPhotosContext = isAllPhotosContext
            self.folderPath = folderPath
        }

        /// True when the slideshow was launched against a specific target rather
        /// than the generic all-photos / auto-slideshow entry point.
        var isExplicit: Bool {
            albumId != nil || personId != nil || tagId != nil || city != nil || isFavorite || isAllPhotosContext || folderPath != nil
        }
    }

    /// Where the slideshow should source its assets from.
    enum SlideshowSource: Equatable {
        /// Use the explicit selection the user launched the slideshow with.
        case selection(SlideshowSelection)
        /// Use the auto-slideshow config (the `immich-gallery-config` album).
        case config(SlideshowConfig)
    }

    /// Pure decision: given the launch selection and the fetched auto-slideshow
    /// config, decide which one drives the slideshow.
    static func resolveSlideshowSource(selection: SlideshowSelection, config: SlideshowConfig) -> SlideshowSource {
        // An explicit selection (a specific album, person, tag, city, or favorites)
        // always wins. The auto-slideshow config only drives the generic
        // all-photos / inactivity entry point where nothing specific was chosen.
        let configHasValues = !config.albumIds.isEmpty || !config.personIds.isEmpty
        if !selection.isExplicit && configHasValues {
            return .config(config)
        }
        return .selection(selection)
    }

    private func makeProvider(for source: SlideshowSource) -> AssetProvider {
        switch source {
        case .selection(let selection):
            return AssetProviderFactory.createProvider(
                albumId: selection.albumId,
                personId: selection.personId,
                tagId: selection.tagId,
                city: selection.city,
                isFavorite: selection.isFavorite,
                folderPath: selection.folderPath,
                assetService: assetService,
                albumService: albumService,
                slideshowContext: launchContext
            )
        case .config(let config):
            return AssetProviderFactory.createProvider(
                albumId: nil,
                personId: nil,
                tagId: nil,
                isFavorite: false,
                assetService: assetService,
                albumService: albumService,
                config: config
            )
        }
    }

    private func fetchConfigAndUpdateProvider() async -> Bool {
        if let memoryAssets {
            await MainActor.run {
                slideshowConfig = nil
                assetProvider = MemoryAssetProvider(assets: memoryAssets)
            }
            return true
        }

        let selection = SlideshowSelection(
            albumId: albumId,
            personId: personId,
            tagId: tagId,
            city: city,
            isFavorite: isFavorite,
            isAllPhotosContext: launchContext != nil,
            folderPath: folderPath
        )

        // Explicit launches already define their slideshow source. Avoid fetching
        // the auto-slideshow album configuration before loading those assets.
        if selection.isExplicit {
            await MainActor.run {
                self.slideshowConfig = nil
                self.assetProvider = makeProvider(for: .selection(selection))
            }
            return true
        }

        guard let albumService = albumService else {
            // No album service available: fall back to the explicit selection.
            await MainActor.run {
                if !selection.isExplicit {
                    slideshowConfigurationError = "Could not load the slideshow configuration."
                    isLoading = false
                } else {
                    self.assetProvider = makeProvider(for: .selection(selection))
                }
            }
            return selection.isExplicit
        }

        let configService = SlideshowConfigService(albumService: albumService, store: configStore)
        let configResult = await configService.fetchSlideshowConfig()
        let config = configResult.config

        let shouldBlockAutoSlideshow = !selection.isExplicit && configResult.blocksAutoSlideshow
        await MainActor.run {
            self.slideshowConfig = config
            if shouldBlockAutoSlideshow {
                slideshowConfigurationError = configResult.userFacingMessage
                isLoading = false
                assetProvider = nil
                return
            }
            let source = SlideshowView.resolveSlideshowSource(selection: selection, config: config)
            switch source {
            case .config(let cfg):
                debugLog("AutoSlideshow: playing configured sources (albums=\(cfg.albumIds.count), people=\(cfg.personIds.count))")
            case .selection(let sel):
                debugLog("AutoSlideshow: playing \(sel.isExplicit ? "explicit selection" : "all photos")")
            }
            self.assetProvider = makeProvider(for: source)
        }
        return !shouldBlockAutoSlideshow
    }

    private func checkIfAlbumIsShared() async {
        guard let albumId = albumId, let albumService = albumService else { return }
        
        do {
            let album = try await albumService.getAlbumInfo(albumId: albumId, withoutAssets: true)
            print("SlideshowView: Album info - shared: \(album.shared)")
            await MainActor.run {
                self.isSharedAlbum = album.shared
            }
        } catch {
            print("SlideshowView: Failed to get album info: \(error)")
            await MainActor.run {
                self.isSharedAlbum = false
            }
        }
    }

    private func cleanup() {
        // Cancel any ongoing tasks first
        loadAssetsTask?.cancel()
        loadAssetsTask = nil
        immersiveTransitionTask?.cancel()
        immersiveTransitionTask = nil
        resetBackdropTransition()
        origamiReplenishmentTask?.cancel()
        origamiReplenishmentTask = nil
        origamiReplenishmentID = nil

        stopAutoAdvance()
        floatingReduceMotionTimer?.invalidate()
        floatingReduceMotionTimer = nil

        // Clear all image data to free memory
        currentImageData = nil
        immersiveCompanion = nil
        immersiveSlide = nil
        immersiveOutgoingSlide = nil
        immersiveIncomingOpacity = 1
        featuredPreview = nil
        coverFlowAdvanceCount = 0
        photoWallPhotos.removeAll()
        photoWallDominantColors.removeAll()
        photoWallFeaturedCount = 0
        photoWallIntroFinished = false
        photoWallLastCompletedID = nil
        photoWallRecentIDs.removeAll()
        origamiImages.removeAll()
        floatingPhotos.removeAll()
        shiftingTileImages.removeAll()
        imageQueue.removeAll()
        assetQueue.removeAll()

        // Embedded previews do not control display sleep or inactivity monitoring.
        if previewEffect == nil {
            UIApplication.shared.isIdleTimerDisabled = false
            NotificationCenter.default.post(name: NSNotification.Name(NotificationNames.resumeInactivityMonitoring), object: nil)
        }
    }

    /// Fetches the first page of assets. `fromStartingIndex` only applies to the
    /// first play-through: a loop restart replays the source from its very first
    /// asset, no matter which photo the user launched the slideshow from.
    private func loadInitialAssets(
        fromStartingIndex: Bool = true,
        startingAssetAlreadyDisplayed: Bool = false
    ) async {
        guard !Task.isCancelled, let assetProvider = assetProvider else { return }

        do {
            let imageAssets: [ImmichAsset]
            let hasMore: Bool
            var locatedOffset: Int?
            if fromStartingIndex, let launchContext, (!enableShuffle || isSharedAlbum) {
                guard let located = try await SlideshowStartPosition.find(
                    assetID: launchContext.startingAsset.id,
                    fetchPage: { cursor in
                        let result = try await assetProvider.fetchAssets(cursor: cursor, limit: 100)
                        return SlideshowAssetPage(
                            items: result.assets.filter { $0.type == .image },
                            nextCursor: result.nextPage
                        )
                    },
                    id: \.id
                ) else {
                    throw SlideshowStartAssetNotFound()
                }
                imageAssets = located.items
                locatedOffset = located.offset
                hasMore = located.nextCursor != nil
                await MainActor.run { self.nextCursor = located.nextCursor }
            } else {
                let result: SearchResult
                if enableShuffle && !isSharedAlbum {
                    let target = Self.needsInitialCompositionQueue(imageEffect) ? initialImageTarget : 1
                    let queuedImages = startingAssetAlreadyDisplayed ? await MainActor.run { self.imageQueue.count } : 0
                    let count = max(1, target - queuedImages)
                    result = try await assetProvider.fetchRandomAssets(limit: count, assetType: .image)
                } else {
                    result = try await assetProvider.fetchAssets(cursor: nil, limit: 100)
                }
                imageAssets = result.assets.filter { $0.type == .image }
                await MainActor.run { self.nextCursor = result.nextPage }
                hasMore = result.nextPage != nil || (enableShuffle && !isSharedAlbum && !imageAssets.isEmpty)
            }

            await MainActor.run {
                let actualStartingIndex = fromStartingIndex && (!enableShuffle || isSharedAlbum) ? (locatedOffset ?? min(startingIndex, max(0, imageAssets.count - 1))) : 0
                var assetsToQueue = Array(imageAssets.dropFirst(actualStartingIndex))
                if startingAssetAlreadyDisplayed, let startingID = launchContext?.startingAsset.id {
                    if enableShuffle && !isSharedAlbum {
                        assetsToQueue.removeAll { $0.id == startingID }
                    } else if assetsToQueue.first?.id == startingID {
                        assetsToQueue.removeFirst()
                    }
                }
                if enableShuffle && !isSharedAlbum && startingAssetAlreadyDisplayed {
                    let target = Self.needsInitialCompositionQueue(imageEffect) ? initialImageTarget : 1
                    assetsToQueue = Array(assetsToQueue.prefix(max(0, target - imageQueue.count)))
                }
                self.assetQueue = assetsToQueue
                self.hasMoreAssets = hasMore
                if (self.enableShiftingTiles || self.imageEffect == .photoWall) && !self.enableShuffle && !hasMore {
                    self.initialImagesTarget = min(self.initialImagesTarget ?? assetsToQueue.count, self.imageQueue.count + assetsToQueue.count)
                }
                print("SlideshowView: Loaded \(imageAssets.count) assets, starting at index \(actualStartingIndex)")
            }
        } catch {
            await MainActor.run {
                print("SlideshowView: Failed to load initial assets: \(error)")
                if error is SlideshowStartAssetNotFound {
                    self.slideshowConfigurationError = "The focused photo is no longer in the current filtered results."
                    self.assetProvider = nil
                } else if let message = configurationRequestErrorMessage(for: error) {
                    self.slideshowConfigurationError = message
                    self.assetProvider = nil
                }
                self.isLoading = false
            }
        }
    }

    private struct SlideshowStartAssetNotFound: Error {}

    private func configurationRequestErrorMessage(for error: Error) -> String? {
        guard slideshowConfig != nil else { return nil }
        guard case let ImmichError.httpError(statusCode, message) = error else { return nil }

        let serverMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let serverMessage, !serverMessage.isEmpty {
            return "Immich returned HTTP \(statusCode): \(serverMessage)"
        }
        return "Immich returned HTTP \(statusCode)."
    }

    private func loadInitialImages(continueAcrossPages: Bool = false) async {
        // Standard effects show the first available image promptly. Multi-image
        // effects need a populated queue before composing their initial layout.
        let target = Self.initialImageLoadTarget(for: imageEffect, compositionTarget: initialImageTarget)
        var loadedCount = await MainActor.run { self.imageQueue.count }
        await MainActor.run { self.initialImagesLoaded = loadedCount }
        var failedAssets: [ImmichAsset] = []
        var attempts = 0
        var fetchedPages = 0
        let maxAttempts = target == 1 ? 3 : target

        while loadedCount < target && attempts < maxAttempts && !Task.isCancelled {
            if await MainActor.run(body: { self.assetQueue.isEmpty }) {
                // A focused asset may be at the end of a page, and random
                // startup batches may need replacement assets after failures.
                // Bound follow-up fetches to avoid stalling startup indefinitely.
                guard (continueAcrossPages || (enableShuffle && !isSharedAlbum)), fetchedPages < 3,
                      await MainActor.run(body: { self.hasMoreAssets }) else { break }
                fetchedPages += 1
                await loadMoreAssets()
                continue
            }

            guard let asset = await MainActor.run(body: { self.assetQueue.first }) else { break }
            if imageEffect == .photoWall,
               await MainActor.run(body: { self.imageQueue.contains { $0.asset.id == asset.id } }) {
                await MainActor.run {
                    if self.assetQueue.first?.id == asset.id { self.assetQueue.removeFirst() }
                }
                continue
            }
            attempts += 1
            let loaded = await loadImageIntoQueue(asset: asset)
            await MainActor.run {
                if self.assetQueue.first?.id == asset.id {
                    self.assetQueue.removeFirst()
                }
            }

            if loaded {
                loadedCount += 1
                await MainActor.run { self.initialImagesLoaded = loadedCount }
            } else {
                failedAssets.append(asset)
            }
        }
        await MainActor.run { self.requeueFailedAssets(failedAssets) }
    }

    /// Raised when a full-image load outlives its deadline so the caller can treat
    /// it like any other load failure.
    private struct ImageLoadTimeout: Error {}

    /// Loads one asset image into the display queue using the effect's chosen
    /// quality; Origami always uses the server-generated preview.
    /// Returns false when the load failed, timed out, or produced no image, so the
    /// caller can decide what to do with the asset instead of silently dropping it.
    private func loadImageIntoQueue(asset: ImmichAsset) async -> Bool {
        guard !Task.isCancelled else { return false }

        // One stalled download starves the whole queue. Cap each load at 2x
        // the slide interval, never under 15s so short intervals don't cut off
        // legitimate loads.
        let deadline = max(slideInterval * 2, 15)
        let assetService = self.assetService
        let quality = self.queuedImageQuality

        do {
            let image = try await withThrowingTaskGroup(of: UIImage?.self) { group -> UIImage? in
                group.addTask {
                    try await assetService.image(for: asset, quality: quality)
                }
                group.addTask {
                    try await Task.sleep(nanoseconds: UInt64(deadline * 1_000_000_000))
                    throw ImageLoadTimeout()
                }
                defer { group.cancelAll() }
                return try await group.next() ?? nil
            }

            guard let image = image else {
                print("SlideshowView: loadFullImage returned nil for asset \(asset.id)")
                return false
            }

            let dominantColor = slideshowBackgroundColor == "auto" && imageEffect != .immersive && imageEffect != .photoWall ?
                await ImageColorExtractor.extractDominantColorAsync(from: image) : nil

            await MainActor.run {
                if self.imageEffect == .photoWall, self.currentImageData != nil,
                   !self.photoWallPhotos.isEmpty {
                    if let slot = Self.photoWallInsertionSlot(
                        occupiedIDs: self.photoWallPhotos.map { $0?.id }, incomingID: asset.id
                    ) {
                        withAnimation(.easeOut(duration: 0.55)) {
                            self.photoWallPhotos[slot] = PhotoWallPhoto(asset: asset, image: image)
                            self.photoWallDominantColors[slot] = dominantColor
                        }
                    } else if !self.photoWallPhotos.contains(where: { $0?.id == asset.id }) {
                        self.imageQueue.append((asset: asset, image: image, dominantColor: dominantColor))
                    }
                } else {
                    self.imageQueue.append((asset: asset, image: image, dominantColor: dominantColor))
                }
                print("SlideshowView: Loaded image for asset \(asset.id)")
            }
            return true
        } catch is ImageLoadTimeout {
            print("SlideshowView: Timed out after \(deadline)s loading asset \(asset.id)")
            return false
        } catch {
            print("SlideshowView: Failed to load image for asset \(asset.id): \(error)")
            return false
        }
    }

    /// Sends assets that failed to load to the back of the asset queue for one more
    /// attempt. Already-retried assets are dropped so a permanently broken asset
    /// can't cycle through the queue forever.
    @MainActor
    private func requeueFailedAssets(_ assets: [ImmichAsset]) {
        for asset in assets {
            guard !retriedAssetIDs.contains(asset.id) else {
                print("SlideshowView: Dropping asset \(asset.id) after failed retry")
                continue
            }
            retriedAssetIDs.insert(asset.id)
            assetQueue.append(asset)
        }
    }

    private func showFirstImage() async {
        await MainActor.run {
            // Move first image from queue to current
            guard !self.imageQueue.isEmpty else {
                print("SlideshowView: No images in queue to show")
                self.isLoading = false
                // Nothing loaded on the cold start (slow server, timed-out loads):
                // retry rather than sitting on the empty-state screen forever.
                self.scheduleEmptyQueueRetry()
                return
            }
            self.currentImageData = self.imageQueue.removeFirst()
            if self.imageEffect == .immersive, let currentImageData = self.currentImageData {
                self.selectImmersiveCompanion()
                self.immersiveSlide = ImmersiveSlide(primary: currentImageData.image, companion: self.immersiveCompanion?.image)
            }
            self.featuredPreview = nil
            self.isLoading = false
            if self.previewEffect == nil && !self.hasShownAdvanceHint {
                self.hasShownAdvanceHint = true
                self.showingAdvanceHint = true
            }

            if self.imageEffect == .photoWall, let currentImageData = self.currentImageData {
                let slotOrder = PhotoWallSlideshowView.slotOrder
                let slotCount = slotOrder.count
                let selectedSlot = slotOrder[0]
                var surroundingImages = Array(self.imageQueue.prefix(slotCount - 1))
                surroundingImages.shuffle()
                var wallPhotos = Array<PhotoWallPhoto?>(repeating: nil, count: slotCount)
                var wallColors = Array<Color?>(repeating: nil, count: slotCount)
                wallPhotos[selectedSlot] = PhotoWallPhoto(asset: currentImageData.asset, image: currentImageData.image)
                wallColors[selectedSlot] = currentImageData.dominantColor
                for (slot, image) in zip(slotOrder.dropFirst(), surroundingImages) {
                    wallPhotos[slot] = PhotoWallPhoto(asset: image.asset, image: image.image)
                    wallColors[slot] = image.dominantColor
                }
                self.photoWallPhotos = wallPhotos
                self.photoWallDominantColors = wallColors
                self.photoWallSelectedSlot = selectedSlot
                self.photoWallFeaturedCount = 0
                self.photoWallLastCompletedID = nil
                self.photoWallRecentIDs = [currentImageData.asset.id]
                self.imageQueue.removeFirst(min(slotCount - 1, self.imageQueue.count))
            }

            if self.imageEffect == .origami {
                self.prepareOrigamiComposition()
            }

            if self.imageEffect == .floating, let currentImageData = self.currentImageData {
                let additionalImages = Array(self.imageQueue.prefix(5))
                self.floatingPhotos = [CoverFlowPhoto(asset: currentImageData.asset, image: currentImageData.image)]
                    + additionalImages.map { CoverFlowPhoto(asset: $0.asset, image: $0.image) }
                self.imageQueue.removeFirst(additionalImages.count)
                self.configureFloatingReduceMotionTimer()
            }

            if self.enableShiftingTiles {
                let additionalImages = self.imageQueue.prefix(ShiftingTilesView.tileLimit - 1).map { ShiftingTilePhoto(asset: $0.asset, thumbnail: $0.image) }
                let current = self.currentImageData!
                self.shiftingTileImages = [ShiftingTilePhoto(asset: current.asset, thumbnail: current.image)] + additionalImages
                self.imageQueue.removeFirst(additionalImages.count)
            }

            // Set dominant color if available
            if let dominantColor = self.currentImageData?.dominantColor,
               self.slideshowBackgroundColor == "auto" {
                self.dominantColor = dominantColor
            }

            // Start Ken Burns effect
            self.startKenBurnsEffect()

            // The first Origami composition is displayed without a transition,
            // so its initial hold starts here. Later holds start on completion.
            // Tile and floating modes advance independently of the slide timer.
            // Photo Wall starts its timer when its opening sequence completes.
            if !self.enableShiftingTiles && self.imageEffect != .floating && self.imageEffect != .photoWall {
                self.startAutoAdvance()
            }

            // Preload more images if needed
            if self.imageEffect == .origami {
                self.startOrigamiReplenishment()
            } else if !self.isLocatingStartingPosition {
                Task { await self.maintainImageQueue() }
            }
        }
    }

    private func maintainImageQueue() async {
        let minimumQueueDepth = minimumImageQueueDepth
        await MainActor.run {
            if self.imageQueue.count < minimumQueueDepth {
                Task {
                    await self.loadMoreImagesIfNeeded()
                }
            }
        }
    }

    private func startOrigamiReplenishment() {
        guard origamiReplenishmentTask == nil else { return }
        let id = UUID()
        origamiReplenishmentID = id
        origamiReplenishmentTask = Task {
            await replenishOrigamiQueue()
            await MainActor.run {
                guard self.origamiReplenishmentID == id else { return }
                self.origamiReplenishmentTask = nil
                self.origamiReplenishmentID = nil
            }
        }
    }

    private func replenishOrigamiQueue() async {
        // A composition can consume four images while a prior preload is
        // already running. Wait for it and top up without overlapping loads.
        while !Task.isCancelled {
            let state = await MainActor.run {
                (preloading: self.isPreloadingImages,
                 needsMore: self.imageQueue.count < self.minimumImageQueueDepth,
                 canLoad: (!self.assetQueue.isEmpty || self.hasMoreAssets) && !self.isLocatingStartingPosition)
            }
            guard state.needsMore && state.canLoad else { return }
            if state.preloading {
                try? await Task.sleep(nanoseconds: 100_000_000)
                continue
            }
            await loadMoreImagesIfNeeded()
            guard !Task.isCancelled else { return }
            // A failed batch may have been requeued or more pages may remain.
            // Yield before checking again so a persistently slow server cannot
            // turn this into a tight loop.
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    private func loadMoreImagesIfNeeded() async {
        // One preloader at a time: the empty-queue retry can fire while a slow load
        // is still running, and overlapping runs would consume the same assets twice.
        let shouldPreload = await MainActor.run {
            guard !self.isPreloadingImages else {
                print("SlideshowView: Preload already in progress")
                return false
            }
            self.isPreloadingImages = true
            return true
        }
        guard shouldPreload else { return }

        let shouldLoadAssets = await MainActor.run {
            let needsAssets = self.enableShuffle && !self.isSharedAlbum
                ? self.assetQueue.count < self.imageLoadBatchSize
                : self.assetQueue.count <= 2
            return needsAssets && self.hasMoreAssets && !self.isLoadingAssets && !self.isLocatingStartingPosition
        }

        if shouldLoadAssets {
            await loadMoreAssets(randomTarget: imageLoadBatchSize)
        }

        // Load images from asset queue
        let assetsToLoad = await MainActor.run {
            let batchSize = self.imageLoadBatchSize
            return Array(self.assetQueue.prefix(min(batchSize, self.assetQueue.count)))
        }

        var failedAssets: [ImmichAsset] = []
        for asset in assetsToLoad {
            let loaded = await loadImageIntoQueue(asset: asset)
            if !loaded {
                failedAssets.append(asset)
            }
        }

        await MainActor.run {
            self.assetQueue.removeFirst(min(assetsToLoad.count, self.assetQueue.count))
            self.requeueFailedAssets(failedAssets)
            self.isPreloadingImages = false
            // Keep filling a sparse wall from the already-fetched assets; do
            // not repeatedly fetch a tiny shuffled source just to fill gaps.
            let hasEmptySlots = self.photoWallPhotos.contains { $0 == nil }
            if self.imageEffect == .photoWall, self.currentImageData != nil,
               hasEmptySlots, self.imageQueue.count < self.minimumImageQueueDepth,
               !self.assetQueue.isEmpty, !Task.isCancelled {
                Task { await self.maintainImageQueue() }
            }
        }
    }

    private func advanceFromRemote() {
        guard !isLoading, currentImageData != nil, !isTransitioning, !isRestarting,
              imageEffect != .photoWall || photoWallIntroFinished,
              Date().timeIntervalSince(lastManualAdvance) >= 1.5 else { return }
        lastManualAdvance = Date()

        switch imageEffect {
        case .shiftingTiles, .floating:
            manualAdvanceID += 1
        default:
            stopAutoAdvance()
            nextImage()
        }
    }

    private func nextImage() {
        print("SlideshowView: nextImage() called")

        // Photo Wall advances among its visible tiles even if its refresh queue
        // is temporarily empty; queue maintenance can catch up independently.
        if imageEffect == .photoWall {
            advanceMultiImageEffect()
            return
        }

        // Check if we have next image ready
        guard !imageQueue.isEmpty else {
            print("SlideshowView: No more images in queue")
            scheduleEmptyQueueRetry()
            return
        }

        if imageEffect == .immersive {
            advanceImmersiveSlide()
            return
        }

        if imageEffect == .origami {
            currentImageData = imageQueue.removeFirst()
            prepareOrigamiComposition()
            emptyQueueRetryCount = 0
            startOrigamiReplenishment()
            // A fresh composition ID always triggers a transition, even when a
            // one-photo source loops back to the same asset. Its completion
            // callback starts the next hold timer.
            return
        }

        if keepsPreviousImages {
            advanceMultiImageEffect()
            return
        }

        print("SlideshowView: Starting slide out animation")
        // Start slide out animation
        withAnimation(.easeInOut(duration: slideAnimationDuration)) {
            isTransitioning = true
        }

        // Wait for slide out to complete, then change image
        DispatchQueue.main.asyncAfter(deadline: .now() + slideAnimationDuration) {
            // Move next image from queue to current
            guard !self.imageQueue.isEmpty else {
                print("SlideshowView: No more images in queue to advance")
                // The queue drained during the transition: slide the current image
                // back in rather than stranding the view mid-animation, and retry.
                withAnimation(.easeInOut(duration: self.slideAnimationDuration)) {
                    self.isTransitioning = false
                }
                self.scheduleEmptyQueueRetry()
                return
            }

            // Retain the old backdrop only for the duration of the crossfade.
            let previousBackdrop = self.imageEffect.usesSelectedPhotoBlur(background: self.slideshowBackgroundColor)
                ? self.currentImageData?.image : nil
            self.resetBackdropTransition()
            self.outgoingBackdrop = previousBackdrop
            self.backdropIncomingOpacity = previousBackdrop == nil ? 1 : 0
            self.currentImageData = self.imageQueue.removeFirst()
            if previousBackdrop != nil {
                self.animateBackdropTransition()
            }
            self.emptyQueueRetryCount = 0

            // Set dominant color if available
            if let dominantColor = self.currentImageData?.dominantColor,
               self.slideshowBackgroundColor == "auto" {
                self.dominantColor = dominantColor
            }

            // Set new slide direction/transition for the incoming image.
            self.slideDirection = self.nextTransition()

            // Ensure slide-in animation plays
            withAnimation(.easeInOut(duration: self.slideAnimationDuration)) {
                self.isTransitioning = false
            }

            // Start Ken Burns effect
            self.startKenBurnsEffect()

            // Start timer for next image
            self.startAutoAdvance()

            // Maintain image queue
            Task {
                await self.maintainImageQueue()
            }

            print("SlideshowView: Advanced to next image, queue size: \(self.imageQueue.count)")
        }
    }

    private func resetBackdropTransition() {
        backdropTransitionTask?.cancel()
        backdropTransitionTask = nil
        outgoingBackdrop = nil
        backdropIncomingOpacity = 1
    }

    private func animateBackdropTransition() {
        backdropTransitionTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: slideAnimationDuration)) {
                backdropIncomingOpacity = 1
            }
            try? await Task.sleep(for: .seconds(slideAnimationDuration))
            guard !Task.isCancelled else { return }
            outgoingBackdrop = nil
            backdropTransitionTask = nil
        }
    }

    private func advanceImmersiveSlide() {
        guard let immersiveSlide, !imageQueue.isEmpty else { return }
        immersiveTransitionTask?.cancel()

        // Keep the outgoing composition opaque until the incoming one has
        // completely covered it; fading both exposes the black background.
        immersiveOutgoingSlide = immersiveSlide
        immersiveIncomingOpacity = 0
        currentImageData = imageQueue.removeFirst()
        selectImmersiveCompanion()
        if let currentImageData {
            self.immersiveSlide = ImmersiveSlide(primary: currentImageData.image, companion: immersiveCompanion?.image)
        }
        emptyQueueRetryCount = 0

        immersiveTransitionTask = Task { @MainActor in
            // Commit the initial opacity before beginning the animation.
            await Task.yield()
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 1.5)) {
                immersiveIncomingOpacity = 1
            }
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            immersiveOutgoingSlide = nil
            immersiveTransitionTask = nil
            startAutoAdvance()
        }
        Task { await maintainImageQueue() }
    }

    /// Pair adjacent portraits only, preserving the source order and never
    /// consuming a landscape merely to fill the second slot.
    private func selectImmersiveCompanion() {
        immersiveCompanion = nil
        guard let currentImageData,
              ImmersiveSlideshowView.canPair(currentImageData.image.size, imageQueue.first?.image.size) else { return }
        immersiveCompanion = imageQueue.removeFirst()
    }

    private func shufflePhotoWall() {
        guard let currentID = currentImageData?.asset.id, photoWallLastCompletedID != currentID else { return }
        photoWallLastCompletedID = currentID
        photoWallFeaturedCount += 1
        guard photoWallFeaturedCount % 4 == 0,
              photoWallPhotos.count == photoWallDominantColors.count else { return }
        if imageQueue.isEmpty {
            if assetQueue.isEmpty && !hasMoreAssets && !isLoadingAssets && !isPreloadingImages {
                restartFloatingSource()
            } else {
                Task { await maintainImageQueue() }
            }
        }

        // Refresh part of the wall from the already-buffered queue, then move
        // the retained and new photos together. Avoid duplicating visible IDs.
        var photos = photoWallPhotos
        var colors = photoWallDominantColors
        let emptySlots = PhotoWallSlideshowView.slotOrder.filter { photos[$0] == nil }
        let occupiedSlots = photos.indices.filter {
            photos[$0] != nil && photos[$0]?.id != currentImageData?.asset.id
        }.shuffled()
        let candidates = emptySlots + occupiedSlots
        var visibleIDs = Set(photos.compactMap { $0?.id })
        var replaced = 0
        for slot in candidates {
            guard replaced < 4, !imageQueue.isEmpty else { break }
            let next = imageQueue.removeFirst()
            guard !visibleIDs.contains(next.asset.id) else { continue }
            if let oldID = photos[slot]?.id { visibleIDs.remove(oldID) }
            visibleIDs.insert(next.asset.id)
            photos[slot] = PhotoWallPhoto(asset: next.asset, image: next.image)
            colors[slot] = next.dominantColor
            replaced += 1
        }
        // Shuffle photos, not empty slots, so sparse walls remain centered.
        let occupied = photos.indices.filter { photos[$0] != nil }.shuffled()
        var shuffledPhotos = Array<PhotoWallPhoto?>(repeating: nil, count: photos.count)
        var shuffledColors = Array<Color?>(repeating: nil, count: colors.count)
        for (slot, source) in zip(PhotoWallSlideshowView.slotOrder, occupied) {
            shuffledPhotos[slot] = photos[source]
            shuffledColors[slot] = colors[source]
        }
        withAnimation(.easeInOut(duration: 0.8)) {
            photoWallPhotos = shuffledPhotos
            photoWallDominantColors = shuffledColors
            if let currentID = currentImageData?.asset.id,
               let newSlot = shuffledPhotos.firstIndex(where: { $0?.id == currentID }) {
                photoWallSelectedSlot = newSlot
            }
        }
        Task { await maintainImageQueue() }
    }

    private func advanceMultiImageEffect() {
        if imageEffect == .photoWall {
            // A remote advance can cancel the featured animation before its
            // completion callback. Count that interrupted photo exactly once so
            // repeated presses still refresh the wall.
            if photoWallPhotos.indices.contains(photoWallSelectedSlot),
               photoWallPhotos[photoWallSelectedSlot]?.id == currentImageData?.asset.id,
               photoWallLastCompletedID != currentImageData?.asset.id {
                shufflePhotoWall()
            }
            let candidates = photoWallPhotos.indices.filter { index in
                guard let photo = photoWallPhotos[index] else { return false }
                return photo.id != currentImageData?.asset.id
            }
            var unseen = candidates.filter { index in
                guard let photo = photoWallPhotos[index] else { return false }
                return !photoWallRecentIDs.contains(photo.id)
            }
            if unseen.isEmpty {
                photoWallRecentIDs = Set([currentImageData?.asset.id].compactMap { $0 })
                unseen = candidates
            }
            guard let selectedSlot = unseen.randomElement() ?? photoWallPhotos.firstIndex(where: { $0 != nil }),
                  let selectedPhoto = photoWallPhotos[selectedSlot] else {
                scheduleEmptyQueueRetry()
                return
            }

            featuredPreview = nil
            photoWallLastCompletedID = nil
            photoWallRecentIDs.insert(selectedPhoto.id)
            let selectedColor = photoWallDominantColors.indices.contains(selectedSlot)
                ? photoWallDominantColors[selectedSlot]
                : nil
            withAnimation(.spring(response: 0.9, dampingFraction: 0.82)) {
                photoWallSelectedSlot = selectedSlot
                currentImageData = (
                    asset: selectedPhoto.asset,
                    image: selectedPhoto.image,
                    dominantColor: selectedColor
                )
                emptyQueueRetryCount = 0

                if let selectedColor, slideshowBackgroundColor == "auto" {
                    dominantColor = selectedColor
                }
            }

            startAutoAdvance()
            Task { await maintainImageQueue() }
            print("SlideshowView: Advanced Photo Wall to a random tile, queue size: \(imageQueue.count)")
            return
        }

        guard !imageQueue.isEmpty else {
            scheduleEmptyQueueRetry()
            return
        }

        // Consume the queue in the same transaction as advancing the current
        // cover, so the incoming card keeps its identity and previous slot.
        withAnimation(.easeInOut(duration: 1.6)) {
            let next = imageQueue.removeFirst()
            if let currentImageData {
                previousImageData.insert(
                    (asset: currentImageData.asset, image: currentImageData.image),
                    at: 0
                )
                if previousImageData.count > 3 {
                    previousImageData.removeLast(previousImageData.count - 3)
                }
            }
            currentImageData = next
            featuredPreview = nil
            if imageEffect == .coverFlow { coverFlowAdvanceCount += 1 }
            emptyQueueRetryCount = 0

            if let nextColor = next.dominantColor, slideshowBackgroundColor == "auto" {
                dominantColor = nextColor
            }
        }

        startAutoAdvance()
        Task { await maintainImageQueue() }
        print("SlideshowView: Advanced \(imageEffect.rawValue), queue size: \(imageQueue.count)")
    }

    /// Consume the queue in source order. A short queue produces a smaller
    /// mosaic rather than delaying a transition or reusing photos immediately.
    private func prepareOrigamiComposition() {
        guard let currentImageData else { return }
        let randomCount = Bool.random() ? 1 : Int.random(in: 2...4)
        let requestedCount = Self.origamiCompositionCount(primarySize: currentImageData.image.size,
                                                          queuedSizes: Array(imageQueue.prefix(2)).map { $0.image.size },
                                                          fallback: randomCount)
        let additionalCount = Self.origamiAdditionalImageCount(requestedCount: requestedCount, availableCount: imageQueue.count)
        origamiImages = [currentImageData.image] + imageQueue.prefix(additionalCount).map(\.image)
        imageQueue.removeFirst(additionalCount)
        origamiCompositionID = UUID()
    }

    static func origamiCompositionCount(primarySize: CGSize, queuedSizes: [CGSize], fallback: Int) -> Int {
        if ImmersiveSlideshowView.isPortrait(primarySize), queuedSizes.count >= 2,
           queuedSizes.prefix(2).allSatisfy(ImmersiveSlideshowView.isPortrait) {
            return 3
        }
        let count = min(4, max(1, fallback))
        func isLandscape(_ size: CGSize) -> Bool {
            size.width.isFinite && size.height.isFinite && size.height > 0 && size.width > size.height
        }
        if count == 2, let next = queuedSizes.first, isLandscape(primarySize), isLandscape(next) {
            return 1
        }
        return count
    }

    static func origamiAdditionalImageCount(requestedCount: Int, availableCount: Int) -> Int {
        min(max(0, min(4, requestedCount) - 1), max(0, availableCount))
    }

    private func configureFloatingReduceMotionTimer() {
        floatingReduceMotionTimer?.invalidate()
        floatingReduceMotionTimer = nil
        guard imageEffect == .floating, reduceMotion, !floatingPhotos.isEmpty else { return }
        floatingReduceMotionTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { _ in
            Task { @MainActor in _ = self.takeNextFloatingPhoto(excluding: []) }
        }
    }

    @MainActor
    private func takeNextFloatingPhoto(excluding activeIDs: Set<String>) -> CoverFlowPhoto? {
        guard let index = imageQueue.firstIndex(where: { !activeIDs.contains($0.asset.id) }) else {
            if !isLoadingAssets && !isPreloadingImages && !isLocatingStartingPosition {
                if imageQueue.isEmpty && assetQueue.isEmpty && !hasMoreAssets {
                    restartFloatingSource()
                } else if imageQueue.isEmpty || !assetQueue.isEmpty || hasMoreAssets {
                    Task { await loadMoreImagesIfNeeded() }
                }
            }
            return nil
        }
        let next = imageQueue.remove(at: index)
        currentImageData = next
        let photo = CoverFlowPhoto(asset: next.asset, image: next.image)
        floatingPhotos.removeAll { $0.id == photo.id }
        floatingPhotos.append(photo)
        if floatingPhotos.count > 6 { floatingPhotos.removeFirst(floatingPhotos.count - 6) }
        Task { await maintainImageQueue() }
        return photo
    }

    private func restartFloatingSource() {
        guard !isRestarting else { return }
        isRestarting = true
        nextCursor = nil
        hasMoreAssets = true
        retriedAssetIDs.removeAll()
        loadAssetsTask = Task {
            await loadInitialAssets(fromStartingIndex: false)
            await loadMoreImagesIfNeeded()
            guard !Task.isCancelled else { return }
            await MainActor.run { self.isRestarting = false }
        }
    }

    @MainActor
    private func takeNextTileImage() -> ShiftingTilePhoto? {
        guard !imageQueue.isEmpty else {
            Task { await maintainImageQueue() }
            return nil
        }
        let next = imageQueue.removeFirst()
        Task { await maintainImageQueue() }
        return ShiftingTilePhoto(asset: next.asset, thumbnail: next.image)
    }

    private func startAutoAdvance() {
        stopAutoAdvance()
        // Start a one-shot timer after the image is loaded and visible
        autoAdvanceTimer = Timer.scheduledTimer(withTimeInterval: slideInterval, repeats: false) { _ in
            print("SlideshowView: Timer fired - queue size: \(self.imageQueue.count)")
            self.nextImage()
        }
    }

    /// Called whenever an advance finds nothing to show. Either the queue is only
    /// temporarily starved (retry with backoff) or the source has been played to
    /// the end (loop back to the beginning).
    private func scheduleEmptyQueueRetry() {
        // Nothing buffered, nothing pending, nothing left to fetch: the slideshow
        // has played everything, so loop back to the first asset. The current
        // image has already had its full interval by the time we get here, and it
        // stays on screen while the first page reloads.
        if assetQueue.isEmpty && !hasMoreAssets && !isLoadingAssets && !isPreloadingImages {
            guard currentImageData != nil else {
                // Never showed anything at all (empty album, no matching assets):
                // leave the empty state up instead of polling the server forever.
                print("SlideshowView: No assets to display, nothing to loop back to")
                return
            }
            restartFromBeginning()
            return
        }

        armEmptyQueueRetryTimer()
    }

    /// Arms the backoff timer that re-attempts an advance, and restarts the
    /// preloader, so a queue starved by a slow server recovers on its own.
    private func armEmptyQueueRetryTimer() {
        let delay = Self.emptyQueueRetryDelays[min(emptyQueueRetryCount, Self.emptyQueueRetryDelays.count - 1)]
        emptyQueueRetryCount += 1
        print("SlideshowView: Queue empty - retrying advance in \(delay)s")

        // Reuse autoAdvanceTimer so dismissal cancels the retry like any other timer
        stopAutoAdvance()
        autoAdvanceTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            self.nextImage()
        }

        Task {
            await self.maintainImageQueue()
        }
    }

    /// Starts the source over from its first asset once every asset has played.
    /// The last image keeps showing until the first image of the new cycle is
    /// buffered, so the loop has no loading flash and no shortened slide.
    private func restartFromBeginning() {
        guard !isRestarting else { return }
        isRestarting = true
        print("SlideshowView: Reached the end - looping back to the beginning")

        // Reset pagination so the next fetch is page one again, and forget which
        // assets already burned their retry so each cycle gets fresh attempts.
        stopAutoAdvance()
        nextCursor = nil
        hasMoreAssets = true
        retriedAssetIDs.removeAll()

        loadAssetsTask = Task {
            await loadInitialAssets(fromStartingIndex: false)
            await loadMoreImagesIfNeeded()

            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.isRestarting = false
                guard !self.imageQueue.isEmpty else {
                    // The whole cycle produced nothing loadable. Fall back to the
                    // backoff timer rather than restarting again immediately, so a
                    // broken source can't hot-loop fetches.
                    print("SlideshowView: Loop restart loaded no images")
                    self.armEmptyQueueRetryTimer()
                    return
                }
                self.nextImage()
            }
        }
    }

    private func stopAutoAdvance() {
        autoAdvanceTimer?.invalidate()
        autoAdvanceTimer = nil
    }


    private func calculateActualImageSize(imageSize: CGSize, containerSize: CGSize) -> CGSize {
        let imageAspectRatio = imageSize.width / imageSize.height
        let containerAspectRatio = containerSize.width / containerSize.height

        if imageAspectRatio > containerAspectRatio {
            // Image is wider than container - width will be constrained
            let actualWidth = containerSize.width
            let actualHeight = actualWidth / imageAspectRatio
            return CGSize(width: actualWidth, height: actualHeight)
        } else {
            // Image is taller than container - height will be constrained
            let actualHeight = containerSize.height
            let actualWidth = actualHeight * imageAspectRatio
            return CGSize(width: actualWidth, height: actualHeight)
        }
    }


    private func startKenBurnsEffect() {
        guard enableKenBurnsEffect else {
            // Reset to default values if Ken Burns is disabled
            kenBurnsScale = 1.0
            kenBurnsOffset = .zero
            kenBurnsBaseScale = 1
            return
        }

        guard let imageSize = currentImageData?.image.size else { return }
        let motion = SlideshowMotion.random(for: imageSize)
        kenBurnsBaseScale = motion.startOffset == motion.endOffset ? 1 : 1.2
        kenBurnsScale = motion.startScale
        kenBurnsOffset = motion.startOffset

        withAnimation(.linear(duration: slideInterval)) {
            kenBurnsScale = motion.endScale
            kenBurnsOffset = motion.endOffset
        }
    }


    private func loadMoreAssets(randomTarget: Int? = nil) async {
        // Prevent multiple simultaneous loads
        let shouldLoad = await MainActor.run {
            guard !self.isLoadingAssets && self.hasMoreAssets else {
                print("SlideshowView: Skipping asset load - already loading or no more assets")
                return false
            }
            self.isLoadingAssets = true
            return true
        }

        guard shouldLoad else { return }
        guard let assetProvider = assetProvider else {
            await MainActor.run { self.isLoadingAssets = false }
            return
        }

        do {
            let searchResult: SearchResult
            if enableShuffle && !isSharedAlbum {
                let count = await MainActor.run {
                    let target = randomTarget ?? (Self.needsInitialCompositionQueue(self.imageEffect) ? self.initialImageTarget : 1)
                    return Self.randomAssetRequestSize(target: target, queuedImages: randomTarget == nil ? self.imageQueue.count : 0, queuedAssets: self.assetQueue.count)
                }
                guard count > 0 else {
                    await MainActor.run { self.isLoadingAssets = false }
                    return
                }
                searchResult = try await assetProvider.fetchRandomAssets(limit: count, assetType: .image)
            } else {
                // Continue from the opaque cursor returned by the previous request.
                searchResult = try await assetProvider.fetchAssets(cursor: nextCursor, limit: 100)
            }

            await MainActor.run {
                let imageAssets = searchResult.assets.filter { $0.type == .image }
                let assetsToAppend: [ImmichAsset]
                if self.imageEffect == .photoWall && self.isLoading {
                    var seen = Set(self.imageQueue.map { $0.asset.id } + self.assetQueue.map(\.id))
                    assetsToAppend = imageAssets.filter { seen.insert($0.id).inserted }
                } else {
                    assetsToAppend = imageAssets
                }
                self.assetQueue.append(contentsOf: assetsToAppend)
                self.nextCursor = searchResult.nextPage
                self.hasMoreAssets = searchResult.nextPage != nil || (enableShuffle && !isSharedAlbum && !assetsToAppend.isEmpty)
                self.isLoadingAssets = false
                print("SlideshowView: Loaded \(imageAssets.count) more assets, total queue: \(self.assetQueue.count)")
            }
        } catch {
            await MainActor.run {
                print("SlideshowView: Failed to load more assets: \(error)")
                self.isLoadingAssets = false
                self.hasMoreAssets = enableShuffle && !isSharedAlbum // Keep trying for shuffle mode on non-shared albums
            }
        }
    }


}

#Preview {
    // Set the UserDefaults value before creating the view
    UserDefaults.standard.set("auto", forKey: "slideshowBackgroundColor")
    UserDefaults.standard.set("10", forKey: "slideshowInterval")
    UserDefaults.standard.showCurrentTimeWidget = false
    UserDefaults.standard.set(true, forKey: "enableReflectionsInSlideshow")
    UserDefaults.standard.set(true, forKey: "enableKenBurnsEffect")
     return SlideshowView(albumId: nil, personId: nil, tagId: nil, city: nil, startingIndex: 0, isFavorite: false)
}
