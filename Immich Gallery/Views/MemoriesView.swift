import SwiftUI

struct MemoriesView: View {
    let networkService: NetworkService
    let assetService: AssetService
    let authService: AuthenticationService

    @State private var memories: [ImmichMemory] = []
    @State private var savedMemories: [ImmichMemory] = []
    @State private var localMemories: [LocalMemory] = []
    @State private var localMemoryError: String?
    @State private var isLoadingLocalMemories = false
    @State private var localMemoryTask: Task<Void, Never>?
    @State private var selectedLocalMemory: LocalMemory?
    @State private var isLoading = false
    @State private var hasLoaded = false
    @State private var loadedDateKey: String?
    @State private var errorMessage: String?
    @State private var selectedMemory: ImmichMemory?
    @State private var showingYearReview = false
    @State private var yearReviewCardPhotos: [ImmichAsset] = []
    @State private var focusedMemoryID: String?
    @State private var isBackgroundBlurred = false
    @State private var isScrolling = false
    @FocusState private var isYearReviewFocused: Bool

    private var focusedMemory: ImmichMemory? {
        (memories + savedMemories).first { $0.id == focusedMemoryID } ?? memories.first ?? savedMemories.first
    }

    private var focusedLocalMemory: LocalMemory? {
        localMemories.first { $0.id == focusedMemoryID }
    }

    var body: some View {
        ZStack {
            ShowcaseBackground(
                selectedItem: (focusedLocalMemory?.coverAsset ?? focusedMemory?.coverAsset).map { ExploreAsset(asset: $0) },
                assetService: assetService,
                isBlurred: isBackgroundBlurred,
                searchLocationAlternatives: false,
                portraitCompanionAssets: focusedLocalMemory?.assets ?? focusedMemory?.assets ?? [],
                selectionID: focusedLocalMemory?.id ?? focusedMemory?.id
            )

            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    showcase
                    yearReviewRow
                    if isLoading {
                        ProgressView("Loading memories...").padding(.horizontal, 80).padding(.top, 40)
                    } else if let errorMessage {
                        HStack(spacing: 24) {
                            Text("Could not load memories: \(errorMessage)").font(.title3)
                            Button("Retry") { loadMemories() }.buttonStyle(SettingsActionButtonStyle())
                        }.padding(.horizontal, 80).padding(.top, 40)
                    }
                    localMemoriesRow
                    if !isLoading && errorMessage == nil {
                        serverMemoriesRows
                    }
                    Color.clear.frame(height: 80)
                }
            }
            .onScrollPhaseChange { _, phase, context in
                isScrolling = ThumbnailScrollLoadingPolicy.shouldPauseLoading(during: phase, velocity: context.velocity)
            }
        }
        .toolbar(.visible, for: .tabBar)
        .fullScreenCover(isPresented: $showingYearReview) {
            YearReviewView(assetService: assetService, authService: authService)
        }
        .fullScreenCover(item: $selectedMemory) { memory in
            SlideshowView(memoryAssets: memory.assets, sourceTitle: memory.title)
        }
        .fullScreenCover(item: $selectedLocalMemory) { memory in
            SlideshowView(memoryAssets: memory.assets, sourceTitle: memory.title)
        }
        .onAppear {
            if (!hasLoaded || loadedDateKey != MemoryService.todayQuery()) && !isLoading { loadMemories() }
        }
        .task {
            guard yearReviewCardPhotos.isEmpty else { return }
            let options = RandomAssetSearchOptions(assetType: .image, isAllPhotos: true, limit: 6)
            if let result = try? await assetService.fetchRandomAssets(options: options), !Task.isCancelled {
                yearReviewCardPhotos = YearReviewBuilder.collagePhotos(from: result.assets, limit: 6)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if loadedDateKey != MemoryService.todayQuery() && !isLoading { loadMemories() }
        }
    }

    private var serverMemoriesRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("On This Day").font(.system(size: 36, weight: .semibold)).padding(.horizontal, 80)
                if memories.isEmpty {
                    Text("No memories for today.")
                        .font(.title3).foregroundStyle(.secondary)
                        .padding(.horizontal, 80)
                        .padding(.vertical, 25)
                } else {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 32) {
                            ForEach(memories) { memory in
                                MemoryCard(memory: memory, assetService: assetService,
                                           size: CGSize(width: 380, height: 260),
                                           showsYearsAgo: true,
                                           shouldLoadImage: !isScrolling,
                                           onFocus: { focusedMemoryID = memory.id },
                                           onSelect: { selectedMemory = memory })
                            }
                        }
                        .padding(.horizontal, 80)
                        .padding(.top, 8)
                        .padding(.bottom, 18)
                    }
                    .focusSection()
                }
            }
            .padding(.top, 44)

            VStack(alignment: .leading, spacing: 4) {
                Text("Favorite Memories").font(.system(size: 36, weight: .semibold)).padding(.horizontal, 80)
                if savedMemories.isEmpty {
                    Text("Save memories in Immich to see them here.")
                        .font(.title3).foregroundStyle(.secondary)
                        .padding(.horizontal, 80)
                        .padding(.vertical, 25)
                } else {
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 50) {
                            ForEach(savedMemories) { memory in
                                MemoryCard(memory: memory, assetService: assetService,
                                           size: CGSize(width: 800, height: 450),
                                           shouldLoadImage: !isScrolling,
                                           onFocus: { focusedMemoryID = memory.id },
                                           onSelect: { selectedMemory = memory })
                            }
                        }
                        .padding(.horizontal, 80)
                        .padding(.top, 8)
                        .padding(.bottom, 30)
                    }
                    .focusSection()
                }
            }
            .padding(.top, 38)
        }
    }

    private var yearReviewRow: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your Year").font(.system(size: 36, weight: .semibold))
            Button { focusedMemoryID = nil; showingYearReview = true } label: {
                ZStack(alignment: .bottomLeading) {
                    Color(red: 0.12, green: 0.18, blue: 0.16)
                    HStack(spacing: 3) {
                        ForEach(yearReviewCardPhotos) { asset in
                            YearReviewCardPhoto(asset: asset, assetService: assetService)
                        }
                    }
                    .frame(width: 560, height: 260)
                    .clipped()
                    LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0.85)],
                                   startPoint: .top, endPoint: .bottom)
                    Rectangle()
                        .fill(Color(red: 0.71, green: 0.61, blue: 0.43))
                        .frame(width: 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(YearReviewBuilder.reviewCalendar().component(.year, from: Date()).formatted(.number.grouping(.never))) SO FAR")
                            .font(.system(size: 23, weight: .bold)).tracking(3)
                        Text("Your Year in Review").font(.system(size: 38, weight: .bold))
                        Text("A little story, made from your memories")
                            .font(.system(size: 22, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(28)
                }
                .foregroundStyle(.white)
                .frame(width: 560, height: 260)
            }
            .frame(width: 560, height: 260)
            .buttonStyle(.card)
            .accessibilityIdentifier("yearReviewCard")
            .onChange(of: isYearReviewFocused) { _, focused in if focused { focusedMemoryID = nil } }
            .focused($isYearReviewFocused)
        }
        .padding(.horizontal, 80)
        .padding(.top, 36)
        // Span the viewport so entering from any tab-bar position reaches this
        // first section instead of a horizontally aligned card farther down.
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusSection()
    }

    private var localMemoriesRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Recent Moments · Experiment")
                .font(.system(size: 36, weight: .semibold)).padding(.horizontal, 80)
            if isLoadingLocalMemories {
                ProgressView("Finding moments from the last month…")
                    .padding(.horizontal, 80).padding(.vertical, 25)
            } else if let localMemoryError {
                Text("Could not find recent moments: \(localMemoryError)")
                    .font(.title3).foregroundStyle(.secondary).padding(.horizontal, 80).padding(.vertical, 25)
            } else if localMemories.isEmpty {
                Text("No moments with five photos of the same person were found in the last month.")
                    .font(.title3).foregroundStyle(.secondary).padding(.horizontal, 80).padding(.vertical, 25)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 32) {
                        ForEach(localMemories) { memory in
                            LocalMemoryCard(memory: memory, assetService: assetService,
                                            shouldLoadImage: !isScrolling,
                                            onFocus: { focusedMemoryID = memory.id },
                                            onSelect: { selectedLocalMemory = memory })
                        }
                    }
                    .padding(.horizontal, 80).padding(.top, 8).padding(.bottom, 18)
                }
                .focusSection()
            }
        }
        .padding(.top, 44)
    }

    private var showcase: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .topLeading) { length, _ in length * 0.35 }
            .onScrollVisibilityChange { isVisible in
                withAnimation(.easeInOut(duration: 0.35)) {
                    isBackgroundBlurred = !isVisible
                }
            }
            .allowsHitTesting(false)
    }

    private func loadMemories() {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        let dateKey = MemoryService.todayQuery()
        localMemoryTask?.cancel()
        isLoadingLocalMemories = true
        localMemoryError = nil
        localMemoryTask = Task {
            do {
                let result = try await LocalMemoryService(assetService: assetService).fetch()
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    localMemories = result
                    isLoadingLocalMemories = false
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    localMemoryError = error.localizedDescription
                    isLoadingLocalMemories = false
                }
            }
        }
        Task {
            do {
                let service = MemoryService(networkService: networkService)
                async let today = service.fetchTodayMemories(query: dateKey)
                async let saved = service.fetchSavedMemories()
                let (todayResult, savedResult) = try await (today, saved)
                await MainActor.run {
                    memories = todayResult
                    savedMemories = savedResult
                    loadedDateKey = dateKey
                    hasLoaded = true
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                }
            }
        }
    }
}

private struct YearReviewCardPhoto: View {
    let asset: ImmichAsset
    let assetService: AssetService
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white.opacity(0.08)
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }
            }
        }
        .task(id: asset.id) {
            await ThumbnailLoadGate.shared.acquire()
            if !Task.isCancelled {
                let loaded = try? await assetService.loadImage(assetId: asset.id, size: "thumbnail")
                if !Task.isCancelled { image = loaded }
            }
            await ThumbnailLoadGate.shared.release()
        }
    }
}

private struct LocalMemoryCard: View {
    let memory: LocalMemory
    let assetService: AssetService
    let shouldLoadImage: Bool
    let onFocus: () -> Void
    let onSelect: () -> Void
    @FocusState private var isFocused: Bool
    @State private var image: UIImage?
    private let size = CGSize(width: 560, height: 315)

    var body: some View {
        Button(action: onSelect) {
            ZStack(alignment: .bottomLeading) {
                Color.gray.opacity(0.35)
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: size.width, height: size.height).clipped()
                }
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    Text(memory.title).font(.system(size: 30, weight: .bold)).lineLimit(2)
                    Text("\(memory.subtitle) · \(memory.assets.count) photos")
                        .font(.system(size: 23, weight: .medium))
                }
                .foregroundStyle(.white).shadow(radius: 4).padding(22)
            }
            .frame(width: size.width, height: size.height)
        }
        .frame(width: size.width, height: size.height)
        .buttonStyle(.card)
        .focused($isFocused)
        .onChange(of: isFocused) { _, focused in if focused { onFocus() } }
        .task(id: "\(memory.id)-\(shouldLoadImage)") {
            guard shouldLoadImage, image == nil, let cover = memory.coverAsset else { return }
            image = try? await assetService.loadImage(assetId: cover.id, size: "preview")
        }
        .accessibilityLabel("\(memory.title), \(memory.subtitle), \(memory.assets.count) photos")
    }
}

private struct MemoryCard: View {
    let memory: ImmichMemory
    let assetService: AssetService
    let size: CGSize
    var showsYearsAgo = false
    let shouldLoadImage: Bool
    let onFocus: () -> Void
    let onSelect: () -> Void
    @FocusState private var isFocused: Bool
    @State private var image: UIImage?

    private var cardTitle: String { showsYearsAgo ? memory.yearsAgoTitle() : memory.title }
    private var cardSubtitle: String? { showsYearsAgo ? nil : memory.subtitle }

    var body: some View {
        Button(action: onSelect) {
            ZStack(alignment: .bottomLeading) {
                Color.gray.opacity(0.35)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                } else {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 38))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: size.width, height: size.height)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(cardTitle)
                        .font(.custom("DancingScript-Bold", size: 38))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let subtitle = cardSubtitle {
                        Text(subtitle)
                            .font(.custom("DancingScript-Bold", size: size.width > 500 ? 25 : 20))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                .padding(size.width > 500 ? 24 : 18)
            }
            .frame(width: size.width, height: size.height)
        }
        .frame(width: size.width, height: size.height)
        .buttonStyle(.card)
        .focused($isFocused)
        .onChange(of: isFocused) { _, focused in if focused { onFocus() } }
        .task(id: "\(memory.id)-\(shouldLoadImage)") {
            guard shouldLoadImage, image == nil, let cover = memory.coverAsset else { return }
            image = try? await assetService.loadImage(assetId: cover.id, size: "preview")
        }
        .accessibilityLabel([cardTitle, cardSubtitle, memory.isSaved ? "saved" : nil].compactMap { $0 }.joined(separator: ", "))
    }
}
