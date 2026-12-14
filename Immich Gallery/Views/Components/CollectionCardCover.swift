import SwiftUI

/// Artwork and placeholder shared by native collection cards. Loading remains with each caller.
struct CollectionCardCover: View {
    let image: UIImage?
    let fallbackIconName: String
    let cardSize: CGSize

    var body: some View {
        ZStack {
            Color.gray.opacity(0.35)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: cardSize.width, height: cardSize.height)
                    .clipped()
            } else {
                Image(systemName: fallbackIconName)
                    .font(.system(size: 38))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: cardSize.width, height: cardSize.height)
            }
        }
    }
}
