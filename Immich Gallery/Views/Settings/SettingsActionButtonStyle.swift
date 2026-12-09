import SwiftUI

/// A consistent tvOS action style with explicit contrast in both focus states.
struct SettingsActionButtonStyle: ButtonStyle {
    var isPrimary = false
    var isPremium = false

    func makeBody(configuration: Configuration) -> some View {
        SettingsActionButton(configuration: configuration, isPrimary: isPrimary, isPremium: isPremium)
    }

    private struct SettingsActionButton: View {
        let configuration: ButtonStyleConfiguration
        let isPrimary: Bool
        let isPremium: Bool
        @Environment(\.isFocused) private var isFocused
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .foregroundStyle(isFocused ? Color.black : Color.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background {
                    if isPremium {
                        PlusCardBackground(isFocused: isFocused)
                            .overlay {
                                if isFocused {
                                    RoundedRectangle(cornerRadius: 12).fill(Color.white)
                                }
                            }
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isFocused ? Color.white : (isPrimary ? Color.blue.opacity(0.55) : Color.white.opacity(0.12)))
                    }
                }
                .opacity(isEnabled ? 1 : 0.45)
                .scaleEffect(isFocused ? 1.025 : 1)
                .animation(.easeOut(duration: 0.18), value: isFocused)
        }
    }
}
