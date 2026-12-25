import SwiftUI
import UIKit

/// A softly darkened, full-bleed version of a photo for use behind fitted images.
struct PhotoBlurBackdrop: View {
    let image: UIImage
    let size: CGSize

    var body: some View {
        ZStack {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .scaleEffect(1.12)
                .blur(radius: max(1, size.width * 0.025))
                .clipped()

            LinearGradient(
                colors: [.black.opacity(0.35), .clear, .black.opacity(0.42)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
