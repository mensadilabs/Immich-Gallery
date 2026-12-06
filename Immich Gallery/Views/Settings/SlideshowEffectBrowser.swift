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
    @State private var slideshowInterval: Double = UserDefaults.standard.object(forKey: UserDefaultsKeys.slideshowInterval) as? Double ?? 8.0
    @AppStorage(UserDefaultsKeys.slideshowBackgroundColor) private var slideshowBackgroundColor = "white"
    @AppStorage(UserDefaultsKeys.use24HourClock) private var use24HourClock = true
    @AppStorage(UserDefaultsKeys.enableSlideshowShuffle) private var enableSlideshowShuffle = false
    @AppStorage(UserDefaultsKeys.hideImageOverlay) private var hideImageOverlay = true
    @State private var showingPerformanceAlert = false

    init(imageEffect: Binding<String>, returnToPurchase: Bool = false) {
        self._imageEffect = imageEffect
        self.returnToPurchase = returnToPurchase
    }

    private var selectedEffect: SlideshowImageEffect {
        SlideshowImageEffect(rawValue: imageEffect) ?? .none
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 32) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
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
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                Spacer(minLength: 12)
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
                        .font(.system(size: 29, weight: effect == selectedEffect ? .semibold : .medium))
                        .buttonStyle(SettingsActionButtonStyle())
                        .focused($focusedEffect, equals: effect)
                    }
                }
                        // tvOS enlarges focused buttons; leave room for the focus effect.
                        .padding(.horizontal, 25)
                        .padding(.vertical, 18)
                }
                .frame(width: 360)
                .focusSection()

                VStack(alignment: .leading, spacing: 12) {
                    ZStack {
                        Color.black
                        if let previewEffect {
                            SlideshowView(previewEffect: previewEffect, previewOverlays: !UserDefaults.standard.hideImageOverlay)
                                .id(previewID)
                                .allowsHitTesting(false)
                        } else {
                            ProgressView("Loading preview…").foregroundStyle(.white)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(.white.opacity(0.35), lineWidth: 2)
                            .allowsHitTesting(false)
                    }

                    ZStack(alignment: .trailing) {
                        if let effect = highlightedEffect,
                           effect.requiresSlideshowPack && !purchaseManager.hasSlideshowPack {
                            Button("Get Immich Gallery+") {
                                if returnToPurchase { dismiss() } else { showingPurchase = true }
                            }
                            .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48, alignment: .trailing)

                    slideshowSettingsCards
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 36)
                .focusSection()
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 60)
        .padding(.vertical, 36)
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
        .alert("Performance Warning", isPresented: $showingPerformanceAlert) {
            Button("Cancel", role: .cancel) {
                slideshowBackgroundColor = "black"
                UserDefaults.standard.slideshowBackgroundColor = "black"
            }
            Button("Enable Auto Color") { }
        } message: {
            Text("Auto background color analyzes each image and may affect performance with large photos.")
        }
    }

    private var slideshowSettingsCards: some View {
        HStack(alignment: .center, spacing: 14) {
            settingCard(title: "DURATION", symbol: "timer") {
                HStack(spacing: 10) {
                    Button {
                        slideshowInterval = max(1, slideshowInterval - 1)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                    Text("\(Int(slideshowInterval))s")
                        .monospacedDigit()
                        .frame(minWidth: 52)
                    Button {
                        slideshowInterval = min(60, slideshowInterval + 1)
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle())
                }
                .font(.system(size: 27, weight: .semibold))
                .onChange(of: slideshowInterval) { _, value in
                    UserDefaults.standard.set(value, forKey: UserDefaultsKeys.slideshowInterval)
                }
            }

            settingCard(title: "BACKGROUND", symbol: "paintpalette.fill") {
                HStack(spacing: 10) {
                    Picker("Background", selection: $slideshowBackgroundColor) {
                        ForEach(["auto", "black", "white", "gray", "blue", "purple"], id: \.self) { color in
                            Text(color.capitalized).tag(color)
                        }
                    }
                    .pickerStyle(.menu)
                    .buttonStyle(SettingsActionButtonStyle())
                    .fixedSize()
                    .onChange(of: slideshowBackgroundColor) { _, value in
                        UserDefaults.standard.slideshowBackgroundColor = value
                        if value == "auto" { showingPerformanceAlert = true }
                    }

                    Group {
                        if slideshowBackgroundColor == "auto" {
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(
                                        colors: [.red, .orange, .yellow, .green, .blue, .purple],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ))
                                Image(systemName: "paintpalette.fill")
                                    .foregroundStyle(.white)
                                    .font(.system(size: 15, weight: .semibold))
                            }
                        } else {
                            Circle().fill(backgroundColor(for: slideshowBackgroundColor))
                        }
                    }
                    .frame(width: 28, height: 28)
                    .overlay(Circle().stroke(.white.opacity(0.45), lineWidth: 1))
                }
            }

            settingCard(title: "SHUFFLE", symbol: "shuffle") {
                twoStateSwitch(isOn: $enableSlideshowShuffle, offTitle: "Off", onTitle: "On", symbol: "shuffle")
                    .onChange(of: enableSlideshowShuffle) { _, value in
                        UserDefaults.standard.enableSlideshowShuffle = value
                    }
            }

            settingCard(title: "CLOCK", symbol: "clock") {
                twoStateSwitch(isOn: $use24HourClock, offTitle: "12 Hour", onTitle: "24 Hour", symbol: "clock")
                    .onChange(of: use24HourClock) { _, value in
                        UserDefaults.standard.use24HourClock = value
                    }
            }

            settingCard(title: "OVERLAYS", symbol: "eye") {
                twoStateSwitch(
                    isOn: Binding(
                        get: { !hideImageOverlay },
                        set: { hideImageOverlay = !$0 }
                    ),
                    offTitle: "Hidden",
                    onTitle: "Shown",
                    symbol: "eye"
                )
                .onChange(of: hideImageOverlay) { _, value in
                    UserDefaults.standard.hideImageOverlay = value
                }
            }
        }
    }

    private func twoStateSwitch(
        isOn: Binding<Bool>,
        offTitle: String,
        onTitle: String,
        symbol: String
    ) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                Text(isOn.wrappedValue ? onTitle : offTitle)
            }
            .font(.system(size: 22, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(SettingsActionButtonStyle())
    }

    private func backgroundColor(for name: String) -> Color {
        switch name {
        case "black": .black
        case "white": .white
        case "gray": .gray
        case "blue": .blue
        case "purple": .purple
        default: .black
        }
    }

    private func settingCard<Content: View>(
        title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 10) {
            Label(title, systemImage: symbol)
                .font(.system(size: 18, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            content()
                .font(.system(size: 24, weight: .semibold))
                .buttonStyle(SettingsActionButtonStyle())
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func startPreview(_ effect: SlideshowImageEffect) {
        previewID = UUID()
        previewEffect = effect
    }
}
