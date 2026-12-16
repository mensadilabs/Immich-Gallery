import SwiftUI
import UIKit
import ImageIO

/// Displays GIF data without retaining a decoded copy of every frame. Supply the
/// original GIF bytes (server-generated thumbnails are usually static).
struct AnimatedAssetView: UIViewRepresentable {
    let data: Data
    var contentMode: UIView.ContentMode = .scaleAspectFit
    var isPlaying = true

    func makeUIView(context: Context) -> AnimatedAssetImageView {
        let view = AnimatedAssetImageView()
        view.clipsToBounds = true
        return view
    }

    func updateUIView(_ view: AnimatedAssetImageView, context: Context) {
        view.contentMode = contentMode
        view.setData(data)
        view.isPlaying = isPlaying
    }

    static func dismantleUIView(_ view: AnimatedAssetImageView, coordinator: ()) {
        view.stop()
    }
}

/// ImageIO's animation API handles frame timing, GIF compositing, and loop
/// metadata. Its callback supplies one decoded frame at a time.
final class AnimatedAssetImageView: UIImageView {
    var isPlaying = true {
        didSet { if oldValue != isPlaying { updatePlayback() } }
    }

    private var data: Data?
    private var generation = 0
    private var isDecodingAnimation = false

    func setData(_ newData: Data) {
        guard data != newData else { return }
        stop()
        data = newData
        image = nil
        updatePlayback()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updatePlayback()
    }

    func stop() {
        generation += 1
        isDecodingAnimation = false
    }

    private func updatePlayback() {
        guard window != nil, isPlaying, let data else {
            stop()
            return
        }
        guard !isDecodingAnimation else { return }
        isDecodingAnimation = true
        generation += 1
        let currentGeneration = generation

        // ImageIO delivers frames on the main queue, regardless of the queue
        // used to start playback. The stop pointer is valid only in this block.
        let status = CGAnimateImageDataWithBlock(data as CFData, nil) { [weak self] _, frame, stop in
            guard let self, self.generation == currentGeneration,
                  self.window != nil, self.isPlaying else {
                stop.pointee = true
                return
            }
            self.image = UIImage(cgImage: frame)
        }
        if status != 0 {
            isDecodingAnimation = false
        }
    }
}
