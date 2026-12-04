//
//  SimpleVideoPlayerView.swift
//  Immich Gallery
//
//  Created by Codex on 2024-09-19.
//

import SwiftUI
import AVKit
import Combine

@MainActor
private final class SimpleVideoPlayerModel: ObservableObject {
    @Published private(set) var player: AVPlayer?
    @Published private(set) var isLoading = true
    @Published private(set) var errorMessage: String?

    private var looper: AVPlayerLooper?
    private var observers = Set<AnyCancellable>()
    private var loadID = UUID()

    func load(asset: ImmichAsset, assetService: AssetService, authenticationService: AuthenticationService) async {
        stop()
        let requestID = loadID
        isLoading = true
        errorMessage = nil

        do {
            let url = try await assetService.loadVideoURL(asset: asset)
            guard !Task.isCancelled, requestID == loadID else { return }
            let headers = authenticationService.getAuthHeaders()
            let options: [String: Any]? = headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers]
            let item = AVPlayerItem(asset: AVURLAsset(url: url, options: options))

            // Observe before attaching the item, so fast failures are not lost.
            if UserDefaults.standard.loopVideos {
                let queuePlayer = AVQueuePlayer()
                self.player = queuePlayer

                queuePlayer.publisher(for: \.currentItem, options: [.initial, .new])
                    .compactMap { $0 }
                    .map { currentItem in
                        currentItem.publisher(for: \.status, options: [.initial, .new])
                            .compactMap { [weak currentItem] status in
                                currentItem.map { ($0, status) }
                            }
                    }
                    .switchToLatest()
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] currentItem, status in
                        self?.handleItemStatus(status, item: currentItem, requestID: requestID)
                    }
                    .store(in: &observers)

                NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: nil)
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] notification in
                        self?.handleFailedToPlayToEndTime(notification, requestID: requestID)
                    }
                    .store(in: &observers)

                let looper = AVPlayerLooper(player: queuePlayer, templateItem: item)
                self.looper = looper

                looper.publisher(for: \.status, options: [.initial, .new])
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self, weak looper] status in
                        guard let self, let looper, self.loadID == requestID, self.looper === looper, self.errorMessage == nil else { return }
                        if status == .failed {
                            self.showFailure(looper.error)
                        }
                    }
                    .store(in: &observers)
            } else {
                let player = AVPlayer()
                self.player = player

                item.publisher(for: \.status, options: [.initial, .new])
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self, weak item] status in
                        guard let self, let item else { return }
                        self.handleItemStatus(status, item: item, requestID: requestID)
                    }
                    .store(in: &observers)

                NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: item)
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] notification in
                        self?.handleFailedToPlayToEndTime(notification, requestID: requestID)
                    }
                    .store(in: &observers)

                player.replaceCurrentItem(with: item)
            }
        } catch {
            guard !Task.isCancelled, requestID == loadID else { return }
            showFailure(error)
        }
    }

    func stop() {
        loadID = UUID()
        isLoading = false
        observers.removeAll()
        looper?.disableLooping()
        looper = nil
        player?.pause()
        if let queuePlayer = player as? AVQueuePlayer {
            queuePlayer.removeAllItems()
        } else {
            player?.replaceCurrentItem(with: nil)
        }
        player = nil
    }

    private func handleItemStatus(_ status: AVPlayerItem.Status, item: AVPlayerItem, requestID: UUID) {
        guard loadID == requestID, player?.currentItem === item, errorMessage == nil else { return }
        switch status {
        case .readyToPlay:
            if isLoading {
                isLoading = false
                player?.play()
            }
        case .failed:
            showFailure(item.error)
        case .unknown:
            break
        @unknown default:
            break
        }
    }

    private func handleFailedToPlayToEndTime(_ notification: Notification, requestID: UUID) {
        guard let item = notification.object as? AVPlayerItem,
              loadID == requestID,
              player?.currentItem === item,
              errorMessage == nil else { return }
        let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
        showFailure(error ?? item.error)
    }

    private func showFailure(_ error: Error?) {
        debugLog("Video playback failed: \(error?.localizedDescription ?? "unknown error")")
        looper?.disableLooping()
        looper = nil
        player?.pause()
        isLoading = false
        errorMessage = "Check your connection and access permissions. This video format may not be supported by Apple TV."
    }
}

struct SimpleVideoPlayerView: View {
    let asset: ImmichAsset
    @ObservedObject var assetService: AssetService
    @ObservedObject var authenticationService: AuthenticationService
    @StateObject private var model = SimpleVideoPlayerModel()
    @FocusState private var retryFocused: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player = model.player, model.errorMessage == nil {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            }

            if model.isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.3)
                    Text("Loading video…")
                        .foregroundColor(.white.opacity(0.8))
                        .font(.title3)
                }
            }

            if let message = model.errorMessage {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 60))
                        .foregroundColor(.orange)
                    Text("Unable to play video")
                        .font(.title2)
                        .foregroundColor(.white)
                    Text(message)
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    Button("Try Again") {
                        Task { await model.load(asset: asset, assetService: assetService, authenticationService: authenticationService) }
                    }
                    .buttonStyle(.borderedProminent)
                    .focused($retryFocused)
                }
                .onAppear { retryFocused = true }
            }
        }
        .task(id: asset.id) {
            await model.load(asset: asset, assetService: assetService, authenticationService: authenticationService)
        }
        .onDisappear { model.stop() }
    }
}
