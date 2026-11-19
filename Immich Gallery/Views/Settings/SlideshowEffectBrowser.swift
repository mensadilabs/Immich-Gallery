import SwiftUI

/// Shared effect browser for settings and the Immich Gallery+ purchase screen.
struct SlideshowEffectBrowser: View {
    @Binding var imageEffect: String
    var returnToPurchase = false

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var purchaseManager = SlideshowPurchaseManager.shared
    @FocusState private var focusedEffect: SlideshowImageEffect?
    @State private var previewEffect: SlideshowImageEffect?
    @State private var highlightedEffect: SlideshowImageEffect?
    @State private var showingPurchase = false
    @State private var previewID = UUID()

    private var selectedEffect: SlideshowImageEffect {
        SlideshowImageEffect(rawValue: imageEffect) ?? .none
    }

    var body: some View {
        HStack(alignment: .top, spacing: 32) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Slideshow Effects").font(.title2.bold()).padding(.bottom, 12)
                    ForEach(SlideshowImageEffect.allCases, id: \.self) { effect in
                        Button {
                            if effect.requiresSlideshowPack && !purchaseManager.hasSlideshowPack {
                                if returnToPurchase { dismiss() } else { showingPurchase = true }
                            } else {
                                imageEffect = effect.rawValue
                                dismiss()
                            }
                        } label: {
                            HStack {
                                Text(effect.displayName)
                                Spacer()
                                if effect == selectedEffect {
                                    Image(systemName: "checkmark")
                                        .accessibilityLabel("Selected")
                                }
                                if effect.requiresSlideshowPack && !purchaseManager.hasSlideshowPack {
                                    Image(systemName: "lock.fill")
                                        .accessibilityLabel("Immich Gallery+ required")
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(SettingsActionButtonStyle())
                        .focused($focusedEffect, equals: effect)
                    }
                }
                // tvOS enlarges focused buttons; leave room for the focus effect.
                .padding(.horizontal, 25)
                .padding(.vertical, 18)
            }
            .frame(width: 410)
            .focusSection()

            VStack(alignment: .leading, spacing: 20) {
                // Reserve the same space whether the purchase action is present
                // or not, so switching effects never moves the preview.
                ZStack(alignment: .trailing) {
                    if let effect = highlightedEffect,
                       effect.requiresSlideshowPack && !purchaseManager.hasSlideshowPack {
                        Button("Get Immich Gallery+") {
                            if returnToPurchase { dismiss() } else { showingPurchase = true }
                        }
                        .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                        .padding(.horizontal, 20)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 100, maxHeight: 100, alignment: .trailing)

                ZStack {
                    Color.black
                    if let previewEffect {
                        SlideshowView(previewEffect: previewEffect)
                            .id(previewID)
                            .allowsHitTesting(false)
                    } else {
                        ProgressView("Loading preview…").foregroundStyle(.white)
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(.white.opacity(0.35), lineWidth: 2)
                        .allowsHitTesting(false)
                }

                if let effect = highlightedEffect {
                    Text(effect.requiresSlideshowPack && !purchaseManager.hasSlideshowPack
                         ? "Included with Immich Gallery+"
                         : effect == selectedEffect ? "Currently selected" : "Select to apply this effect")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusSection()
        }
        .padding(.horizontal, 60)
        .padding(.vertical, 45)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black.ignoresSafeArea())
        .presentationBackground(.black)
        .onAppear { focusedEffect = selectedEffect }
        .task(id: focusedEffect) {
            guard let effect = focusedEffect else { return }
            highlightedEffect = effect
            // Keep the current preview and its frame visible during quick swipes.
            // Avoid starting image downloads for each item during a quick swipe.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            startPreview(effect)
        }
        .sheet(isPresented: $showingPurchase) { SlideshowPackPurchaseView() }
    }

    private func startPreview(_ effect: SlideshowImageEffect) {
        previewID = UUID()
        previewEffect = effect
    }
}
