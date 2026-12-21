import SwiftUI

struct SlideshowToolbarButton: View {
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "play.rectangle")
                .foregroundColor(.white)
        }
        .disabled(!isEnabled)
        .accessibilityLabel("Start slideshow")
    }
}
