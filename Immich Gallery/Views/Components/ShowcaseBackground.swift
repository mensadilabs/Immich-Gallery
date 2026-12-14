import SwiftUI

/// Applies the shared Explore and Memories background treatment.
struct ShowcaseBackground: View {
    let selectedItem: ExploreAsset?
    let assetService: AssetService
    let isBlurred: Bool
    var searchLocationAlternatives = true
    var portraitCompanionAssets: [ImmichAsset] = []
    var selectionID: String? = nil

    var body: some View {
        GeometryReader { geometry in
            BackgroundImageView(
                selectedItem: selectedItem,
                assetService: assetService,
                searchLocationAlternatives: searchLocationAlternatives,
                portraitCompanionAssets: portraitCompanionAssets,
                selectionID: selectionID
            )
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .overlay {
                Rectangle()
                    .fill(.regularMaterial)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.25),
                                .init(color: .black.opacity(isBlurred ? 1 : 0.3), location: 0.375),
                                .init(color: .black.opacity(isBlurred ? 1 : 0), location: 0.5),
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    }
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }
}
