//
//  ArtModeOverlay.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-01-02.
//

import SwiftUI

/// Simple overlay view that creates a dimming effect similar to Samsung Frame TV Art Mode
struct ArtModeOverlay: View {
    let level: ArtModeLevel
    
    var body: some View {
        if level == .automatic {
            SwiftUI.TimelineView(.periodic(from: .now, by: 60)) { context in
                overlay(at: context.date)
            }
        } else {
            overlay(at: Date())
        }
    }

    private func overlay(at date: Date) -> some View {
        Rectangle()
            .fill(Color.black.opacity(overlayOpacity(at: date)))
            .allowsHitTesting(false)
            .ignoresSafeArea()
    }
    
    private func overlayOpacity(at date: Date) -> Double {
        switch level {
        case .off:
            return 0.0
        case .low:
            return 0.15 // Legacy setting: 15% darkening
        case .high:
            return 0.35 // Legacy setting: 35% darkening
        case .automatic:
            return Self.automaticOpacity(
                at: date,
                dayStart: UserDefaults.standard.artModeDayStart,
                nightStart: UserDefaults.standard.artModeNightStart,
                dayPercentage: UserDefaults.standard.artModeDayDimPercentage,
                nightPercentage: UserDefaults.standard.artModeNightDimPercentage
            )
        case .custom:
            return Double(UserDefaults.standard.artModeDimPercentage) / 100
        }
    }
    
    /// Calculates opacity based on current time and user-defined day/night hours
    static func automaticOpacity(at date: Date, dayStart: Int, nightStart: Int, dayPercentage: Int, nightPercentage: Int, calendar: Calendar = .current) -> Double {
        let currentHour = calendar.component(.hour, from: date)
        let isDayTime = dayStart < nightStart
            ? currentHour >= dayStart && currentHour < nightStart
            : currentHour >= dayStart || currentHour < nightStart
        let percentage = isDayTime ? dayPercentage : nightPercentage
        return Double(min(max(percentage, 0), 100)) / 100
    }
}

/// Art Mode levels
enum ArtModeLevel: String, CaseIterable {
    case off = "off"
    case low = "low"
    case high = "high"
    case automatic = "automatic"
    case custom = "custom"
    
    var displayName: String {
        switch self {
        case .off: return "Off"
        case .low: return "Low (Always)"
        case .high: return "High (Always)"
        case .automatic: return "Automatic (Time-based)"
        case .custom: return "Custom"
        }
    }
}

#Preview {
    ZStack {
        // Sample image background
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [.blue, .purple, .pink],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        
        Text("Sample Image Content")
            .font(.largeTitle)
            .foregroundColor(.white)
        
        // Art Mode overlay
        ArtModeOverlay(level: .low)
    }
    .frame(width: 400, height: 300)
}