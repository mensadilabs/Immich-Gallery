import SwiftUI
import UIKit
import QuartzCore

/// Core Animation drives each photo independently of slideshow timing and
/// SwiftUI redraws. The parent keeps the small pool of prepared photos supplied.
struct FloatingSlideshowView: View {
    let photos: [CoverFlowPhoto]
    var paused = false
    var maximumPhotos = 6
    var showsClock = false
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
                if showsClock {
                    GeometryReader { geometry in
                        FloatingClockCard(scale: min(geometry.size.width / 1920, geometry.size.height / 1080, 1))
                            .frame(width: 560 * min(geometry.size.width / 1920, geometry.size.height / 1080, 1),
                                   height: 315 * min(geometry.size.width / 1920, geometry.size.height / 1080, 1))
                            .padding(70)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                }
            } else {
                FloatingCanvas(photos: photos, paused: paused, maximumPhotos: maximumPhotos, showsClock: showsClock, nextPhoto: nextPhoto)
            }
        }
        .clipped()
        .ignoresSafeArea()
        .accessibilityLabel("Floating photo slideshow")
    }
}

private struct FloatingClockCard: View {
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

private struct FloatingCanvas: UIViewRepresentable {
    let photos: [CoverFlowPhoto]
    let paused: Bool
    let maximumPhotos: Int
    let showsClock: Bool
    let nextPhoto: ((Set<String>) -> CoverFlowPhoto?)?

    func makeUIView(context: Context) -> FloatingAnimationView {
        FloatingAnimationView()
    }

    func updateUIView(_ view: FloatingAnimationView, context: Context) {
        view.configure(photos: photos, maximumPhotos: maximumPhotos, showsClock: showsClock, nextPhoto: nextPhoto)
        view.setPaused(paused)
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
    private var showsClock = false
    private var clockHost: UIHostingController<FloatingClockCard>?
    private var started = false
    private var stopped = false
    private let reverse = Bool.random()
    private var lastGlobalEntry: CFTimeInterval?
    private var generation = 0
    private var displaySize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        clipsToBounds = true
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(photos: [CoverFlowPhoto], maximumPhotos: Int, showsClock: Bool, nextPhoto: ((Set<String>) -> CoverFlowPhoto?)?) {
        let previousID = pool.isEmpty ? nil : pool[cursor % pool.count].id
        var seen = Set<String>()
        pool = photos.filter { seen.insert($0.id).inserted }
        cursor = previousID.flatMap { id in pool.firstIndex { $0.id == id } } ?? 0
        limit = min(8, max(1, maximumPhotos))
        self.nextPhoto = nextPhoto
        if self.showsClock != showsClock {
            self.showsClock = showsClock
            if showsClock { startClockIfReady() } else { removeClock() }
        }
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
        startClockIfReady()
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

    func stop() {
        stopped = true
        timer?.invalidate()
        timer = nil
        nextPhoto = nil
        removeClock()
        clearAnimations()
        pool.removeAll()
        prepared.removeAll()
        preparing.removeAll()
    }

    private func clearAnimations() {
        generation += 1
        removeClock()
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
        let start = CGPoint(x: reverse ? right : left, y: y)
        let end = CGPoint(x: reverse ? left : right, y: y)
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
        let animation = CABasicAnimation(keyPath: "position")
        animation.fromValue = NSValue(cgPoint: start)
        animation.toValue = NSValue(cgPoint: end)
        animation.duration = FloatingLaneSchedule.duration(for: lane)
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        animation.timeOffset = animation.duration * initialProgress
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

    private func startClockIfReady() {
        guard showsClock, !stopped, clockHost == nil, bounds.width > 0, bounds.height > 0 else { return }
        let scale = min(bounds.width / 1920, bounds.height / 1080, 1)
        let host = UIHostingController(rootView: FloatingClockCard(scale: scale))
        host.view.backgroundColor = .clear
        host.view.isUserInteractionEnabled = false
        let width = 560 * scale
        let height = 315 * scale
        host.view.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        host.view.layer.zPosition = 3
        addSubview(host.view)
        clockHost = host
        animateClock(host.view, initialProgress: 0.42)
    }

    private func animateClock(_ clock: UIView, initialProgress: Double) {
        guard showsClock, !stopped, clockHost?.view === clock else { return }
        let margin = clock.bounds.width / 2 + 2
        let start = CGPoint(x: reverse ? bounds.width + margin : -margin, y: bounds.height * 0.5)
        let end = CGPoint(x: reverse ? -margin : bounds.width + margin, y: bounds.height * 0.5)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clock.layer.position = end
        CATransaction.commit()
        let animation = CABasicAnimation(keyPath: "position")
        animation.fromValue = NSValue(cgPoint: start)
        animation.toValue = NSValue(cgPoint: end)
        // Cross between the regular lanes rather than obscuring a photo in
        // the same lane throughout its whole journey.
        animation.duration = FloatingLaneSchedule.duration(for: 1) * 1.2
        animation.timeOffset = animation.duration * initialProgress
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        let token = generation
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak clock] in
            guard let self, let clock, self.generation == token,
                  self.showsClock, self.clockHost?.view === clock else { return }
            self.animateClock(clock, initialProgress: 0)
        }
        clock.layer.add(animation, forKey: "floating.clock")
        CATransaction.commit()
    }

    private func removeClock() {
        clockHost?.view.layer.removeAllAnimations()
        clockHost?.view.removeFromSuperview()
        clockHost = nil
    }

    private func requestPhoto() {
        guard !stopped else { return }
        let used = Set(active.values.map { $0.photo.id })
        _ = nextPhoto?(used)
    }
}
