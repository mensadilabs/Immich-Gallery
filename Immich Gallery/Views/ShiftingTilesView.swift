import SwiftUI
import UIKit

/// A passive photo mosaic that continuously recomposes itself around the
/// aspect ratios of the images currently on screen.
struct ShiftingTilesView: View {
    private enum EntryEdge: CaseIterable {
        case left, top, bottom

        func offset(for size: CGSize) -> CGSize {
            switch self {
            case .left: return CGSize(width: -size.width, height: 0)
            case .top: return CGSize(width: 0, height: -size.height)
            case .bottom: return CGSize(width: 0, height: size.height)
            }
        }
    }

    private struct Tile: Identifiable {
        let id = UUID()
        let image: UIImage
        var frame: CGRect = .zero
        var isVisible = true
        var entryEdge: EntryEdge?

        var aspectRatio: CGFloat {
            max(0.2, min(5, image.size.width / max(1, image.size.height)))
        }

        var isPortrait: Bool { aspectRatio < 0.85 }
    }

    private struct LayoutCandidate {
        let rows: [[Int]]
        let naturalHeight: CGFloat
        let score: CGFloat
    }

    let images: [UIImage]
    let interval: TimeInterval
    let nextImage: @MainActor () -> UIImage?

    @State private var tiles: [Tile] = []
    @State private var timer: Timer?
    @State private var boardSize: CGSize = .zero

    private let borderWidth: CGFloat = 7
    private let animationDuration = 1.15

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                SharedGradientBackground()
                ForEach(tiles) { tile in
                    tileView(tile, in: geometry.size)
                }
            }
            .clipped()
            .onAppear { configureIfNeeded(for: geometry.size) }
            .onChange(of: geometry.size) { _, size in relayout(for: size, randomize: false) }
            .onDisappear { stopTimer() }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func tileView(_ tile: Tile, in size: CGSize) -> some View {
        Image(uiImage: tile.image)
            .resizable()
            // The generated frame matches the source ratio. Fit guarantees that
            // landscape photos are never cropped; portraits may fill tiny rounding gaps.
            .aspectRatio(contentMode: tile.isPortrait ? .fill : .fit)
            .frame(width: max(1, tile.frame.width), height: max(1, tile.frame.height))
            .background(.black)
            .clipped()
            .overlay(Rectangle().strokeBorder(.black, lineWidth: borderWidth))
            .position(x: tile.frame.midX, y: tile.frame.midY)
            .offset(tile.entryEdge?.offset(for: size) ?? .zero)
            .scaleEffect(tile.isVisible ? 1 : 0.82)
            .opacity(tile.isVisible ? 1 : 0)
            .animation(.easeInOut(duration: animationDuration), value: tile.frame)
            .animation(.easeOut(duration: animationDuration), value: tile.entryEdge)
            .animation(.easeInOut(duration: animationDuration * 0.55), value: tile.isVisible)
    }

    private func configureIfNeeded(for size: CGSize) {
        guard tiles.isEmpty, size.width > 0, size.height > 0 else { return }
        boardSize = size
        // Both photo order and row composition are randomized on first display.
        tiles = Array(images.prefix(9)).shuffled().map { Tile(image: $0) }
        relayout(for: size, randomize: true)
        startTimer()
    }

    private func advance() {
        guard tiles.count > 1, let replacement = nextImage() else { return }

        // Any tile, including a tile in the middle, can dissolve into the board.
        let removedIndex = Int.random(in: 0..<tiles.count)
        let removedID = tiles[removedIndex].id
        withAnimation { tiles[removedIndex].isVisible = false }

        DispatchQueue.main.asyncAfter(deadline: .now() + animationDuration * 0.55) {
            guard let actualIndex = tiles.firstIndex(where: { $0.id == removedID }) else { return }
            tiles.remove(at: actualIndex)

            // Insert at the left of the sequence. Every photo before the removed
            // position is pushed forward into its neighbour's former place.
            tiles.insert(Tile(image: replacement, entryEdge: EntryEdge.allCases.randomElement() ?? .left), at: 0)
            relayout(for: boardSize, randomize: true)

            DispatchQueue.main.async {
                guard let incomingIndex = tiles.firstIndex(where: { $0.entryEdge != nil }) else { return }
                tiles[incomingIndex].entryEdge = nil
            }
        }
    }

    private func relayout(for size: CGSize, randomize: Bool) {
        guard size.width > 0, size.height > 0, !tiles.isEmpty else { return }
        boardSize = size
        let frames = makeAspectPreservingFrames(size: size, randomize: randomize)
        for index in tiles.indices where frames.indices.contains(index) {
            tiles[index].frame = frames[index]
        }
    }

    /// Finds row groupings whose natural justified height most closely fills the
    /// TV. Choosing among several good candidates keeps the grid changing without
    /// sacrificing source aspect ratios.
    private func makeAspectPreservingFrames(size: CGSize, randomize: Bool) -> [CGRect] {
        let aspects = tiles.map(\.aspectRatio)
        let candidates = layoutCandidates(aspects: aspects, size: size)
        let pool = Array(candidates.prefix(min(8, candidates.count)))
        let chosen = randomize ? (pool.randomElement() ?? candidates[0]) : candidates[0]
        let scale = min(1, size.height / chosen.naturalHeight)
        let contentWidth = size.width * scale
        let contentHeight = chosen.naturalHeight * scale
        let originX = (size.width - contentWidth) / 2
        var y = (size.height - contentHeight) / 2
        var frames = Array(repeating: CGRect.zero, count: tiles.count)

        for row in chosen.rows {
            let aspectSum = row.reduce(CGFloat.zero) { $0 + aspects[$1] }
            let rowHeight = contentWidth / max(0.1, aspectSum)
            var x = originX
            for index in row {
                let width = rowHeight * aspects[index]
                frames[index] = CGRect(x: x, y: y, width: width, height: rowHeight)
                x += width
            }
            y += rowHeight
        }
        return frames
    }

    private func layoutCandidates(aspects: [CGFloat], size: CGSize) -> [LayoutCandidate] {
        guard aspects.count > 1 else {
            return [LayoutCandidate(rows: [[0]], naturalHeight: size.width / aspects[0], score: 0)]
        }

        var results: [LayoutCandidate] = []
        let breakCount = aspects.count - 1
        for mask in 0..<(1 << breakCount) {
            var rows: [[Int]] = [[]]
            for index in aspects.indices {
                rows[rows.count - 1].append(index)
                if index < breakCount, mask & (1 << index) != 0 { rows.append([]) }
            }
            guard (2...4).contains(rows.count), rows.allSatisfy({ !$0.isEmpty }) else { continue }
            let heights = rows.map { row in
                size.width / row.reduce(CGFloat.zero) { $0 + aspects[$1] }
            }
            let naturalHeight = heights.reduce(0, +)
            let tinyTilePenalty = heights.reduce(CGFloat.zero) { $0 + max(0, 150 - $1) * 2 }
            let score = abs(naturalHeight - size.height) + tinyTilePenalty
            results.append(LayoutCandidate(rows: rows, naturalHeight: naturalHeight, score: score))
        }

        return results.sorted { $0.score < $1.score }
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: max(2.5, interval), repeats: true) { _ in
            advance()
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}
