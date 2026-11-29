import Foundation
import Testing
@testable import Immich_Gallery

struct SlideshowImageEffectTests {
    @Test func onlyNewEffectsRequireThePack() {
        for effect in SlideshowImageEffect.allCases {
            #expect(effect.requiresSlideshowPack == [.shiftingTiles, .coverFlow, .photoWall].contains(effect))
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
