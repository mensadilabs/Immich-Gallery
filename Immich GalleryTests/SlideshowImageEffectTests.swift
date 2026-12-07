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

    @Test func framedZoomDoesNotPan() {
        for kind in [SlideshowMotion.Kind.zoomIn, .zoomOut] {
            let motion = SlideshowMotion.make(for: CGSize(width: 1600, height: 900), kind: kind)
            #expect(motion.startScale != motion.endScale)
            #expect(motion.startOffset == .zero)
            #expect(motion.endOffset == .zero)
        }
    }

    @Test func framedPanFollowsPhotoOrientationWithoutZooming() {
        for kind in [SlideshowMotion.Kind.panForward, .panBackward] {
            let landscape = SlideshowMotion.make(for: CGSize(width: 1600, height: 900), kind: kind)
            let portrait = SlideshowMotion.make(for: CGSize(width: 900, height: 1600), kind: kind)
            for motion in [landscape, portrait] {
                #expect(motion.startScale == 1)
                #expect(motion.endScale == 1)
            }
            #expect(landscape.startOffset.height == 0 && landscape.endOffset.height == 0)
            #expect(landscape.startOffset.width == -landscape.endOffset.width)
            #expect(landscape.startOffset.width != 0)
            #expect(portrait.startOffset.width == 0 && portrait.endOffset.width == 0)
            #expect(portrait.startOffset.height == -portrait.endOffset.height)
            #expect(portrait.startOffset.height != 0)
        }
    }

    @Test func framedPanScalesToTheDisplayedPhoto() {
        let motion = SlideshowMotion.make(for: CGSize(width: 900, height: 1600), kind: .panForward)
        let size = CGSize(width: 300, height: 600)
        #expect(motion.offset(at: 0, in: size) == CGSize(width: 0, height: -60))
        #expect(motion.offset(at: 0.5, in: size) == .zero)
        #expect(motion.offset(at: 1, in: size) == CGSize(width: 0, height: 60))
    }

    @Test func migratesLegacyShiftingTilesPreference() {
        withDefaults { defaults in
            defaults.enableShiftingTiles = true

            #expect(defaults.slideshowImageEffect == .shiftingTiles)
        }
    }

    @Test func migratesSavedPlainPanAndZoomToPlus() {
        withDefaults { defaults in
            defaults.set("kenBurns", forKey: UserDefaultsKeys.slideshowImageEffect)
            defaults.enableShiftingTiles = true
            #expect(defaults.slideshowImageEffect == .kenBurnsPlus)
            #expect(SlideshowImageEffect.fromStoredValue("kenBurns") == .kenBurnsPlus)
            #expect(!SlideshowImageEffect.allCases.contains { $0.rawValue == "kenBurns" })
        }
    }

    @Test func migratesLegacyPlainPanAndZoomToPlus() {
        withDefaults { defaults in
            defaults.enableKenBurnsEffect = true
            #expect(defaults.slideshowImageEffect == .kenBurnsPlus)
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
