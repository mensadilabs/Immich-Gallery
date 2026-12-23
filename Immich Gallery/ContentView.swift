//
//  ContentView.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-06-29.
//
//⁠‌‌​​​​‌​‌​‌​‌​​‌​‌‌​‌‌​‌​‌‌​​‌​‌​‌‌​‌‌‌​​‌‌‌​​‌‌​‌‌​​​​‌​‌‌​​‌​​​‌‌​‌​​‌​‌‌​‌‌​​​‌‌​​​​‌​‌‌​​​‌​​‌‌‌​​‌‌⁠

import SwiftUI

enum TabName: Int, CaseIterable, Hashable {
    case photos = 0
    case albums = 1
    case people = 2
    case tags = 3
    case folders = 4
    case explore = 5
    case search = 6
    case settings = 7
    case fun = 8
    case memories = 9
    
    var title: LocalizedStringKey {
        switch self {
        case .photos: return "Photos"
        case .albums: return "Albums"
        case .people: return "People"
        case .tags: return "Tags"
        case .folders: return "Folders"
        case .explore: return "Explore"
        case .memories: return "Memories"
        case .search: return "Search"
        case .fun: return "Fun"
        case .settings: return "Settings"
        }
    }
    
    var iconName: String {
        switch self {
        case .photos: return "photo.on.rectangle"
        case .albums: return "folder"
        case .people: return "person.crop.circle"
        case .tags: return "tag"
        case .folders: return "folder.fill"
        case .explore: return "globe"
        case .memories: return "sparkles.rectangle.stack"
        case .search: return "magnifyingglass"
        case .fun: return "puzzlepiece"
        case .settings: return "gear"
        }
    }

    var storedValue: String {
        switch self {
        case .photos: return "photos"
        case .albums: return "albums"
        case .people: return "people"
        case .tags: return "tags"
        case .folders: return "folders"
        case .explore: return "explore"
        case .memories: return "memories"
        case .search: return "search"
        case .fun: return "fun"
        case .settings: return "settings"
        }
    }

    static func from(storedValue: String) -> TabName? {
        allCases.first { $0.storedValue == storedValue }
    }
}

extension Notification.Name {
    static let refreshAllTabs = Notification.Name(NotificationNames.refreshAllTabs)
}

struct ContentView: View {
    // Auto slideshow state
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(UserDefaultsKeys.autoSlideshowTimeout) private var autoSlideshowTimeout: Int = 0
    @AppStorage(UserDefaultsKeys.launchIntoSlideshow) private var launchIntoSlideshow: Bool = false
    @AppStorage("privacyScreenEnabled") private var privacyScreenEnabled = false
    @AppStorage("privacyScreenPIN") private var privacyScreenPIN = ""
    @State private var isPrivacyScreenLocked = UserDefaults.standard.bool(forKey: "privacyScreenEnabled")
    @State private var privacyPINEntry = ""
    @State private var privacyPINError: LocalizedStringKey?
    @State private var showingPrivacyResetConfirmation = false
    @State private var isResettingPrivacyScreen = false
    @FocusState private var isPrivacyPINFocused: Bool
    @State private var inactivityTask: Task<Void, Never>?
    @State private var launchSlideshowTask: Task<Void, Never>?
    @State private var isInactivityMonitoringPaused = false
    @State private var suppressNextTabActivity = false
    @State private var showingAutoSlideshow = false
    @State private var autoSlideshowRequest: UUID?
    @StateObject private var userManager = UserManager()
    @StateObject private var networkService: NetworkService
    @StateObject private var authService: AuthenticationService
    @StateObject private var assetService: AssetService
    @StateObject private var albumService: AlbumService
    @StateObject private var peopleService: PeopleService
    @StateObject private var tagService: TagService
    @StateObject private var folderService: FolderService
    @StateObject private var exploreService: ExploreService
    @StateObject private var searchService: SearchService
    @State private var selectedTab = 0
    @State private var refreshTrigger = UUID()
    @State private var showWhatsNew = false
    @State private var showingLanguagePrompt = false
    @AppStorage(UserDefaultsKeys.appLanguage) private var appLanguage = AppLanguage.system.rawValue
    @AppStorage(UserDefaultsKeys.languagePromptCompleted) private var languagePromptCompleted = false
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
    @AppStorage(UserDefaultsKeys.lastSeenVersion) private var lastSeenVersion = ""
    @AppStorage(UserDefaultsKeys.navigationStyle) private var navigationStyle = NavigationStyle.tabs.rawValue
    @State private var searchTabHighlighted = false
    @State private var nearbyBirthdayCount = 0
    @State private var deepLinkedAsset: ImmichAsset?
    @State private var deepLinkedAssetIndex = 0
    
    init() {
        let userManager = UserManager()
        let networkService = NetworkService(userManager: userManager)
        _userManager = StateObject(wrappedValue: userManager)
        _networkService = StateObject(wrappedValue: networkService)
        _authService = StateObject(wrappedValue: AuthenticationService(networkService: networkService, userManager: userManager))
        _assetService = StateObject(wrappedValue: AssetService(networkService: networkService))
        _albumService = StateObject(wrappedValue: AlbumService(networkService: networkService))
        _peopleService = StateObject(wrappedValue: PeopleService(networkService: networkService))
        _tagService = StateObject(wrappedValue: TagService(networkService: networkService))
        _folderService = StateObject(wrappedValue: FolderService(networkService: networkService))
        _exploreService = StateObject(wrappedValue: ExploreService(networkService: networkService))
        _searchService = StateObject(wrappedValue: SearchService(networkService: networkService))
    }
    
    private var currentNavigationStyle: NavigationStyle {
        NavigationStyle(rawValue: navigationStyle) ?? .tabs
    }

    private var isPrivacyLockVisible: Bool {
        privacyScreenEnabled && !privacyScreenPIN.isEmpty && isPrivacyScreenLocked
    }

    private var appNavigation: some View {
        NavigationView {
            ZStack {
                if !authService.isAuthenticated {
                    // Show sign-in view
                    SignInView(authService: authService, userManager: userManager, mode: .signIn)
                        .errorBoundary(context: "Authentication")
                } else {
                    // Main app interface
                    TabView(selection: $selectedTab) {
                        if showPhotosTab {
                            TimelineView(
                                assetService: assetService,
                                authService: authService,
                                showYearReviewAnnouncement: showMemoriesTab,
                                openMemories: { selectedTab = TabName.memories.rawValue }
                            )
                            .errorBoundary(context: "Photos Tab")
                            .tabItem {
                                Image(systemName: TabName.photos.iconName)
                                Text(TabName.photos.title)
                            }
                            .tag(TabName.photos.rawValue)
                        }

                        if showAlbumsTab {
                            AlbumListView(albumService: albumService, authService: authService, assetService: assetService, userManager: userManager)
                                .errorBoundary(context: "Albums Tab")
                                .tabItem {
                                    Image(systemName: TabName.albums.iconName)
                                    Text(TabName.albums.title)
                                }
                                .tag(TabName.albums.rawValue)
                        }

                        if showPeopleTab {
                            PeopleGridView(
                                peopleService: peopleService,
                                authService: authService,
                                assetService: assetService,
                                onNearbyBirthdayCountChange: { nearbyBirthdayCount = $0 }
                            )
                                .errorBoundary(context: "People Tab")
                                .tabItem {
                                    if nearbyBirthdayCount > 0 {
                                        Image(systemName: "party.popper")
                                    } else {
                                        Image(systemName: TabName.people.iconName)
                                    }
                                    Text(TabName.people.title)
                                }
                                .tag(TabName.people.rawValue)
                        }
                        
                        if showTagsTab {
                            TagsGridView(tagService: tagService, authService: authService, assetService: assetService)
                                .errorBoundary(context: "Tags Tab")
                                .tabItem {
                                    Image(systemName: TabName.tags.iconName)
                                    Text(TabName.tags.title)
                                }
                                .tag(TabName.tags.rawValue)
                        }

                        if showFoldersTab {
                            FoldersView(folderService: folderService, assetService: assetService, authService: authService)
                                .errorBoundary(context: "Folders Tab")
                                .tabItem {
                                    Image(systemName: TabName.folders.iconName)
                                    Text(TabName.folders.title)
                                }
                                .tag(TabName.folders.rawValue)
                        }
                        
                        if showExploreTab {
                            ExploreView(exploreService: exploreService, assetService: assetService, authService: authService, userManager: userManager)
                                .errorBoundary(context: "Explore Tab")
                                .tabItem {
                                    Image(systemName: TabName.explore.iconName)
                                    Text(TabName.explore.title)
                                }
                                .tag(TabName.explore.rawValue)
                        }

                        if showMemoriesTab {
                            MemoriesView(networkService: networkService, assetService: assetService, authService: authService)
                                .errorBoundary(context: "Memories Tab")
                                .tabItem {
                                    Image(systemName: TabName.memories.iconName)
                                    Text(TabName.memories.title)
                                }
                                .tag(TabName.memories.rawValue)
                        }

                        if showSearchTab {
                            SearchView(searchService: searchService, assetService: assetService, authService: authService)
                                .errorBoundary(context: "Search Tab")
                                .tabItem {
                                    Image(systemName: TabName.search.iconName)
                                    Text(TabName.search.title)
                                }
                                .tag(TabName.search.rawValue)
                        }
                        
                        if showFunTab {
                            FunPuzzleView(assetService: assetService)
                                .errorBoundary(context: "Fun Tab")
                                .tabItem {
                                    Image(systemName: TabName.fun.iconName)
                                    Text(TabName.fun.title)
                                }
                                .tag(TabName.fun.rawValue)
                        }

                        SettingsView(authService: authService, userManager: userManager)
                            .errorBoundary(context: "Settings Tab")
                            .tabItem {
                                Image(systemName: TabName.settings.iconName)
                                Text(TabName.settings.title)
                            }
                            .tag(TabName.settings.rawValue)
                    }
                    .tabNavigationStyle(currentNavigationStyle)
                    .onAppear {
                        setDefaultTab()
                        if AppLanguage.shouldPrompt(existingInstall: !lastSeenVersion.isEmpty || !userManager.savedUsers.isEmpty, completed: languagePromptCompleted) {
                            showingLanguagePrompt = true
                        } else {
                            languagePromptCompleted = true
                            beginStartupPresentations()
                        }
                        recordUserActivity()
                    }
                    .onChange(of: selectedTab) { oldValue, newValue in
                        searchTabHighlighted = false
                        if suppressNextTabActivity {
                            suppressNextTabActivity = false
                        } else {
                            recordUserActivity()
                        }
                    }
                    .onChange(of: autoSlideshowTimeout) { _, _ in
                        recordUserActivity()
                    }
                    .id(refreshTrigger) // Force refresh when user switches
                    .diagnosticsOverlay() // No-op unless enabled in Settings
                    // .accentColor(.blue)
                }
            }
            .navigationTitle("Immich Gallery")
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    var body: some View {
        Group {
            if isPrivacyLockVisible {
                privacyScreenLockView
            } else {
                appNavigation
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshAllTabs)) { _ in
            folderService.invalidateCache()
            refreshTrigger = UUID()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name(NotificationNames.openAsset))) { notification in
            guard !isPrivacyLockVisible else { return }
            if let assetId = notification.userInfo?["assetId"] as? String {
                print("ContentView: Received OpenAsset notification for asset: \(assetId)")
                
                // Switch to Photos and open the requested asset.
                selectedTab = TabName.photos.rawValue

                Task {
                    do {
                        let asset = try await assetService.fetchAssetDetails(assetId: assetId)
                        await MainActor.run {
                            guard !isPrivacyLockVisible else { return }
                            deepLinkedAssetIndex = 0
                            deepLinkedAsset = asset
                        }
                    } catch {
                        print("ContentView: Failed to open deep-linked asset \(assetId): \(error)")
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(
            TapGesture().onEnded { recordUserActivity() }
        )
        .onReceive(NotificationCenter.default.publisher(for: UIFocusSystem.didUpdateNotification)) { notification in
            guard
                let context = notification.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext,
                !context.focusHeading.isEmpty
            else { return }

            recordUserActivity()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIFocusSystem.movementDidFailNotification)) { _ in
            recordUserActivity()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name(NotificationNames.pauseInactivityMonitoring))) { _ in
            print("ContentView: Pausing inactivity monitoring")
            isInactivityMonitoringPaused = true
            cancelIdleSlideshowTasks()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name(NotificationNames.resumeInactivityMonitoring))) { _ in
            print("ContentView: Resuming inactivity monitoring")
            isInactivityMonitoringPaused = false
            recordUserActivity()
        }
        .onChange(of: autoSlideshowRequest) { _, request in
            if request != nil {
                presentAutoSlideshow()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                recordUserActivity()
            case .inactive, .background:
                cancelIdleSlideshowTasks()
                if privacyScreenEnabled {
                    isPrivacyScreenLocked = true
                    privacyPINEntry = ""
                    privacyPINError = nil
                    showingAutoSlideshow = false
                    deepLinkedAsset = nil
                    showWhatsNew = false
                }
            @unknown default:
                cancelIdleSlideshowTasks()
            }
        }
        .onDisappear {
            cancelIdleSlideshowTasks()
            launchSlideshowTask?.cancel()
            launchSlideshowTask = nil
        }
        .fullScreenCover(isPresented: $showingLanguagePrompt, onDismiss: {
            if languagePromptCompleted && !isPrivacyLockVisible {
                beginStartupPresentations()
                recordUserActivity()
            }
        }) {
            LanguagePromptView(selection: $appLanguage) {
                languagePromptCompleted = true
                showingLanguagePrompt = false
            }
        }
        .fullScreenCover(isPresented: $showWhatsNew) {
            WhatsNewView(onDismiss: {
                showWhatsNew = false
                lastSeenVersion = getCurrentAppVersion()
            })
        }
        .fullScreenCover(isPresented: $showingAutoSlideshow) {
            SlideshowView()
        }
        .fullScreenCover(item: $deepLinkedAsset) { asset in
            FullScreenImageView(
                asset: asset,
                assets: [asset],
                assetService: assetService,
                authenticationService: authService,
                currentAssetIndex: $deepLinkedAssetIndex
            )
        }
    }

    private var privacyScreenLockView: some View {
        VStack(spacing: 28) {
            Image(systemName: "lock.fill")
                .font(.system(size: 72, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))

            Text("Privacy Screen")
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(.white)

            Text("Enter your PIN to continue")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))

            SecureField("4-digit PIN", text: $privacyPINEntry)
                .focused($isPrivacyPINFocused)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .frame(width: 420)
                .padding(18)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .onChange(of: privacyPINEntry) { _, value in
                    let digits = String(value.filter(\.isNumber).prefix(4))
                    if digits != value { privacyPINEntry = digits }
                }
                .onSubmit(unlockPrivacyScreen)

            if let privacyPINError {
                Text(privacyPINError)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(.red)
            }

            HStack(spacing: 24) {
                Button("Unlock", action: unlockPrivacyScreen)
                    .buttonStyle(.borderedProminent)
                    .disabled(privacyPINEntry.count != 4 || isResettingPrivacyScreen)

                Button("Forgot PIN?") {
                    showingPrivacyResetConfirmation = true
                }
                .buttonStyle(.bordered)
                .foregroundStyle(.red)
                .disabled(isResettingPrivacyScreen)
            }
        }
        .alert("Reset Privacy Screen?", isPresented: $showingPrivacyResetConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Clear PIN and Sign Out All Users", role: .destructive) {
                Task { await resetPrivacyScreen() }
            }
        } message: {
            Text("This clears the PIN and removes all saved users from this Apple TV. Everyone will need to sign in again. Your Immich data will not be deleted.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .ignoresSafeArea()
        .focusSection()
        .onAppear { isPrivacyPINFocused = true }
        .onExitCommand {}
    }

    @MainActor
    private func resetPrivacyScreen() async {
        guard !isResettingPrivacyScreen else { return }
        isResettingPrivacyScreen = true
        defer { isResettingPrivacyScreen = false }

        do {
            try await authService.signOutAllUsers()
            cancelIdleSlideshowTasks()
            showingAutoSlideshow = false
            deepLinkedAsset = nil
            showWhatsNew = false
            privacyPINEntry = ""
            privacyPINError = nil
            privacyScreenPIN = ""
            privacyScreenEnabled = false
            isPrivacyScreenLocked = false
        } catch {
            privacyPINError = "Could not remove saved users. Please try again."
        }
    }

    private func unlockPrivacyScreen() {
        guard !isResettingPrivacyScreen, privacyPINEntry.count == 4 else { return }
        if privacyPINEntry == privacyScreenPIN {
            isPrivacyScreenLocked = false
            privacyPINEntry = ""
            privacyPINError = nil
        } else {
            privacyPINEntry = ""
            privacyPINError = "Incorrect PIN. Try again."
        }
    }
    
    // MARK: - Inactivity Logic
    private func recordUserActivity() {
        guard !isInactivityMonitoringPaused else { return }

        scheduleInactivityCountdown()
    }

    private func scheduleInactivityCountdown() {
        inactivityTask?.cancel()
        inactivityTask = nil

        guard
            autoSlideshowTimeout > 0,
            authService.isAuthenticated,
            scenePhase == .active,
            !isInactivityMonitoringPaused,
            !showingLanguagePrompt
        else { return }

        let timeout = autoSlideshowTimeout
        print("ContentView: Scheduling auto-slideshow after \(timeout) minutes of inactivity")
        inactivityTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(timeout * 60))
            } catch {
                return
            }

            guard !Task.isCancelled else { return }
            inactivityTask = nil
            handleInactivityTimeout()
        }
    }

    private func handleInactivityTimeout() {
        print("ContentView: Auto-slideshow inactivity timeout reached")

        if showPhotosTab && selectedTab != TabName.photos.rawValue {
            suppressNextTabActivity = true
            selectedTab = TabName.photos.rawValue
        }

        autoSlideshowRequest = UUID()
    }

    private func cancelIdleSlideshowTasks() {
        inactivityTask?.cancel()
        inactivityTask = nil
    }
    
    /// Kick off the auto-slideshow right after launch when the user has opted in.
    /// Uses the same root presentation as the inactivity timer.
    private func startLaunchSlideshowIfNeeded() {
        guard launchIntoSlideshow else { return }
        print("ContentView: Launch-into-slideshow enabled, starting slideshow")
        if showPhotosTab {
            selectedTab = TabName.photos.rawValue
        }
        // Give the root view time to finish its initial presentation.
        launchSlideshowTask?.cancel()
        launchSlideshowTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(5))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            // Handle the request in onChange so it reads the current scene phase.
            autoSlideshowRequest = UUID()
            launchSlideshowTask = nil
        }
    }

    private func presentAutoSlideshow() {
        guard
            authService.isAuthenticated,
            scenePhase == .active,
            !isInactivityMonitoringPaused,
            !showingLanguagePrompt,
            !showingAutoSlideshow
        else { return }

        isInactivityMonitoringPaused = true
        cancelIdleSlideshowTasks()
        showingAutoSlideshow = true
    }

    private func setDefaultTab() {
        let requestedTab = TabName.from(storedValue: defaultStartupTab)
        let fallbackTab = configurableTabs.first(where: isTabVisible) ?? .settings
        selectedTab = requestedTab.flatMap {
            $0 != .settings && isTabVisible($0) ? $0.rawValue : nil
        }
            ?? fallbackTab.rawValue
    }

    private var configurableTabs: [TabName] {
        [.photos, .albums, .people, .tags, .folders, .explore, .search, .fun]
    }

    private func isTabVisible(_ tab: TabName) -> Bool {
        switch tab {
        case .photos: return showPhotosTab
        case .albums: return showAlbumsTab
        case .people: return showPeopleTab
        case .tags: return showTagsTab
        case .folders: return showFoldersTab
        case .explore: return showExploreTab
        case .memories: return showMemoriesTab
        case .search: return showSearchTab
        case .fun: return showFunTab
        case .settings: return true
        }
    }
    
    private func beginStartupPresentations() {
        checkForAppUpdate()
        startLaunchSlideshowIfNeeded()
    }

    private func checkForAppUpdate() {
        let currentVersion = getCurrentAppVersion()
        
        // Show What's New if this is first launch or version changed
        if lastSeenVersion.isEmpty || lastSeenVersion != currentVersion {
            // Delay showing to ensure app is fully loaded
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                showWhatsNew = true
            }
        }
    }
    
    private func getCurrentAppVersion() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version).\(build)"
    }
}

private struct TabNavigationStyleModifier: ViewModifier {
    let style: NavigationStyle
    
    func body(content: Content) -> some View {
        switch style {
        case .sidebar:
            content.tabViewStyle(.sidebarAdaptable)
        case .tabs:
            content
        }
    }
}

private extension View {
    func tabNavigationStyle(_ style: NavigationStyle) -> some View {
        modifier(TabNavigationStyleModifier(style: style))
    }
}

#Preview {
    ContentView()
}
