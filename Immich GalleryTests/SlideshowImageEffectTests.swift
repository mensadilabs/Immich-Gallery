import Foundation
import Testing
@testable import Immich_Gallery

struct SlideshowImageEffectTests {
    @Test func onlyNewEffectsRequireThePack() {
        for effect in SlideshowImageEffect.allCases {
            #expect(effect.requiresSlideshowPack == [.immersive, .shiftingTiles, .coverFlow, .photoWall].contains(effect))
        }
    }

    @Test func paidEffectsRequireEntitlementForPlayback() {
        for effect in SlideshowImageEffect.allCases {
            #expect(effect.availableForPlayback(hasSlideshowPack: true) == effect)
            #expect(effect.availableForPlayback(hasSlideshowPack: false) == (effect.requiresSlideshowPack ? .none : effect))
        }
    }

    @Test func storedEffectTakesPriorityOverLegacyPreferences() {
        withDefaults { defaults in
            defaults.enableShiftingTiles = true
            defaults.slideshowImageEffect = .coverFlow

            #expect(defaults.slideshowImageEffect == .coverFlow)
        }
    }

    @Test func storesPhotoWallEffect() {
        withDefaults { defaults in
            defaults.slideshowImageEffect = .photoWall

            #expect(defaults.slideshowImageEffect == .photoWall)
        }
    }

    @Test func multiImageEffectsPrepareTheirInitialComposition() {
        for effect in SlideshowImageEffect.allCases {
            #expect(SlideshowView.needsInitialCompositionQueue(effect) ==
                [.shiftingTiles, .coverFlow, .photoWall, .immersive].contains(effect))
        }
    }

    @Test func storesImmersiveEffect() {
        withDefaults { defaults in
            defaults.slideshowImageEffect = .immersive

            #expect(defaults.slideshowImageEffect == .immersive)
        }
    }

    @Test func immersiveDistinguishesPortraitsFromLandscapes() {
        #expect(ImmersiveSlideshowView.isPortrait(CGSize(width: 600, height: 900)))
        #expect(!ImmersiveSlideshowView.isPortrait(CGSize(width: 900, height: 600)))
        #expect(!ImmersiveSlideshowView.isPortrait(CGSize(width: 600, height: 600)))
        #expect(!ImmersiveSlideshowView.isPortrait(.zero))
    }

    @Test func immersivePairsOnlyAdjacentPortraits() {
        let portrait = CGSize(width: 600, height: 900)
        let landscape = CGSize(width: 900, height: 600)
        #expect(ImmersiveSlideshowView.canPair(portrait, portrait))
        #expect(!ImmersiveSlideshowView.canPair(portrait, landscape))
        #expect(!ImmersiveSlideshowView.canPair(landscape, portrait))
        #expect(!ImmersiveSlideshowView.canPair(portrait, nil))
    }

    @Test func migratesLegacyShiftingTilesPreference() {
        withDefaults { defaults in
            defaults.enableShiftingTiles = true

            #expect(defaults.slideshowImageEffect == .shiftingTiles)
        }
    }

    @Test func migratesLegacyDynamicPanAndZoomPreference() {
        withDefaults { defaults in
            defaults.enableKenBurnsEffect = true
            defaults.enableDynamicTransitions = true

            #expect(defaults.slideshowImageEffect == .kenBurnsPlus)
        }
    }

    private func withDefaults(_ body: (UserDefaults) -> Void) {
        let suiteName = "SlideshowImageEffectTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        body(defaults)
        defaults.removePersistentDomain(forName: suiteName)
    }
}
