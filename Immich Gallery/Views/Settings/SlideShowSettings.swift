//
//  SlideShowSettings.swift
//  Immich Gallery
//
//  Created by mensadi labs on 2025-07-28.
//
//⁠‌‌​​​​‌​‌​‌​‌​​‌​‌‌​‌‌​‌​‌‌​​‌​‌​‌‌​‌‌‌​​‌‌‌​​‌‌​‌‌​​​​‌​‌‌​​‌​​​‌‌​‌​​‌​‌‌​‌‌​​​‌‌​​​​‌​‌‌​​​‌​​‌‌‌​​‌‌⁠

import Foundation
import SwiftUI

// MARK: - Slideshow Settings Component

struct SlideshowSettings: View {
    @Binding var slideshowInterval: Double
    @Binding var slideshowBackgroundColor: String
    @Binding var use24HourClock: Bool
    @Binding var showCurrentTimeWidget: Bool
    @Binding var imageEffect: String
    @Binding var enableShuffle: Bool
    var showsEffectPicker = true
    var showsInlineControls = true
    var showsClockControl = true
    @FocusState.Binding var isMinusFocused: Bool
    @FocusState.Binding var isPlusFocused: Bool
    @FocusState.Binding var focusedColor: String?
    @State private var showPerformanceAlert = false
    @State private var showEffectBrowser = false
    
    
    var body: some View {
        VStack(spacing: 12) {
            if showsInlineControls {
            // Slideshow Interval Setting
            SettingsRow(
                icon: "timer",
                title: "Slideshow Interval",
                subtitle: "Time between slides in slideshow mode",
                content: AnyView(
                    HStack(spacing: 40) {
                        Button(action: {
                            print("clicked -")
                            print(slideshowInterval)
                            if slideshowInterval > 1 {
                                slideshowInterval -= 1
                            }
                        }) {
                            Image(systemName: "minus.circle.fill")
                                .foregroundColor(isMinusFocused ? .white : .blue)
                                .font(.title2)
                        }
                        .buttonStyle(CustomFocusButtonStyle())
                        .focused($isMinusFocused)
                        
                        Text("\(Int(slideshowInterval))s")
                            .font(.title3)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                            .frame(minWidth: 50)
                            .id("slideshow-interval-\(Int(slideshowInterval))")
                        
                        Button(action: {
                            print("clicked +")
                            print(slideshowInterval)
                            if slideshowInterval < 60 {
                                slideshowInterval += 1
                            }
                        }) {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(isPlusFocused ? .white : .blue)
                                .font(.title2)
                        }
                        .buttonStyle(CustomFocusButtonStyle())
                        .focused($isPlusFocused)
                    }
                )
            )
            
            // Slideshow Background Color Setting
            SettingsRow(
                icon: "paintbrush",
                title: "Slideshow Background",
                subtitle: "Background color for slideshow mode",
                content: AnyView(
                    HStack {
                        // Color preview circle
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
                                        .foregroundColor(.white)
                                        .font(.caption)
                                }
                            } else {
                                Circle()
                                    .fill(getBackgroundColor(slideshowBackgroundColor))
                            }
                        }
                        .frame(width: 32, height: 32)
                        
                        Picker("Background Color", selection: $slideshowBackgroundColor) {
                            ForEach(["auto", "black", "white", "gray", "blue", "purple"], id: \.self) { color in
                                Text(LocalizedStringKey(color.capitalized)).tag(color)
                            }
                        }
                        .pickerStyle(.menu)
                        .onChange(of: slideshowBackgroundColor) { _, newValue in
                            if newValue == "auto" {
                                showPerformanceAlert = true
                            }
                        }
                    }
                )
            )
            
            }

            if showsEffectPicker {
                SettingsRow(
                    icon: "camera.macro.circle",
                    title: "Slideshow Effects",
                    subtitle: "Choose and customize slideshow effects",
                    content: AnyView(
                        Button("Choose and Customize Slideshow Effects") {
                            showEffectBrowser = true
                        }
                        .buttonStyle(SettingsActionButtonStyle())
                        .frame(width: 500, alignment: .trailing)
                    )
                )
            }
            
            if showsInlineControls {
            SettingsRow(
                icon: "shuffle",
                title: "Shuffle Images (beta)",
                subtitle: "Randomly shuffle image order during slideshow (This uses `/search/random` endpoint. Does not work when viewing an album that is shared-in. To my knowledge, this is a limitation of Immich random endpoint. If you disagree, open a GH issue with details.) ",
                content: AnyView(
                    Picker("Shuffle Images", selection: $enableShuffle) {
                        Text("Off").tag(false)
                        Text("On").tag(true)
                    }
                    .pickerStyle(.menu)
                    .frame(width: 300, alignment: .trailing)
                ),
                isOn: enableShuffle
            )

            }

            if showsClockControl {
            VStack(spacing: 12) {
                SettingsRow(
                    icon: "clock.badge",
                    title: "Clock",
                    subtitle: "Choose the slideshow clock format or turn it off.",
                    content: AnyView(
                        Picker("Clock", selection: Binding(
                            get: { SlideshowClockFormat(showClock: showCurrentTimeWidget, use24HourClock: use24HourClock) },
                            set: { format in
                                if format != .off { use24HourClock = format == .twentyFourHour }
                                showCurrentTimeWidget = format != .off
                            }
                        )) {
                            ForEach(SlideshowClockFormat.allCases, id: \.self) { format in
                                Text(LocalizedStringKey(format.displayName)).tag(format)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(width: 300, alignment: .trailing)
                    ),
                    isOn: showCurrentTimeWidget
                )


            }
            }
        }
        .fullScreenCover(isPresented: $showEffectBrowser) {
            SlideshowEffectBrowser(imageEffect: $imageEffect, returnToPurchase: false)
        }
        .alert("Performance Warning", isPresented: $showPerformanceAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Enable Auto Color") {
                slideshowBackgroundColor = "auto"
            }
        } message: {
            Text("Auto background color analyzes each image to extract dominant colors. This may cause performance issues with large images during slideshow transitions.")
        }
    }
    
    private func getBackgroundColor(_ colorName: String) -> Color {
        switch colorName {
        case "auto": return .black // Fallback for preview, actual auto color is handled in slideshow
        case "black": return .black
        case "white": return .white
        case "gray": return .gray
        case "blue": return .blue
        case "purple": return .purple
        default: return .black
        }
    }
}


#Preview {
    @State var slideshowInterval: Double = 8.0
    @State var slideshowBackgroundColor = "white"
    @State var use24HourClock = true
    @State var showCurrentTimeWidget = true
    @State var imageEffect = SlideshowImageEffect.reflections.rawValue
    @State var enableShuffle = false
    @FocusState var isMinusFocused: Bool
    @FocusState var isPlusFocused: Bool
    @FocusState var focusedColor: String?
    
    return SlideshowSettings(
        slideshowInterval: $slideshowInterval,
        slideshowBackgroundColor: $slideshowBackgroundColor,
        use24HourClock: $use24HourClock,
        showCurrentTimeWidget: $showCurrentTimeWidget,
        imageEffect: $imageEffect,
        enableShuffle: $enableShuffle,
        showsEffectPicker: true,
        isMinusFocused: $isMinusFocused,
        isPlusFocused: $isPlusFocused,
        focusedColor: $focusedColor
    )
    .preferredColorScheme(.light)
    .padding()
}
