//
//  ExploreView.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-09-05.
//

import SwiftUI

struct ExploreView: View {
    @ObservedObject var exploreService: ExploreService
    @ObservedObject var assetService: AssetService
    @ObservedObject var authService: AuthenticationService
    @ObservedObject var userManager: UserManager
    
    @State private var assets: [ImmichAsset] = []
    @State private var exploreItems: [ExploreAsset] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedAsset: ImmichAsset?
    @State private var showingFullScreen = false
    @State private var currentAssetIndex: Int = 0
    @State private var showingStats = false
    @State private var selectedExploreItem: ExploreAsset?
    @State private var showcaseHeight: CGFloat = 0
    @State private var showcaseHighlightedItem: ExploreAsset?
    @State private var focusedItemID: String?
    @State private var navigationDirection: BackgroundImageView.NavigationDirection = .none
    @State private var previousFocusedItemID: String?
    @State private var randomizedFirstRowItems: [ExploreAsset] = []
    @State private var isBackgroundBlurred = false
    @State private var isScrolling = false
    
    // Computed property to get the focused explore item
    private var focusedExploreItem: ExploreAsset? {
        guard let focusedItemID = focusedItemID else {
            print("🎯 ExploreView: No focused item ID, using first randomized item")
            return randomizedFirstRowItems.first
        }
        let item = exploreItems.first { $0.id == focusedItemID }
        print("🎯 ExploreView: Focused item - ID: \(focusedItemID), Found: \(item?.primaryTitle ?? "nil")")
        return item
    }
    
    var body: some View {
        ZStack {
            // Background with gradient mask
            GeometryReader { geometry in
                BackgroundImageView(
                    selectedItem: focusedExploreItem ?? exploreItems.first,
                    assetService: assetService,
                    navigationDirection: navigationDirection
                )
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .overlay {
                    Rectangle()
                        .fill(.regularMaterial)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .mask {
                            LinearGradient(
                                stops: [
                                    .init(color: .black, location: 0.25),
                                    .init(
                                        color: .black.opacity(isBackgroundBlurred ? 1 : 0.3),
                                        location: 0.375
                                    ),
                                    .init(
                                        color: .black.opacity(isBackgroundBlurred ? 1 : 0),
                                        location: 0.5
                                    ),
                                ],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        }
                        .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea()
            .onAppear {
                print("🎯 BackgroundImageView: Initial item - \((focusedExploreItem ?? exploreItems.first)?.primaryTitle ?? "nil")")
            }
            
            if isLoading {
                ProgressView("Loading explore data...")
                    .foregroundColor(.white)
                    .scaleEffect(1.5)
            } else if let errorMessage = errorMessage {
                VStack {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 60))
                        .foregroundColor(.orange)
                    Text("Error")
                        .font(.title)
                        .foregroundColor(.white)
                    Text(errorMessage)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding()
                    Button("Retry") {
                        loadExploreData()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if exploreItems.isEmpty {
                ReloadableEmptyStateView(
                    icon: "photo",
                    title: "No Places Found",
                    message: "Photos with location data will appear here",
                    onReload: loadExploreData
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Above-the-fold showcase section
                        VStack(alignment: .leading) {
                            if let displayItem = focusedExploreItem ?? exploreItems.first {
                                HStack(alignment: .center, spacing: 40) {
                                    VStack(alignment: .leading, spacing: 20) {
                                        Spacer(minLength: 40)
                                        
                                        Text(displayItem.primaryTitle.isEmpty == true ? "Unknown City" : displayItem.primaryTitle )
                                            .font(.largeTitle)
                                            .fontWeight(.bold)
                                            .foregroundColor(.white)
                                            .animation(.easeInOut(duration: 0.3), value: displayItem.id)
                                        
                                        Text("\(displayItem.secondaryTitle ?? "")")
                                            .font(.title2)
                                            .foregroundColor(.white.opacity(0.8))
                                        
                                        HStack(spacing: 20) {
                                            Button(action: {
                                                showingStats = true
                                            }) {
                                                HStack(spacing: 8) {
                                                    Image(systemName: "chart.line.uptrend.xyaxis")
                                                        .font(.title2)
                                                        .foregroundColor(Color.teal)
                                                    Text("View Library Stats")
                                                        .font(.caption)
                                                        .foregroundColor(.primary)
                                                }
                                                .padding(16)
                                                .cornerRadius(12)
                                            }
                                            .buttonStyle(.card)
                                        }
                                        
                                        Spacer(minLength: 20)
                                    }
                                    
                                    Spacer()
                                }
                                .padding(.horizontal, 60)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .focusSection()
                        .containerRelativeFrame(.vertical, alignment: .topLeading) {
                            length, _ in length * 0.6
                        }
                        .onScrollVisibilityChange { isVisible in
                            withAnimation(.easeInOut(duration: 0.35)) {
                                isBackgroundBlurred = !isVisible
                            }
                        }
                        
                        //                        .frame(height: calculateShowcaseHeight())
                        // First Row (Above the fold)
                        ExploreFirstRow(
                            exploreItems: randomizedFirstRowItems,
                            assetService: assetService,
                            shouldLoadImage: !isScrolling,
                            focusedItemID: $focusedItemID,
                            onItemSelected: { item in
                                selectedExploreItem = item
                            }
                        )
                        .padding(.horizontal)
                        
                        // Remaining Grid Items (Below the fold)
                        if exploreItems.count > ExploreGridMetrics.columnCount {
                            ExploreRemainingGrid(
                                exploreItems: exploreItems,
                                assetService: assetService,
                                shouldLoadImage: !isScrolling,
                                focusedItemID: $focusedItemID,
                                onItemSelected: { item in
                                    selectedExploreItem = item
                                }
                            )
                            .padding(.top, 56)
                            .padding(.bottom)
                        }
                    }
                }
                .onScrollPhaseChange { _, newPhase, context in
                    isScrolling = ThumbnailScrollLoadingPolicy.shouldPauseLoading(
                        during: newPhase,
                        velocity: context.velocity
                    )
                }
                //                .scrollTargetBehavior(
                //                    FoldSnappingScrollTargetBehavior(
                //                        aboveFold: !belowFold,
                //                        showcaseHeight: showcaseHeight
                //                    )
                //                )
            }
        }
        .fullScreenCover(isPresented: $showingStats) {
            StatsView(statsService: createStatsService())
        }
        .fullScreenCover(item: $selectedExploreItem) { exploreItem in
            ExploreDetailView(city: exploreItem.primaryTitle, assetService: assetService, authService: authService)
        }
        .onAppear {
            if assets.isEmpty {
                loadExploreData()
            } else if randomizedFirstRowItems.isEmpty {
                // If data is already loaded but first row items aren't randomized yet
                randomizeFirstRowItems()
            }
        }
        .onChange(of: focusedItemID) { oldValue, newValue in
            print("🎯 ExploreView: focusedItemID changed from \(oldValue ?? "nil") to \(newValue ?? "nil")")
            
            // Determine navigation direction based on index changes
            if let oldValue = oldValue, let newValue = newValue,
               let oldIndex = exploreItems.firstIndex(where: { $0.id == oldValue }),
               let newIndex = exploreItems.firstIndex(where: { $0.id == newValue }) {
                
                if newIndex > oldIndex {
                    navigationDirection = .forward
                } else if newIndex < oldIndex {
                    navigationDirection = .backward
                } else {
                    navigationDirection = .none
                }
            } else {
                navigationDirection = .none
            }
            
            if let newValue = newValue, let item = exploreItems.first(where: { $0.id == newValue }) {
                print("🎯 ExploreView: Above-the-fold should update to: \(item.primaryTitle), direction: \(navigationDirection)")
            }
            
            previousFocusedItemID = oldValue
        }
    }
    
    private func loadExploreData() {
        guard authService.isAuthenticated else {
            errorMessage = "Not authenticated. Please check your credentials."
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                let result = try await exploreService.fetchExploreData()
                await MainActor.run {
                    self.assets = result
                    self.exploreItems = result.map { ExploreAsset(asset: $0) }
                    self.isLoading = false
                    self.randomizeFirstRowItems()
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }
    
    //    private func calculateShowcaseHeight() -> CGFloat {
    //        let screenHeight = UIScreen.main.bounds.height
    //        let screenWidth = UIScreen.main.bounds.width
    //
    //        // Detect 4K vs 1080p based on screen dimensions
    //        if screenHeight >= 2160 || screenWidth >= 3840 {
    //            // 4K Apple TV
    //            let height: CGFloat = 1600
    //            showcaseHeight = height
    //            return height
    //        } else {
    //            // 1080p Apple TV
    //            let height: CGFloat = 800
    //            showcaseHeight = height
    //            return height
    //        }
    //    }
    
    private func randomizeFirstRowItems() {
        let columnsCount = ExploreGridMetrics.columnCount
        if exploreItems.count > columnsCount {
            randomizedFirstRowItems = Array(exploreItems.shuffled().prefix(columnsCount))
        } else {
            randomizedFirstRowItems = exploreItems
        }
        print("🎯 ExploreView: Randomized first row items: \(randomizedFirstRowItems.map { $0.primaryTitle })")
    }
    
    private func createStatsService() -> StatsService {
        let networkService = NetworkService(userManager: userManager)
        let exploreService = ExploreService(networkService: networkService)
        let peopleService = PeopleService(networkService: networkService)
        return StatsService(exploreService: exploreService, peopleService: peopleService, networkService: networkService)
    }
    
}

// MARK: - First Row Component
struct ExploreFirstRow: View {
    let exploreItems: [ExploreAsset]
    let assetService: AssetService
    let shouldLoadImage: Bool
    @Binding var focusedItemID: String?
    let onItemSelected: (ExploreAsset) -> Void
    
    @FocusState private var localFocusedItem: String?
    
    var body: some View {
        HStack(alignment: .top, spacing: ExploreGridMetrics.spacing) {
            Spacer()
            ForEach(exploreItems) { item in
                FirstRowItem(
                    item: item,
                    assetService: assetService,
                    shouldLoadImage: shouldLoadImage,
                    onItemSelected: onItemSelected
                )
                .focused($localFocusedItem, equals: item.id)
            }
            Spacer()
        }
        .focusSection()
        .onChange(of: localFocusedItem) { oldValue, newValue in
            print("🎯 ExploreFirstRow: Focus changed from \(oldValue ?? "nil") to \(newValue ?? "nil")")
            if let newValue = newValue {
                focusedItemID = newValue
                if let item = exploreItems.first(where: { $0.id == newValue }) {
                    print("🎯 ExploreFirstRow: Focus gained - \(item.primaryTitle)")
                }
            }
        }
        .onAppear {
            print("🎯 ExploreFirstRow: onAppear - items count: \(exploreItems.count)")
            // Let user naturally focus on items instead of auto-focusing
        }
    }
}

// MARK: - First Row Item (No bottom text)
struct FirstRowItem: View {
    let item: ExploreAsset
    let assetService: AssetService
    let shouldLoadImage: Bool
    let onItemSelected: (ExploreAsset) -> Void

    private let cardSize = CGSize(width: 380, height: 260)
    
    var body: some View {
        Button(action: {
            onItemSelected(item)
        }) {
            ExploreCard(
                item: item,
                assetService: assetService,
                cardSize: cardSize,
                shouldLoadImage: shouldLoadImage
            )
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .buttonStyle(.card)
        .padding(.top, 100)
        .onAppear {
            print("🎯 FirstRowItem (\(item.primaryTitle)): onAppear")
        }
    }
}

private struct ExploreCard: View {
    let item: ExploreAsset
    let assetService: AssetService
    let cardSize: CGSize
    let shouldLoadImage: Bool
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.gray.opacity(0.35)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: cardSize.width, height: cardSize.height)
                    .clipped()
            } else {
                Image(systemName: item.iconName)
                    .font(.system(size: 38))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: cardSize.width, height: cardSize.height)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text((item.primaryTitle.isEmpty ? "Unknown City" : item.primaryTitle).uppercased())
                    .font(.system(size: 38, weight: .heavy).width(.condensed))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let subtitle = item.secondaryTitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 20, weight: .semibold))
                        .lineLimit(1)
                }
                HStack(alignment: .bottom) {
                    Text(ExploreMetadataFormatter.createdDate(for: item))
                        .font(.system(size: 20, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if item.asset.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 20, weight: .bold))
                    }
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
            .padding(18)
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .task(id: "\(item.id)-\(shouldLoadImage)") {
            guard shouldLoadImage, image == nil else { return }
            image = try? await assetService.loadImage(assetId: item.asset.id, size: "thumbnail")
        }
    }
}

// MARK: - Remaining Grid Component
struct ExploreRemainingGrid: View {
    let exploreItems: [ExploreAsset]
    let assetService: AssetService
    let shouldLoadImage: Bool
    @Binding var focusedItemID: String?
    let onItemSelected: (ExploreAsset) -> Void
    
    private let columns = ExploreGridMetrics.columns
    private let spacing = ExploreGridMetrics.spacing
    
    var body: some View {
        LazyVStack(spacing: 20) {
            LazyVGrid(columns: columns, spacing: spacing) {
                ForEach(exploreItems) { item in
                    FocusableGridItem(
                        item: item,
                        assetService: assetService,
                        shouldLoadImage: shouldLoadImage,
                        isCurrentlyFocused: focusedItemID == item.id,
                        onFocusChange: { isFocused in
                            print("🎯 RemainingGrid: Focus change for \(item.primaryTitle) - isFocused: \(isFocused)")
                            if isFocused {
                                focusedItemID = item.id
                            }
                        },
                        onItemSelected: onItemSelected
                    )
                }
            }
        }
        // .background(Color.black.opacity(0.3))
    }
}

// MARK: - Custom Focus-Aware Grid
struct ExploreCustomGrid: View {
    let exploreItems: [ExploreAsset]
    let assetService: AssetService
    @Binding var focusedItemID: String?
    let onItemSelected: (ExploreAsset) -> Void
    
    private let columns = ExploreGridMetrics.columns
    private let spacing = ExploreGridMetrics.spacing
    
    var body: some View {
        LazyVStack(spacing: 20) {
            LazyVGrid(columns: columns, spacing: spacing) {
                ForEach(exploreItems) { item in
                    FocusableGridItem(
                        item: item,
                        assetService: assetService,
                        isCurrentlyFocused: focusedItemID == item.id,
                        onFocusChange: { isFocused in
                            print("🎯 FocusableGridItem: Focus change for \(item.primaryTitle) - isFocused: \(isFocused)")
                            if isFocused {
                                print("🎯 FocusableGridItem: Setting focusedItemID to: \(item.id)")
                                focusedItemID = item.id
                            }
                        },
                        onItemSelected: onItemSelected
                    )
                }
            }
        }
        .onAppear {
            // Set initial focus to first item if no focus is set
            print("🎯 ExploreCustomGrid: onAppear - exploreItems count: \(exploreItems.count)")
            if focusedItemID == nil && !exploreItems.isEmpty {
                let firstItemID = exploreItems.first?.id
                print("🎯 ExploreCustomGrid: Setting initial focus to: \(firstItemID ?? "nil")")
                focusedItemID = firstItemID
            } else {
                print("🎯 ExploreCustomGrid: Focus already set to: \(focusedItemID ?? "nil")")
            }
        }
    }
}

// MARK: - Focusable Grid Item
struct FocusableGridItem: View {
    let item: ExploreAsset
    let assetService: AssetService
    var shouldLoadImage = true
    let isCurrentlyFocused: Bool
    let onFocusChange: (Bool) -> Void
    let onItemSelected: (ExploreAsset) -> Void
    
    @Environment(\.isFocused) private var isFocused: Bool
    private let cardSize = CGSize(width: 380, height: 260)
    
    var body: some View {
        Button(action: {
            onItemSelected(item)
        }) {
            ExploreCard(
                item: item,
                assetService: assetService,
                cardSize: cardSize,
                shouldLoadImage: shouldLoadImage
            )
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .buttonStyle(.card)
        .onChange(of: isFocused) { _, newValue in
            print("🎯 FocusableGridItem (\(item.primaryTitle)): isFocused changed from environment - newValue: \(newValue)")
            onFocusChange(newValue)
        }
        .onAppear {
            print("🎯 FocusableGridItem (\(item.primaryTitle)): onAppear - initial isFocused: \(isFocused)")
        }
    }
}

private enum ExploreMetadataFormatter {
    static func createdDate(for item: ExploreAsset) -> String {
        DateFormatter.formatSpecificISO8601(item.asset.fileCreatedAt, includeTime: false)
    }
}

// MARK: - Background Image View
// MARK: - Fold Snapping Scroll Behavior
struct FoldSnappingScrollTargetBehavior: ScrollTargetBehavior {
    var aboveFold: Bool
    var showcaseHeight: CGFloat
    
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let firstRowHeight = 300.00 + 100 // item + padding
        let secondRowStart = showcaseHeight + firstRowHeight + 100
        
        // Only apply snapping if we're scrolling beyond the first row
        guard target.rect.minY > firstRowHeight else {
            // Allow normal scrolling in the first row area
            return
        }
        
        // Check if we're in the second row area where snapping should occur
        if target.rect.minY > secondRowStart * 0.5 && target.rect.minY < secondRowStart * 1.5 {
            if target.rect.minY > secondRowStart {
                // Snap to show the second row fully (align at top of screen)
                target.rect.origin.y = secondRowStart
            } else {
                // Snap back to show first row (showcase + first row visible)
                target.rect.origin.y = 0
            }
        }
        
        // For scrolling far down, allow normal behavior
        if target.rect.minY > secondRowStart * 1.5 {
            return
        }
        
        // For scrolling back up from deep in content
        if !aboveFold && target.rect.minY < showcaseHeight * 0.6 {
            target.rect.origin.y = 0
        }
    }
}

private enum ExploreGridMetrics {
    static let columnCount = 4
    static let spacing: CGFloat = 50
    static let columns = Array(
        repeating: GridItem(.fixed(400), spacing: 20),
        count: columnCount
    )
}
