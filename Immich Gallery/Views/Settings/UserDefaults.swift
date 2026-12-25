//
//  UserDefaults.swift
//  Immich Gallery
//
//  Created by mensadi labs on 2025-07-28.
//

import Foundation

enum SlideshowImageEffect: String, CaseIterable {
    case none
    case reflections
    case kenBurnsPlus
    case immersive
    case shiftingTiles
    case coverFlow
    case photoWall
    case origami
    case floating

    static let allCases: [SlideshowImageEffect] = [
        .none, .reflections, .kenBurnsPlus, .immersive, .shiftingTiles, .coverFlow, .photoWall, .origami
        // .floating — not included in 2.0
    ]

    var displayName: String {
        switch self {
        case .none: "None"
        case .reflections: "Reflections"
        case .kenBurnsPlus: "Pan & Zoom+"
        case .immersive: "Immersive"
        case .shiftingTiles: "Shifting Tiles"
        case .coverFlow: "Album Covers"
        case .photoWall: "Photo Wall"
        case .origami: "Origami"
        case .floating: "Floating"
        }
    }

    static func fromStoredValue(_ rawValue: String) -> SlideshowImageEffect? {
        switch rawValue {
        case "kenBurns": .kenBurnsPlus
        case "ipodAlbum": .coverFlow
        default: SlideshowImageEffect(rawValue: rawValue)
        }
    }

    var requiresSlideshowPack: Bool {
        self == .immersive || self == .shiftingTiles || self == .coverFlow || self == .photoWall || self == .origami || self == .floating
    }

    var usesSlideshowDuration: Bool { self != .floating }
    var usesSlideshowOverlays: Bool { self != .photoWall && self != .shiftingTiles }
    var supportsClockStyles: Bool { self == .immersive || self == .origami }

    enum BackgroundStyle: Equatable {
        case selectable, photoBlur, photoBlurAndBlack, darkWall, black
    }

    var backgroundStyle: BackgroundStyle {
        switch self {
        case .none, .reflections, .kenBurnsPlus: .selectable
        case .immersive: .photoBlur
        case .origami: .photoBlurAndBlack
        case .photoWall: .darkWall
        case .shiftingTiles, .coverFlow, .floating: .black
        }
    }

    func usesSelectedPhotoBlur(background: String) -> Bool {
        backgroundStyle == .selectable && background == SlideshowBackground.blur.rawValue
    }

    func availableForPlayback(hasSlideshowPack: Bool) -> SlideshowImageEffect {
        requiresSlideshowPack && !hasSlideshowPack ? .none : self
    }
}

enum SlideshowBackground: String, CaseIterable {
    case auto, black, white, gray, blue, purple, blur
}

enum SlideshowClockFormat: String, CaseIterable {
    case off, twelveHour, twentyFourHour

    var displayName: String {
        switch self {
        case .off: "Off"
        case .twelveHour: "12 Hour"
        case .twentyFourHour: "24 Hour"
        }
    }

    init(showClock: Bool, use24HourClock: Bool) {
        self = !showClock ? .off : (use24HourClock ? .twentyFourHour : .twelveHour)
    }
}

enum ImmersiveClockStyle: String, CaseIterable {
    case immersive, glass, handwritten

    var displayName: String {
        switch self {
        case .immersive: "Immersive"
        case .glass: "Glass"
        case .handwritten: "Handwritten"
        }
    }
}

enum VideoPlaybackMode: String, CaseIterable {
    case preferTranscoded
    case originalOnly

    var displayName: String {
        switch self {
        case .preferTranscoded: "Prefer transcoded"
        case .originalOnly: "Original only - Experimental"
        }
    }
}

// Extension to make overlay setting easily accessible throughout the app
extension UserDefaults {
    var videoPlaybackMode: VideoPlaybackMode {
        get { VideoPlaybackMode(rawValue: string(forKey: UserDefaultsKeys.videoPlaybackMode) ?? "") ?? .preferTranscoded }
        set { set(newValue.rawValue, forKey: UserDefaultsKeys.videoPlaybackMode) }
    }

    var autoSlideshowTimeout: Int {
        get {
            let value = integer(forKey: UserDefaultsKeys.autoSlideshowTimeout)
            return value >= 0 ? value : 0 // 0 = off
        }
        set { set(newValue, forKey: UserDefaultsKeys.autoSlideshowTimeout) }
    }
    func migrateOverlaySettingsIfNeeded() {
        guard !bool(forKey: UserDefaultsKeys.overlaySettingsMigrated) else { return }
        // The old master hid both the clock and photo details. Preserve that
        // visible state before replacing it with independent preferences.
        if bool(forKey: UserDefaultsKeys.hideImageOverlay) {
            showCurrentTimeWidget = false
            photoDateDisplayMode = "none"
            showLocationOverlay = false
            showPeopleOverlay = false
        }
        set(true, forKey: UserDefaultsKeys.overlaySettingsMigrated)
    }

    var showCurrentTimeWidget: Bool {
        get {
            if object(forKey: UserDefaultsKeys.showCurrentTimeWidget) == nil { return true }
            return bool(forKey: UserDefaultsKeys.showCurrentTimeWidget)
        }
        set { set(newValue, forKey: UserDefaultsKeys.showCurrentTimeWidget) }
    }

    var slideshowClockFormat: SlideshowClockFormat {
        get { SlideshowClockFormat(showClock: showCurrentTimeWidget, use24HourClock: use24HourClock) }
        set {
            if newValue != .off { use24HourClock = newValue == .twentyFourHour }
            showCurrentTimeWidget = newValue != .off
        }
    }

    var immersiveClockStyle: ImmersiveClockStyle {
        get { ImmersiveClockStyle(rawValue: string(forKey: UserDefaultsKeys.immersiveClockStyle) ?? "") ?? .immersive }
        set { set(newValue.rawValue, forKey: UserDefaultsKeys.immersiveClockStyle) }
    }

    var photoDateDisplayMode: String {
        get { string(forKey: UserDefaultsKeys.photoDateDisplayMode) ?? "dateAndTime" }
        set { set(newValue, forKey: UserDefaultsKeys.photoDateDisplayMode) }
    }

    var showLocationOverlay: Bool {
        get {
            if object(forKey: UserDefaultsKeys.showLocationOverlay) == nil { return true }
            return bool(forKey: UserDefaultsKeys.showLocationOverlay)
        }
        set { set(newValue, forKey: UserDefaultsKeys.showLocationOverlay) }
    }

    var showPeopleOverlay: Bool {
        get {
            if object(forKey: UserDefaultsKeys.showPeopleOverlay) == nil { return true }
            return bool(forKey: UserDefaultsKeys.showPeopleOverlay)
        }
        set { set(newValue, forKey: UserDefaultsKeys.showPeopleOverlay) }
    }
    
    var slideshowInterval: TimeInterval {
        get { 
            let value = double(forKey: UserDefaultsKeys.slideshowInterval)
            return value > 0 ? value : 6.0
        }
        set { set(newValue, forKey: UserDefaultsKeys.slideshowInterval) }
    }
    
    var slideshowBackgroundColor: String {
        get { string(forKey: UserDefaultsKeys.slideshowBackgroundColor) ?? "black" }
        set { set(newValue, forKey: UserDefaultsKeys.slideshowBackgroundColor) }
    }
    
    var showTagsTab: Bool {
        get { bool(forKey: UserDefaultsKeys.showTagsTab) }
        set { set(newValue, forKey: UserDefaultsKeys.showTagsTab) }
    }
    
    var showFoldersTab: Bool {
        get { bool(forKey: UserDefaultsKeys.showFoldersTab) }
        set { set(newValue, forKey: UserDefaultsKeys.showFoldersTab) }
    }
    
    var use24HourClock: Bool {
        get { bool(forKey: UserDefaultsKeys.use24HourClock) }
        set { set(newValue, forKey: UserDefaultsKeys.use24HourClock) }
    }
    
    var enableReflectionsInSlideshow: Bool {
        get { bool(forKey: UserDefaultsKeys.enableReflectionsInSlideshow) }
        set { set(newValue, forKey: UserDefaultsKeys.enableReflectionsInSlideshow) }
    }
    
    var enableKenBurnsEffect: Bool {
        get { bool(forKey: UserDefaultsKeys.enableKenBurnsEffect) }
        set { set(newValue, forKey: UserDefaultsKeys.enableKenBurnsEffect) }
    }

    var enableDynamicTransitions: Bool {
        get { bool(forKey: UserDefaultsKeys.enableDynamicTransitions) }
        set { set(newValue, forKey: UserDefaultsKeys.enableDynamicTransitions) }
    }

    var enableShiftingTiles: Bool {
        get { bool(forKey: UserDefaultsKeys.enableShiftingTiles) }
        set { set(newValue, forKey: UserDefaultsKeys.enableShiftingTiles) }
    }

    var slideshowImageEffect: SlideshowImageEffect {
        get {
            if let rawValue = string(forKey: UserDefaultsKeys.slideshowImageEffect),
               let effect = SlideshowImageEffect.fromStoredValue(rawValue) {
                return effect
            }

            // Preserve the user's existing effect when upgrading from the legacy
            // set of mutually-exclusive Boolean preferences.
            if enableShiftingTiles { return .shiftingTiles }
            if enableKenBurnsEffect { return .kenBurnsPlus }
            if enableReflectionsInSlideshow { return .reflections }
            return .none
        }
        set { set(newValue.rawValue, forKey: UserDefaultsKeys.slideshowImageEffect) }
    }
    
    var enableSlideshowShuffle: Bool {
        get { bool(forKey: UserDefaultsKeys.enableSlideshowShuffle) }
        set { set(newValue, forKey: UserDefaultsKeys.enableSlideshowShuffle) }
    }

    var reverseFullscreenHorizontalNavigation: Bool {
        get { bool(forKey: UserDefaultsKeys.reverseFullscreenHorizontalNavigation) }
        set { set(newValue, forKey: UserDefaultsKeys.reverseFullscreenHorizontalNavigation) }
    }

    var loopVideos: Bool {
        get { bool(forKey: UserDefaultsKeys.loopVideos) }
        set { set(newValue, forKey: UserDefaultsKeys.loopVideos) }
    }
    
    var navigationStyle: String {
        get { string(forKey: UserDefaultsKeys.navigationStyle) ?? NavigationStyle.tabs.rawValue }
        set { set(newValue, forKey: UserDefaultsKeys.navigationStyle) }
    }
    
    var lockupThumbnailMode: String {
        get { string(forKey: UserDefaultsKeys.lockupThumbnailMode) ?? LockupThumbnailMode.current.rawValue }
        set { set(newValue, forKey: UserDefaultsKeys.lockupThumbnailMode) }
    }

    var allPhotosSortOrder: String {
        get { string(forKey: UserDefaultsKeys.allPhotosSortOrder) ?? "desc" }
        set { set(newValue, forKey: UserDefaultsKeys.allPhotosSortOrder) }
    }

    var assetSortOrder: String {
        get { string(forKey: UserDefaultsKeys.assetSortOrder) ?? "desc" }
        set { set(newValue, forKey: UserDefaultsKeys.assetSortOrder) }
    }

    var allPhotosFilterCity: String? {
        get { string(forKey: UserDefaultsKeys.allPhotosFilterCity) }
        set {
            if let value = newValue, !value.isEmpty {
                set(value, forKey: UserDefaultsKeys.allPhotosFilterCity)
            } else {
                removeObject(forKey: UserDefaultsKeys.allPhotosFilterCity)
            }
        }
    }

    var allPhotosFilterState: String? {
        get { optionalFilterString(forKey: UserDefaultsKeys.allPhotosFilterState) }
        set { setOptionalFilterString(newValue, forKey: UserDefaultsKeys.allPhotosFilterState) }
    }

    var allPhotosFilterCountry: String? {
        get { optionalFilterString(forKey: UserDefaultsKeys.allPhotosFilterCountry) }
        set { setOptionalFilterString(newValue, forKey: UserDefaultsKeys.allPhotosFilterCountry) }
    }

    var allPhotosFilterCameraMake: String? {
        get { optionalFilterString(forKey: UserDefaultsKeys.allPhotosFilterCameraMake) }
        set { setOptionalFilterString(newValue, forKey: UserDefaultsKeys.allPhotosFilterCameraMake) }
    }

    var allPhotosFilterCameraModel: String? {
        get { optionalFilterString(forKey: UserDefaultsKeys.allPhotosFilterCameraModel) }
        set { setOptionalFilterString(newValue, forKey: UserDefaultsKeys.allPhotosFilterCameraModel) }
    }

    var allPhotosFilterLensModel: String? {
        get { optionalFilterString(forKey: UserDefaultsKeys.allPhotosFilterLensModel) }
        set { setOptionalFilterString(newValue, forKey: UserDefaultsKeys.allPhotosFilterLensModel) }
    }

    var allPhotosFilterYear: Int? {
        get { object(forKey: UserDefaultsKeys.allPhotosFilterYear) as? Int }
        set {
            if let value = newValue {
                set(value, forKey: UserDefaultsKeys.allPhotosFilterYear)
            } else {
                removeObject(forKey: UserDefaultsKeys.allPhotosFilterYear)
            }
        }
    }

    var appBackgroundStyle: String {
        get { string(forKey: UserDefaultsKeys.appBackgroundStyle) ?? "graphite" }
        set { set(newValue, forKey: UserDefaultsKeys.appBackgroundStyle) }
    }

    private func optionalFilterString(forKey key: String) -> String? {
        string(forKey: key)
    }

    private func setOptionalFilterString(_ value: String?, forKey key: String) {
        if let value, !value.isEmpty {
            set(value, forKey: key)
        } else {
            removeObject(forKey: key)
        }
    }
    
    var artModeLevel: String {
        get { string(forKey: UserDefaultsKeys.artModeLevel) ?? "off" }
        set { set(newValue, forKey: UserDefaultsKeys.artModeLevel) }
    }

    var artModeDimPercentage: Int {
        get {
            guard object(forKey: UserDefaultsKeys.artModeDimPercentage) != nil else { return 35 }
            return min(max(integer(forKey: UserDefaultsKeys.artModeDimPercentage), 0), 100)
        }
        set { set(min(max(newValue, 0), 100), forKey: UserDefaultsKeys.artModeDimPercentage) }
    }
    
    var artModeDayDimPercentage: Int {
        get { object(forKey: UserDefaultsKeys.artModeDayDimPercentage) == nil ? 15 : min(max(integer(forKey: UserDefaultsKeys.artModeDayDimPercentage), 0), 100) }
        set { set(min(max(newValue, 0), 100), forKey: UserDefaultsKeys.artModeDayDimPercentage) }
    }

    var artModeNightDimPercentage: Int {
        get { object(forKey: UserDefaultsKeys.artModeNightDimPercentage) == nil ? 35 : min(max(integer(forKey: UserDefaultsKeys.artModeNightDimPercentage), 0), 100) }
        set { set(min(max(newValue, 0), 100), forKey: UserDefaultsKeys.artModeNightDimPercentage) }
    }

    var artModeAutomatic: Bool {
        get { bool(forKey: UserDefaultsKeys.artModeAutomatic) }
        set { set(newValue, forKey: UserDefaultsKeys.artModeAutomatic) }
    }
    
    var artModeDayStart: Int {
        get { object(forKey: UserDefaultsKeys.artModeDayStart) == nil ? 7 : integer(forKey: UserDefaultsKeys.artModeDayStart) }
        set { set(newValue, forKey: UserDefaultsKeys.artModeDayStart) }
    }
    
    var artModeNightStart: Int {
        get { object(forKey: UserDefaultsKeys.artModeNightStart) == nil ? 20 : integer(forKey: UserDefaultsKeys.artModeNightStart) }
        set { set(newValue, forKey: UserDefaultsKeys.artModeNightStart) }
    }
}
