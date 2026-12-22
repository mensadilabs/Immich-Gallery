# Agent Notes

## tvOS Button Styling

Never use plain SwiftUI buttons (`.buttonStyle(.plain)`) in the Apple TV interface. Plain buttons have poor focus feedback on tvOS. Use an explicit, visible focus style such as `SettingsActionButtonStyle` or the app's established filter-button style.

