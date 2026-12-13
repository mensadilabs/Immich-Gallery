import SwiftUI

/// These controls change photo metadata only; slideshow clock settings are separate.
struct FullScreenViewerSettings: View {
    @Binding var photoDateDisplayMode: String
    @Binding var showLocationOverlay: Bool
    @Binding var showPeopleOverlay: Bool

    var body: some View {
        VStack(spacing: 12) {
            SettingsRow(
                icon: "eye",
                title: "All Photo Information",
                subtitle: "Show or hide people, photo date, and location together in the full screen viewer.",
                content: AnyView(
                    Toggle("All Photo Information", isOn: Binding(
                        get: { showPeopleOverlay || photoDateDisplayMode != "none" || showLocationOverlay },
                        set: { show in
                            showPeopleOverlay = show
                            photoDateDisplayMode = show ? "dateAndTime" : "none"
                            showLocationOverlay = show
                        }
                    ))
                    .labelsHidden()
                    .frame(width: 300, alignment: .trailing)
                ),
                isOn: showPeopleOverlay || photoDateDisplayMode != "none" || showLocationOverlay
            )

            SettingsRow(
                icon: "person.2",
                title: "People",
                subtitle: "Show the names of people in the photo.",
                content: AnyView(
                    Picker("People", selection: $showPeopleOverlay) {
                        Text("Show").tag(true)
                        Text("Hide").tag(false)
                    }
                    .pickerStyle(.menu)
                    .frame(width: 300, alignment: .trailing)
                ),
                isOn: showPeopleOverlay
            )

            SettingsRow(
                icon: "calendar",
                title: "Photo Date",
                subtitle: "What to show for the photo's taken date.",
                content: AnyView(
                    Picker("Photo Date", selection: $photoDateDisplayMode) {
                        Text("Date & Time").tag("dateAndTime")
                        Text("Date Only").tag("dateOnly")
                        Text("Hidden").tag("none")
                    }
                    .pickerStyle(.menu)
                    .frame(width: 300, alignment: .trailing)
                ),
                isOn: photoDateDisplayMode != "none"
            )

            SettingsRow(
                icon: "location",
                title: "Location",
                subtitle: "Show the photo's location (city, state, country).",
                content: AnyView(
                    Picker("Location", selection: $showLocationOverlay) {
                        Text("Show").tag(true)
                        Text("Hide").tag(false)
                    }
                    .pickerStyle(.menu)
                    .frame(width: 300, alignment: .trailing)
                ),
                isOn: showLocationOverlay
            )
        }
    }
}
