//
//  LockScreenStyleOverlay.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-06-29.
//

import SwiftUI



// MARK: - LockScreenStyleOverlay View
struct LockScreenStyleOverlay: View {
    let asset: ImmichAsset
    let isSlideshowMode: Bool // Determines larger font sizes for slideshow
    let responsiveTo: CGSize?
    
    @State private var currentTime = Date()
    @State private var timeUpdateTimer: Timer?
    
    private var use24HourClock: Bool {
        UserDefaults.standard.bool(forKey: "use24HourClock")
    }

    private var showCurrentTimeWidget: Bool {
        UserDefaults.standard.showCurrentTimeWidget
    }

    private var photoDateDisplayMode: String {
        UserDefaults.standard.photoDateDisplayMode
    }

    private var showLocationOverlay: Bool {
        !isSlideshowMode && UserDefaults.standard.showLocationOverlay
    }

    private var showPeopleOverlay: Bool {
        !isSlideshowMode && UserDefaults.standard.showPeopleOverlay
    }

    private var showsPhotoDate: Bool {
        !isSlideshowMode && photoDateDisplayMode != "none"
    }
    
    init(asset: ImmichAsset, isSlideshowMode: Bool = false, responsiveTo: CGSize? = nil) {
        self.asset = asset
        self.isSlideshowMode = isSlideshowMode
        self.responsiveTo = responsiveTo
    }

    private var responsiveScale: CGFloat {
        guard let responsiveTo else { return 1 }
        return min(max(responsiveTo.width / 1920, 0.35), max(responsiveTo.height / 1080, 0.35), 1)
    }

    private func overlayFontSize(_ base: CGFloat) -> CGFloat {
        base * responsiveScale
    }
    
    var body: some View {
        
        
        VStack(alignment: .trailing, spacing: 24) { // Increased spacing for tvOS
            // MARK: - Clock and Date Display
            if isSlideshowMode && showCurrentTimeWidget {

                VStack(alignment: .trailing, spacing: 12) { // Increased spacing
                    // Current time in large text
                    Text(formatCurrentTime())
                        .font(.system(size: overlayFontSize(isSlideshowMode ? 100 : 48), weight: .light, design: .default)) // Larger sizes
                        .foregroundColor(isSlideshowMode ? .white : .black)
                        .shadow(color: isSlideshowMode ? .black.opacity(0.6) : .white.opacity(0.6), radius: 6, x: 0, y: 3)
                    
                    // Current date
                    Text(formatCurrentDate())
                        .font(.system(size: overlayFontSize(isSlideshowMode ? 32 : 22), weight: .regular, design: .default)) // Larger sizes
                        .foregroundColor(isSlideshowMode ? .white.opacity(0.95) : .black.opacity(0.95))
                        .shadow(color: isSlideshowMode ? .black.opacity(0.6) : .white.opacity(0.6), radius: 6, x: 0, y: 3)
                }
                .padding(.horizontal, 48)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .lockScreenOverlayBackground()
            }
            
            Spacer() // Pushes content to the top (or bottom if this is the only spacer)
            let nonEmptyNames = asset.people.compactMap(\.name).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if (showPeopleOverlay && !nonEmptyNames.isEmpty) || (showLocationOverlay && getLocationString() != nil) || showsPhotoDate {
            VStack(alignment: .trailing, spacing: 0) { // This VStack will get the single background and shadow
                // MARK: - Group for internal padding (all text/HStacks inside this will share the padding)
                Group {
                    // MARK: - People names with elegant styling
                    if showPeopleOverlay && !nonEmptyNames.isEmpty {
                        Text(nonEmptyNames.joined(separator: ", "))
                            .font(.system(size: overlayFontSize(24), weight: .medium, design: .rounded))
                            .foregroundColor(.white)
                    }
                    
                    // MARK: - Location with elegant styling
                    if showLocationOverlay, let location = getLocationString() {
                        HStack(spacing: 0) {
                            Image(systemName: "location.fill")
                                .font(.system(size: overlayFontSize(20)))
                                .foregroundColor(.white.opacity(0.85))
                            Text(location)
                                .font(.system(size: overlayFontSize(20), weight: .regular, design: .rounded))
                                .foregroundColor(.white)
                        }
                    }

                    // MARK: - Date with elegant styling
                    if showsPhotoDate {
                        HStack(spacing: 0) {
                            Image(systemName: "calendar")
                                .font(.system(size: overlayFontSize(20)))
                                .foregroundColor(.white.opacity(0.85))
                            Text(getDisplayDate())
                                .font(.system(size: overlayFontSize(20), weight: .regular, design: .rounded))
                                .foregroundColor(.white)
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .lockScreenOverlayBackground()
            }
        }
        //        .padding(40) // Overall padding for the entire overlay to push it in from edges
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing) // Align content to top right
        .onAppear {
            if isSlideshowMode && showCurrentTimeWidget {
                startTimeUpdate()
            }
        }
        .onDisappear {
            stopTimeUpdate()
        }
    }
    
    // MARK: - Logic Functions (Unchanged)
    private func getDisplayDate() -> String {
        if let dateTimeOriginal = asset.exifInfo?.dateTimeOriginal {
            return formatDisplayDate(dateTimeOriginal)
        } else {
            return formatDisplayDate(asset.fileCreatedAt)
        }
    }
    
    private func formatDisplayDate(_ dateString: String) -> String {
        if let date = parseAssetDate(dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            displayFormatter.timeStyle = photoDateDisplayMode == "dateOnly" ? .none : .short
            return displayFormatter.string(from: date)
        }
        return dateString
    }

    private func parseAssetDate(_ dateString: String) -> Date? {
        // EXIF "yyyy:MM:dd HH:mm:ss"
        let exifFormatter = DateFormatter()
        exifFormatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        if let date = exifFormatter.date(from: dateString) { return date }

        // ISO 8601 with timezone offset (e.g. "2025-07-05T15:42:30+00:00")
        let isoWithTZ = ISO8601DateFormatter()
        isoWithTZ.formatOptions = [.withInternetDateTime]
        if let date = isoWithTZ.date(from: dateString) { return date }

        // ISO 8601 with fractional seconds (e.g. "2025-07-05T15:42:30.123+00:00")
        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoWithFractional.date(from: dateString) { return date }

        // Legacy: "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        let legacyFormatter = DateFormatter()
        legacyFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        legacyFormatter.timeZone = TimeZone(abbreviation: "UTC")
        if let date = legacyFormatter.date(from: dateString) { return date }

        return nil
    }
    
    private func getLocationString() -> String? {
        if let city = asset.exifInfo?.city, let state = asset.exifInfo?.state, let country = asset.exifInfo?.country {
            return "\(city), \(state), \(country)"
        } else if let city = asset.exifInfo?.city, let country = asset.exifInfo?.country {
            return "\(city), \(country)"
        } else if let country = asset.exifInfo?.country {
            return country
        }
        return nil
    }
    
    // MARK: - Time Management for Slideshow Mode (Unchanged logic)
    
    private func formatCurrentTime() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: currentTime)
    }
    
    private func formatCurrentDate() -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .full // e.g., "Friday, July 5, 2025"
        formatter.timeStyle = .none
        return formatter.string(from: currentTime)
    }
    
    private func startTimeUpdate() {
        // Invalidate any existing timer first to prevent duplicates
        stopTimeUpdate()
        // Update time immediately
        currentTime = Date()
        
        // Set up timer to update every second
        timeUpdateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            currentTime = Date()
        }
    }
    
    private func stopTimeUpdate() {
        timeUpdateTimer?.invalidate()
        timeUpdateTimer = nil
    }
}


private extension View {
    @ViewBuilder
    func lockScreenOverlayBackground() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        if #available(tvOS 26.0, *) {
            glassEffect(.clear.tint(.black.opacity(0.2)), in: shape)
        } else {
            background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color.black.opacity(0.2)))
            }
        }
    }
}

#Preview {
    SlideshowView(albumId: nil, personId: nil, tagId: nil, startingIndex: 0, isFavorite: false)
}
