import SwiftUI
import AVFoundation
import Combine

/// Plays the video paired with an Immich Live Photo without taking remote focus.
@MainActor
final class LivePhotoPlayback: ObservableObject {
    @Published private(set) var player: AVPlayer?
    @Published private(set) var isVisible = false
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var loadTask: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()
    private var requestID = UUID()
    private var preparedVideoID: String?
    private var isHolding = false

    /// Keep only the currently displayed Live Photo prepared. Nothing is fetched
    /// for other assets, and changing photos releases the player and its buffer.
    func prepare(videoID: String, assetService: AssetService, authenticationService: AuthenticationService) {
        guard preparedVideoID != videoID else { return }
        discard()
        preparedVideoID = videoID
        let id = requestID

        loadTask = Task {
            do {
                let video = try await assetService.fetchAssetDetails(assetId: videoID)
                try Task.checkCancellation()
                let url = try await assetService.loadVideoURL(asset: video)
                try Task.checkCancellation()
                guard id == requestID else { return }

                let headers = authenticationService.getAuthHeaders()
                let options: [String: Any]? = headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers]
                let item = AVPlayerItem(asset: AVURLAsset(url: url, options: options))
                let player = AVPlayer(playerItem: item)
                player.actionAtItemEnd = .pause
                self.player = player

                item.publisher(for: \.status, options: [.initial, .new])
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self, weak item] status in
                        guard let self, let item, self.requestID == id, self.player?.currentItem === item else { return }
                        switch status {
                        case .readyToPlay:
                            self.isLoading = false
                            if self.isHolding { self.playPrepared() }
                        case .failed:
                            print("LivePhoto: player item failed: \(item.error?.localizedDescription ?? "unknown error")")
                            self.fail()
                        case .unknown:
                            break
                        @unknown default:
                            break
                        }
                    }
                    .store(in: &observers)

                NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: item)
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] _ in
                        guard self?.requestID == id else { return }
                        self?.stop()
                    }
                    .store(in: &observers)

                NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: item)
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] _ in
                        guard self?.requestID == id else { return }
                        self?.fail()
                    }
                    .store(in: &observers)

            } catch is CancellationError {
                return
            } catch {
                guard id == requestID else { return }
                print("LivePhoto: failed to load paired video: \(error)")
                fail()
            }
        }
    }

    func start(videoID: String, assetService: AssetService, authenticationService: AuthenticationService) {
        prepare(videoID: videoID, assetService: assetService, authenticationService: authenticationService)
        isHolding = true
        errorMessage = nil
        if player?.currentItem?.status == .readyToPlay {
            playPrepared()
        } else {
            isLoading = true
        }
    }

    private func playPrepared() {
        guard isHolding, let player else { return }
        player.seek(to: .zero)
        withAnimation(.easeInOut(duration: 0.18)) {
            isVisible = true
        }
        player.play()
    }

    /// Releasing Select hides the video, but keeps the prepared item for another hold.
    func stop() {
        isHolding = false
        player?.pause()
        withAnimation(.easeInOut(duration: 0.18)) {
            isVisible = false
        }
        isLoading = false
    }

    func discard() {
        stop()
        requestID = UUID()
        preparedVideoID = nil
        loadTask?.cancel()
        loadTask = nil
        observers.removeAll()
        player?.replaceCurrentItem(with: nil)
        player = nil
        errorMessage = nil
    }

    private func fail() {
        discard()
        errorMessage = "Unable to play Live Photo"
    }
}

struct LivePhotoPlayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.playerLayer.player = player
    }

    static func dismantleUIView(_ view: PlayerView, coordinator: ()) {
        view.playerLayer.player = nil
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
