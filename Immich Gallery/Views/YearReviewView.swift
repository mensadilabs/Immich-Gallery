import SwiftUI

private struct ReviewScene: Identifiable {
    let id: String
    let eyebrow: String
    let title: String
    let detail: String
    let symbol: String
    var images: [ImmichAsset]
    var count: Int? = nil
    var suffix: String = ""
    var monthlyCounts: [Int]? = nil
    var monthlyPhotos: [ImmichAsset?]? = nil
    var photoVideoCounts: (photos: Int, videos: Int)? = nil
    var busiestPerson: YearReviewPerson? = nil
    var places: [YearReviewPlace]? = nil
    var countryNames: [String] = []
    var stateNames: [String] = []
    var isPhotoPile = false
    var isFavoritesWall = false
    var isYearSoFarReveal = false
    var summary: YearReview? = nil
}

struct YearReviewView: View {
    let assetService: AssetService
    let authService: AuthenticationService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    @State private var review: YearReview?
    @State private var errorMessage: String?
    @State private var loadingCount = 0
    @State private var loadID = UUID()
    @State private var sceneIndex = 0
    @State private var isPlaying = true
    @State private var animationCycle = 0
    @State private var showingFavorites = false
    @State private var reviewScenes: [ReviewScene] = []
    @FocusState private var playbackFocused: Bool
    @FocusState private var sceneActionFocused: Bool
    @State private var wasIdleTimerDisabled = false
    @State private var hasStarted = false

    private func makeScenes(for review: YearReview) -> [ReviewScene] {
        let year = String(review.year)
        var result = [
            ReviewScene(
                id: "intro", eyebrow: "YOUR YEAR IN REVIEW", title: "\(year) so far",
                detail: "A little story, made from your memories.", symbol: "sparkles",
                images: review.introPhotos, isYearSoFarReveal: true),
            ReviewScene(
                id: "total", eyebrow: "EVERY PICTURE TELLS A STORY", title: "moments captured",
                detail: "", symbol: "camera.fill", images: review.pilePhotos, count: review.total,
                photoVideoCounts: (review.photoCount, review.videoCount), isPhotoPile: true),
            ReviewScene(
                id: "favorites", eyebrow: "THE ONES YOU LOVED", title: "favorites",
                detail: review.favorites.isEmpty
                    ? "Your favorites will find a home here." : "The moments you marked with a heart.",
                symbol: "heart.fill", images: review.favorites,
                count: review.favorites.count, isFavoritesWall: true),
        ]
        if let person = review.topPerson {
            result.append(
                ReviewScene(
                    id: "star", eyebrow: "YOUR STAR OF THE YEAR", title: person.name,
                    detail: "The person appearing in the most photos.", symbol: "star.fill",
                    images: person.photos.shuffled(), count: person.photoCount, suffix: " photos"))
        }
        if let person = review.mostDaysPerson {
            result.append(
                ReviewScene(
                    id: "days", eyebrow: "SO MANY DAYS TO REMEMBER", title: person.name,
                    detail: "So many moments, side by side.",
                    symbol: "person.2.fill", images: person.photos.shuffled(), count: person.dayCount, suffix: " days"))
        }
        if let date = review.busiestDay {
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(secondsFromGMT: 0)!
            let formatter = DateFormatter()
            formatter.dateStyle = .full
            formatter.locale = locale
            formatter.calendar = utc
            formatter.timeZone = utc.timeZone
            let label = formatter.string(from: date)
            let busyImages = (review.busiestDayPerson?.photos ?? []) + review.busiestDayPhotos
            result.append(
                ReviewScene(
                    id: "busy", eyebrow: "YOUR BUSIEST DAY", title: label,
                    detail: "Your busiest day for photos and videos.", symbol: "calendar", images: busyImages,
                    count: review.busiestDayCount, suffix: " moments", busiestPerson: review.busiestDayPerson))
        }
        if !review.places.isEmpty {
            result.append(
                ReviewScene(
                    id: "places", eyebrow: "PLACES IN YOUR PHOTOS", title: "Cities in your story",
                    detail: "Based on location metadata in your photos and videos.", symbol: "mappin.and.ellipse",
                    images: review.places.compactMap { $0.assets.first }, count: review.placeCount,
                    places: review.places, countryNames: review.countryNames, stateNames: review.stateNames))
        }
        result.append(
            ReviewScene(
                id: "months", eyebrow: "MONTH BY MONTH", title: "A year in moments",
                detail: "A glimpse of the moments that made your year.", symbol: "chart.bar.fill",
                images: review.monthlyHighlights, monthlyCounts: review.monthlyCounts,
                monthlyPhotos: review.monthlyPhotoHighlights))
        result.append(
            ReviewScene(
                id: "summary", eyebrow: "THE STORY SO FAR", title: "\(year) in review",
                detail: "", symbol: "photo.stack",
                images: review.closingPhotos, summary: review))
        var usedPhotoIDs = Set<String>()
        for index in result.indices {
            if result[index].isPhotoPile || result[index].isYearSoFarReveal {
                // Decorative walls should not exhaust the pool for later scenes.
                var excluded = Set<String>()
                let limit = result[index].isYearSoFarReveal ? 100 : 50
                result[index].images = YearReviewBuilder.scenePhotos(from: result[index].images, excluding: &excluded, limit: limit)
            } else if result[index].summary != nil {
                // Preserve the favorites-first selection, even if it appeared earlier.
                continue
            } else if result[index].isFavoritesWall {
                // Keep the complete favorites collection, in order, for the scrolling wall.
                continue
            } else {
                result[index].images = YearReviewBuilder.scenePhotos(from: result[index].images, excluding: &usedPhotoIDs)
            }
        }
        return result
    }

    private var scenes: [ReviewScene] { reviewScenes }
    private var hasSceneAction: Bool {
        guard scenes.indices.contains(sceneIndex) else { return false }
        return (scenes[sceneIndex].id == "favorites" && !(review?.favorites.isEmpty ?? true))
            || sceneIndex == scenes.count - 1
    }

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.13, blue: 0.12).ignoresSafeArea()
            if let errorMessage {
                VStack(spacing: 26) {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 65)).foregroundStyle(
                        .orange)
                    Text("Could Not Create Your Review").font(.largeTitle.bold())
                    Text(errorMessage).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(
                        .center)
                    HStack {
                        Button("Try Again") {
                            self.errorMessage = nil
                            loadingCount = 0
                            loadID = UUID()
                        }
                        Button("Close") { dismiss() }
                    }.buttonStyle(SettingsActionButtonStyle())
                }.padding(80)
            } else if let review, review.total == 0 {
                VStack(spacing: 24) {
                    Image(systemName: "photo.stack").font(.system(size: 70)).foregroundStyle(.white.opacity(0.7))
                    Text("No moments yet this year").font(.largeTitle.bold())
                    Text("Photos and videos in your timeline will appear here.").font(.title3)
                        .foregroundStyle(.secondary)
                    Button("Close") { dismiss() }.buttonStyle(SettingsActionButtonStyle())
                }
            } else if !scenes.isEmpty {
                let scene = scenes[min(sceneIndex, scenes.count - 1)]
                ReviewSceneView(scene: scene, assetService: assetService)
                    .id("\(scene.id)-\(animationCycle)")
                    .transition(.opacity)
                // Like the full-screen slideshow, playback needs a focus target
                // to receive directional commands when no action button exists.
                Color.clear
                    .contentShape(Rectangle())
                    .focusable(!hasSceneAction && !showingFavorites)
                    .focused($playbackFocused)
                    .accessibilityLabel("Year in Review playback")
                    .accessibilityIdentifier("yearReviewPlayback")
                VStack {
                    HStack(spacing: 8) {
                        ForEach(scenes.indices, id: \.self) { index in
                            Capsule().fill(index <= sceneIndex ? Color.white : Color.white.opacity(0.25))
                                .frame(height: 5)
                        }
                    }
                    Spacer()
                    HStack(spacing: 24) {
                        Text(isPlaying ? "← →  Previous / Next    ⏯  Hold slide" : "← →  Previous / Next    ⏯  Resume")
                            .font(.system(size: 23, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8))
                            .shadow(color: .black.opacity(0.8), radius: 5)
                            .allowsHitTesting(false)
                        if scene.id == "favorites", let review, !review.favorites.isEmpty {
                            Button("View Favorites") {
                                isPlaying = false
                                showingFavorites = true
                            }
                            .focused($sceneActionFocused)
                        }
                        if sceneIndex == scenes.count - 1 {
                            Button("Watch Again") {
                                sceneIndex = 0
                                animationCycle += 1
                                isPlaying = true
                            }
                            .focused($sceneActionFocused)
                        }
                        Spacer()
                        Text("\(sceneIndex + 1) / \(scenes.count)")
                            .font(.system(size: 23, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                }
                .padding(.horizontal, 90).padding(.vertical, 65)
            } else {
                VStack(spacing: 24) {
                    ProgressView().scaleEffect(1.6)
                    Text("Creating your year in review…").font(.title2.bold())
                    Text("Checking \(loadingCount.formatted()) moments").font(.title3).foregroundStyle(
                        .secondary)
                    Button("Cancel") { dismiss() }.buttonStyle(SettingsActionButtonStyle())
                }
            }
        }
        .foregroundStyle(.white)
        .task(id: loadID) {
            do {
                let result = try await YearReviewService(assetService: assetService).fetch {
                    loadingCount = $0
                }
                guard !Task.isCancelled else { return }
                review = result
                reviewScenes = makeScenes(for: result)
                playbackFocused = !reviewScenes.isEmpty
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
        .task(id: "\(sceneIndex)-\(isPlaying)-\(showingFavorites)-\(review != nil)-\(scenePhase)") {
            guard !showingFavorites, !scenes.isEmpty, scenePhase == .active else { return }
            // A held slide keeps animating and restarts its visual sequence at
            // the end of each cycle; only automatic navigation is paused.
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(12)) } catch { return }
                guard !Task.isCancelled else { return }
                if !isPlaying {
                    animationCycle += 1
                } else if sceneIndex < scenes.count - 1 {
                    withAnimation(.easeInOut(duration: 0.7)) { sceneIndex += 1 }
                    return
                } else {
                    isPlaying = false
                    return
                }
            }
        }
        .onMoveCommand { direction in
            switch direction {
            case .left: moveScene(-1)
            case .right: moveScene(1)
            case .up, .down: break
            @unknown default: break
            }
        }
        .onPlayPauseCommand { if !scenes.isEmpty && !showingFavorites { isPlaying.toggle() } }
        .onChange(of: sceneIndex) { _, _ in
            updateSceneFocus()
        }
        .onExitCommand { dismiss() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                isPlaying = false
                UIApplication.shared.isIdleTimerDisabled = wasIdleTimerDisabled
            } else {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onAppear {
            if !hasStarted {
                wasIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
                hasStarted = true
            }
            UIApplication.shared.isIdleTimerDisabled = true
            NotificationCenter.default.post(
                name: NSNotification.Name(NotificationNames.pauseInactivityMonitoring), object: nil)
        }
        .onDisappear {
            guard !showingFavorites else { return }
            UIApplication.shared.isIdleTimerDisabled = wasIdleTimerDisabled
            NotificationCenter.default.post(
                name: NSNotification.Name(NotificationNames.resumeInactivityMonitoring), object: nil)
        }
        .fullScreenCover(
            isPresented: $showingFavorites,
            onDismiss: {
                UIApplication.shared.isIdleTimerDisabled = true
                NotificationCenter.default.post(
                    name: NSNotification.Name(NotificationNames.pauseInactivityMonitoring), object: nil)
                updateSceneFocus()
            }
        ) {
            if let review {
                YearReviewFavoritesView(
                    assets: review.favorites, assetService: assetService, authService: authService)
            }
        }
    }

    private func updateSceneFocus() {
        guard !scenes.isEmpty, !showingFavorites else { return }
        let targetIndex = sceneIndex
        playbackFocused = false
        sceneActionFocused = false
        // Wait until SwiftUI inserts the new scene's action button before
        // handing it focus; disabling the old target alone can leave no focus.
        Task { @MainActor in
            await Task.yield()
            guard sceneIndex == targetIndex, !showingFavorites else { return }
            if hasSceneAction {
                sceneActionFocused = true
            } else {
                playbackFocused = true
            }
        }
    }

    private func moveScene(_ offset: Int) {
        guard !scenes.isEmpty, !showingFavorites else { return }
        withAnimation(.easeInOut(duration: 0.5)) {
            sceneIndex = min(max(0, sceneIndex + offset), scenes.count - 1)
        }
    }
}

private struct ReviewSceneView: View {
    let scene: ReviewScene
    let assetService: AssetService
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                backgroundColor
                if scene.isFavoritesWall {
                    // Dancing Script has no heart glyph, so a soft outline supplies
                    // the handwritten motif without falling back to an emoji font.
                    ReviewSketchHeart()
                        .stroke(
                            Color(red: 0.87, green: 0.55, blue: 0.52).opacity(0.22),
                            style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
                        .frame(width: geometry.size.width * 0.43, height: geometry.size.height * 0.72)
                        .rotationEffect(.degrees(-11))
                        .position(x: geometry.size.width * 0.25, y: geometry.size.height * 0.5)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
                if scene.isYearSoFarReveal {
                    ReviewYearSoFarReveal(
                        assets: scene.images, assetService: assetService, appeared: appeared,
                        eyebrow: scene.eyebrow, title: scene.title, detail: scene.detail)
                } else {
                HStack(spacing: 60) {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack(spacing: 16) {
                            Rectangle().fill(accentColor).frame(width: 36, height: 4)
                            Text(scene.eyebrow)
                                .font(.system(size: 24, weight: .bold)).tracking(3)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        if let count = scene.count {
                            Text("\((appeared ? count : 0).formatted())\(scene.suffix)")
                                .font(.system(size: scene.suffix.isEmpty ? 110 : 64, weight: .bold))
                                .contentTransition(.numericText())
                                .foregroundStyle(.white)
                        }
                        Text(scene.title)
                            .font(titleFont)
                            .lineLimit(2).minimumScaleFactor(0.65)
                        if let summary = scene.summary {
                            summaryDetails(summary)
                        } else {
                            sceneDetails
                            if let counts = scene.monthlyCounts { monthlyChart(counts) }
                        }
                    }
                    .frame(width: geometry.size.width * 0.43, alignment: .leading)
                    .offset(y: appeared ? 0 : 20).opacity(appeared ? 1 : 0)
                    Group {
                        if let monthlyPhotos = scene.monthlyPhotos {
                            ReviewMonthlyPhotoGrid(photos: monthlyPhotos, assetService: assetService, appeared: appeared)
                        } else if scene.summary != nil {
                            ReviewMonthlyPhotoGrid(photos: scene.images.map(Optional.some), assetService: assetService, appeared: appeared)
                        } else if scene.isPhotoPile {
                            ReviewPhotoPile(assets: scene.images, assetService: assetService, appeared: appeared)
                        } else if scene.isFavoritesWall {
                            ReviewFavoritesWall(assets: scene.images, assetService: assetService, appeared: appeared)
                        } else {
                            ReviewPhotoCollage(assets: scene.images, assetService: assetService, appeared: appeared)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 100).padding(.vertical, 145)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2)) { appeared = true }
        }
    }

    @ViewBuilder
    private var sceneDetails: some View {
        if let counts = scene.photoVideoCounts {
            Text("\((appeared ? counts.photos : 0).formatted()) photos · \((appeared ? counts.videos : 0).formatted()) videos")
                .contentTransition(.numericText())
                .font(.system(size: 29, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
        } else if let places = scene.places {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(places.prefix(3).enumerated()), id: \.offset) { _, place in
                    Text("\(place.city) · \((appeared ? place.assetCount : 0).formatted()) moments")
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .contentTransition(.numericText())
                }
                if scene.countryNames.count > 1 {
                    Label("\(scene.countryNames.count.formatted()) countries", systemImage: "globe.americas.fill")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(accentColor.opacity(0.22), in: Capsule())
                        .padding(.top, 8)
                }
            }
            .font(.system(size: 28, weight: .medium))
        } else if let person = scene.busiestPerson {
            Text("\(person.name) appeared in \((appeared ? person.photoCount : 0).formatted()) of the day’s photos.")
                .contentTransition(.numericText())
                .font(.system(size: 29, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(scene.detail).font(.system(size: 29, weight: .medium))
                .foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var backgroundColor: Color {
        switch scene.id {
        case "favorites": return Color(red: 0.23, green: 0.15, blue: 0.14)
        case "star", "days": return Color(red: 0.12, green: 0.18, blue: 0.16)
        case "busy": return Color(red: 0.20, green: 0.18, blue: 0.14)
        case "places": return Color(red: 0.13, green: 0.18, blue: 0.20)
        case "summary": return Color(red: 0.18, green: 0.17, blue: 0.15)
        default: return Color(red: 0.10, green: 0.13, blue: 0.12)
        }
    }

    private var titleFont: Font {
        switch scene.id {
        case "favorites", "star", "days": return .custom("DancingScript-Bold", size: 82)
        case "months", "summary": return .custom("DancingScript-Bold", size: 80)
        default: return .system(size: scene.count == nil ? 76 : 58, weight: .bold)
        }
    }

    private var accentColor: Color {
        Color(red: 0.78, green: 0.68, blue: 0.50)
    }

    private func summaryDetails(_ review: YearReview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            summaryRow("Moments", "\((appeared ? review.total : 0).formatted()) total")
            summaryRow("Captured", "\((appeared ? review.photoCount : 0).formatted()) photos · \((appeared ? review.videoCount : 0).formatted()) videos")
            summaryRow("Favorites", (appeared ? review.favorites.count : 0).formatted())
            if !review.places.isEmpty {
                summaryRow("Cities in photos", (appeared ? review.placeCount : 0).formatted())
            }
            if let person = review.topPerson {
                summaryRow("Most photographed", "\(person.name) · \((appeared ? person.photoCount : 0).formatted()) photos")
            }
            if let person = review.mostDaysPerson {
                summaryRow("Most photo days", "\(person.name) · \((appeared ? person.dayCount : 0).formatted()) days")
            }
        }
        .padding(.top, 2)
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(label).foregroundStyle(.white.opacity(0.7))
                .frame(width: 240, alignment: .leading)
            Text(value).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .font(.system(size: 26))
    }

    private func monthlyChart(_ counts: [Int]) -> some View {
        let maxCount = max(counts.max() ?? 0, 1)
        var calendar = YearReviewBuilder.reviewCalendar()
        calendar.locale = locale
        let labels = calendar.shortMonthSymbols
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(counts.indices, id: \.self) { index in
                VStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(counts[index] == maxCount ? accentColor : Color.white.opacity(0.55))
                        .frame(height: appeared ? max(5, CGFloat(counts[index]) / CGFloat(maxCount) * 115) : 5)
                    Text(labels[index].prefix(1)).font(.system(size: 24, weight: .bold)).foregroundStyle(
                        .white.opacity(0.8))
                }.frame(maxWidth: .infinity)
            }
        }.frame(height: 150, alignment: .bottom).padding(.top, 12)
    }
}

/// A loose brush-like outline that complements the review's script lettering.
private struct ReviewSketchHeart: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        path.move(to: point(0.5, 0.89))
        path.addCurve(to: point(0.08, 0.31), control1: point(0.34, 0.78), control2: point(0.02, 0.57))
        path.addCurve(to: point(0.5, 0.25), control1: point(0.13, 0.02), control2: point(0.39, 0.03))
        path.addCurve(to: point(0.92, 0.30), control1: point(0.66, -0.02), control2: point(0.91, 0.06))
        path.addCurve(to: point(0.5, 0.89), control1: point(0.97, 0.56), control2: point(0.68, 0.79))
        return path
    }
}

private struct ReviewFavoritesWall: View {
    let assets: [ImmichAsset]
    let assetService: AssetService
    let appeared: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var elapsed = 0.0

    private let travelDuration = 6.5

    var body: some View {
        GeometryReader { geometry in
            let columns = 3
            let gap: CGFloat = 10
            let tileWidth = (geometry.size.width - gap * 2) / CGFloat(columns)
            let tileHeight = tileWidth * 0.76
            let stride = tileHeight + gap
            let rowCount = (assets.count + columns - 1) / columns
            let viewportHeight = geometry.size.height * 0.82
            let progress = reduceMotion ? 1 : min(elapsed / travelDuration, 1)
            // For large libraries, scroll a representative, evenly spaced sample
            // instead of racing through thousands of invisible rows.
            let wallRowCount = min(rowCount, 15)
            let wallHeight = max(0, CGFloat(wallRowCount) * stride - gap)
            let wallTravel = max(0, wallHeight - viewportHeight)
            let offset = wallTravel * progress
            let visibleStart = max(0, Int(floor(offset / stride)) - 1)
            let visibleEnd = min(wallRowCount, Int(ceil((offset + viewportHeight) / stride)) + 1)
            let visibleIndices = visibleStart < visibleEnd ? Array((visibleStart * columns)..<(visibleEnd * columns)) : []

            ZStack(alignment: .topLeading) {
                if assets.isEmpty {
                    Image(systemName: "heart")
                        .font(.system(size: 110)).foregroundStyle(.white.opacity(0.15))
                        .frame(width: geometry.size.width, height: viewportHeight)
                }
                ForEach(visibleIndices, id: \.self) { index in
                    let wallRow = index / columns
                    let sourceRow = wallRowCount <= 1 ? 0 : wallRow * (rowCount - 1) / (wallRowCount - 1)
                    let sourceIndex = sourceRow * columns + index % columns
                    if sourceIndex < assets.count {
                        ReviewPhoto(asset: assets[sourceIndex], assetService: assetService, size: "thumbnail")
                            .frame(width: tileWidth, height: tileHeight)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .offset(x: CGFloat(index % columns) * (tileWidth + gap),
                                    y: CGFloat(wallRow) * stride - offset)
                    }
                }
            }
            .frame(width: geometry.size.width, height: viewportHeight, alignment: .topLeading)
            .clipped()
            .frame(width: geometry.size.width, height: geometry.size.height)
            .opacity(appeared ? 1 : 0)
        }
        .task(id: "\(appeared)-\(reduceMotion)") {
            guard appeared, !reduceMotion, elapsed < travelDuration else { return }
            var lastTick = Date()
            while elapsed < travelDuration {
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                guard !Task.isCancelled else { return }
                let now = Date()
                elapsed = min(travelDuration, elapsed + max(0, now.timeIntervalSince(lastTick)))
                lastTick = now
            }
        }
    }
}

private struct ReviewYearSoFarReveal: View {
    let assets: [ImmichAsset]
    let assetService: AssetService
    let appeared: Bool
    let eyebrow: String
    let title: String
    let detail: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()

    var body: some View {
        GeometryReader { geometry in
            let photos = YearReviewBuilder.collagePhotos(from: assets, limit: 100)
            let columns = 5
            let gap: CGFloat = 10
            let width = (geometry.size.width - gap * 4) / 5
            let height = width * 0.65
            let stride = height + gap
            let rows = (photos.count + columns - 1) / columns
            let travel = max(0, CGFloat(rows) * stride - geometry.size.height)
            ZStack {
                SwiftUI.TimelineView(.animation(paused: reduceMotion || !appeared)) { timeline in
                    let elapsed = max(0, timeline.date.timeIntervalSince(startedAt))
                    let progress = reduceMotion ? 0 : min(elapsed / 12, 1)
                    let offset = travel * progress
                    // Preload two rows on either side without constructing all 100
                    // thumbnails on every display frame.
                    let firstRow = max(0, Int(floor(offset / stride)) - 2)
                    let lastRow = min(rows, Int(ceil((offset + geometry.size.height) / stride)) + 2)
                    let startIndex = min(photos.count, firstRow * columns)
                    let endIndex = min(photos.count, lastRow * columns)
                    ZStack(alignment: .topLeading) {
                        ForEach(startIndex..<max(startIndex, endIndex), id: \.self) { index in
                            let column = index % columns
                            let row = index / columns
                            ReviewPhoto(asset: photos[index], assetService: assetService, size: "thumbnail")
                                .frame(width: width, height: height)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                .position(x: CGFloat(column) * (width + gap) + width / 2,
                                          y: CGFloat(row) * stride + height / 2 - offset)
                        }
                    }
                }
                Color.black.opacity(0.38)
                    .allowsHitTesting(false)
                VStack(spacing: 18) {
                    Text(eyebrow).font(.system(size: 27, weight: .bold)).tracking(3)
                        .foregroundStyle(.white.opacity(0.85))
                    Text(title).font(.custom("DancingScript-Bold", size: 112))
                        .lineLimit(2).minimumScaleFactor(0.7)
                    Text(detail).font(.system(size: 31, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(0.85), radius: 14, y: 4)
                .offset(y: appeared ? 0 : 40)
                .opacity(appeared ? 1 : 0)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .onChange(of: appeared) { _, isVisible in
            if isVisible { startedAt = Date() }
        }
    }
}

private struct ReviewPhotoPile: View {
    let assets: [ImmichAsset]
    let assetService: AssetService
    let appeared: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleCount = 0

    var body: some View {
        GeometryReader { geometry in
            let photos = YearReviewBuilder.collagePhotos(from: assets, limit: 100)
            let columns = 10
            let rows = 5
            let cardWidth = min(geometry.size.width * 0.22, 165)
            let cardHeight = cardWidth * 0.76
            ZStack {
                if photos.isEmpty {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 125)).foregroundStyle(.white.opacity(0.15))
                }
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, asset in
                    let column = index % columns
                    let row = index / columns
                    let x = (CGFloat(column) / CGFloat(columns - 1) - 0.5) * (geometry.size.width - cardWidth * 1.12)
                    let y = (CGFloat(row) / CGFloat(rows - 1) - 0.5) * (geometry.size.height * 0.70 - cardHeight)
                    ReviewPhoto(asset: asset, assetService: assetService, size: "thumbnail")
                        .frame(width: cardWidth, height: cardHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .padding(4)
                        .background(Color(red: 0.9, green: 0.88, blue: 0.83))
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                        .rotationEffect(.degrees(Double((index * 37) % 17 - 8)))
                        .offset(x: x + CGFloat((index * 19) % 13 - 6), y: index < visibleCount ? y : y - 100)
                        .scaleEffect(index < visibleCount ? 1 : 1.15)
                        .opacity(index < visibleCount ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: visibleCount)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task(id: "\(appeared)-\(reduceMotion)") {
            guard appeared else { visibleCount = 0; return }
            let count = YearReviewBuilder.collagePhotos(from: assets, limit: 100).count
            if reduceMotion { visibleCount = count; return }
            guard visibleCount < count else { return }
            for index in visibleCount..<count {
                do {
                    // Begin as individual prints, then quickly build into a flurry.
                    let delay = 0.38 * pow(0.82, Double(index)) + 0.025
                    try await Task.sleep(for: .seconds(delay))
                } catch { return }
                guard !Task.isCancelled else { return }
                visibleCount = index + 1
            }
        }
    }
}

private struct ReviewPhotoCollage: View {
    let assets: [ImmichAsset]
    let assetService: AssetService
    let appeared: Bool

    var body: some View {
        GeometryReader { geometry in
            let photos = YearReviewBuilder.collagePhotos(from: assets)
            let gap: CGFloat = 12
            let width = geometry.size.width
            let height = geometry.size.height * 0.82
            let heroWidth = width * 0.49
            let sideWidth = (width - heroWidth - gap * 2) / 2
            let sideHeight = (height - gap) / 2
            HStack(spacing: gap) {
                if photos.isEmpty {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 125)).foregroundStyle(.white.opacity(0.15))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    photo(photos[0], width: photos.count == 1 ? width : heroWidth, height: height)
                    if photos.count > 1 {
                        VStack(spacing: gap) {
                            HStack(spacing: gap) {
                                photo(photos[1], width: photos.count == 2 ? sideWidth * 2 + gap : sideWidth, height: sideHeight)
                                if photos.count > 2 { photo(photos[2], width: sideWidth, height: sideHeight) }
                            }
                            if photos.count > 3 {
                                HStack(spacing: gap) {
                                    photo(photos[3], width: photos.count == 4 ? sideWidth * 2 + gap : sideWidth, height: sideHeight)
                                    if photos.count > 4 { photo(photos[4], width: sideWidth, height: sideHeight) }
                                }
                            } else {
                                Color.clear.frame(height: sideHeight)
                            }
                        }
                    }
                }
            }
            .frame(width: width, height: geometry.size.height)
            .offset(y: appeared ? 0 : 15).opacity(appeared ? 1 : 0)
        }
    }

    private func photo(_ asset: ImmichAsset, width: CGFloat, height: CGFloat) -> some View {
        ReviewPhoto(asset: asset, assetService: assetService)
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

private struct ReviewMonthlyPhotoGrid: View {
    let photos: [ImmichAsset?]
    let assetService: AssetService
    let appeared: Bool

    var body: some View {
        GeometryReader { geometry in
            let images = YearReviewBuilder.collagePhotos(from: photos.compactMap { $0 }, limit: 12)
            let width = geometry.size.width
            let height = geometry.size.height * 0.82
            // A loose, varied mosaic rather than empty month slots or a rigid calendar.
            let positions: [(CGFloat, CGFloat, CGFloat, CGFloat, Double)] = [
                (0.18, 0.28, 0.34, 0.46, -3), (0.51, 0.20, 0.27, 0.32, 2),
                (0.80, 0.27, 0.27, 0.43, -2), (0.22, 0.72, 0.30, 0.34, 2),
                (0.52, 0.67, 0.28, 0.49, -2), (0.82, 0.72, 0.28, 0.37, 3),
                (0.36, 0.46, 0.18, 0.23, 4), (0.67, 0.47, 0.19, 0.22, -4),
                (0.09, 0.51, 0.15, 0.21, -3), (0.94, 0.50, 0.14, 0.20, 3),
                (0.37, 0.91, 0.17, 0.17, -2), (0.68, 0.92, 0.17, 0.16, 2),
            ]
            ZStack(alignment: .topLeading) {
                if images.isEmpty {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 100)).foregroundStyle(.white.opacity(0.2))
                        .frame(width: width, height: height)
                }
                ForEach(Array(images.enumerated()), id: \.element.id) { index, asset in
                    let layout = positions[index]
                    ReviewPhoto(asset: asset, assetService: assetService, size: "thumbnail")
                        .frame(width: width * layout.2, height: height * layout.3)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                        .rotationEffect(.degrees(layout.4))
                        .position(x: width * layout.0, y: height * layout.1)
                }
            }
            .frame(width: width, height: height)
            .frame(height: geometry.size.height)
            .offset(y: appeared ? 0 : 15).opacity(appeared ? 1 : 0)
        }
    }
}

private struct ReviewPhoto: View {
    let asset: ImmichAsset
    let assetService: AssetService
    var fit = false
    var size = "preview"
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white.opacity(0.12)
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                } else {
                    Image(systemName: "photo").font(.system(size: 50)).foregroundStyle(.white.opacity(0.35))
                }
                if asset.type == .video {
                    Image(systemName: "play.circle.fill").font(.system(size: 54))
                        .foregroundStyle(.white).shadow(radius: 8)
                }
            }
        }
        .task(id: asset.id) {
            await ThumbnailLoadGate.shared.acquire()
            if !Task.isCancelled {
                let loaded = try? await assetService.loadImage(assetId: asset.id, size: size)
                if !Task.isCancelled { image = loaded }
            }
            await ThumbnailLoadGate.shared.release()
        }
    }
}

private struct YearReviewFavoritesView: View {
    let assets: [ImmichAsset]
    let assetService: AssetService
    let authService: AuthenticationService
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            AssetGridView(
                assetService: assetService, authService: authService,
                assetProvider: MemoryAssetProvider(assets: assets), albumId: nil, personId: nil,
                tagId: nil, city: nil, isFavorite: false, onAssetsLoaded: nil,
                allowsSlideshow: false, sourceTitle: "Your Favorites"
            )
            .navigationTitle("Your Favorites")
            .toolbar { Button("Done") { dismiss() }.buttonStyle(SettingsActionButtonStyle()) }
        }
        .onExitCommand { dismiss() }
    }
}
