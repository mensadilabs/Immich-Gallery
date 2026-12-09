import SwiftUI
import UIKit
import QuartzCore
import CoreImage
import simd

// Parent supplies a stable ID and all loaded images for each composition.
struct OrigamiSlideshowView: UIViewRepresentable {
    let compositionID: String
    let images: [UIImage]
    var paused = false
    var transitionDuration: Double? = nil
    var onTransitionFinished: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> Renderer { Renderer() }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
        context.coordinator.attach(view)
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {
        let r = context.coordinator
        r.finished = onTransitionFinished
        r.setPaused(paused)
        r.submit(id: compositionID, images: images, duration: transitionDuration, reduced: reduceMotion)
    }
    static func dismantleUIView(_ view: UIView, coordinator: Renderer) { coordinator.stop() }
}

extension OrigamiSlideshowView {
    enum Motion: CaseIterable {
        case accordion, foldAway, threeFold, centre, flip, mosaic, alternating, corner, concertina
        var duration: Double {
            switch self {
            case .flip, .alternating, .mosaic: 3.2
            default: 2.3
            }
        }
    }
    struct Direction {
        let vertical: Bool
        let reverse: Bool
        static func random() -> Self { .init(vertical: Bool.random(), reverse: Bool.random()) }
    }
    struct Plan {
        let motion: Motion
        let direction: Direction
        let count: Int
        let duration: Double
        let order: [Int]
        let stagger: Float
        let reduced: Bool
    }
    struct Panel {
        var points: [SIMD3<Float>]
        var uv: CGRect
        var opacity: Float = 1
        var incoming: Bool = false
    }
    struct Composition {
        let images: [UIImage]
        let tiles: [CGRect]
        let fits: [Bool]
        let backdrops: [UIImage?]
    }

    struct MosaicLayout {
        // Rectangles remain in photo order; the screen position of each photo
        // may change to find the best match without changing queue consumption.
        let tiles: [CGRect]
        let fits: [Bool]
        let cropScore: Double
    }

    static func layoutOptions(_ count: Int) -> [[CGRect]] {
        func r(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat) -> CGRect {
            CGRect(x:x,y:y,width:w,height:h)
        }
        switch count {
        case 2:
            return [[r(0,0,0.5,1),r(0.5,0,0.5,1)],
                    [r(0,0,1,0.5),r(0,0.5,1,0.5)]]
        case 3:
            return [[r(0,0,0.5,1),r(0.5,0,0.5,0.5),r(0.5,0.5,0.5,0.5)],
                    [r(0,0,1/3,1),r(1/3,0,1/3,1),r(2/3,0,1/3,1)],
                    [r(0,0,1,0.5),r(0,0.5,0.5,0.5),r(0.5,0.5,0.5,0.5)],
                    [r(0,0,0.36,1),r(0.36,0,0.32,1),r(0.68,0,0.32,1)]]
        case 4:
            return [[r(0,0,0.5,0.5),r(0.5,0,0.5,0.5),r(0,0.5,0.5,0.5),r(0.5,0.5,0.5,0.5)],
                    [r(0,0,0.5,1),r(0.5,0,0.5,0.5),r(0.5,0.5,0.25,0.5),r(0.75,0.5,0.25,0.5)],
                    [r(0,0,1,0.5),r(0,0.5,1/3,0.5),r(1/3,0.5,1/3,0.5),r(2/3,0.5,1/3,0.5)]]
        default: return [[r(0,0,1,1)]]
        }
    }

    /// Candidate layouts sized to the images, in addition to the fixed mosaic
    /// templates. Matching widths/heights reduces blurred margins without
    /// forcing a tighter crop. Rectangles use normalized screen coordinates.
    static func adaptiveLayoutOptions(imageSizes: [CGSize], screenAspect: CGFloat) -> [[CGRect]] {
        guard (2...4).contains(imageSizes.count), screenAspect.isFinite, screenAspect > 0,
              imageSizes.allSatisfy({ $0.width.isFinite && $0.height.isFinite && $0.width > 0 && $0.height > 0 }) else { return [] }
        let ratios = imageSizes.map { $0.width / $0.height }
        func partitions(_ count: Int) -> [[Int]] {
            guard count > 0 else { return [[]] }
            return (1...count).flatMap { first in partitions(count - first).map { [first] + $0 } }
        }
        var result: [[CGRect]] = []
        for groups in partitions(ratios.count) {
            var index = 0
            let rows: [[CGFloat]] = groups.map { count in
                defer { index += count }
                return Array(ratios[index..<(index + count)])
            }
            // Side-by-side photos share a height; their widths follow aspect.
            let rowWeights = rows.map { 1 / $0.reduce(0, +) }
            let rowTotal = rowWeights.reduce(0, +)
            var y: CGFloat = 0
            var rowTiles: [CGRect] = []
            for (row, weight) in zip(rows, rowWeights) {
                let height = weight / rowTotal
                let total = row.reduce(0, +)
                var x: CGFloat = 0
                for ratio in row {
                    let width = ratio / total
                    rowTiles.append(CGRect(x: x, y: y, width: width, height: height))
                    x += width
                }
                y += height
            }
            result.append(rowTiles)

            // Stacked photos share a width; their heights follow inverse aspect.
            let columnWeights = rows.map { 1 / $0.reduce(CGFloat.zero) { $0 + 1 / $1 } }
            let columnTotal = columnWeights.reduce(0, +)
            var x: CGFloat = 0
            var columnTiles: [CGRect] = []
            for (column, weight) in zip(rows, columnWeights) {
                let width = weight / columnTotal
                let total = column.reduce(CGFloat.zero) { $0 + 1 / $1 }
                var y: CGFloat = 0
                for ratio in column {
                    let height = (1 / ratio) / total
                    columnTiles.append(CGRect(x: x, y: y, width: width, height: height))
                    y += height
                }
                x += width
            }
            result.append(columnTiles)
        }
        // Avoid creating sliver-like tiles for extreme panoramas or portraits;
        // those photos can instead use the existing fit-and-blur fallback.
        return result.filter { layout in
            layout.allSatisfy { $0.width >= 0.12 && $0.height >= 0.12 }
        }
    }

    static func isStackedPair(_ layout: [CGRect]) -> Bool {
        guard layout.count == 2 else { return false }
        let first = layout[0], second = layout[1]
        let sameWidth = abs(first.minX - second.minX) < 0.000001 && abs(first.width - second.width) < 0.000001
        let stacked = abs(first.maxY - second.minY) < 0.000001 || abs(second.maxY - first.minY) < 0.000001
        return sameWidth && stacked
    }

    /// Prefer orientation-compatible tiles, then maximize the visible fraction
    /// of every photo. Try all assignments (at most 4!) and break ties randomly.
    static func mosaicLayout(imageSizes: [CGSize], screenAspect: CGFloat, options: [[CGRect]]? = nil) -> MosaicLayout {
        guard !imageSizes.isEmpty else { return MosaicLayout(tiles: [], fits: [], cropScore: 0) }
        let aspect = screenAspect.isFinite && screenAspect > 0 ? screenAspect : 16.0 / 9.0
        let candidates = options ?? (layoutOptions(imageSizes.count) + adaptiveLayoutOptions(imageSizes: imageSizes, screenAspect: aspect))
        // Do not offer a top-and-bottom pair of landscape photos. The parent
        // normally presents such pairs separately; this also protects direct
        // callers and adaptive layouts without affecting portrait pairs.
        let isLandscapePair = imageSizes.count == 2 && imageSizes.allSatisfy {
            $0.width.isFinite && $0.height.isFinite && $0.height > 0 && $0.width > $0.height
        }
        let compatible = isLandscapePair ? candidates.filter { !isStackedPair($0) } : candidates
        let layouts = compatible.isEmpty && isLandscapePair ? [layoutOptions(2)[0]] : compatible
        // If no arrangement matches every photo, fit incompatible photos over
        // their blurred backdrops rather than cropping them aggressively.
        let hasCompatibleAssignment = layouts.contains { layout in
            guard layout.count == imageSizes.count else { return false }
            func match(_ photo: Int, _ remaining: [CGRect]) -> Bool {
                if remaining.isEmpty { return true }
                return remaining.indices.contains { index in
                    guard !orientationMismatch(imageSize: imageSizes[photo], tile: remaining[index], screenAspect: aspect) else { return false }
                    var rest = remaining
                    rest.remove(at: index)
                    return match(photo + 1, rest)
                }
            }
            return match(0, layout)
        }
        var best: [MosaicLayout] = []
        var bestScore = Double.infinity
        for layout in layouts where layout.count == imageSizes.count {
            func assign(_ remaining: [CGRect], _ assigned: [CGRect]) {
                if remaining.isEmpty {
                    if hasCompatibleAssignment && zip(imageSizes, assigned).contains(where: {
                        orientationMismatch(imageSize: $0, tile: $1, screenAspect: aspect)
                    }) { return }
                    let visible = zip(imageSizes, assigned).map { size, tile in
                        visibleFraction(imageSize: size, tile: tile, screenAspect: aspect)
                    }
                    let score = mosaicScore(imageSizes: imageSizes, tiles: assigned, screenAspect: aspect)
                    let fits = zip(zip(imageSizes, assigned), visible).map { pair, fraction in
                        fraction < 0.85 || orientationMismatch(imageSize: pair.0, tile: pair.1, screenAspect: aspect)
                    }
                    let result = MosaicLayout(tiles: assigned, fits: fits, cropScore: score)
                    if score < bestScore - 0.000001 { bestScore = score; best = [result] }
                    else if abs(score - bestScore) <= 0.000001 { best.append(result) }
                    return
                }
                for index in remaining.indices {
                    var rest = remaining
                    let tile = rest.remove(at: index)
                    assign(rest, assigned + [tile])
                }
            }
            assign(layout, [])
        }
        return best.randomElement() ?? MosaicLayout(tiles: [full], fits: [true], cropScore: 0)
    }

    static func mosaicScore(imageSizes: [CGSize], tiles: [CGRect], screenAspect: CGFloat) -> Double {
        zip(imageSizes, tiles).reduce(0) { total, item in
            let (size, tile) = item
            let visible = visibleFraction(imageSize: size, tile: tile, screenAspect: screenAspect)
            guard size.width > 0, size.height > 0, tile.width > 0, tile.height > 0 else { return total + 2 }
            let mismatch = orientationMismatch(imageSize: size, tile: tile, screenAspect: screenAspect)
            return total + (1 - visible) + (mismatch ? 1 : 0)
        }
    }

    static func orientationMismatch(imageSize: CGSize, tile: CGRect, screenAspect: CGFloat) -> Bool {
        guard imageSize.width > 0, imageSize.height > 0, tile.width > 0, tile.height > 0 else { return false }
        let photoAspect = imageSize.width / imageSize.height
        let tileAspect = screenAspect * tile.width / tile.height
        // Square-ish photos/tiles are neutral rather than forcing a match.
        return (photoAspect < 0.9 && tileAspect > 1.1) || (photoAspect > 1.1 && tileAspect < 0.9)
    }

    static func visibleFraction(imageSize: CGSize, tile: CGRect, screenAspect: CGFloat) -> Double {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              tile.width > 0, tile.height > 0, screenAspect.isFinite, screenAspect > 0 else { return 0 }
        let photoAspect = imageSize.width / imageSize.height
        let tileAspect = screenAspect * tile.width / tile.height
        return Double(min(photoAspect / tileAspect, tileAspect / photoAspect))
    }
    static func ease(_ x: Float) -> Float {
        let t = max(0,min(1,x)); return t*t*(3-2*t)
    }
    static let full = CGRect(x:0,y:0,width:1,height:1)

    // Coordinates are physical units: screen height = 1, width = aspect.
    // Positive Z points toward the viewer. UVs use top-left origin.
    static func flat(_ rect: CGRect, aspect: Float, incoming: Bool) -> Panel {
        let x = Float(rect.minX)*aspect, y = Float(rect.minY)
        let w = Float(rect.width)*aspect, h = Float(rect.height)
        return Panel(points:[.init(x,y,0),.init(x+w,y,0),.init(x,y+h,0),.init(x+w,y+h,0)],uv:rect,incoming:incoming)
    }
    // Forward kinematics. Every new hinge starts at the previous endpoint.
    // Angles are absolute world angles, not independent local rotations.
    static func chain(angles: [Float], direction d: Direction, aspect: Float,
                      offset: Float = 0, depth: Float = 0, incoming: Bool) -> (panels:[Panel], end:Float, z:Float) {
        let n = angles.count, extent = d.vertical ? 1 : aspect
        let length = extent / Float(n)
        var s = offset, z = depth, result: [Panel] = []
        func point(_ along: Float,_ across: Float,_ depth: Float) -> SIMD3<Float> {
            let a = d.reverse ? extent-along : along
            return d.vertical ? .init(across,a,depth) : .init(a,across,depth)
        }
        for (i,a) in angles.enumerated() {
            let end = s + length*cos(a), nextZ = z + length*sin(a)
            let cross: Float = d.vertical ? aspect : 1
            var pts = [point(s,0,z),point(end,0,nextZ),point(s,cross,z),point(end,cross,nextZ)]
            if d.vertical { pts = [pts[0],pts[2],pts[1],pts[3]] }
            if d.reverse { pts = d.vertical ? [pts[2],pts[3],pts[0],pts[1]] : [pts[1],pts[0],pts[3],pts[2]] }
            let k = CGFloat(d.reverse ? n-1-i : i), f = CGFloat(n)
            let uv = d.vertical ? CGRect(x:0,y:k/f,width:1,height:1/f) : CGRect(x:k/f,y:0,width:1/f,height:1)
            if abs(cos(a)) > 0.00001 { result.append(Panel(points:pts,uv:uv,incoming:incoming)) }
            s = end; z = nextZ
        }
        return (result,s,z)
    }
    static func tile(_ rect: CGRect, aspect: Float, angle: Float, vertical: Bool,
                     reverse: Bool, incoming: Bool) -> Panel {
        var p = flat(rect,aspect:aspect,incoming:incoming)
        let pivot = vertical ? Float(reverse ? rect.maxY : rect.minY) : Float(reverse ? rect.maxX : rect.minX)*aspect
        p.points = p.points.map { v in
            let a = (vertical ? v.y : v.x)-pivot
            let b = pivot+a*cos(angle), z = a*sin(angle)*(reverse ? -1:1)
            return vertical ? .init(v.x,b,z) : .init(b,v.y,z)
        }
        return p
    }
    static func panels(_ plan: Plan, progress: Float, aspect: Float,
                       old: [CGRect], new: [CGRect]) -> [Panel] {
        let p = max(0,min(1,progress)), t = ease(p), half = Float.pi/2
        if p <= 0 { return [flat(full,aspect:aspect,incoming:false)] }
        if p >= 1 { return [flat(full,aspect:aspect,incoming:true)] }
        if plan.reduced {
            var a = flat(full,aspect:aspect,incoming:false), b = flat(full,aspect:aspect,incoming:true)
            a.opacity = 1; b.opacity = t; b.points = b.points.map { $0 + SIMD3<Float>(0,0,0.0001) }
            return [a,b]
        }
        let d = plan.direction, n = plan.count
        let extent: Float = d.vertical ? 1 : aspect
        func alternating(_ a: Float, _ count: Int) -> [Float] { (0..<count).map { $0.isMultiple(of:2) ? a : -a } }
        switch plan.motion {
        case .accordion, .foldAway:
            let a = half*t
            let outgoing = chain(angles:alternating(a,n),direction:d,aspect:aspect,incoming:false)
            let b: Float = plan.motion == .accordion ? acos(max(0,min(1,1-outgoing.end/extent))) : 0
            let next = chain(angles:alternating(b,plan.motion == .foldAway ? 1 : n),direction:d,aspect:aspect,offset:outgoing.end,depth:outgoing.z,incoming:true)
            return outgoing.panels + next.panels
        case .threeFold, .concertina:
            let count = plan.motion == .threeFold ? 3 : 4
            let opening = p >= 0.5, q = opening ? (p-0.5)*2 : p*2
            let delay: Float = 0.12
            let angles = (0..<count).map { i -> Float in
                let index = opening ? i : count-1-i
                let f = ease((q-Float(index)*delay)/(1-Float(count-1)*delay))
                return half*(opening ? 1-f : f)*(i.isMultiple(of:2) ? 1 : -1)
            }
            return chain(angles:angles,direction:d,aspect:aspect,incoming:opening).panels
        case .centre:
            let opening = p >= 0.5, a = half*(opening ? 1-ease(p*2-1) : ease(p*2))
            let rects = d.vertical ? [CGRect(x:0,y:0,width:1,height:0.5),CGRect(x:0,y:0.5,width:1,height:0.5)] : [CGRect(x:0,y:0,width:0.5,height:1),CGRect(x:0.5,y:0,width:0.5,height:1)]
            return rects.enumerated().map { tile($0.element,aspect:aspect,angle:a,vertical:d.vertical,reverse:$0.offset==0,incoming:opening) }
        case .flip, .alternating:
            let rects = plan.motion == .alternating ? old : (old == new ? old : [full])
            return rects.enumerated().map { i,r in
                let rank = plan.order.firstIndex(of:i) ?? i
                let delay = plan.stagger*Float(rank), q = ease((p-delay)/max(0.1,1-plan.stagger*Float(rects.count-1)))
                let opening = q >= 0.5, a = half*(opening ? 2-2*q : 2*q)
                return tile(r,aspect:aspect,angle:opening ? -a:a,vertical:plan.motion == .flip || i.isMultiple(of:2),reverse:d.reverse,incoming:opening)
            }
        case .mosaic, .corner:
            let opening = p >= 0.5, rects = opening ? new : old, q = opening ? p*2-1 : p*2
            let sorted = rects.indices.sorted { i,j in
                if plan.motion == .mosaic { return rects[i].width*rects[i].height > rects[j].width*rects[j].height }
                func distance(_ r:CGRect)->CGFloat { (d.reverse ? 1-r.midX:r.midX)+(d.vertical ? 1-r.midY:r.midY) }
                return distance(rects[i]) < distance(rects[j])
            }
            return rects.enumerated().compactMap { i,r in
                let rank = sorted.firstIndex(of:i) ?? i
                let delay = Float(opening ? rank : rects.count-1-rank)*0.12
                let f = ease((q-delay)/max(0.1,1-Float(rects.count-1)*0.12))
                // Keep half of the extra travel beyond 90° to shorten the
                // edge-on gap between the outgoing and incoming panels.
                let maxAngle = plan.motion == .mosaic ? Float.pi * 0.56 : half
                let angle = maxAngle*(opening ? 1-f:f)
                // Hide the back face after the panel passes edge-on, until it
                // returns through edge-on with the incoming composition.
                if plan.motion == .mosaic && angle >= half { return nil }
                return tile(r,aspect:aspect,angle:angle,vertical:i.isMultiple(of:2),reverse:d.reverse,incoming:opening)
            }
        }
    }
}


extension OrigamiSlideshowView {
    // Each rigid panel clips native image views for every intersecting tile.
    // Fitted photos use a pre-blurred copy behind the unmodified foreground.
    final class Surface: CATransformLayer {
        let clip = CALayer()
        var backdrops: [UIImageView] = []
        var pictures: [UIImageView] = []

        override init() {
            super.init()
            anchorPoint = .zero
            clip.anchorPoint = .zero
            clip.masksToBounds = true
            addSublayer(clip)
        }
        override init(layer: Any) { super.init(layer: layer) }
        required init?(coder: NSCoder) { fatalError("Not supported") }
        func configure(_ composition: Composition, rect: CGRect, size: CGSize) {
            let w = rect.width * size.width, h = rect.height * size.height
            bounds = CGRect(x: 0, y: 0, width: w, height: h)
            clip.frame = bounds
            while pictures.count < composition.images.count {
                let backdrop = UIImageView()
                backdrop.contentMode = .scaleAspectFill
                backdrop.clipsToBounds = true
                backdrops.append(backdrop)
                clip.addSublayer(backdrop.layer)
                let image = UIImageView()
                image.contentMode = .scaleAspectFill
                image.clipsToBounds = true
                pictures.append(image)
                clip.addSublayer(image.layer)
            }
            for (i, image) in pictures.enumerated() {
                let backdrop = backdrops[i]
                guard i < composition.tiles.count else { image.isHidden = true; backdrop.isHidden = true; continue }
                let tile = composition.tiles[i]
                // Generated tile rectangles can differ from the panel UV by a
                // fraction of a point. Ignore boundary-only intersections so
                // neighbouring images cannot cover a panel as it rotates.
                let overlap = tile.intersection(rect)
                let visible = !overlap.isNull && overlap.width > 0.000001 && overlap.height > 0.000001
                image.isHidden = !visible
                backdrop.isHidden = !visible || composition.backdrops[i] == nil
                image.contentMode = composition.fits[i] ? .scaleAspectFit : .scaleAspectFill
                if image.image !== composition.images[i] { image.image = composition.images[i] }
                if backdrop.image !== composition.backdrops[i] { backdrop.image = composition.backdrops[i] }
                let frame = CGRect(x: (tile.minX-rect.minX)*size.width,
                                   y: (tile.minY-rect.minY)*size.height,
                                   width: tile.width*size.width, height: tile.height*size.height)
                backdrop.frame = frame
                image.frame = frame
            }
        }
    }

    final class Renderer: NSObject {
        weak var view: UIView?
        private let scene = CATransformLayer()
        private var surfaces: [Surface] = []
        private var current: Composition?
        private var next: Composition?
        private var plan: Plan?
        private var lastMotion: Motion?
        private var submittedID: String?
        private var pending: (String,[UIImage],Double?,Bool)?
        private var clock: CADisplayLink?
        private let backdropQueue = DispatchQueue(label: "origami.backdrop.preparation", qos: .userInitiated)
        private var backdropCache: [ObjectIdentifier: UIImage] = [:]
        private var preparingBackdrops = Set<ObjectIdentifier>()
        private var generation = 0
        private var elapsed: Double = 0
        private var lastTime: CFTimeInterval?
        private var paused = false
        var finished: (() -> Void)?

        func attach(_ view: UIView) {
            self.view = view
            scene.anchorPoint = .zero
            view.layer.addSublayer(scene)
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFramesPerSecond = 60
            link.add(to: .main, forMode: .common)
            clock = link
        }
        func stop() {
            generation += 1
            clock?.invalidate(); clock = nil
            scene.removeFromSuperlayer()
            surfaces.removeAll(); current = nil; next = nil; pending = nil; finished = nil
            backdropCache.removeAll(); preparingBackdrops.removeAll()
        }
        func setPaused(_ value: Bool) {
            if paused != value { paused = value; lastTime = nil }
        }
        func submit(id: String, images: [UIImage], duration: Double?, reduced: Bool) {
            guard submittedID != id, !images.isEmpty else { return }
            submittedID = id
            if next != nil { pending = (id,images,duration,reduced); return }
            begin(images: images, duration: duration, reduced: reduced)
        }
        private func begin(images: [UIImage], duration: Double?, reduced: Bool) {
            let photos = Array(images.prefix(4))
            let size = view?.bounds.size ?? .zero
            let aspect = size.width > 0 && size.height > 0 ? size.width / size.height : 16.0 / 9.0
            let sizes = photos.map(\.size)
            let chosen = OrigamiSlideshowView.mosaicLayout(imageSizes: sizes, screenAspect: aspect)
            let alternatingLayout = current.flatMap { existing -> MosaicLayout? in
                guard existing.tiles.count == photos.count, photos.count > 1 else { return nil }
                if photos.count == 2 && sizes.allSatisfy({ $0.width > $0.height && $0.height > 0 }) && OrigamiSlideshowView.isStackedPair(existing.tiles) {
                    return nil
                }
                let fractions = zip(sizes, existing.tiles).map { OrigamiSlideshowView.visibleFraction(imageSize: $0, tile: $1, screenAspect: aspect) }
                let fits = zip(zip(sizes, existing.tiles), fractions).map { pair, fraction in
                    fraction < 0.85 || OrigamiSlideshowView.orientationMismatch(imageSize: pair.0, tile: pair.1, screenAspect: aspect)
                }
                let candidate = MosaicLayout(tiles: existing.tiles, fits: fits, cropScore: OrigamiSlideshowView.mosaicScore(imageSizes: sizes, tiles: existing.tiles, screenAspect: aspect))
                let introducesMismatch = zip(sizes, existing.tiles).contains { OrigamiSlideshowView.orientationMismatch(imageSize: $0, tile: $1, screenAspect: aspect) }
                let chosenHasMismatch = zip(sizes, chosen.tiles).contains { OrigamiSlideshowView.orientationMismatch(imageSize: $0, tile: $1, screenAspect: aspect) }
                return (!introducesMismatch || chosenHasMismatch) && candidate.cropScore <= chosen.cropScore + 0.000001 ? candidate : nil
            }
            let options = Motion.allCases.filter { motion in
                guard motion != lastMotion else { return false }
                switch motion {
                case .alternating: return alternatingLayout != nil
                case .mosaic, .corner: return photos.count > 1
                default: return true
                }
            }
            let motion = options.randomElement() ?? .foldAway
            // Alternating requires matching geometry and tile order across both
            // compositions. Only use it when that pairing is also optimal.
            let selected: MosaicLayout
            if motion == .alternating, let alternatingLayout {
                selected = alternatingLayout
            } else {
                selected = chosen
            }
            let tiles = selected.tiles
            let composition = Composition(images: photos, tiles: tiles, fits: selected.fits,
                                          backdrops: zip(photos, selected.fits).map { photo, fit in
                                              fit ? backdropCache[ObjectIdentifier(photo)] : nil
                                          })
            prepareBackdrops(for: composition)
            guard current != nil else { current = composition; render(0); return }
            next = composition
            lastMotion = motion
            plan = Plan(motion: motion, direction: .random(), count: Bool.random() ? 2 : 4,
                        duration: reduced ? 0.35 : max(0.2,duration ?? motion.duration),
                        order: Array(0..<max(tiles.count,current?.tiles.count ?? 1)).shuffled(),
                        stagger: Float.random(in: 0.06...0.12), reduced: reduced)
            elapsed = 0; lastTime = nil
            render(0)
        }
        private func prepareBackdrops(for composition: Composition) {
            let retained = Set(([current, next].compactMap { $0 }.flatMap(\.images) + composition.images).map { ObjectIdentifier($0) })
            backdropCache = backdropCache.filter { retained.contains($0.key) }
            for (photo, fit) in zip(composition.images, composition.fits) where fit {
                let id = ObjectIdentifier(photo)
                guard backdropCache[id] == nil, preparingBackdrops.insert(id).inserted else { continue }
                let token = generation
                backdropQueue.async { [weak self] in
                    let blurred = autoreleasepool { Self.makeBackdrop(photo) }
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.generation == token else { return }
                        self.preparingBackdrops.remove(id)
                        guard let blurred else { return }
                        let used = [self.current, self.next].compactMap { $0 }
                            .contains { $0.images.contains { $0 === photo } }
                        guard used else { return }
                        self.backdropCache[id] = blurred
                        func updated(_ composition: Composition?) -> Composition? {
                            guard let composition else { return nil }
                            let backdrops = zip(composition.images, composition.fits).map { image, fit in
                                fit ? self.backdropCache[ObjectIdentifier(image)] : nil
                            }
                            return Composition(images: composition.images, tiles: composition.tiles, fits: composition.fits, backdrops: backdrops)
                        }
                        self.current = updated(self.current)
                        self.next = updated(self.next)
                        self.render(self.plan.map { Float(min(1, self.elapsed / $0.duration)) } ?? 0)
                    }
                }
            }
        }

        private static func makeBackdrop(_ photo: UIImage) -> UIImage? {
            guard photo.size.width > 0, photo.size.height > 0 else { return nil }
            // Blur a small, orientation-correct copy once, not on every frame.
            let scale = min(1, 320 / max(photo.size.width, photo.size.height))
            let size = CGSize(width: max(1, photo.size.width * scale), height: max(1, photo.size.height * scale))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                photo.draw(in: CGRect(origin: .zero, size: size))
            }
            guard let input = CIImage(image: normalized),
                  let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
            filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
            filter.setValue(max(2, size.width * 0.025), forKey: kCIInputRadiusKey)
            guard let output = filter.outputImage?.cropped(to: input.extent),
                  let cgImage = CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: input.extent) else { return nil }
            return UIImage(cgImage: cgImage)
        }

        @objc private func tick(_ link: CADisplayLink) {
            guard let view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            if !paused, let plan {
                if let lastTime { elapsed += max(0,link.timestamp-lastTime) }
                lastTime = link.timestamp
                let p = Float(min(1,elapsed/plan.duration))
                render(p)
                if p >= 1 {
                    current = next; next = nil; self.plan = nil; lastTime = nil
                    render(0)
                    finished?()
                    if next == nil, let item = pending {
                        pending = nil
                        begin(images: item.1,duration: item.2,reduced: item.3)
                    }
                }
            } else if scene.bounds.size != view.bounds.size || surfaces.isEmpty {
                render(plan.map { Float(min(1,elapsed/$0.duration)) } ?? 0)
            }
        }
        private func render(_ progress: Float) {
            guard let view, let current else { return }
            let size = view.bounds.size
            guard size.width > 0, size.height > 0 else { return }
            let aspect = Float(size.width/size.height)
            let panels = plan.map { OrigamiSlideshowView.panels($0,progress:progress,aspect:aspect,old:current.tiles,new:next?.tiles ?? current.tiles) }
                ?? [OrigamiSlideshowView.flat(OrigamiSlideshowView.full,aspect:aspect,incoming:false)]
            CATransaction.begin(); CATransaction.setDisableActions(true)
            scene.bounds = CGRect(origin: .zero,size:size)
            scene.position = .zero
            // Common camera, centred on the screen. No per-panel perspective.
            var camera = CATransform3DIdentity
            camera.m34 = -1/(4*size.height)
            camera.m31 = -size.width/2 * camera.m34
            camera.m32 = -size.height/2 * camera.m34
            scene.sublayerTransform = camera
            while surfaces.count < panels.count {
                let surface = Surface(); scene.addSublayer(surface); surfaces.append(surface)
            }
            for (i,surface) in surfaces.enumerated() {
                guard i < panels.count else { surface.isHidden = true; continue }
                let panel = panels[i]
                let composition = panel.incoming ? next ?? current : current
                surface.isHidden = false
                surface.configure(composition,rect:panel.uv,size:size)
                let a = panel.points[0], b = panel.points[1], c = panel.points[2]
                let x = (b-a)/Float(panel.uv.width*CGFloat(aspect))
                let y = (c-a)/Float(panel.uv.height)
                let z = simd_cross(x,y)
                var transform = CATransform3DIdentity
                transform.m11 = CGFloat(x.x); transform.m12 = CGFloat(x.y); transform.m13 = CGFloat(x.z)
                transform.m21 = CGFloat(y.x); transform.m22 = CGFloat(y.y); transform.m23 = CGFloat(y.z)
                transform.m31 = CGFloat(z.x); transform.m32 = CGFloat(z.y); transform.m33 = CGFloat(z.z)
                transform.m41 = CGFloat(a.x)*size.height
                transform.m42 = CGFloat(a.y)*size.height
                transform.m43 = CGFloat(a.z)*size.height
                surface.position = .zero
                surface.transform = transform
                surface.clip.opacity = panel.opacity
            }
            CATransaction.commit()
        }
    }
}
