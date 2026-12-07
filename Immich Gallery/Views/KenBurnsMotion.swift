import CoreGraphics

/// A single zoom or orientation-aware pan for the framed slideshow effects.
struct SlideshowMotion {
    enum Kind: CaseIterable {
        case zoomIn, zoomOut, panForward, panBackward
    }

    let startScale: CGFloat
    let endScale: CGFloat
    // Pan offsets are expressed as a fraction of the displayed image dimensions.
    let startOffset: CGSize
    let endOffset: CGSize

    static func random(for imageSize: CGSize) -> SlideshowMotion {
        make(for: imageSize, kind: Kind.allCases.randomElement() ?? .zoomIn)
    }

    static func make(for imageSize: CGSize, kind: Kind) -> SlideshowMotion {
        switch kind {
        case .zoomIn, .zoomOut:
            return SlideshowMotion(
                startScale: kind == .zoomIn ? 1 : 1.2,
                endScale: kind == .zoomIn ? 1.2 : 1,
                startOffset: .zero,
                endOffset: .zero
            )
        case .panForward, .panBackward:
            let distance: CGFloat = kind == .panForward ? 0.1 : -0.1
            let isPortrait = imageSize.width > 0 && imageSize.height > 0 && imageSize.width < imageSize.height
            let offset = isPortrait
                ? CGSize(width: 0, height: distance)
                : CGSize(width: distance, height: 0)
            return SlideshowMotion(
                startScale: 1,
                endScale: 1,
                startOffset: CGSize(width: -offset.width, height: -offset.height),
                endOffset: offset
            )
        }
    }

    func offset(at progress: CGFloat, in size: CGSize) -> CGSize {
        CGSize(
            width: (startOffset.width + (endOffset.width - startOffset.width) * progress) * size.width,
            height: (startOffset.height + (endOffset.height - startOffset.height) * progress) * size.height
        )
    }
}
