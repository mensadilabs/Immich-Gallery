import SwiftUI

struct SlideshowPackPurchaseView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var purchaseManager = SlideshowPurchaseManager.shared
    @AppStorage(UserDefaultsKeys.slideshowImageEffect) private var imageEffect = UserDefaults.standard.slideshowImageEffect.rawValue
    @State private var showingPreview = false
    @FocusState private var focusedAction: Action?
    var onUnlock: () -> Void = {}

    private enum Action: Hashable {
        case introduction, preview, purchase, restore, retry, close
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

                VStack(alignment: .leading, spacing: 20) {
                    Text("What do you get?")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .focusable()
                        .focused($focusedAction, equals: .introduction)

                    Text("For the most part, this is a donation and helps cover App Store costs. Having said that, as a thank you, currently you get three different slideshow options and the gratitude of everyone who benefits from it. You can preview the effects below.")

                    Text("If you don't feel like buying, that's okay too. I have no plans to stop supporting any existing features. The app will continue to be supported as it is today.")

                    Text("Have a question before you buy? Create a GitHub issue or email me if you’d like to keep it private.")
                }
                .font(.body)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(30)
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
        .onAppear { focusedAction = .introduction }
        .fullScreenCover(isPresented: $showingPreview) {
            SlideshowEffectBrowser(imageEffect: $imageEffect, returnToPurchase: true)
        }
    }

}
