import CoreGraphics

/// Randomized endpoints shared by the standard and immersive slideshow effects.
struct KenBurnsMotion {
    let startScale: CGFloat
    let endScale: CGFloat
    let startOffset: CGSize
    let endOffset: CGSize

    static func random() -> KenBurnsMotion {
        let zoomIn = Bool.random()
        let maxOffset: CGFloat = 20
        return KenBurnsMotion(
            startScale: zoomIn ? 1.0 : 1.2,
            endScale: zoomIn ? 1.2 : 1.0,
            startOffset: CGSize(width: .random(in: -maxOffset...maxOffset), height: .random(in: -maxOffset...maxOffset)),
            endOffset: CGSize(width: .random(in: -maxOffset...maxOffset), height: .random(in: -maxOffset...maxOffset))
        )
    }
}
