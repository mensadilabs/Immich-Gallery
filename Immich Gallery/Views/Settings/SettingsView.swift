//
//  SettingsView.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-06-29.
//
//⁠‌‌​​​​‌​‌​‌​‌​​‌​‌‌​‌‌​‌​‌‌​​‌​‌​‌‌​‌‌‌​​‌‌‌​​‌‌​‌‌​​​​‌​‌‌​​‌​​​‌‌​‌​​‌​‌‌​‌‌​​​‌‌​​​​‌​‌‌​​​‌​​‌‌‌​​‌‌⁠


import SwiftUI
import TVServices

// MARK: - Reusable Components

struct InformationalBanner: View {
    let message: LocalizedStringKey
    var tint: Color = .yellow

    var body: some View {
        Label(message, systemImage: "info.circle.fill")
            .font(.caption)
            .foregroundStyle(tint)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.1))
            .cornerRadius(10)
    }
}

struct SettingsRow: View {
    let icon: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let content: AnyView
    let isOn: Bool
    
    init(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey, content: AnyView, isOn: Bool = false) {
            self.icon = icon
            self.title = title
            self.subtitle = subtitle
            self.content = content
            self.isOn = isOn
        }

    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(isOn ? .green : .blue)
                .font(.title3)
                .frame(width: 24)
                .padding()
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .foregroundColor(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            content
        }
        .padding(16)
        .background(isOn ? Color.green.opacity(0.05): Color.gray.opacity(0.05))
        .cornerRadius(12)
    }
}

// MARK: - Main Settings View

struct SettingsView: View {
    @ObservedObject private var thumbnailCache = ThumbnailCache.shared
    @ObservedObject private var purchaseManager = SlideshowPurchaseManager.shared
    @State private var showingSlideshowPack = false
    @ObservedObject var authService: AuthenticationService
    @ObservedObject var userManager: UserManager
    @State private var showingClearCacheAlert = false
    @State private var showingDeleteUserAlert = false
    @State private var userToDelete: SavedUser?
    @State private var showingSignIn = false
    @State private var showingWhatsNew = false
    @State private var showingVisibleTabs = false
    @State private var showingPrivacyPINSetup = false
    @State private var slideshowConfigResult: SlideshowConfigLoadResult?
    @State private var hasLocalSlideshowConfig = false
    @State private var showingSlideshowSources = false

    private var slideshowConfigStore: SlideshowConfigStore? {
        userManager.currentUser.map { SlideshowConfigStore(userID: $0.id) }
    }
    @AppStorage(UserDefaultsKeys.appLanguage) private var appLanguage = AppLanguage.system.rawValue
    @AppStorage(UserDefaultsKeys.showCurrentTimeWidget) private var showCurrentTimeWidget = true
    @AppStorage(UserDefaultsKeys.photoDateDisplayMode) private var photoDateDisplayMode = "dateAndTime"
    @AppStorage(UserDefaultsKeys.showLocationOverlay) private var showLocationOverlay = true
    @AppStorage(UserDefaultsKeys.showPeopleOverlay) private var showPeopleOverlay = true
    @State private var slideshowInterval: Double = UserDefaults.standard.object(forKey: "slideshowInterval") as? Double ?? 8.0
    @AppStorage("slideshowBackgroundColor") private var slideshowBackgroundColor = "white"
    @AppStorage(UserDefaultsKeys.showPhotosTab) private var showPhotosTab = true
    @AppStorage(UserDefaultsKeys.showAlbumsTab) private var showAlbumsTab = true
    @AppStorage(UserDefaultsKeys.showPeopleTab) private var showPeopleTab = true
    @AppStorage(UserDefaultsKeys.showTagsTab) private var showTagsTab = false
    @AppStorage(UserDefaultsKeys.showFoldersTab) private var showFoldersTab = false
    @AppStorage(UserDefaultsKeys.showExploreTab) private var showExploreTab = true
    @AppStorage(UserDefaultsKeys.showMemoriesTab) private var showMemoriesTab = true
    @AppStorage(UserDefaultsKeys.showSearchTab) private var showSearchTab = true
    @AppStorage(UserDefaultsKeys.showFunTab) private var showFunTab = true
    @AppStorage(UserDefaultsKeys.defaultStartupTab) private var defaultStartupTab = "photos"
    @AppStorage("use24HourClock") private var use24HourClock = true
    @AppStorage(UserDefaultsKeys.slideshowImageEffect) private var slideshowImageEffect = UserDefaults.standard.slideshowImageEffect.rawValue
    @AppStorage("enableSlideshowShuffle") private var enableSlideshowShuffle = false
    @AppStorage(UserDefaultsKeys.reverseFullscreenHorizontalNavigation) private var reverseFullscreenHorizontalNavigation = false
    @AppStorage(UserDefaultsKeys.videoPlaybackMode) private var videoPlaybackMode = VideoPlaybackMode.preferTranscoded.rawValue
    @AppStorage(UserDefaultsKeys.loopVideos) private var loopVideos = false
    @AppStorage(UserDefaultsKeys.lockupThumbnailMode) private var lockupThumbnailMode = LockupThumbnailMode.current.rawValue
    @AppStorage("privacyScreenEnabled") private var privacyScreenEnabled = false
    @AppStorage("privacyScreenPIN") private var privacyScreenPIN = ""
    @AppStorage(UserDefaultsKeys.appBackgroundStyle) private var appBackgroundStyle = AppBackgroundStyle.graphite.rawValue
    @AppStorage("navigationStyle") private var navigationStyle = NavigationStyle.tabs.rawValue
    @AppStorage("enableTopShelf", store: UserDefaults(suiteName: AppConstants.appGroupIdentifier)) private var enableTopShelf = true
    @AppStorage("topShelfStyle", store: UserDefaults(suiteName: AppConstants.appGroupIdentifier)) private var topShelfStyle = "sectioned"
    @AppStorage("topShelfImageSelection", store: UserDefaults(suiteName: AppConstants.appGroupIdentifier)) private var topShelfImageSelection = "recent"
    @AppStorage(UserDefaultsKeys.topShelfAlbumId, store: UserDefaults(suiteName: AppConstants.appGroupIdentifier)) private var topShelfAlbumId = ""
    @AppStorage(UserDefaultsKeys.topShelfAlbumName, store: UserDefaults(suiteName: AppConstants.appGroupIdentifier)) private var topShelfAlbumName = ""
    @State private var topShelfAlbums: [ImmichAlbum] = []
    @State private var isLoadingTopShelfAlbums = false
    @AppStorage(UserDefaultsKeys.autoSlideshowTimeout) private var autoSlideshowTimeout: Int = 0 // 0 = off
    @AppStorage(UserDefaultsKeys.launchIntoSlideshow) private var launchIntoSlideshow: Bool = false
    @AppStorage(UserDefaultsKeys.showDiagnosticsOverlay) private var showDiagnosticsOverlay = false
    @AppStorage("artModeLevel") private var artModeLevel = "off"
    @AppStorage(UserDefaultsKeys.artModeDimPercentage) private var artModeDimPercentage = 35
    @AppStorage(UserDefaultsKeys.artModeDayDimPercentage) private var artModeDayDimPercentage = 15
    @AppStorage(UserDefaultsKeys.artModeNightDimPercentage) private var artModeNightDimPercentage = 35
    @AppStorage("artModeDayStart") private var artModeDayStart = 7
    @AppStorage("artModeNightStart") private var artModeNightStart = 20
    @FocusState private var isMinusFocused: Bool
    @FocusState private var isPlusFocused: Bool
    @FocusState private var focusedColor: String?

    private func dimLevelControls(_ percentage: Binding<Int>, label: String, onChange: (() -> Void)? = nil) -> some View {
        HStack(spacing: 12) {
            Button {
                percentage.wrappedValue = max(0, percentage.wrappedValue - 5)
                onChange?()
            } label: {
                Image(systemName: "minus.circle.fill")
            }
            .buttonStyle(SettingsActionButtonStyle())
            .accessibilityLabel("Decrease \(label) dim level")

            Text("\(percentage.wrappedValue)%")
                .font(.headline.monospacedDigit())
                .frame(minWidth: 70)
                .accessibilityLabel("\(label) dim level")
                .accessibilityValue("\(percentage.wrappedValue) percent")

            Button {
                percentage.wrappedValue = min(100, percentage.wrappedValue + 5)
                onChange?()
            } label: {
                Image(systemName: "plus.circle.fill")
            }
            .buttonStyle(SettingsActionButtonStyle())
            .accessibilityLabel("Increase \(label) dim level")
        }
    }

    private var visibleTabs: Set<TabName> {
        var tabs = Set<TabName>()
        if showPhotosTab { tabs.insert(.photos) }
        if showAlbumsTab { tabs.insert(.albums) }
        if showPeopleTab { tabs.insert(.people) }
        if showTagsTab { tabs.insert(.tags) }
        if showFoldersTab { tabs.insert(.folders) }
        if showExploreTab { tabs.insert(.explore) }
        if showMemoriesTab { tabs.insert(.memories) }
        if showSearchTab { tabs.insert(.search) }
        if showFunTab { tabs.insert(.fun) }
        return tabs
    }

    private var visibleTabsSummary: Text {
        Text("\(visibleTabs.count) visible")
    }
    
    private var serverInfoSection: some View {
        Button(action: {
            refreshServerConnection()
        }) {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Color.gray.opacity(0.1))
                        .frame(width: 100, height: 100)
                    
                    Image(systemName: authService.baseURL.lowercased().hasPrefix("https") ? "lock.fill" : "lock.open.fill")
                        .foregroundColor(authService.baseURL.lowercased().hasPrefix("https") ? .green : .red)
                        .font(.system(size: 100 * 0.4))
                }
                .padding(.trailing, 10)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(authService.baseURL)
                        .font(.headline)
                        .foregroundColor(.primary)

                    if purchaseManager.hasSlideshowPack {
                        Text("Immich Gallery+")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Immich Gallery Plus unlocked")
                    }
                }
                
                Spacer()
                
                Label("Refresh", systemImage: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.title3)
            }
            .padding()
            .background {
                if purchaseManager.hasSlideshowPack {
                    PlusCardBackground(cornerRadius: 0, showsBorder: false)
                } else {
                    RoundedRectangle(cornerRadius: 12).fill(Color.green.opacity(0.05))
                }
            }
        }
        .buttonStyle(CardButtonStyle())
    }
    private var slideshowPackSection: some View {
        Button {
            showingSlideshowPack = true
        } label: {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Color.blue.opacity(0.1))
                        .frame(width: 100, height: 100)
                    Image(systemName: "sparkles.tv")
                        .foregroundColor(.blue)
                        .font(.system(size: 40))
                }
                .padding(.trailing, 10)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Get Immich Gallery+")
                        .font(.headline)
                    Text("Unlock five slideshow effects")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.blue)
                    .font(.title3)
            }
            .padding()
            .background(Color.blue.opacity(0.05))
            .cornerRadius(12)
        }
        .buttonStyle(CardButtonStyle())
    }

    private var userActionsSection: some View {
        VStack(spacing: 16) {
            if userManager.savedUsers.count > 0 {
                ForEach(userManager.savedUsers, id: \.id) { user in
                    userRow(user: user)
                }
            }
            
            Button(action: {
                showingSignIn = true
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "person.badge.plus")
                        .font(.title2)
                        .foregroundColor(.blue)
                    Text("Add User")
                        .font(.caption)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(Color.blue.opacity(0.1))
                .cornerRadius(12)
            }
            .buttonStyle(CardButtonStyle())
        }
    }
    
    private func userRow(user: SavedUser) -> some View {
        HStack {
            Button(action: {
                switchToUser(user)
            }) {
                HStack {
                    HStack(spacing: 16) {
                        ProfileImageView(
                            userId: user.id,
                            authType: user.authType,
                            size: 100,
                            profileImageData: user.profileImageData
                        )
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Badge(
                                    user.authType == .apiKey ? "API Key" : "Password",
                                    color: user.authType == .apiKey ? Color.orange : Color.blue
                                )
                                
                                Text(user.name)
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.primary)
                            }
                            
                            Text(user.email)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            
                            Text(user.serverURL)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    
                    Spacer()
                    
                    if userManager.currentUser?.id == user.id {
                        Badge("Active", color: Color.green)
                    } else {
                        Image(systemName: "arrow.right.circle")
                            .foregroundColor(user.authType == .apiKey ? .orange : .blue)
                            .font(.title3)
                    }
                }
                .padding()
                .background {
                    let accentColor = user.authType == .apiKey ? Color.orange : Color.blue
                    RoundedRectangle(cornerRadius: 12)
                        .fill(accentColor.opacity(0.05))
                }
            }
            .buttonStyle(CardButtonStyle())
            
            Button(action: {
                userToDelete = user
                showingDeleteUserAlert = true
            }) {
                Image(systemName: "trash")
                    .foregroundColor(.red)
                    .font(.title2)
                    .padding(8)
            }
            .buttonStyle(CardButtonStyle())
        }
    }
    
    private var footerSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                Text("Powered by")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Text("Maple Syrup")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
                
                Text("🍁")
                    .font(.caption)
            }
        }
        .padding(.vertical, 20)
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                SharedGradientBackground()
                    .ignoresSafeArea()
                
                ScrollView {
                    LazyVStack(spacing: 30) {
                        
                        serverInfoSection
                        if !purchaseManager.hasSlideshowPack {
                            slideshowPackSection
                        }
                        userActionsSection
                        
                        // Interface Settings Section
                        SettingsSection(title: "Interface") {
                            AnyView(VStack(spacing: 12) {
                                    SettingsRow(
                                        icon: "globe",
                                        title: "Language",
                                        subtitle: "Choose the app language or follow the Apple TV setting.",
                                        content: AnyView(
                                            Picker("Language", selection: $appLanguage) {
                                                Text("System").tag(AppLanguage.system.rawValue)
                                                Text(verbatim: "English").tag(AppLanguage.english.rawValue)
                                                Text(verbatim: "Deutsch").tag(AppLanguage.german.rawValue)
                                            }
                                            .onChange(of: appLanguage) { _, _ in
                                                UserDefaults.standard.set(true, forKey: UserDefaultsKeys.languagePromptCompleted)
                                            }
                                            .pickerStyle(.menu)
                                            .frame(width: 300, alignment: .trailing)
                                        )
                                    )
                                    SettingsRow(
                                        icon: "rectangle.3.group",
                                        title: "Tabs",
                                        subtitle: "Choose visible tabs and the default startup tab",
                                        content: AnyView(
                                            Button(action: { showingVisibleTabs = true }) {
                                                HStack(spacing: 8) {
                                                    visibleTabsSummary
                                                    Image(systemName: "chevron.right")
                                                }
                                            }
                                            .buttonStyle(.bordered)
                                        )
                                    )
                                    SettingsRow(
                                        icon: "photo.on.rectangle",
                                        title: "Lockup Thumbnails",
                                        subtitle: "Choose whether album, people, tag, and folder cards use the current cover or a random matching asset.",
                                        content: AnyView(
                                            Picker("Lockup Thumbnails", selection: $lockupThumbnailMode) {
                                                Text("Current").tag(LockupThumbnailMode.current.rawValue)
                                                Text("Random").tag(LockupThumbnailMode.random.rawValue)
                                            }
                                                .pickerStyle(.menu)
                                                .frame(width: 300, alignment: .trailing)
                                        )
                                    )

                                    SettingsRow(
                                        icon: "paintpalette",
                                        title: "App Background",
                                        subtitle: "Change the background style used across the app",
                                        content: AnyView(
                                            Picker("App Background", selection: $appBackgroundStyle) {
                                                ForEach(AppBackgroundStyle.allCases, id: \.self) { style in
                                                    Text(LocalizedStringKey(style.displayName)).tag(style.rawValue)
                                                }
                                            }
                                                .pickerStyle(.menu)
                                                .frame(width: 300, alignment: .trailing)
                                        )
                                    )

                                    SettingsRow(
                                        icon: "rectangle.split.3x1",
                                        title: "Navigation Style",
                                        subtitle: "Choose between a classic tab bar or the adaptive sidebar layout",
                                        content: AnyView(
                                            Picker("Navigation Style", selection: Binding(
                                                get: { NavigationStyle(rawValue: navigationStyle) ?? .tabs },
                                                set: { navigationStyle = $0.rawValue }
                                            )) {
                                                ForEach(NavigationStyle.allCases, id: \.self) { style in
                                                    Text(LocalizedStringKey(style.displayName)).tag(style)
                                                }
                                            }
                                                .pickerStyle(.menu)
                                                .frame(width: 300, alignment: .trailing)
                                        )
                                    )

                                    SettingsRow(
                                        icon: "lock.shield",
                                        title: "Privacy Screen",
                                        subtitle: "Shows a PIN when you return to the app. It only hides the screen; it does not protect your data.",
                                        content: AnyView(
                                            Button {
                                                if privacyScreenEnabled {
                                                    privacyScreenEnabled = false
                                                    privacyScreenPIN = ""
                                                } else {
                                                    showingPrivacyPINSetup = true
                                                }
                                            } label: {
                                                Text(privacyScreenEnabled ? "Clear PIN and Turn Off" : "Set PIN")
                                            }
                                            .buttonStyle(.bordered)
                                            .sheet(isPresented: $showingPrivacyPINSetup) {
                                                PrivacyPINSetupView(
                                                    onCancel: { showingPrivacyPINSetup = false },
                                                    onSave: { pin in
                                                        privacyScreenPIN = pin
                                                        privacyScreenEnabled = true
                                                        showingPrivacyPINSetup = false
                                                    }
                                                )
                                            }
                                        ),
                                        isOn: privacyScreenEnabled
                                    )

                                    HStack {
                                        Text("Full Screen Viewer")
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        Spacer()
                                    }
                                    .padding(.top, 16)
                                    .padding(.horizontal, 4)

                                    SettingsRow(
                                        icon: "arrow.left.arrow.right",
                                        title: "Reverse Fullscreen Left/Right",
                                        subtitle: "Flip horizontal navigation in the fullscreen image viewer.",
                                        content: AnyView(
                                            Picker("Reverse Fullscreen Left/Right", selection: $reverseFullscreenHorizontalNavigation) {
                                                Text("Off").tag(false)
                                                Text("On").tag(true)
                                            }
                                            .pickerStyle(.menu)
                                            .frame(width: 300, alignment: .trailing)
                                        ),
                                        isOn: reverseFullscreenHorizontalNavigation
                                    )
                                    FullScreenViewerSettings(
                                        photoDateDisplayMode: $photoDateDisplayMode,
                                        showLocationOverlay: $showLocationOverlay,
                                        showPeopleOverlay: $showPeopleOverlay
                                    )
                                }
                            )
                        }
                        
                        SettingsSection(title: "Video Playback") {
                            AnyView(VStack(alignment: .leading, spacing: 12) {
                                SettingsRow(
                                    icon: "play.rectangle",
                                    title: "Video Source",
                                    subtitle: "Prefer transcoded uses the original when no transcode is available.",
                                    content: AnyView(
                                        Picker("Video Source", selection: Binding(
                                            get: { VideoPlaybackMode(rawValue: videoPlaybackMode) ?? .preferTranscoded },
                                            set: { videoPlaybackMode = $0.rawValue }
                                        )) {
                                            ForEach(VideoPlaybackMode.allCases, id: \.self) { mode in
                                                Text(LocalizedStringKey(mode.displayName)).tag(mode)
                                            }
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 350, alignment: .trailing)
                                    )
                                )
                                if VideoPlaybackMode(rawValue: videoPlaybackMode) == .originalOnly {
                                    InformationalBanner(
                                        message: "Expect playback issues; please report them. No transcoded fallback. Requires download permission."
                                    )
                                    .padding(.horizontal, 20)
                                }
                                SettingsRow(
                                    icon: "repeat",
                                    title: "Loop Videos",
                                    subtitle: "Restart videos from the beginning when they finish.",
                                    content: AnyView(
                                        Picker("Loop Videos", selection: $loopVideos) {
                                            Text("Off").tag(false)
                                            Text("On").tag(true)
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 300, alignment: .trailing)
                                    ),
                                    isOn: loopVideos
                                )
                            })
                        }

                        // TopShelf Settings Section
                        SettingsSection(title: "Top Shelf") {
                            AnyView(VStack(spacing: 12) {
                                SettingsRow(
                                    icon: "tv",
                                    title: "Top Shelf Extension",
                                    subtitle: "Choose display style or disable Top Shelf entirely. Compact mode shows a mix of portrait and landscape photos.",
                                    content: AnyView(
                                        Picker("Top Shelf", selection: Binding(
                                            get: { enableTopShelf ? topShelfStyle : "off" },
                                            set: { newValue in
                                                if newValue == "off" {
                                                    enableTopShelf = false
                                                } else {
                                                    enableTopShelf = true
                                                    topShelfStyle = newValue
                                                }
                                            }
                                        )) {
                                            Text("Off").tag("off")
                                            Text("Compact").tag("sectioned")
                                            Text("Fullscreen").tag("carousel")
                                        }
                                            .pickerStyle(.menu)
                                            .frame(width: 300, alignment: .trailing)
                                    ),
                                    isOn: enableTopShelf
                                )
                                
                                SettingsRow(
                                    icon: "photo.on.rectangle.angled",
                                    title: "Image Selection",
                                    subtitle: "Choose recent photos, random photos from your library, or random photos from one album.",
                                    content: AnyView(
                                        Picker("Image Selection", selection: $topShelfImageSelection) {
                                            Text("Recent Photos").tag("recent")
                                            Text("Random Photos").tag("random")
                                            Text("From Album").tag("album")
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 500, alignment: .trailing)
                                        .onChange(of: topShelfImageSelection) { _, newValue in
                                            if newValue == "album" {
                                                Task { await loadTopShelfAlbums() }
                                            }
                                            TVTopShelfContentProvider.topShelfContentDidChange()
                                        }
                                    )
                                )
                                .disabled(!enableTopShelf)

                                SettingsRow(
                                    icon: "rectangle.stack",
                                    title: "Top Shelf Album",
                                    subtitle: "Only photos from this album appear on Top Shelf. If unavailable, no photos are shown.",
                                    content: AnyView(
                                        Picker("Top Shelf Album", selection: Binding(
                                            get: { topShelfAlbumId },
                                            set: { newValue in
                                                topShelfAlbumId = newValue
                                                topShelfAlbumName = topShelfAlbums.first { $0.id == newValue }?.albumName ?? ""
                                                TVTopShelfContentProvider.topShelfContentDidChange()
                                            }
                                        )) {
                                            if topShelfAlbumId.isEmpty {
                                                Text(isLoadingTopShelfAlbums ? "Loading…" : "Choose Album").tag("")
                                            }
                                            // Keep the saved album selectable before the list loads (or if it's gone).
                                            if !topShelfAlbumId.isEmpty && !topShelfAlbums.contains(where: { $0.id == topShelfAlbumId }) {
                                                if topShelfAlbumName.isEmpty {
                                                    Text("Saved Album").tag(topShelfAlbumId)
                                                } else {
                                                    Text(verbatim: topShelfAlbumName).tag(topShelfAlbumId)
                                                }
                                            }
                                            ForEach(topShelfAlbums) { album in
                                                Text(album.albumName).tag(album.id)
                                            }
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 500, alignment: .trailing)
                                    )
                                )
                                .disabled(!enableTopShelf || topShelfImageSelection != "album")
                            })
                        }
                        
                        // Slideshow Settings Section
                        SettingsSection(title: "Slideshow") {
                            AnyView(VStack(spacing: 12) {
                                SettingsRow(
                                    icon: "play.rectangle.on.rectangle",
                                    title: "Launch Into Slideshow",
                                    subtitle: "Start the slideshow automatically when the app opens using your configured sources, or all photos.",
                                    content: AnyView(
                                        Picker("Launch Into Slideshow", selection: $launchIntoSlideshow) {
                                            Text("On").tag(true)
                                            Text("Off").tag(false)
                                        }
                                            .pickerStyle(.menu)
                                            .frame(width: 300, alignment: .trailing)
                                    ),
                                    isOn: launchIntoSlideshow
                                )

                                SettingsRow(
                                    icon: "clock.arrow.circlepath",
                                    title: "Auto-Start Slideshow",
                                    subtitle: "Start the slideshow after inactivity using your configured sources, or all photos.",
                                    content: AnyView(AutoSlideshowTimeoutPicker(timeout: $autoSlideshowTimeout)),
                                    isOn: autoSlideshowTimeout > 0
                                )

                                VStack(alignment: .leading, spacing: 8) {
                                    SettingsRow(
                                        icon: "gearshape.fill",
                                        title: "Auto-Start Slideshow Configuration",
                                        subtitle: "Choose albums and people for automatic slideshows, or use all photos.",
                                        content: AnyView(
                                            Button("Configure") { showingSlideshowSources = true }
                                                .buttonStyle(SettingsActionButtonStyle())
                                                .disabled(slideshowConfigStore == nil)
                                        ),
                                        isOn: slideshowConfigResult.map { if case .configured = $0 { return true }; return false } ?? false
                                    )
                                    if hasLocalSlideshowConfig {
                                        InformationalBanner(
                                            message: "Your slideshow sources are saved in this app. If you previously used the \(AppConstants.configAlbumName) album, you can delete it from your server."
                                        )
                                    }
                                }

                                SlideshowSettings(
                                    slideshowInterval: $slideshowInterval,
                                    slideshowBackgroundColor: $slideshowBackgroundColor,
                                    use24HourClock: $use24HourClock,
                                    showCurrentTimeWidget: $showCurrentTimeWidget,
                                    imageEffect: $slideshowImageEffect,
                                    enableShuffle: $enableSlideshowShuffle,
                                    showsEffectPicker: true,
                                    showsInlineControls: false,
                                    showsClockControl: false,
                                    isMinusFocused: $isMinusFocused,
                                    isPlusFocused: $isPlusFocused,
                                    focusedColor: $focusedColor
                                )
                                .onChange(of: slideshowInterval) { _, newValue in
                                    UserDefaults.standard.set(newValue, forKey: "slideshowInterval")
                                }

                                SettingsRow(
                                    icon: "clock",
                                    title: "Time-Based Dimming",
                                    subtitle: "Use separate dim levels for day and night.",
                                    content: AnyView(
                                        Picker("Time-Based Dimming", selection: Binding(
                                            get: { artModeLevel == "automatic" },
                                            set: { enabled in
                                                artModeLevel = enabled ? "automatic" : (artModeDimPercentage == 0 ? "off" : "custom")
                                            }
                                        )) {
                                            Text("Off").tag(false)
                                            Text("On").tag(true)
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 300, alignment: .trailing)
                                    ),
                                    isOn: artModeLevel == "automatic"
                                )

                                if artModeLevel != "automatic" {
                                    SettingsRow(
                                        icon: "paintbrush",
                                        title: "Dim Level",
                                        subtitle: "Manual dimming from 0% to 100% in 5% steps.",
                                        content: AnyView(
                                            dimLevelControls($artModeDimPercentage, label: "Manual") {
                                                artModeLevel = artModeDimPercentage == 0 ? "off" : "custom"
                                            }
                                        ),
                                        isOn: artModeDimPercentage > 0
                                    )
                                }

                                if artModeLevel == "automatic" {
                                    SettingsRow(
                                        icon: "sun.max",
                                        title: "Day Mode",
                                        subtitle: "Start time and dim level for daytime.",
                                        content: AnyView(
                                            HStack(spacing: 24) {
                                                Picker("Day Start", selection: $artModeDayStart) {
                                                    ForEach(0..<24, id: \.self) { hour in
                                                        Text(String(format: "%02d:00", hour)).tag(hour)
                                                    }
                                                }
                                                .pickerStyle(.menu)
                                                .frame(width: 200, alignment: .trailing)
                                                dimLevelControls($artModeDayDimPercentage, label: "Day")
                                            }
                                        )
                                    )
                                    
                                    SettingsRow(
                                        icon: "moon.stars",
                                        title: "Night Mode",
                                        subtitle: "Start time and dim level for nighttime.",
                                        content: AnyView(
                                            HStack(spacing: 24) {
                                                Picker("Night Start", selection: $artModeNightStart) {
                                                    ForEach(0..<24, id: \.self) { hour in
                                                        Text(String(format: "%02d:00", hour)).tag(hour)
                                                    }
                                                }
                                                .pickerStyle(.menu)
                                                .frame(width: 200, alignment: .trailing)
                                                dimLevelControls($artModeNightDimPercentage, label: "Night")
                                            }
                                        )
                                    )
                                }

                                SlideshowSettings(
                                    slideshowInterval: $slideshowInterval,
                                    slideshowBackgroundColor: $slideshowBackgroundColor,
                                    use24HourClock: $use24HourClock,
                                    showCurrentTimeWidget: $showCurrentTimeWidget,
                                    imageEffect: $slideshowImageEffect,
                                    enableShuffle: $enableSlideshowShuffle,
                                    showsEffectPicker: false,
                                    showsInlineControls: false,
                                    showsClockControl: true,
                                    isMinusFocused: $isMinusFocused,
                                    isPlusFocused: $isPlusFocused,
                                    focusedColor: $focusedColor
                                )
                            })
                        }
                        
                        // Help Section
                        SettingsSection(title: "Help & Support") {
                            AnyView(VStack(spacing: 12) {
                                SettingsRow(
                                    icon: "play.circle",
                                    title: "Start Slideshow",
                                    subtitle: "Press play anywhere in the photo grid to start slideshow from the highlighted image",
                                    content: AnyView(
                                        HStack(spacing: 8) {
                                            Image(systemName: "play.fill")
                                                .font(.title3)
                                            Text("Play/Pause")
                                                .font(.caption)
                                        }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color.blue.opacity(0.1))
                                            .cornerRadius(8)
                                    )
                                )
                                
                                SettingsRow(
                                    icon: "arrow.up.and.down.and.arrow.left.and.right",
                                    title: "Navigate Photos",
                                    subtitle: "Swipe left or right to navigate. Swipe up and down to show hide image details in the fullscreen view",
                                    content: AnyView(
                                        HStack(spacing: 4) {
                                            Image(systemName: "arrow.left")
                                                .foregroundColor(.gray)
                                                .font(.caption)
                                            Image(systemName: "arrow.right")
                                                .foregroundColor(.gray)
                                                .font(.caption)
                                            Image(systemName: "arrow.up")
                                                .foregroundColor(.gray)
                                                .font(.caption)
                                            Image(systemName: "arrow.down")
                                                .foregroundColor(.gray)
                                                .font(.caption)
                                        }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color.gray.opacity(0.1))
                                            .cornerRadius(8)
                                    )
                                )

                                SettingsRow(
                                    icon: "ladybug",
                                    title: "Report an Issue",
                                    subtitle: "Scan with your phone to open https://github.com/mensadilabs/Immich-Gallery/issues",
                                    content: AnyView(
                                        Image("GitHubIssuesQRCode")
                                            .resizable()
                                            .interpolation(.none)
                                            .scaledToFit()
                                            .frame(width: 160, height: 160)
                                            .padding(12)
                                            .background(Color.white)
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                            .accessibilityLabel("QR code for Immich Gallery GitHub Issues")
                                    )
                                )
                                
                                Button(action: {
                                    showingWhatsNew = true
                                }) {
                                    SettingsRow(
                                        icon: "doc.text",
                                        title: "What's New",
                                        subtitle: "View changelog and latest features",
                                        content: AnyView(
                                            HStack(spacing: 8) {
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.blue)
                                                    .font(.caption)
                                            }
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(Color.blue.opacity(0.1))
                                                .cornerRadius(8)
                                        )
                                    )
                                }
                                .buttonStyle(CardButtonStyle())
                                
                                Button(action: {
                                    requestAppStoreReview()
                                }) {
                                    SettingsRow(
                                        icon: "star",
                                        title: "Rate App",
                                        subtitle: "Leave a review on the App Store",
                                        content: AnyView(
                                            HStack(spacing: 8) {
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.blue)
                                                    .font(.caption)
                                            }
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(Color.blue.opacity(0.1))
                                                .cornerRadius(8)
                                        )
                                    )
                                }
                                .buttonStyle(CardButtonStyle())
                            })
                        }
                        
                        // Diagnostics Section
                        // Available in release builds so field reporters can
                        // capture performance data without connecting Xcode.
                        SettingsSection(title: "Diagnostics") {
                            AnyView(VStack(spacing: 12) {
                                SettingsRow(
                                    icon: "waveform.path.ecg",
                                    title: "Show Diagnostics Overlay",
                                    subtitle: "Display live Timeline, network, CPU, UI-delay, and memory-footprint measurements.",
                                    content: AnyView(
                                        Picker("Show Diagnostics Overlay", selection: $showDiagnosticsOverlay) {
                                            Text("Off").tag(false)
                                            Text("On").tag(true)
                                        }
                                        .pickerStyle(.menu)
                                        .frame(width: 300, alignment: .trailing)
                                    ),
                                    isOn: showDiagnosticsOverlay
                                )
                            })
                        }

                        // Cache Section (Debug only)

#if DEBUG
                        CacheSection(
                            thumbnailCache: thumbnailCache,
                            showingClearCacheAlert: $showingClearCacheAlert
                        )
#endif
                        
                        footerSection
                    }
                    .padding()
                }
            }
            .fullScreenCover(isPresented: $showingSignIn) {
                SignInView(authService: authService, userManager: userManager, mode: .addUser, onUserAdded: { userManager.loadUsers() })
            }
            .fullScreenCover(isPresented: $showingWhatsNew) {
                WhatsNewView(onDismiss: {
                    showingWhatsNew = false
                })
            }
            .sheet(isPresented: $showingSlideshowPack) {
                SlideshowPackPurchaseView()
            }
            .sheet(isPresented: $showingVisibleTabs) {
                VisibleTabsSettingsView(
                    initialSelection: visibleTabs,
                    initialDefaultTab: TabName.from(storedValue: defaultStartupTab) ?? .photos
                ) { selection, defaultTab in
                    applyVisibleTabs(selection, defaultTab: defaultTab)
                }
            }
            .sheet(isPresented: $showingSlideshowSources, onDismiss: {
                Task { await refreshSlideshowConfig() }
            }) {
                if let store = slideshowConfigStore {
                    SlideshowSourceSettingsView(
                        networkService: authService.authenticatedNetworkService,
                        initialConfig: store.load()?.config ?? .empty
                    ) { config in
                        store.save(config, migratedFromServer: store.load()?.migratedFromServer ?? false)
                        slideshowConfigResult = config == .empty ? .configAlbumNotFound : .configured(config)
                        hasLocalSlideshowConfig = true
                    }
                }
            }
            .task(id: userManager.currentUser?.id) {
                slideshowConfigResult = nil
                hasLocalSlideshowConfig = false
                await refreshSlideshowConfig()
            }
            .task {
                if topShelfImageSelection == "album" {
                    await loadTopShelfAlbums()
                }
            }
            .alert("Clear Cache", isPresented: $showingClearCacheAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Clear All", role: .destructive) {
                    thumbnailCache.clearAllCaches()
                }
            } message: {
                Text("This will remove all cached thumbnails from both memory and disk. Images will be re-downloaded when needed.")
            }
            .alert("Delete User", isPresented: $showingDeleteUserAlert) {
                Button("Cancel", role: .cancel) {
                    userToDelete = nil
                }
                Button("Delete", role: .destructive) {
                    if let user = userToDelete {
                        removeUser(user)
                    }
                    userToDelete = nil
                }
            } message: {
                if let user = userToDelete {
                    let isCurrentUser = userManager.currentUser?.id == user.id
                    let isLastUser = userManager.savedUsers.count == 1
                    
                    if isCurrentUser && isLastUser {
                        Text("Are you sure you want to delete this user? This will sign you out and you'll need to sign in again to access your photos.")
                    } else if isCurrentUser {
                        Text("Are you sure you want to delete the current user? You will be switched to another saved user.")
                    } else {
                        Text("Are you sure you want to delete this user account?")
                    }
                } else {
                    Text("Are you sure you want to delete this user?")
                }
            }
            .onAppear {
                userManager.loadUsers()
                thumbnailCache.refreshCacheStatistics()
            }
        }
    }

    private func applyVisibleTabs(_ tabs: Set<TabName>, defaultTab: TabName) {
        defaultStartupTab = defaultTab.storedValue
        showPhotosTab = tabs.contains(.photos)
        showAlbumsTab = tabs.contains(.albums)
        showPeopleTab = tabs.contains(.people)
        showTagsTab = tabs.contains(.tags)
        showFoldersTab = tabs.contains(.folders)
        showExploreTab = tabs.contains(.explore)
        showMemoriesTab = tabs.contains(.memories)
        showSearchTab = tabs.contains(.search)
        showFunTab = tabs.contains(.fun)
    }
    
    
    private func switchToUser(_ user: SavedUser) {
        Task {
            do {
                try await authService.switchUser(user)
                
                await MainActor.run {
                    // Refresh the app by posting a notification
                    NotificationCenter.default.post(name: NSNotification.Name(NotificationNames.refreshAllTabs), object: nil)
                }
                
            } catch {
                print("SettingsView: Failed to switch user: \(error)")
                // Handle error - could show alert to user
            }
        }
    }
    
    
    private func removeUser(_ user: SavedUser) {
        Task {
            do {
                let wasCurrentUser = userManager.currentUser?.id == user.id
                
                try await userManager.removeUser(user)
                
                // If we removed the current user, update the authentication service
                if wasCurrentUser {
                    if userManager.hasCurrentUser {
                        // Switch to the new current user
                        print("SettingsView: Switching to next available user after removal")
                        authService.updateCredentialsFromCurrentUser()
                        
                        await MainActor.run {
                            authService.isAuthenticated = true
                        }
                        
                        // Fetch the new current user info
                        try await authService.fetchUserInfo()
                        
                        // Refresh the app UI
                        NotificationCenter.default.post(name: NSNotification.Name(NotificationNames.refreshAllTabs), object: nil)
                    } else {
                        // No users left, sign out completely
                        print("SettingsView: No users left, signing out completely")
                        await MainActor.run {
                            authService.isAuthenticated = false
                            authService.currentUser = nil
                        }
                        authService.clearCredentials()
                    }
                }
            } catch {
                print("SettingsView: Failed to remove user: \(error)")
                // Handle error - could show alert to user
            }
        }
    }
    
    
    
    
    private func loadTopShelfAlbums() async {
        guard topShelfAlbums.isEmpty, !isLoadingTopShelfAlbums else { return }
        isLoadingTopShelfAlbums = true
        defer { isLoadingTopShelfAlbums = false }
        do {
            let albums = try await AlbumService(
                networkService: authService.authenticatedNetworkService
            ).fetchAlbums()
            topShelfAlbums = albums
                .filter { $0.albumName != AppConstants.configAlbumName }
                .sorted { $0.albumName.localizedCaseInsensitiveCompare($1.albumName) == .orderedAscending }
            // Refresh the cached name in case the album was renamed on the server.
            if let current = topShelfAlbums.first(where: { $0.id == topShelfAlbumId }),
               current.albumName != topShelfAlbumName {
                topShelfAlbumName = current.albumName
                TVTopShelfContentProvider.topShelfContentDidChange()
            }
        } catch {
            print("SettingsView: Failed to load albums for Top Shelf: \(error)")
        }
    }

    @MainActor private func refreshSlideshowConfig() async {
        guard let userID = userManager.currentUser?.id, let store = slideshowConfigStore else { return }
        if let record = store.load() {
            slideshowConfigResult = record.config == .empty ? .configAlbumNotFound : .configured(record.config)
            hasLocalSlideshowConfig = true
            return
        }

        // Only check the legacy album when no in-app choice has been saved yet.
        let result = await SlideshowConfigService(
            albumService: AlbumService(networkService: authService.authenticatedNetworkService),
            store: store
        ).fetchSlideshowConfig()
        guard !Task.isCancelled, userManager.currentUser?.id == userID else { return }
        if let record = store.load() {
            slideshowConfigResult = record.config == .empty ? .configAlbumNotFound : .configured(record.config)
            hasLocalSlideshowConfig = true
        } else {
            slideshowConfigResult = result
            hasLocalSlideshowConfig = false
        }
    }

    private func refreshServerConnection() {
        Task {
            do {
                // Refresh user info to verify connection
                try await authService.fetchUserInfo()
                print("✅ Server connection refreshed successfully")
                
                // Post notification to refresh all tabs
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: NSNotification.Name(NotificationNames.refreshAllTabs), object: nil)
                }
            } catch {
                print("❌ Failed to refresh server connection: \(error)")
                // You could add an alert here to show the error to the user
            }
        }
    }
    private func requestAppStoreReview() {
        let appStoreID = "id6748482378"
        if let url = URL(string: "itms-apps://itunes.apple.com/app/id\(appStoreID)?action=write-review") {
            UIApplication.shared.open(url)
        }
    }
}


private struct PrivacyPINSetupView: View {
    let onCancel: () -> Void
    let onSave: (String) -> Void

    @State private var pin = ""
    @State private var confirmation = ""
    @State private var errorMessage: String?
    @FocusState private var pinFieldFocused: Bool

    private var canSave: Bool {
        pin.count == 4 && confirmation.count == 4 && pin == confirmation
    }

    var body: some View {
        VStack(spacing: 24) {
            Text("Set Privacy PIN")
                .font(.system(size: 44, weight: .bold))

            Text("Choose a 4-digit PIN to reveal the app when you return.")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            SecureField("New 4-digit PIN", text: $pin)
                .keyboardType(.numberPad)
                .focused($pinFieldFocused)
                .onChange(of: pin) { _, value in
                    let digits = String(value.filter(\.isNumber).prefix(4))
                    if digits != value { pin = digits }
                    errorMessage = nil
                }
                .frame(width: 420)

            SecureField("Confirm PIN", text: $confirmation)
                .keyboardType(.numberPad)
                .onChange(of: confirmation) { _, value in
                    let digits = String(value.filter(\.isNumber).prefix(4))
                    if digits != value { confirmation = digits }
                    errorMessage = nil
                }
                .frame(width: 420)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.red)
            }

            HStack(spacing: 24) {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                Button("Save PIN") {
                    guard canSave else {
                        errorMessage = "Enter the same 4-digit PIN in both fields."
                        return
                    }
                    onSave(pin)
                }
                .buttonStyle(.borderedProminent)
                .disabled(pin.count != 4 || confirmation.count != 4)
            }
        }
        .padding(64)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .onAppear { pinFieldFocused = true }
    }
}

#Preview {
    let userManager = UserManager()
    
    // Create fake users for preview
    let apiKeyUser = SavedUser(
        id: "1",
        email: "admin@example.com",
        name: "Admin User",
        serverURL: "https://demo.immich.app",
        authType: .apiKey
    )
    
    let passwordUser = SavedUser(
        id: "2",
        email: "john.doe@company.com",
        name: "John Doe",
        serverURL: "https://photos.myserver.com",
        authType: .jwt
    )
    
    let anotherApiKeyUser = SavedUser(
        id: "3",
        email: "service@automation.net",
        name: "Service Account",
        serverURL: "https://immich.local:2283",
        authType: .apiKey
    )
    
    // Set fake data after initialization
    DispatchQueue.main.async {
        userManager.savedUsers = [apiKeyUser, passwordUser, anotherApiKeyUser]
        userManager.currentUser = passwordUser
    }
    
    let networkService = NetworkService(userManager: userManager)
    let authService = AuthenticationService(networkService: networkService, userManager: userManager)
    
    return SettingsView(authService: authService, userManager: userManager)
}
