import SwiftUI

/// Shown once to existing users when app language selection becomes available.
struct LanguagePromptView: View {
    @Binding var selection: String
    let onContinue: () -> Void
    @FocusState private var focusedLanguage: AppLanguage?

    var body: some View {
        ZStack {
            SharedGradientBackground().ignoresSafeArea()

            VStack(spacing: 28) {
                Image(systemName: "globe")
                    .font(.system(size: 64))
                    .foregroundStyle(.blue)

                Text("Choose Your Language")
                    .font(.largeTitle.bold())
                Text("Follow your Apple TV language or choose one for Immich Gallery. You can change this later in Settings → Interface.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 1000)

                VStack(spacing: 14) {
                    languageButton(.system) { Text("System") }
                    languageButton(.english) { Text(verbatim: "English") }
                    languageButton(.german) { Text(verbatim: "Deutsch") }
                }
                .padding(.vertical, 12)

                Button("Continue", action: onContinue)
                    .buttonStyle(SettingsActionButtonStyle(isPrimary: true))
            }
            .padding(60)
        }
        .onAppear { focusedLanguage = AppLanguage(rawValue: selection) ?? .system }
        .onExitCommand(perform: onContinue)
    }

    private func languageButton<Label: View>(
        _ language: AppLanguage,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button {
            selection = language.rawValue
        } label: {
            HStack {
                label()
                Spacer()
                if selection == language.rawValue {
                    Image(systemName: "checkmark")
                }
            }
            .frame(width: 480)
        }
        .buttonStyle(SettingsActionButtonStyle())
        .focused($focusedLanguage, equals: language)
        .accessibilityAddTraits(selection == language.rawValue ? .isSelected : [])
    }
}
