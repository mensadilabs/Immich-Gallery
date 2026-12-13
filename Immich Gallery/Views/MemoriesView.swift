import SwiftUI

struct MemoriesView: View {
    let networkService: NetworkService
    let assetService: AssetService

    @State private var memories: [ImmichMemory] = []
    @State private var savedMemories: [ImmichMemory] = []
    @State private var isLoading = false
    @State private var hasLoaded = false
    @State private var loadedDateKey: String?
    @State private var errorMessage: String?
    @State private var selectedMemory: ImmichMemory?
    @State private var focusedMemoryID: String?
    @State private var isBackgroundBlurred = false
    @State private var isScrolling = false

    private var focusedMemory: ImmichMemory? {
        (memories + savedMemories).first { $0.id == focusedMemoryID } ?? memories.first ?? savedMemories.first
    }

    var body: some View {
        ZStack {
            GeometryReader { geometry in
                BackgroundImageView(
                    selectedItem: focusedMemory?.coverAsset.map { ExploreAsset(asset: $0) },
                    assetService: assetService,
                    navigationDirection: .none,
                    searchLocationAlternatives: false,
                    portraitCompanionAssets: focusedMemory?.assets ?? [],
                    selectionID: focusedMemory?.id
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

            if isLoading {
                ProgressView("Loading memories...").scaleEffect(1.5)
            } else if let errorMessage {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 60)).foregroundStyle(.orange)
                    Text("Could Not Load Memories").font(.title.bold())
                    Text(errorMessage).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Retry") { loadMemories() }.buttonStyle(.borderedProminent)
                }
                .padding(60)
            } else if memories.isEmpty && savedMemories.isEmpty {
                ReloadableEmptyStateView(
                    icon: "sparkles.rectangle.stack", title: "No Memories Found",
                    message: "Today's memories and saved memories will appear here", onReload: loadMemories
                )
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        showcase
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
                        .padding(.bottom, 80)
                    }
                }
                .onScrollPhaseChange { _, phase, context in
                    isScrolling = ThumbnailScrollLoadingPolicy.shouldPauseLoading(during: phase, velocity: context.velocity)
                }
            }
        }
        .fullScreenCover(item: $selectedMemory) { memory in
            SlideshowView(memoryAssets: memory.assets, sourceTitle: memory.title)
        }
        .onAppear {
            if (!hasLoaded || loadedDateKey != MemoryService.todayQuery()) && !isLoading { loadMemories() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if loadedDateKey != MemoryService.todayQuery() && !isLoading { loadMemories() }
        }
    }

    private var showcase: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .topLeading) { length, _ in length * 0.6 }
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
