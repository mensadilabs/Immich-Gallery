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
            let player = AVPlayer()
            self.player = player

            item.publisher(for: \.status, options: [.initial, .new])
                .receive(on: DispatchQueue.main)
                .sink { [weak self, weak item] status in
                    guard let self, let item, self.loadID == requestID, self.player?.currentItem === item, self.errorMessage == nil else { return }
                    switch status {
                    case .readyToPlay:
                        self.isLoading = false
                        self.player?.play()
                    case .failed:
                        self.showFailure(item.error)
                    case .unknown:
                        break
                    @unknown default:
                        break
                    }
                }
                .store(in: &observers)

            NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: item)
                .receive(on: DispatchQueue.main)
                .sink { [weak self, weak item] notification in
                    guard let self, let item, self.loadID == requestID, self.player?.currentItem === item else { return }
                    let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                    self.showFailure(error ?? item.error)
                }
                .store(in: &observers)
            player.replaceCurrentItem(with: item)
        } catch {
            guard !Task.isCancelled, requestID == loadID else { return }
            showFailure(error)
        }
    }

    func stop() {
        loadID = UUID()
        isLoading = false
        observers.removeAll()
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }

    private func showFailure(_ error: Error?) {
        debugLog("Video playback failed: \(error?.localizedDescription ?? "unknown error")")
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
