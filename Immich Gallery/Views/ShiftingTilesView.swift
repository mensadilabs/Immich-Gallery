import SwiftUI
import UIKit

struct ShiftingTilePhoto {
    let asset: ImmichAsset
    let thumbnail: UIImage
}

/// Keep the thumbnail visible during an upgrade and cancel it when a tile
/// shrinks or leaves. The threshold uses actual rendered pixels, not points.
struct ShiftingTileImage: View {
    let photo: ShiftingTilePhoto
    let frameSize: CGSize
    let isPortrait: Bool
    let loadPreview: (ImmichAsset) async throws -> UIImage?

    @Environment(\.displayScale) private var displayScale
    @State private var preview: UIImage?

    static func needsPreview(frameSize: CGSize, displayScale: CGFloat, thumbnailPixels: CGSize) -> Bool {
        guard frameSize.width > 0, frameSize.height > 0,
              thumbnailPixels.width > 0, thumbnailPixels.height > 0 else { return false }
        // 15% headroom avoids repeated upgrades for a negligible upscale.
        return frameSize.width * displayScale > thumbnailPixels.width * 1.15
            || frameSize.height * displayScale > thumbnailPixels.height * 1.15
    }

    var body: some View {
        let pixels = CGSize(width: photo.thumbnail.size.width * photo.thumbnail.scale,
                            height: photo.thumbnail.size.height * photo.thumbnail.scale)
        let wantsPreview = Self.needsPreview(frameSize: frameSize, displayScale: displayScale, thumbnailPixels: pixels)
        Image(uiImage: preview ?? photo.thumbnail)
            .resizable()
            .aspectRatio(contentMode: isPortrait ? .fill : .fit)
            .task(id: wantsPreview) {
                guard wantsPreview else {
                    preview = nil
                    return
                }
                let loaded = try? await loadPreview(photo.asset)
                guard !Task.isCancelled else { return }
                preview = loaded
            }
    }
}

/// A passive photo mosaic that continuously recomposes itself around the
/// aspect ratios of the images currently on screen.
struct ShiftingTilesView: View {
    static let tileLimit = 20
    static let refillThreshold = 20

    enum CycleAction {
        case remove, insert
    }

    static func cycleAction(tileCount: Int) -> CycleAction {
        tileCount < refillThreshold ? .insert : .remove
    }

    static func packingHasRoom(tileCount: Int, canvas: CGSize, occupied: CGSize, minimumBand: CGFloat) -> Bool {
        guard tileCount >= refillThreshold, tileCount < tileLimit else { return false }
        return max(0, canvas.width - occupied.width) >= minimumBand
            || max(0, canvas.height - occupied.height) >= minimumBand
    }

    private enum PackingAxis {
        case bottom, right
    }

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
        let addedAt = Date()
        let photo: ShiftingTilePhoto
        var frame: CGRect = .zero
        var isVisible = true
        var entryEdge: EntryEdge?

        var aspectRatio: CGFloat {
            max(0.2, min(5, photo.thumbnail.size.width / max(1, photo.thumbnail.size.height)))
        }

        var isPortrait: Bool { aspectRatio < 0.85 }
    }

    struct LayoutCandidate {
        let rows: [[Int]]
        let naturalHeight: CGFloat
        let score: CGFloat
    }

    let images: [ShiftingTilePhoto]
    let interval: TimeInterval
    var manualAdvanceID = 0
    let nextImage: @MainActor () -> ShiftingTilePhoto?
    let loadPreview: (ImmichAsset) async throws -> UIImage?
    var onTileCountChanged: (Int) -> Void = { _ in }

    @State private var tiles: [Tile] = []
    @State private var timer: Timer?
    @State private var boardSize: CGSize = .zero
    @State private var isActive = false
    @State private var isAdvancing = false
    @State private var pendingPackingTiles: [Tile] = []
    @State private var pendingPackingAxis: PackingAxis?
    @State private var pendingPackingFrame: CGRect = .zero

    private let borderWidth: CGFloat = 7
    private let animationDuration = 1.15
    private let minimumPackingBand: CGFloat = 150

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                ForEach(tiles) { tile in
                    tileView(tile, in: geometry.size)
                }
            }
            .clipped()
            .onAppear { configureIfNeeded(for: geometry.size) }
            .onChange(of: geometry.size) { _, size in
                resetPendingPacking()
                relayout(for: size, randomize: false)
                fillAvailableBand(for: size)
                if pendingPackingAxis != nil {
                    scheduleInitialPackingRetry(for: size, attemptsRemaining: 8)
                }
            }
            .onChange(of: tiles.count) { _, count in onTileCountChanged(count) }
            .onChange(of: manualAdvanceID) { _, _ in
                guard isActive else { return }
                advance()
                startTimer()
            }
            .onDisappear {
                isActive = false
                stopTimer()
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func tileView(_ tile: Tile, in size: CGSize) -> some View {
        ShiftingTileImage(
            photo: tile.photo,
            frameSize: tile.frame.size,
            isPortrait: tile.isPortrait,
            loadPreview: loadPreview
        )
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
        isActive = true
        boardSize = size
        // Both photo order and row composition are randomized on first display.
        tiles = Array(images.prefix(Self.tileLimit)).shuffled().map { Tile(photo: $0) }
        relayout(for: size, randomize: true)
        if tiles.count >= Self.refillThreshold {
            fillAvailableBand(for: size)
            if pendingPackingAxis != nil {
                scheduleInitialPackingRetry(for: size, attemptsRemaining: 8)
            }
        }
        startTimer()
    }

    private func advance() {
        guard isActive, !isAdvancing, !tiles.isEmpty else { return }

        switch Self.cycleAction(tileCount: tiles.count) {
        case .insert:
            guard let image = nextImage() else { return }
            tiles.insert(Tile(photo: image, entryEdge: EntryEdge.allCases.randomElement() ?? .left), at: 0)
            relayout(for: boardSize, randomize: true)
            revealIncomingTiles()
            if tiles.count >= Self.refillThreshold {
                fillAvailableBand(for: boardSize)
                if pendingPackingAxis != nil {
                    scheduleInitialPackingRetry(for: boardSize, attemptsRemaining: 8)
                }
            }

        case .remove:
            guard tiles.count > 1 else { return }
            isAdvancing = true
            // A new layout invalidates the geometry of any unfinished band.
            resetPendingPacking()
            // Retire the image that has occupied the mosaic the longest.
            let removedIndex = tiles.indices.min {
                tiles[$0].addedAt < tiles[$1].addedAt
            } ?? tiles.startIndex
            let removedID = tiles[removedIndex].id
            withAnimation { tiles[removedIndex].isVisible = false }

            DispatchQueue.main.asyncAfter(deadline: .now() + animationDuration * 0.55) {
                defer { isAdvancing = false }
                guard isActive, let actualIndex = tiles.firstIndex(where: { $0.id == removedID }) else { return }
                tiles.remove(at: actualIndex)
                relayout(for: boardSize, randomize: true)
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

    /// Consolidates symmetric whitespace at the bottom or right, then consumes
    /// enough queued images to turn that band into a useful row or column.
    private func fillAvailableBand(for size: CGSize) {
        let bounds = occupiedBounds
        guard Self.packingHasRoom(tileCount: tiles.count, canvas: size, occupied: bounds.size, minimumBand: minimumPackingBand) else {
            resetPendingPacking()
            return
        }
        if pendingPackingAxis != nil {
            continuePendingPacking()
            return
        }
        // Measure total unused space across opposing edges. Keep the current
        // mosaic centered while images for that band are still buffering.
        let bottomSpace = max(0, size.height - bounds.height)
        let rightSpace = max(0, size.width - bounds.width)

        if bottomSpace >= minimumPackingBand {
            fillBottomBand(height: bottomSpace, width: size.width, y: bounds.height)
        } else if rightSpace >= minimumPackingBand {
            fillRightBand(width: rightSpace, height: size.height, x: bounds.width)
        }
    }

    /// Retry a partially buffered packing band without polling once it is filled.
    private func scheduleInitialPackingRetry(for size: CGSize, attemptsRemaining: Int) {
        guard attemptsRemaining > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            guard isActive, !isAdvancing, tiles.count >= Self.refillThreshold,
                  tiles.count < Self.tileLimit else { return }
            fillAvailableBand(for: size)
            guard pendingPackingAxis != nil else { return }
            scheduleInitialPackingRetry(for: size, attemptsRemaining: attemptsRemaining - 1)
        }
    }

    private func fillBottomBand(height: CGFloat, width: CGFloat, y: CGFloat) {
        pendingPackingAxis = .bottom
        pendingPackingFrame = CGRect(x: 0, y: y, width: width, height: height)
        continuePendingPacking()
    }

    private func commitBottomBand() {
        let aspectSum = pendingPackingTiles.reduce(CGFloat.zero) { $0 + $1.aspectRatio }
        let rowHeight = min(pendingPackingFrame.height, pendingPackingFrame.width / max(0.1, aspectSum))
        var x: CGFloat = 0
        for index in pendingPackingTiles.indices {
            let tileWidth = rowHeight * pendingPackingTiles[index].aspectRatio
            pendingPackingTiles[index].frame = CGRect(
                x: x,
                y: pendingPackingFrame.minY,
                width: tileWidth,
                height: rowHeight
            )
            x += tileWidth
        }
        commitPendingPackingTiles()
    }

    private func fillRightBand(width: CGFloat, height: CGFloat, x: CGFloat) {
        pendingPackingAxis = .right
        pendingPackingFrame = CGRect(x: x, y: 0, width: width, height: height)
        continuePendingPacking()
    }

    private func commitRightBand() {
        let inverseAspectSum = pendingPackingTiles.reduce(CGFloat.zero) { $0 + (1 / $1.aspectRatio) }
        let columnWidth = min(pendingPackingFrame.width, pendingPackingFrame.height / max(0.1, inverseAspectSum))
        var y: CGFloat = 0
        for index in pendingPackingTiles.indices {
            let tileHeight = columnWidth / pendingPackingTiles[index].aspectRatio
            pendingPackingTiles[index].frame = CGRect(
                x: pendingPackingFrame.minX,
                y: y,
                width: columnWidth,
                height: tileHeight
            )
            y += tileHeight
        }
        commitPendingPackingTiles()
    }

    private func continuePendingPacking() {
        guard let axis = pendingPackingAxis else { return }
        let target = axis == .bottom
            ? pendingPackingFrame.width / pendingPackingFrame.height
            : pendingPackingFrame.height / pendingPackingFrame.width
        var filled = pendingPackingTiles.reduce(CGFloat.zero) {
            $0 + (axis == .bottom ? $1.aspectRatio : 1 / $1.aspectRatio)
        }

        while filled < target,
              tiles.count + pendingPackingTiles.count < packingLimit,
              let image = nextImage() {
            var tile = Tile(photo: image)
            tile.entryEdge = EntryEdge.allCases.randomElement() ?? (axis == .bottom ? .bottom : .left)
            filled += axis == .bottom ? tile.aspectRatio : 1 / tile.aspectRatio
            pendingPackingTiles.append(tile)
        }

        guard filled >= target || tiles.count + pendingPackingTiles.count >= packingLimit else { return }
        guard !pendingPackingTiles.isEmpty else {
            resetPendingPacking()
            return
        }
        axis == .bottom ? commitBottomBand() : commitRightBand()
    }

    private func commitPendingPackingTiles() {
        // Only move the existing board to an edge once the new row or column is
        // complete and ready to occupy the consolidated space.
        alignMosaicToTopLeading()
        tiles.append(contentsOf: pendingPackingTiles)
        resetPendingPacking()
        revealIncomingTiles()
    }

    private func resetPendingPacking() {
        pendingPackingTiles = []
        pendingPackingAxis = nil
        pendingPackingFrame = .zero
    }

    private var occupiedBounds: CGRect {
        tiles.reduce(CGRect.null) { $0.union($1.frame) }
    }

    /// Once a packing band exists, it can bypass the former 14-tile preference.
    private var packingLimit: Int {
        Self.tileLimit
    }

    private func alignMosaicToTopLeading() {
        let bounds = occupiedBounds
        guard !bounds.isNull, bounds.minX != 0 || bounds.minY != 0 else { return }
        for index in tiles.indices {
            tiles[index].frame = tiles[index].frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        }
    }

    private func revealIncomingTiles() {
        DispatchQueue.main.async {
            for index in tiles.indices where tiles[index].entryEdge != nil {
                tiles[index].entryEdge = nil
            }
        }
    }

    /// Finds row groupings whose natural justified height most closely fills the
    /// TV. Choosing among several good candidates keeps the grid changing without
    /// sacrificing source aspect ratios.
    private func makeAspectPreservingFrames(size: CGSize, randomize: Bool) -> [CGRect] {
        let aspects = tiles.map(\.aspectRatio)
        let candidates = Self.layoutCandidates(aspects: aspects, size: size)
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

    static func layoutCandidates(aspects: [CGFloat], size: CGSize) -> [LayoutCandidate] {
        guard !aspects.isEmpty else { return [] }
        guard aspects.count > 1 else {
            return [LayoutCandidate(rows: [[0]], naturalHeight: size.width / aspects[0], score: 0)]
        }

        // Compute each contiguous row's height once, then consider only
        // three-row layouts (or two rows when only two photos are available).
        let count = aspects.count
        var heights = Array(repeating: Array(repeating: CGFloat.zero, count: count + 1), count: count)
        for start in 0..<count {
            var sum: CGFloat = 0
            for end in (start + 1)...count {
                sum += aspects[end - 1]
                heights[start][end] = size.width / sum
            }
        }

        var results: [LayoutCandidate] = []
        func addCandidate(_ breaks: [Int]) {
            let boundaries = [0] + breaks + [count]
            var rows: [[Int]] = []
            var naturalHeight: CGFloat = 0
            var penalty: CGFloat = 0
            for index in 0..<(boundaries.count - 1) {
                let start = boundaries[index]
                let end = boundaries[index + 1]
                let height = heights[start][end]
                naturalHeight += height
                penalty += max(0, 150 - height) * 2
                rows.append(Array(start..<end))
            }
            results.append(LayoutCandidate(
                rows: rows,
                naturalHeight: naturalHeight,
                score: abs(naturalHeight - size.height) + penalty
            ))
        }

        for first in 1..<count {
            if count == 2 {
                addCandidate([first])
            } else if first + 1 < count {
                for second in (first + 1)..<count {
                    addCandidate([first, second])
                }
            }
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
