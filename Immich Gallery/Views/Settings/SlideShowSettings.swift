//
//  SlideShowSettings.swift
//  Immich Gallery
//
//  Created by mensadi labs on 2025-07-28.
//

import SwiftUI

struct SlideshowSettings: View {
    @Binding var use24HourClock: Bool
    @Binding var showCurrentTimeWidget: Bool
    @Binding var imageEffect: String
    var showsEffectPicker = true
    var showsClockControl = true
    @State private var showEffectBrowser = false

    var body: some View {
        VStack(spacing: 12) {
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

            if showsClockControl {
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
        .fullScreenCover(isPresented: $showEffectBrowser) {
            SlideshowEffectBrowser(imageEffect: $imageEffect, returnToPurchase: false)
        }
    }
}

#Preview {
    @Previewable @State var use24HourClock = true
    @Previewable @State var showCurrentTimeWidget = true
    @Previewable @State var imageEffect = SlideshowImageEffect.reflections.rawValue

    return SlideshowSettings(
        use24HourClock: $use24HourClock,
        showCurrentTimeWidget: $showCurrentTimeWidget,
        imageEffect: $imageEffect
    )
    .preferredColorScheme(.light)
    .padding()
}
