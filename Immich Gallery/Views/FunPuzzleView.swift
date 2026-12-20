import SwiftUI
import UIKit

struct FunPuzzleView: View {
    @ObservedObject var assetService: AssetService
    @State private var pieces: [UIImage] = []
    @State private var positions: [Int] = []
    @State private var selectedPosition: Int?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var puzzleID = UUID()
    @State private var loadedPuzzleID: UUID?
    @State private var showingHint = false
    @State private var imageAspectRatio: CGFloat = 1
    @State private var photo: UIImage?
    @State private var photoAsset: ImmichAsset?
    @State private var showingCompletedImage = false
    @State private var showingDetails = false
    @State private var startedAt: Date?
    @State private var finishedSeconds: Int?
    @State private var moveCount = 0
    @State private var hintCount = 0
    @State private var completionTask: Task<Void, Never>?
    @State private var showingHelp = false
    @FocusState private var focusedPosition: Int?
    private let spacing: CGFloat = 8
    private var isSolved: Bool { positions.count == 9 && positions == Array(0..<9) }

    var body: some View {
        ZStack {
            SharedGradientBackground().ignoresSafeArea()
            if isLoading && pieces.isEmpty {
                ProgressView("Finding a photo…")
            } else if pieces.isEmpty, let errorMessage {
                VStack(spacing: 24) {
                    Text("Couldn't load a puzzle").font(.title2)
                    Text(errorMessage).font(.body).foregroundStyle(.secondary)
                    Button("Try Again") { puzzleID = UUID() }
                        .buttonStyle(.borderedProminent)
                }
            } else if pieces.count == 9 {
                GeometryReader { geometry in
                    let availableWidth = max(geometry.size.width - 160 - (showingDetails ? 570 : 0), 3)
                    let availableHeight = max(geometry.size.height - 125, 3)
                    let boardWidth = min(availableWidth, availableHeight * imageAspectRatio)
                    let boardHeight = boardWidth / imageAspectRatio
                    let tileSpacing: CGFloat = isSolved ? 0 : spacing
                    let tileWidth = max((boardWidth - tileSpacing * 2) / 3, 1)
                    let tileHeight = max((boardHeight - tileSpacing * 2) / 3, 1)

                    VStack(spacing: 20) {
                        HStack(spacing: 20) {
                            if isLoading {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            SwiftUI.TimelineView(.periodic(from: startedAt ?? .now, by: 1)) { context in
                                let seconds = finishedSeconds ?? startedAt.map { max(0, Int(context.date.timeIntervalSince($0))) } ?? 0
                                Text("\(formattedTime(seconds))  ·  \(moveCount) \(moveCount == 1 ? "move" : "moves")  ·  \(hintCount) \(hintCount == 1 ? "hint" : "hints")")
                                    .font(.body.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Help", systemImage: "questionmark.circle") { showingHelp = true }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            Button(showingHint ? "Hide Hint" : "Hint") {
                                if !showingHint { hintCount += 1 }
                                withAnimation(.easeInOut(duration: 0.35)) { showingHint.toggle() }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(isSolved)
                            Button("Shuffle") { shuffle() }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            Button("New Photo") { puzzleID = UUID() }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                        .frame(maxWidth: 1560)
                        .focusSection()

                        HStack(spacing: 60) {
                        ZStack {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(tileWidth), spacing: tileSpacing), count: 3), spacing: tileSpacing) {
                            ForEach(0..<9, id: \.self) { position in
                                Button {
                                    select(position)
                                } label: {
                                    Image(uiImage: pieces[positions[position]])
                                        .resizable()
                                        .frame(width: tileWidth, height: tileHeight)
                                }
                                .buttonStyle(PuzzleTileButtonStyle(isSelected: selectedPosition == position))
                                .offset(
                                    x: showingHint && positions[position] == position ? CGFloat(1 - position % 3) * tileSpacing : 0,
                                    y: showingHint && positions[position] == position ? CGFloat(1 - position / 3) * tileSpacing : 0
                                )
                                .focusEffectDisabled()
                                .focused($focusedPosition, equals: position)
                                .accessibilityLabel("Puzzle tile, row \(position / 3 + 1), column \(position % 3 + 1)")
                                .accessibilityValue(selectedPosition == position ? "Selected" : "")
                            }
                        }
                        .frame(width: boardWidth)
                        .opacity(showingCompletedImage ? 0 : 1)
                        .disabled(showingCompletedImage)
                        .focusSection()

                        if let photo {
                            Image(uiImage: photo)
                                .resizable()
                                .frame(width: boardWidth, height: boardHeight)
                                .opacity(showingCompletedImage ? 1 : 0)
                                .scaleEffect(showingCompletedImage ? 1 : 0.97)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                        }
                        .frame(width: boardWidth, height: boardHeight)

                        if showingDetails, let photoAsset {
                            completedDetails(photoAsset)
                                .frame(width: 510, alignment: .leading)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                        }
                        .frame(maxWidth: .infinity, minHeight: boardHeight)
                        .focusSection()
                        .animation(.easeInOut(duration: 0.65), value: showingDetails)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 80)
                }
            }
        }
        .task(id: puzzleID) {
            let requestedID = puzzleID
            if loadedPuzzleID != requestedID { await loadPuzzle(for: requestedID) }
        }
        .alert("Couldn't load a new photo", isPresented: Binding(
            get: { errorMessage != nil && !pieces.isEmpty },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
        .sheet(isPresented: $showingHelp) {
            VStack(spacing: 28) {
                Text("How to Play").font(.largeTitle.bold())
                Text("Select two pieces to swap them. Use Hint to bring correctly placed pieces together. Put all nine pieces in place to complete the photo.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 850)
                Button("Got It") { showingHelp = false }
                    .buttonStyle(.borderedProminent)
            }
            .padding(60)
            .frame(width: 1100, height: 500)
        }
    }

    @MainActor
    private func loadPuzzle(for requestedID: UUID) async {
        isLoading = true
        errorMessage = nil
        selectedPosition = nil
        do {
            guard let asset = try await assetService.fetchRandomPuzzlePhoto(),
                  let image = try await assetService.loadImage(assetId: asset.id, size: "preview") else {
                throw PuzzleError.noPhoto
            }
            try Task.checkCancellation()
            let newPieces = Self.slice(image)
            guard newPieces.count == 9 else { throw PuzzleError.invalidImage }
            imageAspectRatio = image.size.width / image.size.height
            photo = image
            photoAsset = asset
            pieces = newPieces
            shuffle()
            loadedPuzzleID = requestedID
            isLoading = false
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            loadedPuzzleID = requestedID
            isLoading = false
        }
    }

    private func shuffle() {
        guard pieces.count == 9 else { return }
        completionTask?.cancel()
        showingCompletedImage = false
        showingDetails = false
        showingHint = false
        moveCount = 0
        hintCount = 0
        finishedSeconds = nil
        startedAt = nil
        repeat { positions = Array(0..<9).shuffled() } while positions == Array(0..<9)
        selectedPosition = nil
    }

    private func select(_ position: Int) {
        guard !isSolved else { return }
        if startedAt == nil { startedAt = Date() }
        if let selectedPosition {
            if selectedPosition != position {
                moveCount += 1
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    positions.swapAt(selectedPosition, position)
                }
            }
            self.selectedPosition = nil
            if isSolved { finishPuzzle() }
        } else {
            selectedPosition = position
        }
    }

    private func finishPuzzle() {
        finishedSeconds = startedAt.map { max(0, Int(Date().timeIntervalSince($0))) } ?? 0
        completionTask?.cancel()
        completionTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 500_000_000)
                withAnimation(.easeInOut(duration: 0.65)) { showingCompletedImage = true }
                try await Task.sleep(nanoseconds: 500_000_000)
                withAnimation(.easeInOut(duration: 0.65)) { showingDetails = true }
            } catch { return }
        }
    }

    private func formattedTime(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remaining = seconds % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, remaining) : String(format: "%d:%02d", minutes, remaining)
    }

    private func completedDetails(_ asset: ImmichAsset) -> some View {
        let date = asset.exifInfo?.dateTimeOriginal ?? asset.fileCreatedAt
        let locations = [asset.exifInfo?.city, asset.exifInfo?.state, asset.exifInfo?.country]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let people = asset.people.compactMap(\.name).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return VStack(alignment: .leading, spacing: 25) {
            Text("Nicely done!").font(.largeTitle.bold())
            Label(DateFormatter.formatSpecificISO8601(date, includeTime: false), systemImage: "calendar")
            if !locations.isEmpty {
                Label(locations.joined(separator: ", "), systemImage: "mappin.and.ellipse")
            }
            if !people.isEmpty {
                Label(people.joined(separator: ", "), systemImage: "person.2")
            }
            Label("\(formattedTime(finishedSeconds ?? 0)) · \(moveCount) \(moveCount == 1 ? "move" : "moves") · \(hintCount) \(hintCount == 1 ? "hint" : "hints")", systemImage: "timer")
        }
        .font(.title3)
    }

    private static func slice(_ image: UIImage) -> [UIImage] {
        guard image.size.width > 0, image.size.height > 0 else { return [] }
        let longestSide = max(image.size.width, image.size.height)
        let pieceWidth = max(1, Int((300 * image.size.width / longestSide).rounded()))
        let pieceHeight = max(1, Int((300 * image.size.height / longestSide).rounded()))
        let size = CGSize(width: pieceWidth * 3, height: pieceHeight * 3)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cgImage = normalized.cgImage else { return [] }
        return (0..<9).compactMap { index in
            let rect = CGRect(x: (index % 3) * pieceWidth, y: (index / 3) * pieceHeight, width: pieceWidth, height: pieceHeight)
            return cgImage.cropping(to: rect).map { UIImage(cgImage: $0) }
        }
    }

    private enum PuzzleError: LocalizedError {
        case noPhoto, invalidImage
        var errorDescription: String? {
            switch self {
            case .noPhoto: "No photo is available. Check your connection and try again."
            case .invalidImage: "The photo couldn't be used for a puzzle. Try another."
            }
        }
    }
}

private struct PuzzleTileButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        PuzzleTile(configuration: configuration, isSelected: isSelected)
    }

    private struct PuzzleTile: View {
        let configuration: ButtonStyleConfiguration
        let isSelected: Bool
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .brightness(isFocused ? 0.12 : 0)
                .overlay {
                    Rectangle()
                        .strokeBorder(isSelected ? Color.yellow : Color.clear, lineWidth: 5)
                }
                .overlay {
                    Rectangle()
                        .inset(by: isSelected ? 7 : 0)
                        .strokeBorder(isFocused ? Color.white : Color.clear, lineWidth: 3)
                }
                .opacity(configuration.isPressed ? 0.8 : 1)
                .animation(.easeOut(duration: 0.15), value: isFocused)
                .animation(.easeOut(duration: 0.15), value: isSelected)
        }
    }
}
