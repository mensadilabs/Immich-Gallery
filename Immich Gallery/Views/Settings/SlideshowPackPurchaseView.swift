import SwiftUI

struct SlideshowPackPurchaseView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var purchaseManager = SlideshowPurchaseManager.shared
    @AppStorage(UserDefaultsKeys.slideshowImageEffect) private var imageEffect = UserDefaults.standard.slideshowImageEffect.rawValue
    @State private var showingPreview = false
    @FocusState private var focusedAction: Action?
    var onUnlock: () -> Void = {}

    private enum Action: Hashable {
        case preview, purchase, restore, retry, close
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    Text("Immich Gallery+")
                        .font(.largeTitle.bold())
                    Text("One-time purchase")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 0) {
                    featureRow("square.grid.3x3.fill", title: "Shifting Tiles", subtitle: "A dynamic mosaic of your photos")
                    Divider().overlay(.white.opacity(0.12))
                    featureRow("rectangle.on.rectangle.angled", title: "Cover Flow", subtitle: "Browse your memories in motion")
                    Divider().overlay(.white.opacity(0.12))
                    featureRow("photo.on.rectangle.angled", title: "Photo Wall", subtitle: "A wall of moments, one at a time")
                }
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))

                VStack(spacing: 18) {
                    if purchaseManager.hasSlideshowPack {
                        Label("Immich Gallery+ Unlocked", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                            .font(.headline)
                    } else {
                        Button {
                            Task {
                                if await purchaseManager.purchaseSlideshowPack() {
                                    onUnlock()
                                    dismiss()
                                }
                            }
                        } label: {
                            HStack(spacing: 16) {
                                Text(purchaseManager.isPurchasing ? "Purchasing…" : "Get Immich Gallery+")
                                if let price = purchaseManager.product?.displayPrice, !purchaseManager.isPurchasing {
                                    Text(price).fontWeight(.semibold)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                        .focused($focusedAction, equals: .purchase)
                        .disabled(purchaseManager.isPurchasing || purchaseManager.isRestoring || purchaseManager.product == nil)
                    }

                    Button {
                        showingPreview = true
                    } label: {
                        Label("Preview Effects", systemImage: "play.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                    .focused($focusedAction, equals: .preview)

                    if !purchaseManager.hasSlideshowPack {
                        Button(purchaseManager.isRestoring ? "Restoring…" : "Restore Purchases") {
                            Task {
                                await purchaseManager.restorePurchases()
                                if purchaseManager.hasSlideshowPack {
                                    onUnlock()
                                    dismiss()
                                }
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle())
                        .focused($focusedAction, equals: .restore)
                        .disabled(purchaseManager.isRestoring || purchaseManager.isPurchasing)

                        if purchaseManager.product == nil {
                            Button(purchaseManager.isLoading ? "Loading…" : "Retry Loading") {
                                Task { await purchaseManager.loadProduct() }
                            }
                            .buttonStyle(SettingsActionButtonStyle())
                            .focused($focusedAction, equals: .retry)
                            .disabled(purchaseManager.isLoading)
                        }
                    }

                    if let message = purchaseManager.errorMessage ?? purchaseManager.statusMessage {
                        Text(message)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    Button("Close") { dismiss() }
                        .buttonStyle(SettingsActionButtonStyle())
                        .focused($focusedAction, equals: .close)
                }
            }
            // Extra space keeps tvOS focus scaling from clipping the buttons.
            .padding(.horizontal, 70)
            .padding(.vertical, 44)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .background(Color.black.ignoresSafeArea())
        .presentationBackground(.black)
        .onAppear { focusedAction = .preview }
        .fullScreenCover(isPresented: $showingPreview) {
            SlideshowEffectBrowser(imageEffect: $imageEffect, returnToPurchase: true)
        }
    }

    private func featureRow(_ symbol: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 22) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.blue)
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }
}
