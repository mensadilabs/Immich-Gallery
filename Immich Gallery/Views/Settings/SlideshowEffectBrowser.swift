import SwiftUI

/// Shared effect browser for settings and the Immich Gallery+ purchase screen.
struct SlideshowEffectBrowser: View {
    @Binding var imageEffect: String
    var returnToPurchase = false
    var launchContext: SlideshowLaunchContext? = nil
    var albumId: String? = nil
    var personId: String? = nil
    var tagId: String? = nil
    var city: String? = nil
    var startingIndex: Int = 0
    var isFavorite = false
    var isLocked = false
    var folderPath: String? = nil
    var sourceTitle: String? = nil
    var onStart: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var purchaseManager = SlideshowPurchaseManager.shared
    @FocusState private var focusedEffect: SlideshowImageEffect?
    @State private var selectedEffect: SlideshowImageEffect
    @State private var previewEffect: SlideshowImageEffect?
    @State private var highlightedEffect: SlideshowImageEffect?
    @State private var showingPurchase = false
    @State private var previewID = UUID()
    @State private var previewLoadCompleted = false
    @State private var isLaunchingSlideshow = false
    @State private var slideshowInterval: Double = UserDefaults.standard.object(forKey: UserDefaultsKeys.slideshowInterval) as? Double ?? 8.0
    @AppStorage(UserDefaultsKeys.slideshowBackgroundColor) private var slideshowBackgroundColor = "white"
    @AppStorage(UserDefaultsKeys.use24HourClock) private var use24HourClock = true
    @AppStorage(UserDefaultsKeys.showCurrentTimeWidget) private var showCurrentTimeWidget = true
    @AppStorage(UserDefaultsKeys.immersiveClockStyle) private var immersiveClockStyle = ImmersiveClockStyle.immersive.rawValue
    @AppStorage(UserDefaultsKeys.enableSlideshowShuffle) private var enableSlideshowShuffle = false
    @AppStorage(UserDefaultsKeys.artModeDimPercentage) private var artModeDimPercentage = 35
    @AppStorage(UserDefaultsKeys.artModeLevel) private var artModeLevel = "off"
    @State private var showingPerformanceAlert = false

    init(
        imageEffect: Binding<String>,
        returnToPurchase: Bool = false,
        launchContext: SlideshowLaunchContext? = nil,
        albumId: String? = nil,
        personId: String? = nil,
        tagId: String? = nil,
        city: String? = nil,
        startingIndex: Int = 0,
        isFavorite: Bool = false,
        isLocked: Bool = false,
        folderPath: String? = nil,
        sourceTitle: String? = nil,
        onStart: (() -> Void)? = nil
    ) {
        self._imageEffect = imageEffect
        self._selectedEffect = State(initialValue: SlideshowImageEffect.fromStoredValue(imageEffect.wrappedValue) ?? .none)
        self.returnToPurchase = returnToPurchase
        self.launchContext = launchContext
        self.albumId = albumId
        self.personId = personId
        self.tagId = tagId
        self.city = city
        self.startingIndex = startingIndex
        self.isFavorite = isFavorite
        self.isLocked = isLocked
        self.folderPath = folderPath
        self.sourceTitle = sourceTitle
        self.onStart = onStart
    }

    var body: some View {
        ZStack {
            previewBackground

            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 32) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(SlideshowImageEffect.allCases, id: \.self) { effect in
                        Button {
                            if effect.requiresSlideshowPack && !purchaseManager.hasSlideshowPack {
                                if returnToPurchase { dismiss() } else { showingPurchase = true }
                            } else {
                                selectedEffect = effect
                                imageEffect = effect.rawValue
                            }
                        } label: {
                            HStack {
                                Text(LocalizedStringKey(effect.displayName))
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
                        .font(.system(size: 29, weight: .bold))
                        .buttonStyle(SettingsActionButtonStyle(isPremium: effect.requiresSlideshowPack))
                        .focused($focusedEffect, equals: effect)
                    }
                }
                        // tvOS enlarges focused buttons; leave room for the focus effect.
                        .padding(.horizontal, 25)
                        .padding(.vertical, 18)
                }
                .frame(width: 360)
                .background {
                    effectListGlassSurface
                }
                .focusSection()

                VStack(alignment: .center, spacing: 12) {
                    Color.clear
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .allowsHitTesting(false)

                    slideshowSettingsCards

                    if onStart != nil {
                        Button {
                            onStart?()
                            isLaunchingSlideshow = true
                        } label: {
                            VStack(spacing: 6) {
                                Label("Start Slideshow", systemImage: "play.fill")
                                    .font(.system(size: 28, weight: .bold))
                                Text("or press Play/Pause anywhere to start slideshow")
                                    .font(.system(size: 20, weight: .medium))
                            }
                            .frame(maxWidth: .infinity, minHeight: 72)
                        }
                        .buttonStyle(ClearGlassActionButtonStyle())
                    }
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .focusSection()
            }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, 60)
            .padding(.vertical, 36)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .presentationBackground(.black)
        .onAppear {
            previewEffect = selectedEffect
            previewLoadCompleted = true
            focusedEffect = selectedEffect
        }
        .onPlayPauseCommand {
            guard !isLaunchingSlideshow, !showingPurchase, !showingPerformanceAlert else { return }
            if let onStart {
                onStart()
            } else {
                NotificationCenter.default.post(
                    name: NSNotification.Name(NotificationNames.pauseInactivityMonitoring),
                    object: nil
                )
            }
            isLaunchingSlideshow = true
        }
        .onChange(of: imageEffect) { _, value in
            selectedEffect = SlideshowImageEffect.fromStoredValue(value) ?? .none
        }
        .task(id: focusedEffect) {
            guard !isLaunchingSlideshow, let effect = focusedEffect else { return }
            highlightedEffect = effect
            // Keep the current preview and its frame visible during quick swipes.
            // Avoid starting image downloads for each item during a quick swipe.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, !isLaunchingSlideshow else { return }
            startPreview(effect)
        }
        .fullScreenCover(isPresented: $isLaunchingSlideshow) {
            SlideshowView(
                albumId: albumId,
                personId: personId,
                tagId: tagId,
                city: city,
                startingIndex: startingIndex,
                isFavorite: isFavorite,
                isLocked: isLocked,
                folderPath: folderPath,
                launchContext: launchContext,
                sourceTitle: sourceTitle
            )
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

    private var previewBackground: some View {
        ZStack {
            Color.black
            if !isLaunchingSlideshow, previewLoadCompleted, let previewEffect {
                SlideshowView(
                    albumId: albumId,
                    personId: personId,
                    tagId: tagId,
                    city: city,
                    startingIndex: startingIndex,
                    isFavorite: isFavorite,
                    isLocked: isLocked,
                    folderPath: folderPath,
                    launchContext: launchContext,
                    sourceTitle: sourceTitle,
                    previewEffect: previewEffect,
                    previewOverlays: true
                )
                .id(previewID)
            } else if !isLaunchingSlideshow {
                ProgressView(previewLoadCompleted ? "Preparing preview…" : "Loading preview…")
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var effectListGlassSurface: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Color.clear
            .background {
                if #available(tvOS 26.0, *) {
                    Color.clear.glassEffect(.clear.tint(.black.opacity(0.4)), in: shape)
                } else {
                    shape.fill(.ultraThinMaterial)
                        .overlay(shape.fill(.black.opacity(0.12)))
                        .overlay(shape.strokeBorder(.white.opacity(0.2), lineWidth: 1))
                }
            }
    }

    private func glassSurface(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return shape
            .fill(.ultraThinMaterial)
            .overlay(shape.fill(.black.opacity(0.3)))
            .overlay(shape.strokeBorder(.white.opacity(0.2), lineWidth: 1))
    }

    private var slideshowSettingsCards: some View {
        HStack(alignment: .center, spacing: 14) {
            settingCard(title: "DURATION", symbol: "timer") {
                if !(highlightedEffect ?? previewEffect ?? selectedEffect).usesSlideshowDuration {
                    VStack(spacing: 4) {
                        Text("Not used")
                            .font(.system(size: 22, weight: .semibold))
                        Text("Continuous motion")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Duration unavailable. Floating uses continuous motion.")
                } else {
                    HStack(spacing: 10) {
                        Button {
                            slideshowInterval = max(1, slideshowInterval - 1)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                        }
                        .buttonStyle(CustomFocusButtonStyle())
                        Text("\(Int(slideshowInterval))s")
                            .monospacedDigit()
                            .frame(minWidth: 52)
                        Button {
                            slideshowInterval = min(60, slideshowInterval + 1)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .buttonStyle(CustomFocusButtonStyle())
                    }
                    .font(.system(size: 27, weight: .semibold))
                    .onChange(of: slideshowInterval) { _, value in
                        UserDefaults.standard.set(value, forKey: UserDefaultsKeys.slideshowInterval)
                    }
                }
            }

            settingCard(title: "BACKGROUND", symbol: "paintpalette.fill") {
                switch (highlightedEffect ?? previewEffect ?? selectedEffect).backgroundStyle {
                case .photoBlur:
                    fixedBackgroundLabel("Blur")
                case .photoBlurAndBlack:
                    fixedBackgroundLabel("Photo blur & black")
                case .darkWall:
                    fixedBackgroundLabel("Dark wall")
                case .black:
                    fixedBackgroundLabel("Black")
                case .selectable:
                    HStack(spacing: 10) {
                        Picker("Background", selection: $slideshowBackgroundColor) {
                            ForEach(SlideshowBackground.allCases, id: \.self) { background in
                                Text(LocalizedStringKey(background.rawValue.capitalized)).tag(background.rawValue)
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
                            } else if slideshowBackgroundColor == SlideshowBackground.blur.rawValue {
                                ZStack {
                                    Circle().fill(.gray.gradient)
                                    Image(systemName: "photo.fill")
                                        .foregroundStyle(.white)
                                        .font(.system(size: 13, weight: .semibold))
                                }
                            } else {
                                Circle().fill(backgroundColor(for: slideshowBackgroundColor))
                            }
                        }
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(.white.opacity(0.45), lineWidth: 1))
                        .accessibilityHidden(true)
                    }
                }
            }

            settingCard(title: "SHUFFLE", symbol: "shuffle") {
                Toggle("Shuffle", isOn: $enableSlideshowShuffle)
                    .labelsHidden()
                    .onChange(of: enableSlideshowShuffle) { _, value in
                        UserDefaults.standard.enableSlideshowShuffle = value
                    }
            }

            settingCard(title: "CLOCK", symbol: "clock") {
                if !(highlightedEffect ?? previewEffect ?? selectedEffect).usesSlideshowOverlays {
                    Text("Not used")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Clock unavailable for this effect")
                } else {
                    Picker("Clock", selection: Binding(
                        get: { SlideshowClockFormat(showClock: showCurrentTimeWidget, use24HourClock: use24HourClock) },
                        set: { format in
                            if format != .off {
                                use24HourClock = format == .twentyFourHour
                            }
                            showCurrentTimeWidget = format != .off
                        }
                    )) {
                        ForEach(SlideshowClockFormat.allCases, id: \.self) { format in
                            Text(LocalizedStringKey(format.displayName)).tag(format)
                        }
                    }
                    .pickerStyle(.menu)
                    .buttonStyle(SettingsActionButtonStyle())
                }
            }

            settingCard(title: "CLOCK STYLE", symbol: "textformat") {
                if (highlightedEffect ?? previewEffect ?? selectedEffect).supportsClockStyles {
                    Picker("Clock Style", selection: $immersiveClockStyle) {
                        ForEach(ImmersiveClockStyle.allCases, id: \.rawValue) { style in
                            Text(LocalizedStringKey(style.displayName)).tag(style.rawValue)
                        }
                    }
                    .pickerStyle(.menu)
                    .buttonStyle(SettingsActionButtonStyle())
                } else {
                    Text("Not used")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Clock styles available for Immersive and Origami")
                }
            }

            settingCard(title: "DIM", symbol: "circle.lefthalf.filled") {
                if artModeLevel == "automatic" {
                    Text("Automatic")
                        .font(.system(size: 22, weight: .semibold))
                } else {
                    HStack(spacing: 10) {
                        Button {
                            artModeDimPercentage = max(0, artModeDimPercentage - 5)
                            UserDefaults.standard.artModeLevel = artModeDimPercentage == 0 ? "off" : "custom"
                        } label: {
                            Image(systemName: "minus.circle.fill")
                        }
                        .buttonStyle(CustomFocusButtonStyle())

                        Text("\(artModeDimPercentage)%")
                            .font(.system(size: 22, weight: .semibold))
                            .monospacedDigit()
                            .frame(minWidth: 70)

                        Button {
                            artModeDimPercentage = min(100, artModeDimPercentage + 5)
                            UserDefaults.standard.artModeLevel = "custom"
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .buttonStyle(CustomFocusButtonStyle())
                    }
                    .font(.system(size: 27, weight: .semibold))
                }
            }
        }
    }

    private func fixedBackgroundLabel(_ title: String) -> some View {
        Text(LocalizedStringKey(title))
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .accessibilityLabel("Background: \(title), not adjustable")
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
        title: LocalizedStringKey,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 10) {
            Label(title, systemImage: symbol)
                .font(.system(size: 18, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .tracking(0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: true, vertical: false)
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
        .background {
            glassSurface(cornerRadius: 14)
        }
    }

    private func startPreview(_ effect: SlideshowImageEffect) {
        previewID = UUID()
        previewEffect = effect
        previewLoadCompleted = true
    }
}

private struct ClearGlassActionButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let label = configuration.label
            .foregroundStyle(isFocused ? Color.black : Color.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)

        label
            .background {
                if isFocused {
                    shape.fill(.white)
                } else if #available(tvOS 26.0, *) {
                    Color.clear.glassEffect(.clear.interactive(), in: shape)
                } else {
                    shape.fill(.ultraThinMaterial)
                        .overlay(shape.strokeBorder(.white.opacity(0.25), lineWidth: 1))
                }
            }
        .scaleEffect(isFocused ? 1.025 : 1)
        .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}
