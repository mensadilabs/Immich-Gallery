import SwiftUI

/// Reusable slideshow loading state. Supply a target when the amount of work is
/// known; otherwise the view shows an indeterminate activity indicator.
struct SlideshowLoadingProgressView: View {
    var title: String
    var loaded: Int
    var target: Int?

    var body: some View {
        VStack(spacing: 18) {
            Text(title)
                .font(.title3.weight(.medium))
            if let target, target > 0 {
                let count = min(max(loaded, 0), target)
                ProgressView(value: Double(count), total: Double(target))
                    .frame(width: 420)
                Text("\(count) / \(target)")
                    .font(.body.monospacedDigit())
            } else {
                ProgressView()
            }
        }
        .foregroundStyle(.white)
        .tint(.white)
        .accessibilityElement(children: .combine)
    }
}
