import SwiftUI
import UIKit
import QuartzCore

/// Core Animation drives each photo independently of slideshow timing and
/// SwiftUI redraws. The parent keeps the small pool of prepared photos supplied.
struct FloatingSlideshowView: View {
    let photos: [CoverFlowPhoto]
    let entersFromRight: Bool
    var paused = false
    var maximumPhotos = 6
    var manualAdvanceID = 0
    var nextPhoto: ((Set<String>) -> CoverFlowPhoto?)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black
            if reduceMotion {
                if let photo = photos.last {
                    Image(uiImage: photo.image)
                        .resizable().scaledToFit()
                        .id(photo.id)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.4), value: photo.id)
                }
            } else {
                FloatingCanvas(photos: photos, entersFromRight: entersFromRight, paused: paused, maximumPhotos: maximumPhotos, manualAdvanceID: manualAdvanceID, nextPhoto: nextPhoto)
            }
        }
        .clipped()
        .ignoresSafeArea()
        .onChange(of: manualAdvanceID) { _, _ in
            if reduceMotion { _ = nextPhoto?([]) }
        }
        .accessibilityLabel("Floating photo slideshow")
    }
}

struct FloatingClockCard: View {
    let scale: CGFloat
    @AppStorage(UserDefaultsKeys.use24HourClock) private var use24HourClock = false

    var body: some View {
        SwiftUI.TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 4 * scale) {
                Text(time(context.date))
                    .font(.system(size: 70 * scale, weight: .medium, design: .rounded))
                    .monospacedDigit()
                Text(context.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 25 * scale, weight: .semibold))
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.65), radius: 8 * scale, y: 3 * scale)
            .padding(.horizontal, 40 * scale)
            .padding(.vertical, 32 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                let shape = RoundedRectangle(cornerRadius: 28 * scale, style: .continuous)
                if #available(tvOS 26.0, *) {
                    Color.clear.glassEffect(.clear.tint(.black.opacity(0.25)), in: shape)
                } else {
                    shape.fill(.ultraThinMaterial)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = use24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }
}

/// Separate transparent clock layer so the shared dimmer stays below it.
struct FloatingClockOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entersFromRight: Bool
    var paused = false

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 1920, geometry.size.height / 1080, 1)
            if reduceMotion {
                FloatingClockCard(scale: scale)
                    .frame(width: 560 * scale, height: 315 * scale)
                    .padding(70 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            } else {
                FloatingClockCanvas(entersFromRight: entersFromRight, paused: paused)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct FloatingClockCanvas: UIViewRepresentable {
    let entersFromRight: Bool
    let paused: Bool

    func makeUIView(context: Context) -> FloatingClockAnimationView { FloatingClockAnimationView(entersFromRight: entersFromRight) }
    func updateUIView(_ view: FloatingClockAnimationView, context: Context) { view.setPaused(paused) }
    static func dismantleUIView(_ view: FloatingClockAnimationView, coordinator: ()) { view.stop() }
}

/// Choose a different vertical lane for each pass, following the photos' direction.
struct FloatingClockPath {
    let start: CGPoint
    let end: CGPoint
    let lane: Int
    let entersFromRight: Bool

    static let laneCount = 5

    static func make(size: CGSize, clockSize: CGSize, entersFromRight: Bool, previousLane: Int? = nil) -> FloatingClockPath {
        let lanes = (0..<laneCount).filter { $0 != previousLane }
        let lane = lanes.randomElement() ?? 0
        let margin = clockSize.width / 2 + 2
        let verticalMargin = min(size.height / 2, clockSize.height / 2 + min(60, size.height * 0.05))
        let travelHeight = max(0, size.height - 2 * verticalMargin)
        let y = verticalMargin + travelHeight * CGFloat(lane) / CGFloat(laneCount - 1)
        return FloatingClockPath(
            start: CGPoint(x: entersFromRight ? size.width + margin : -margin, y: y),
            end: CGPoint(x: entersFromRight ? -margin : size.width + margin, y: y),
            lane: lane,
            entersFromRight: entersFromRight
        )
    }
}

private final class FloatingClockAnimationView: UIView {
    private var clockHost: UIHostingController<FloatingClockCard>?
    private var displaySize = CGSize.zero
    private var isPaused = false
    private var generation = 0
    private var previousLane: Int?
    private let entersFromRight: Bool

    init(entersFromRight: Bool) {
        self.entersFromRight = entersFromRight
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = true
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, displaySize != bounds.size else { return }
        stop()
        displaySize = bounds.size
        let scale = min(bounds.width / 1920, bounds.height / 1080, 1)
        let host = UIHostingController(rootView: FloatingClockCard(scale: scale))
        host.view.backgroundColor = .clear
        host.view.isUserInteractionEnabled = false
        host.view.bounds = CGRect(x: 0, y: 0, width: 560 * scale, height: 315 * scale)
        addSubview(host.view)
        clockHost = host
        animate(host.view, initialProgress: 0.42)
    }

    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused {
            layer.timeOffset = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0
        } else {
            let time = layer.timeOffset
            layer.speed = 1
            layer.timeOffset = 0
            layer.beginTime = 0
            layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - time
        }
    }

    func stop() {
        generation += 1
        clockHost?.view.layer.removeAllAnimations()
        clockHost?.view.removeFromSuperview()
        clockHost = nil
    }

    private func animate(_ clock: UIView, initialProgress: Double) {
        let path = FloatingClockPath.make(
            size: bounds.size,
            clockSize: clock.bounds.size,
            entersFromRight: entersFromRight,
            previousLane: previousLane
        )
        previousLane = path.lane
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clock.layer.position = path.end
        CATransaction.commit()
        let animation = CABasicAnimation(keyPath: "position")
        animation.fromValue = NSValue(cgPoint: path.start)
        animation.toValue = NSValue(cgPoint: path.end)
        animation.duration = FloatingLaneSchedule.duration(for: 1) * 1.2
        animation.timeOffset = animation.duration * initialProgress
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        let token = generation
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak clock] in
            guard let self, let clock, self.generation == token, self.clockHost?.view === clock else { return }
            self.animate(clock, initialProgress: 0)
        }
        clock.layer.add(animation, forKey: "floating.clock")
        CATransaction.commit()
    }
}

private struct FloatingCanvas: UIViewRepresentable {
    let photos: [CoverFlowPhoto]
    let entersFromRight: Bool
    let paused: Bool
    let maximumPhotos: Int
    let manualAdvanceID: Int
    let nextPhoto: ((Set<String>) -> CoverFlowPhoto?)?

    func makeUIView(context: Context) -> FloatingAnimationView {
        FloatingAnimationView(entersFromRight: entersFromRight)
    }

    func updateUIView(_ view: FloatingAnimationView, context: Context) {
        view.configure(photos: photos, maximumPhotos: maximumPhotos, nextPhoto: nextPhoto)
        view.setPaused(paused)
        view.advanceIfRequested(manualAdvanceID)
    }

    static func dismantleUIView(_ view: FloatingAnimationView, coordinator: ()) {
        view.stop()
    }
}

/// A fixed lane is also a fixed depth: lower, foreground photos travel faster.
/// Per-lane entry spacing prevents completion callbacks from producing batches.
struct FloatingLaneSchedule {
    static let laneCount = 3
    static let minimumGap: CFTimeInterval = 9

    static func lane(for slot: Int, count: Int) -> Int {
        let count = max(1, count)
        return min(laneCount - 1, (2 * slot + 1) * laneCount / (2 * count))
    }

    static func duration(for lane: Int) -> CFTimeInterval {
        [48, 36, 26][min(laneCount - 1, max(0, lane))]
    }

    static func initialProgress(for slot: Int, count: Int) -> Double {
        (Double(slot) + 0.5) / Double(max(1, count))
    }

    static func delay(sinceLastEntry elapsed: CFTimeInterval) -> CFTimeInterval {
        max(0, minimumGap - max(0, elapsed))
    }

    static let photoFadeKeyTimes: [NSNumber] = [0, 0.04, 0.19, 0.81, 0.96, 1]
    static let photoFadeValues: [NSNumber] = [0, 0, 1, 1, 0, 0]

    static func photoAnimation(from start: CGPoint, to end: CGPoint, lane: Int, initialProgress: Double, parentTime: CFTimeInterval) -> CAAnimationGroup {
        let duration = duration(for: lane)
        let movement = CABasicAnimation(keyPath: "position")
        movement.fromValue = NSValue(cgPoint: start)
        movement.toValue = NSValue(cgPoint: end)
        movement.duration = duration
        movement.timingFunction = CAMediaTimingFunction(name: .linear)

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = photoFadeValues
        fade.keyTimes = photoFadeKeyTimes
        fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(name: .linear)

        let animation = CAAnimationGroup()
        animation.animations = [movement, fade]
        animation.duration = duration
        // Backdate the group's start instead of using timeOffset: an offset can
        // wrap to the start of the animation before the transaction completes.
        animation.beginTime = parentTime - duration * initialProgress
        return animation
    }
}

final class FloatingAnimationView: UIView {
    private struct ActivePhoto {
        let photo: CoverFlowPhoto
        let layer: CALayer
        let lane: Int
    }
    private struct PreparedPhoto {
        let source: UIImage
        let image: CGImage
    }

    private var pool: [CoverFlowPhoto] = []
    private var active: [String: ActivePhoto] = [:]
    private var prepared: [String: PreparedPhoto] = [:]
    private var preparing = Set<String>()
    private let preparationQueue = DispatchQueue(label: "floating.image.preparation", qos: .userInitiated)
    private var limit = 6
    private var cursor = 0
    private var nextPhoto: ((Set<String>) -> CoverFlowPhoto?)?
    private var timer: Timer?
    private var lastEntry: [CFTimeInterval?] = Array(repeating: nil, count: FloatingLaneSchedule.laneCount)
    private var isPaused = false
    private var started = false
    private var stopped = false
    private let entersFromRight: Bool
    private var lastGlobalEntry: CFTimeInterval?
    private var generation = 0
    private var displaySize = CGSize.zero
    private var lastManualAdvanceID = 0

    init(entersFromRight: Bool) {
        self.entersFromRight = entersFromRight
        super.init(frame: .zero)
        backgroundColor = .black
        clipsToBounds = true
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(photos: [CoverFlowPhoto], maximumPhotos: Int, nextPhoto: ((Set<String>) -> CoverFlowPhoto?)?) {
        let previousID = pool.isEmpty ? nil : pool[cursor % pool.count].id
        var seen = Set<String>()
        pool = photos.filter { seen.insert($0.id).inserted }
        cursor = previousID.flatMap { id in pool.firstIndex { $0.id == id } } ?? 0
        limit = min(8, max(1, maximumPhotos))
        self.nextPhoto = nextPhoto
        let retained = Set(pool.map(\.id)).union(active.values.map { $0.photo.id })
        prepared = prepared.filter { retained.contains($0.key) }
        for photo in pool { prepare(photo) }
        if started { scheduleNextEntry() } else { startIfReady() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size.width > 0, bounds.size.height > 0 else { return }
        if displaySize != .zero && displaySize != bounds.size {
            // Layout changes are uncommon on tvOS; restart offscreen rather than
            // leaving layers travelling along paths from the old display size.
            clearAnimations()
            started = false
        }
        displaySize = bounds.size
        startIfReady()
    }

    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused {
            let time = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0
            layer.timeOffset = time
            timer?.invalidate()
            timer = nil
        } else {
            let time = layer.timeOffset
            layer.speed = 1
            layer.timeOffset = 0
            layer.beginTime = 0
            layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - time
            scheduleNextEntry()
        }
    }

    func advanceIfRequested(_ id: Int) {
        guard id != lastManualAdvanceID else { return }
        lastManualAdvanceID = id
        guard started, !isPaused, !stopped, let key = active.keys.first,
              let outgoing = active.removeValue(forKey: key) else { return }
        outgoing.layer.removeAllAnimations()
        outgoing.layer.removeFromSuperlayer()
        requestPhoto()
        lastEntry[outgoing.lane] = nil
        lastGlobalEntry = nil
        scheduleNextEntry()
    }

    func stop() {
        stopped = true
        timer?.invalidate()
        timer = nil
        nextPhoto = nil
        clearAnimations()
        pool.removeAll()
        prepared.removeAll()
        preparing.removeAll()
    }

    private func clearAnimations() {
        generation += 1
        for entry in active.values {
            entry.layer.removeAllAnimations()
            entry.layer.removeFromSuperlayer()
        }
        active.removeAll()
        lastEntry = Array(repeating: nil, count: FloatingLaneSchedule.laneCount)
        lastGlobalEntry = nil
        timer?.invalidate()
        timer = nil
    }

    private func startIfReady() {
        guard !stopped, !started, bounds.width > 0, bounds.height > 0, !pool.isEmpty,
              pool.allSatisfy({ prepared[$0.id]?.source === $0.image }) else { return }
        started = true
        let count = min(limit, pool.count)
        // Initially distribute photos along their paths; later entries always
        // start completely offscreen.
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        for index in 0..<count {
            let lane = FloatingLaneSchedule.lane(for: index, count: count)
            // Permute the initial slots so photos in the same lane start on
            // opposite sides instead of immediately forming pairs.
            let spacedIndex = (index * 2) % count + (index * 2) / count
            let progress = FloatingLaneSchedule.initialProgress(for: spacedIndex, count: count)
            if spawn(lane: lane, initialProgress: progress) {
                let entered = now - progress * FloatingLaneSchedule.duration(for: lane)
                lastEntry[lane] = max(lastEntry[lane] ?? entered, entered)
            }
        }
        lastGlobalEntry = now
        scheduleNextEntry()
    }

    private func targetCounts() -> [Int] {
        let count = min(limit, pool.count)
        var targets = Array(repeating: 0, count: FloatingLaneSchedule.laneCount)
        for slot in 0..<count { targets[FloatingLaneSchedule.lane(for: slot, count: count)] += 1 }
        return targets
    }

    private func scheduleNextEntry() {
        timer?.invalidate()
        timer = nil
        guard started, !isPaused, !stopped else { return }
        let targets = targetCounts()
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        let delays = (0..<FloatingLaneSchedule.laneCount).compactMap { lane -> CFTimeInterval? in
            guard active.values.filter({ $0.lane == lane }).count < targets[lane] else { return nil }
            return lastEntry[lane].map { FloatingLaneSchedule.delay(sinceLastEntry: now - $0) } ?? 0
        }
        guard let delay = delays.min() else { return }
        let globalDelay = lastGlobalEntry.map { max(0, 2 - (now - $0)) } ?? 0
        // Retry gently if the next image is still decoding or downloading.
        let timer = Timer(timeInterval: max(0.25, delay, globalDelay), repeats: false) { [weak self] _ in
            self?.fillOneLane()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func fillOneLane() {
        timer = nil
        guard started, !isPaused, !stopped else { return }
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        let targets = targetCounts()
        let available = (0..<FloatingLaneSchedule.laneCount).filter { lane in
            active.values.filter({ $0.lane == lane }).count < targets[lane] &&
            (lastEntry[lane].map { FloatingLaneSchedule.delay(sinceLastEntry: now - $0) == 0 } ?? true)
        }
        if let lane = available.min(by: { (lastEntry[$0] ?? -.infinity) < (lastEntry[$1] ?? -.infinity) }),
           spawn(lane: lane, initialProgress: 0) {
            lastEntry[lane] = now
            lastGlobalEntry = now
        }
        scheduleNextEntry()
    }

    @discardableResult
    private func spawn(lane: Int, initialProgress: Double) -> Bool {
        guard !pool.isEmpty else { return false }
        let used = Set(active.values.map { $0.photo.id })
        var selected: CoverFlowPhoto?
        for _ in 0..<pool.count {
            let candidate = pool[cursor % pool.count]
            cursor = (cursor + 1) % pool.count
            if !used.contains(candidate.id), prepared[candidate.id]?.source === candidate.image {
                selected = candidate; break
            }
        }
        guard let photo = selected, let image = prepared[photo.id]?.image else { return false }

        let widths: [CGFloat] = [0.19, 0.24, 0.29]
        let width = bounds.width * widths[lane]
        let ratio = photo.image.size.width / max(1, photo.image.size.height)
        let height = min(bounds.height * 0.40, width / ratio)
        let actualWidth = min(width, height * ratio)
        let lanes: [CGFloat] = [0.22, 0.50, 0.78]
        let y = bounds.height * lanes[lane]
        // A constant lane path means equal-duration photos cannot catch up to
        // each other when their aspect ratios differ.
        let margin = bounds.width * widths[lane] / 2 + 2
        let left = -margin
        let right = bounds.width + margin
        let start = CGPoint(x: entersFromRight ? right : left, y: y)
        let end = CGPoint(x: entersFromRight ? left : right, y: y)
        let photoLayer = CALayer()
        photoLayer.bounds = CGRect(x: 0, y: 0, width: actualWidth, height: height)
        photoLayer.position = end
        photoLayer.zPosition = CGFloat(lane)
        photoLayer.contentsGravity = .resizeAspect
        photoLayer.magnificationFilter = .linear
        photoLayer.minificationFilter = .linear
        photoLayer.contents = image
        layer.addSublayer(photoLayer)
        let token = generation

        let key = UUID().uuidString
        active[key] = ActivePhoto(photo: photo, layer: photoLayer, lane: lane)
        let animation = FloatingLaneSchedule.photoAnimation(
            from: start, to: end, lane: lane, initialProgress: initialProgress,
            parentTime: photoLayer.convertTime(CACurrentMediaTime(), from: nil)
        )
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.generation == token, let entry = self.active.removeValue(forKey: key) else { return }
            entry.layer.removeFromSuperlayer()
            self.requestPhoto()
            self.scheduleNextEntry()
        }
        photoLayer.add(animation, forKey: key)
        CATransaction.commit()
        return true
    }

    private func prepare(_ photo: CoverFlowPhoto) {
        guard prepared[photo.id]?.source !== photo.image, preparing.insert(photo.id).inserted else { return }
        preparationQueue.async { [weak self] in
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let size = CGSize(width: max(1, photo.image.size.width), height: max(1, photo.image.size.height))
            let normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                photo.image.draw(in: CGRect(origin: .zero, size: size))
            }
            let decoded = normalized.preparingForDisplay() ?? normalized
            DispatchQueue.main.async {
                guard let self, !self.stopped else { return }
                self.preparing.remove(photo.id)
                guard let current = self.pool.first(where: { $0.id == photo.id }) else { return }
                guard current.image === photo.image else { self.prepare(current); return }
                guard let cgImage = decoded.cgImage else { return }
                self.prepared[photo.id] = PreparedPhoto(source: photo.image, image: cgImage)
                if self.started { self.scheduleNextEntry() } else { self.startIfReady() }
            }
        }
    }

    private func requestPhoto() {
        guard !stopped else { return }
        let used = Set(active.values.map { $0.photo.id })
        _ = nextPhoto?(used)
    }
}
