import Foundation
import Testing
@testable import Immich_Gallery

struct SlideshowImageEffectTests {
    @Test func shiftingTilesTargetsTwenty() {
        #expect(ShiftingTilesView.cycleAction(tileCount: 20) == .remove)
        #expect(ShiftingTilesView.cycleAction(tileCount: 19) == .insert)
        #expect(ShiftingTilesView.cycleAction(tileCount: 15) == .insert)
        #expect(ShiftingTilesView.cycleAction(tileCount: 9) == .insert)

        let canvas = CGSize(width: 1920, height: 1080)
        #expect(!ShiftingTilesView.packingHasRoom(tileCount: 19, canvas: canvas, occupied: .zero, minimumBand: 150))
        #expect(!ShiftingTilesView.packingHasRoom(tileCount: 20, canvas: canvas, occupied: .zero, minimumBand: 150))
    }

    @Test func shiftingTilesLayoutMatchesExhaustiveSearch() {
        let size = CGSize(width: 1920, height: 1080)
        let samples: [[CGFloat]] = [
            [1.5], [1, 1], [0.5, 1.8, 1.2, 0.8],
            [1.6, 0.7, 1.3, 2.1, 0.9, 1.4, 0.6, 1.8, 1.1, 0.75]
        ]
        for aspects in samples {
            let actual = ShiftingTilesView.layoutCandidates(aspects: aspects, size: size)
            if aspects.count == 1 {
                #expect(actual.count == 1)
                #expect(actual[0].rows == [[0]])
                continue
            }

            var expected: [String: CGFloat] = [:]
            for mask in 0..<(1 << (aspects.count - 1)) {
                var rows: [[Int]] = [[]]
                for index in aspects.indices {
                    rows[rows.count - 1].append(index)
                    if index < aspects.count - 1, mask & (1 << index) != 0 { rows.append([]) }
                }
                guard rows.count == min(3, aspects.count) else { continue }
                let heights = rows.map { row in size.width / row.reduce(CGFloat.zero) { $0 + aspects[$1] } }
                let score = abs(heights.reduce(0, +) - size.height)
                    + heights.reduce(CGFloat.zero) { $0 + max(0, 150 - $1) * 2 }
                expected[rows.map { String($0.count) }.joined(separator: ",")] = score
            }
            #expect(actual.count == expected.count)
            for candidate in actual {
                let key = candidate.rows.map { String($0.count) }.joined(separator: ",")
                #expect(expected[key].map { abs($0 - candidate.score) < 0.000001 } == true)
            }
            #expect(zip(actual, actual.dropFirst()).allSatisfy { $0.score <= $1.score })
        }
        #expect(ShiftingTilesView.layoutCandidates(aspects: [], size: size).isEmpty)
        #expect(ShiftingTilesView.layoutCandidates(aspects: Array(repeating: 1, count: 20), size: size).count == 171)
    }

    @Test func photoWallFillsFromCenterOutward() {
        let order = PhotoWallSlideshowView.slotOrder
        #expect(order.count == 15)
        #expect(Set(order) == Set(0..<15))
        #expect(Array(order.prefix(5)) == [7, 6, 8, 2, 12])
        #expect(Set(order.prefix(9)) == Set([1, 2, 3, 6, 7, 8, 11, 12, 13]))
    }

    @Test func photoWallPeopleUseAvailableNamedVisiblePeopleOnly() {
        func person(_ id: String, _ name: String, hidden: Bool = false) -> Person {
            Person(id: id, name: name, birthDate: nil, thumbnailPath: "", isHidden: hidden,
                   isFavorite: nil, updatedAt: nil, color: nil)
        }
        let people = [
            person("a", "  Alex  "), person("b", " "), person("c", "Hidden", hidden: true),
            person("a", "Alex"), person("d", "Sam"), person("e", "Taylor")
        ]
        let result = PhotoWallSlideshowView.wallPeople(in: people, limit: 2)
        #expect(result.map(\.id) == ["a", "d"])
        #expect(result.map(\.name) == ["Alex", "Sam"])
        #expect(PhotoWallSlideshowView.wallPeople(in: people, limit: 0).isEmpty)
    }

    @Test func photoWallPeopleStayInTheirSlotsAcrossShuffles() {
        let alex = PhotoWallSlideshowView.WallPerson(id: "a", name: "Alex")
        let sam = PhotoWallSlideshowView.WallPerson(id: "s", name: "Sam")
        let taylor = PhotoWallSlideshowView.WallPerson(id: "t", name: "Taylor")
        let initial: [PhotoWallSlideshowView.WallPerson?] = [alex, sam, nil]
        let reordered = PhotoWallSlideshowView.stableWallPeople(initial, available: [sam, alex, taylor])
        #expect(reordered.map { $0?.id } == ["a", "s", "t"])
        let replaced = PhotoWallSlideshowView.stableWallPeople(initial, available: [sam, taylor])
        #expect(replaced.map { $0?.id } == ["t", "s", nil])
    }

    @Test func photoWallStartsWithTenImagesAndAvoidsDuplicates() {
        #expect(SlideshowView.initialImageLoadTarget(for: .photoWall, compositionTarget: 10) == 10)
        #expect(SlideshowView.initialImageLoadTarget(for: .shiftingTiles, compositionTarget: ShiftingTilesView.tileLimit) == 20)
        #expect(SlideshowView.initialImageLoadTarget(for: .none, compositionTarget: 3) == 1)
        var occupied = [String?](repeating: nil, count: 15)
        occupied[7] = "first"
        #expect(SlideshowView.photoWallInsertionSlot(occupiedIDs: occupied, incomingID: "first") == nil)
        #expect(SlideshowView.photoWallInsertionSlot(occupiedIDs: occupied, incomingID: "second") == 6)
        occupied[6] = "second"
        #expect(SlideshowView.photoWallInsertionSlot(occupiedIDs: occupied, incomingID: "third") == 8)
        #expect(SlideshowView.photoWallInsertionSlot(occupiedIDs: Array(repeating: "x", count: 15), incomingID: "new") == nil)
        #expect(SlideshowView.photoWallInsertionSlot(occupiedIDs: [], incomingID: "new") == nil)
    }

    @Test func onlyNewEffectsRequireThePack() {
        for effect in SlideshowImageEffect.allCases {
            #expect(effect.requiresSlideshowPack == [.immersive, .shiftingTiles, .coverFlow, .photoWall, .origami, .floating].contains(effect))
        }
    }

    @Test func floatingIsTheOnlyEffectWithoutDurationControl() {
        for effect in SlideshowImageEffect.allCases {
            #expect(effect.usesSlideshowDuration == (effect != .floating))
        }
    }

    @Test func backgroundControlMatchesEachEffect() {
        #expect(SlideshowImageEffect.none.backgroundStyle == .selectable)
        #expect(SlideshowImageEffect.reflections.backgroundStyle == .selectable)
        #expect(SlideshowImageEffect.kenBurnsPlus.backgroundStyle == .selectable)
        #expect(SlideshowImageEffect.immersive.backgroundStyle == .photoBlur)
        #expect(SlideshowImageEffect.coverFlow.backgroundStyle == .black)
        #expect(SlideshowImageEffect.origami.backgroundStyle == .photoBlurAndBlack)
        #expect(SlideshowImageEffect.photoWall.backgroundStyle == .darkWall)
        #expect(SlideshowImageEffect.shiftingTiles.backgroundStyle == .black)
        #expect(SlideshowImageEffect.floating.backgroundStyle == .black)
    }

    @Test func photoBlurIsSelectableOnlyForStandardEffects() {
        #expect(SlideshowBackground.allCases.map(\.rawValue) == ["auto", "black", "white", "gray", "blue", "purple", "blur"])
        for effect in SlideshowImageEffect.allCases + [.floating] {
            #expect(effect.usesSelectedPhotoBlur(background: "blur") == [.none, .reflections, .kenBurnsPlus].contains(effect))
            for background in SlideshowBackground.allCases where background != .blur {
                #expect(!effect.usesSelectedPhotoBlur(background: background.rawValue))
            }
        }
    }

    @Test func photoBlurPreferencePersistsWithoutChangingTheDefault() {
        withDefaults { defaults in
            #expect(defaults.slideshowBackgroundColor == "black")
            defaults.slideshowBackgroundColor = SlideshowBackground.blur.rawValue
            #expect(defaults.slideshowBackgroundColor == "blur")
            defaults.slideshowBackgroundColor = "blue"
            #expect(defaults.slideshowBackgroundColor == "blue")
        }
    }

    @Test func sharedDimmingOnlyAppliesDuringSlideshowPlayback() {
        #expect(SlideshowView.shouldApplySlideshowDimming(hasImage: true, isLoading: false))
        #expect(!SlideshowView.shouldApplySlideshowDimming(hasImage: true, isLoading: true))
        #expect(!SlideshowView.shouldApplySlideshowDimming(hasImage: false, isLoading: false))
        #expect(!SlideshowView.shouldApplySlideshowDimming(hasImage: false, isLoading: true))
    }

    @Test func onlyEffectsWithOverlaySupportEnableItsControl() {
        for effect in SlideshowImageEffect.allCases {
            #expect(effect.usesSlideshowOverlays == ![.photoWall, .shiftingTiles].contains(effect))
        }
    }

    @Test func clockStylesAreLimitedToImmersiveAndOrigami() {
        for effect in SlideshowImageEffect.allCases + [.floating] {
            #expect(effect.supportsClockStyles == [.immersive, .origami].contains(effect))
        }
    }

    @Test func clockFormatPreservesExistingPreferences() {
        withDefaults { defaults in
            #expect(defaults.slideshowClockFormat == .twelveHour)
            defaults.use24HourClock = true
            #expect(defaults.slideshowClockFormat == .twentyFourHour)
            defaults.showCurrentTimeWidget = false
            #expect(defaults.slideshowClockFormat == .off)
            defaults.slideshowClockFormat = .twelveHour
            #expect(defaults.showCurrentTimeWidget && !defaults.use24HourClock)
            defaults.slideshowClockFormat = .twentyFourHour
            #expect(defaults.showCurrentTimeWidget && defaults.use24HourClock)
            defaults.slideshowClockFormat = .off
            #expect(!defaults.showCurrentTimeWidget && defaults.use24HourClock)
        }
    }

    @Test func hiddenLegacyOverlaysMigrateOnceWithoutCouplingClockAndDetails() {
        withDefaults { defaults in
            defaults.set(true, forKey: UserDefaultsKeys.hideImageOverlay)
            defaults.showCurrentTimeWidget = true
            defaults.photoDateDisplayMode = "dateOnly"
            defaults.showLocationOverlay = true
            defaults.migrateOverlaySettingsIfNeeded()
            #expect(defaults.slideshowClockFormat == .off)
            #expect(defaults.photoDateDisplayMode == "none")
            #expect(!defaults.showLocationOverlay && !defaults.showPeopleOverlay)

            defaults.slideshowClockFormat = .twentyFourHour
            defaults.showPeopleOverlay = true
            defaults.migrateOverlaySettingsIfNeeded()
            #expect(defaults.slideshowClockFormat == .twentyFourHour)
            #expect(defaults.showPeopleOverlay && !defaults.showLocationOverlay)
            #expect(defaults.photoDateDisplayMode == "none")
        }
    }

    @Test func visibleLegacyOverlaysRetainIndividualSettings() {
        withDefaults { defaults in
            defaults.set(false, forKey: UserDefaultsKeys.hideImageOverlay)
            defaults.showCurrentTimeWidget = false
            defaults.photoDateDisplayMode = "dateOnly"
            defaults.showLocationOverlay = false
            defaults.migrateOverlaySettingsIfNeeded()
            #expect(!defaults.showCurrentTimeWidget)
            #expect(defaults.photoDateDisplayMode == "dateOnly")
            #expect(!defaults.showLocationOverlay && defaults.showPeopleOverlay)
        }
    }

    @Test func immersiveClockStyleDefaultsAndPersists() {
        withDefaults { defaults in
            #expect(defaults.immersiveClockStyle == .immersive)
            defaults.immersiveClockStyle = .glass
            #expect(defaults.immersiveClockStyle == .glass)
            defaults.immersiveClockStyle = .handwritten
            #expect(defaults.immersiveClockStyle == .handwritten)
            defaults.set("unknown", forKey: UserDefaultsKeys.immersiveClockStyle)
            #expect(defaults.immersiveClockStyle == .immersive)
        }
    }

    @Test func paidEffectsRequireEntitlementForPlayback() {
        for effect in SlideshowImageEffect.allCases {
            #expect(effect.availableForPlayback(hasSlideshowPack: true) == effect)
            #expect(effect.availableForPlayback(hasSlideshowPack: false) == (effect.requiresSlideshowPack ? .none : effect))
        }
        #expect(SlideshowImageEffect.immersive.availableForPlayback(hasSlideshowPack: false) == .none)
        #expect(SlideshowImageEffect.immersive.availableForPlayback(hasSlideshowPack: true) == .immersive)
    }

    @Test func floatingIsHiddenFromTheEffectBrowser() {
        #expect(!SlideshowImageEffect.allCases.contains(.floating))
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
                [.shiftingTiles, .coverFlow, .photoWall, .immersive, .origami, .floating].contains(effect))
        }
    }

    @Test func floatingClockChangesLaneAndFollowsPhotoDirection() {
        let size = CGSize(width: 1920, height: 1080)
        let clockSize = CGSize(width: 560, height: 315)
        for entersFromRight in [false, true] {
            var previousLane: Int?
            for _ in 0..<100 {
                let path = FloatingClockPath.make(size: size, clockSize: clockSize, entersFromRight: entersFromRight, previousLane: previousLane)
                #expect(path.lane != previousLane)
                #expect(path.entersFromRight == entersFromRight)
                #expect(path.start.y == path.end.y)
                #expect(path.start.y >= clockSize.height / 2)
                #expect(path.start.y <= size.height - clockSize.height / 2)
                #expect(entersFromRight ? path.start.x > size.width : path.start.x < 0)
                #expect(entersFromRight ? path.end.x < 0 : path.end.x > size.width)
                previousLane = path.lane
            }
        }
    }

    @Test func floatingLanesHaveStableDepthAndIncreasingSpeed() {
        #expect((0..<6).map { FloatingLaneSchedule.lane(for: $0, count: 6) } == [0, 0, 1, 1, 2, 2])
        #expect(FloatingLaneSchedule.duration(for: 0) > FloatingLaneSchedule.duration(for: 1))
        #expect(FloatingLaneSchedule.duration(for: 1) > FloatingLaneSchedule.duration(for: 2))
        #expect(FloatingLaneSchedule.initialProgress(for: 0, count: 6) > 0)
        #expect(FloatingLaneSchedule.initialProgress(for: 5, count: 6) < 1)
        #expect(FloatingLaneSchedule.delay(sinceLastEntry: 2) == 7)
        #expect(FloatingLaneSchedule.delay(sinceLastEntry: 9) == 0)
        #expect(FloatingLaneSchedule.photoFadeKeyTimes == [0, 0.04, 0.19, 0.81, 0.96, 1])
        #expect(FloatingLaneSchedule.photoFadeValues == [0, 0, 1, 1, 0, 0])
    }

    @Test func floatingPhotoMovementAndFadeLastForTheWholePass() throws {
        for lane in 0..<FloatingLaneSchedule.laneCount {
            let group = FloatingLaneSchedule.photoAnimation(from: .zero, to: CGPoint(x: 100, y: 50), lane: lane, initialProgress: 0.4, parentTime: 100)
            let animations = try #require(group.animations)
            #expect(animations.count == 2)
            #expect(group.duration == FloatingLaneSchedule.duration(for: lane))
            #expect(animations.allSatisfy { $0.duration == group.duration })
            #expect(group.timeOffset == 0)
            #expect(abs(group.beginTime - (100 - group.duration * 0.4)) < 0.0001)
        }
    }

    @Test func origamiMotionsUseConsistentTiming() {
        for motion in OrigamiSlideshowView.Motion.allCases {
            #expect(motion.duration == 1.725)
        }
    }

    @Test func mosaicHingesGoPastEdgeOnBeforeReturning() {
        let plan = OrigamiSlideshowView.Plan(motion: .mosaic, direction: .init(vertical: false, reverse: false),
                                             count: 2, duration: 3.2, order: [0, 1], stagger: 0, reduced: false)
        let tiles = [CGRect(x: 0, y: 0, width: 0.5, height: 1), CGRect(x: 0.5, y: 0, width: 0.5, height: 1)]
        func panels(_ progress: Float) -> [OrigamiSlideshowView.Panel] {
            OrigamiSlideshowView.panels(plan, progress: progress, aspect: 1, old: tiles, new: tiles)
        }
        #expect(panels(0.25).allSatisfy { !$0.incoming })
        #expect(panels(0.49).isEmpty)
        #expect(panels(0.51).isEmpty)
        #expect(panels(0.75).allSatisfy { $0.incoming })
        #expect(panels(0).count == 1)
        #expect(panels(1).count == 1)
    }

    @Test func shiftingTilesOnlyUpgradeWhenThumbnailIsTooSmall() {
        let thumbnail = CGSize(width: 250, height: 200)
        #expect(!ShiftingTileImage.needsPreview(frameSize: CGSize(width: 250, height: 200), displayScale: 1, thumbnailPixels: thumbnail))
        #expect(!ShiftingTileImage.needsPreview(frameSize: CGSize(width: 280, height: 220), displayScale: 1, thumbnailPixels: thumbnail))
        #expect(ShiftingTileImage.needsPreview(frameSize: CGSize(width: 300, height: 200), displayScale: 1, thumbnailPixels: thumbnail))
        #expect(ShiftingTileImage.needsPreview(frameSize: CGSize(width: 200, height: 200), displayScale: 2, thumbnailPixels: thumbnail))
        #expect(!ShiftingTileImage.needsPreview(frameSize: .zero, displayScale: 1, thumbnailPixels: thumbnail))
    }

    @Test func slideshowEffectsRequestExpectedImageQuality() {
        #expect(SlideshowView.queuedImageQuality(for: .shiftingTiles, isEffectPreview: false) == .thumbnail)
        #expect(SlideshowView.queuedImageQuality(for: .shiftingTiles, isEffectPreview: true) == .preview)
        #expect(SlideshowView.queuedImageQuality(for: .immersive, isEffectPreview: false) == .preview)
        #expect(SlideshowView.queuedImageQuality(for: .immersive, isEffectPreview: true) == .preview)
        #expect(SlideshowView.queuedImageQuality(for: .coverFlow, isEffectPreview: false) == .preview)
        #expect(SlideshowView.queuedImageQuality(for: .coverFlow, isEffectPreview: true) == .preview)
        #expect(SlideshowView.queuedImageQuality(for: .origami, isEffectPreview: false) == .preview)
        #expect(SlideshowView.queuedImageQuality(for: .origami, isEffectPreview: true) == .preview)
        #expect(SlideshowView.queuedImageQuality(for: .photoWall, isEffectPreview: false) == .thumbnail)
        for effect in [SlideshowImageEffect.none, .reflections, .kenBurnsPlus] {
            #expect(SlideshowView.queuedImageQuality(for: effect, isEffectPreview: false) == .preview)
            #expect(SlideshowView.queuedImageQuality(for: effect, isEffectPreview: true) == .preview)
        }
    }

    @Test func randomAssetRequestsOnlyFillTheNeededBatch() {
        #expect(SlideshowView.randomAssetRequestSize(target: 4, queuedImages: 0, queuedAssets: 0) == 4)
        #expect(SlideshowView.randomAssetRequestSize(target: 4, queuedImages: 1, queuedAssets: 2) == 1)
        #expect(SlideshowView.randomAssetRequestSize(target: 4, queuedImages: 2, queuedAssets: 3) == 0)
        #expect(SlideshowView.randomAssetRequestSize(target: 16, queuedImages: 0, queuedAssets: 0) == 16)
    }

    @Test func origamiPrefersThreeConsecutivePortraits() {
        let portrait = CGSize(width: 900, height: 1600)
        let landscape = CGSize(width: 1600, height: 900)
        #expect(SlideshowView.origamiCompositionCount(primarySize: portrait, queuedSizes: [portrait, portrait], fallback: 1) == 3)
        #expect(SlideshowView.origamiCompositionCount(primarySize: portrait, queuedSizes: [portrait, landscape], fallback: 1) == 1)
        #expect(SlideshowView.origamiCompositionCount(primarySize: landscape, queuedSizes: [portrait, portrait], fallback: 2) == 2)
        #expect(SlideshowView.origamiCompositionCount(primarySize: portrait, queuedSizes: [portrait], fallback: 1) == 1)
    }

    @Test func origamiDoesNotPairTwoLandscapes() {
        let landscape = CGSize(width: 1600, height: 900)
        let portrait = CGSize(width: 900, height: 1600)
        #expect(SlideshowView.origamiCompositionCount(primarySize: landscape, queuedSizes: [landscape], fallback: 2) == 1)
        #expect(SlideshowView.origamiCompositionCount(primarySize: landscape, queuedSizes: [portrait], fallback: 2) == 2)
        #expect(SlideshowView.origamiCompositionCount(primarySize: portrait, queuedSizes: [portrait], fallback: 2) == 2)
        let stacked = OrigamiSlideshowView.layoutOptions(2)[1]
        let layout = OrigamiSlideshowView.mosaicLayout(imageSizes: [landscape, landscape], screenAspect: 16.0 / 9.0, options: [stacked])
        #expect(!OrigamiSlideshowView.isStackedPair(layout.tiles))
    }

    @Test func origamiConsumesOnlyAvailableCompanions() {
        #expect(SlideshowView.origamiAdditionalImageCount(requestedCount: 1, availableCount: 8) == 0)
        #expect(SlideshowView.origamiAdditionalImageCount(requestedCount: 4, availableCount: 8) == 3)
        #expect(SlideshowView.origamiAdditionalImageCount(requestedCount: 4, availableCount: 2) == 2)
        #expect(SlideshowView.origamiAdditionalImageCount(requestedCount: 4, availableCount: 0) == 0)
        #expect(SlideshowView.origamiAdditionalImageCount(requestedCount: 10, availableCount: 8) == 3)
    }

    @Test func origamiMosaicsMatchTileOrientationAndProtectExtremePhotos() {
        let portrait = CGSize(width: 900, height: 1600)
        let landscape = CGSize(width: 1600, height: 900)
        let aspect: CGFloat = 16.0 / 9.0
        let portraits = OrigamiSlideshowView.mosaicLayout(imageSizes: [portrait, portrait], screenAspect: aspect)
        #expect(portraits.tiles.allSatisfy { aspect * $0.width / $0.height < 1 })
        let landscapes = OrigamiSlideshowView.mosaicLayout(imageSizes: [landscape, landscape], screenAspect: aspect)
        #expect(!OrigamiSlideshowView.isStackedPair(landscapes.tiles))
        #expect(landscapes.fits.allSatisfy { $0 })
        let mixed = OrigamiSlideshowView.mosaicLayout(imageSizes: [landscape, portrait, portrait], screenAspect: aspect)
        let mixedSizes = [landscape, portrait, portrait]
        for index in mixedSizes.indices {
            if OrigamiSlideshowView.orientationMismatch(imageSize: mixedSizes[index], tile: mixed.tiles[index], screenAspect: aspect) {
                #expect(mixed.fits[index])
            }
        }
        let extreme = OrigamiSlideshowView.mosaicLayout(imageSizes: [CGSize(width: 400, height: 3000), landscape], screenAspect: aspect)
        #expect(extreme.fits[0] || OrigamiSlideshowView.visibleFraction(imageSize: CGSize(width: 400, height: 3000), tile: extreme.tiles[0], screenAspect: aspect) >= 0.85)
    }

    @Test func origamiAdaptiveMosaicsReduceWastedSpace() {
        let sizes = [CGSize(width: 900, height: 1600), CGSize(width: 1200, height: 1600)]
        let aspect: CGFloat = 16.0 / 9.0
        let adaptive = OrigamiSlideshowView.mosaicLayout(imageSizes: sizes, screenAspect: aspect)
        let fixed = OrigamiSlideshowView.mosaicLayout(imageSizes: sizes, screenAspect: aspect,
                                                       options: OrigamiSlideshowView.layoutOptions(sizes.count))
        #expect(adaptive.cropScore < fixed.cropScore)
        #expect(abs(adaptive.tiles.reduce(0) { $0 + $1.width * $1.height } - 1) < 0.000001)
        #expect(adaptive.tiles.allSatisfy { $0.minX >= 0 && $0.minY >= 0 && $0.maxX <= 1.000001 && $0.maxY <= 1.000001 })

        let mixed = OrigamiSlideshowView.mosaicLayout(imageSizes: [CGSize(width: 1600, height: 900), sizes[0], sizes[0]], screenAspect: aspect)
        for (index, size) in [CGSize(width: 1600, height: 900), sizes[0], sizes[0]].enumerated() {
            if OrigamiSlideshowView.orientationMismatch(imageSize: size, tile: mixed.tiles[index], screenAspect: aspect) {
                #expect(mixed.fits[index])
            }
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
