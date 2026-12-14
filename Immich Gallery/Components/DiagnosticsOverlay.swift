//
//  DiagnosticsOverlay.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2026-08-12.
//

import Combine
import Darwin
import SwiftUI

/// A single app-wide sampler keeps session peaks stable when a full-screen
/// presentation needs its own overlay. It runs only while diagnostics are on.
@MainActor
final class DiagnosticsMonitor: ObservableObject {
    static let shared = DiagnosticsMonitor()

    private static let sampleInterval: TimeInterval = 1.0
    private static let historyLimit = 60

    struct Sample: Equatable {
        var performance = PerformanceDiagnostics.Snapshot()
        var cpuPercent = 0.0
        var footprintMB = 0.0
        var peakFootprintMB = 0.0
        var networkBytesPerSecond = 0.0
        var currentMainTimerDelay = 0.0
        var peakMainTimerDelay = 0.0
        var cpuHistory: [Double] = []
        var footprintHistory: [Double] = []
    }

    @Published private(set) var sample = Sample()

    private var ticker: AnyCancellable?
    private var lastSampleUptime: TimeInterval?
    private var lastCPUTime: TimeInterval?
    private var lastResponseBytes: Int64?

    private init() {
        setEnabled(UserDefaults.standard.bool(forKey: UserDefaultsKeys.showDiagnosticsOverlay))
    }

    func setEnabled(_ enabled: Bool) {
        PerformanceDiagnostics.setCollectionEnabled(enabled)

        if enabled {
            guard ticker == nil else { return }
            establishPerformanceBaseline()
            ticker = Timer.publish(every: Self.sampleInterval, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] _ in
                    self?.samplePerformance()
                }
        } else {
            ticker?.cancel()
            ticker = nil
            lastSampleUptime = nil
            lastCPUTime = nil
            lastResponseBytes = nil
            sample.cpuHistory.removeAll()
            sample.footprintHistory.removeAll()
        }
    }

    private func establishPerformanceBaseline() {
        let diagnostics = PerformanceDiagnostics.snapshot()
        lastSampleUptime = ProcessInfo.processInfo.systemUptime
        lastCPUTime = Self.processCPUTime()
        lastResponseBytes = diagnostics.totalResponseBytes
        updateFootprintSample()
        sample.performance = diagnostics
    }

    private func samplePerformance() {
        let now = ProcessInfo.processInfo.systemUptime
        let cpuTime = Self.processCPUTime()
        let diagnostics = PerformanceDiagnostics.snapshot()

        if let previousUptime = lastSampleUptime {
            let elapsed = max(0.001, now - previousUptime)

            // A long gap means the app or run loop was suspended, not that the UI
            // stalled for that entire duration. Re-baseline instead of recording
            // a misleading peak after returning to the foreground.
            if elapsed <= Self.sampleInterval * 3 {
                sample.currentMainTimerDelay = max(0, elapsed - Self.sampleInterval)
                sample.peakMainTimerDelay = max(sample.peakMainTimerDelay, sample.currentMainTimerDelay)

                if let previousCPUTime = lastCPUTime {
                    sample.cpuPercent = max(0, (cpuTime - previousCPUTime) / elapsed * 100)
                }
                if let previousResponseBytes = lastResponseBytes {
                    sample.networkBytesPerSecond = Double(max(0, diagnostics.totalResponseBytes - previousResponseBytes)) / elapsed
                }
            } else {
                sample.currentMainTimerDelay = 0
                sample.cpuPercent = 0
                sample.networkBytesPerSecond = 0
            }
        }

        lastSampleUptime = now
        lastCPUTime = cpuTime
        lastResponseBytes = diagnostics.totalResponseBytes
        updateFootprintSample()
        sample.cpuHistory.append(sample.cpuPercent)
        sample.footprintHistory.append(sample.footprintMB)
        if sample.cpuHistory.count > Self.historyLimit { sample.cpuHistory.removeFirst() }
        if sample.footprintHistory.count > Self.historyLimit { sample.footprintHistory.removeFirst() }
        sample.performance = diagnostics
    }

    private func updateFootprintSample() {
        let megabytes = Double(Self.processPhysicalFootprintBytes()) / 1_048_576
        sample.footprintMB = megabytes
        sample.peakFootprintMB = max(sample.peakFootprintMB, megabytes)
    }

    /// Physical footprint is the closest available process metric to Xcode's
    /// Memory Gauge and is more representative of memory pressure than RSS.
    private static func processPhysicalFootprintBytes() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(
                    mach_task_self_,
                    task_flavor_t(TASK_VM_INFO),
                    $0,
                    &count
                )
            }
        }
        return result == KERN_SUCCESS ? UInt64(info.phys_footprint) : 0
    }

    private static func processCPUTime() -> TimeInterval {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        return timevalSeconds(usage.ru_utime) + timevalSeconds(usage.ru_stime)
    }

    private static func timevalSeconds(_ value: timeval) -> TimeInterval {
        TimeInterval(value.tv_sec) + TimeInterval(value.tv_usec) / 1_000_000
    }
}

/// Optional field diagnostics for performance reports from devices that are not
/// attached to Xcode. The shared monitor publishes at most once per second.
struct SlideshowDiagnostics {
    var effect: String
    var shuffle: Bool
    var queuedImages: Int
    var queuedAssets: Int
    var minimumQueueDepth: Int
    var batchSize: Int
    var isLoadingImages: Bool
    var isLoadingAssets: Bool
    var hasMoreAssets: Bool
    var visibleTiles: Int?
    var tileLimit: Int?
}

struct DiagnosticsOverlay: View {
    var slideshow: SlideshowDiagnostics? = nil
    @ObservedObject private var monitor = DiagnosticsMonitor.shared

    var body: some View {
        let sample = monitor.sample
        let performance = sample.performance

        VStack(alignment: .leading, spacing: 2) {
            Text("DIAGNOSTICS")
            if let slideshow {
                Text("slideshow \(slideshow.effect)  shuffle \(slideshow.shuffle ? "on" : "off")")
                if let visibleTiles = slideshow.visibleTiles, let tileLimit = slideshow.tileLimit {
                    Text("tiles \(visibleTiles)/\(tileLimit)")
                }
                Text("images ready \(slideshow.queuedImages)  refill below \(slideshow.minimumQueueDepth)")
                Text("assets queued \(slideshow.queuedAssets)  batch up to \(slideshow.batchSize)")
                Text("images \(slideshow.isLoadingImages ? "loading" : "idle")  assets \(slideshow.isLoadingAssets ? "loading" : "idle")  more \(slideshow.hasMoreAssets ? "yes" : "no")")
            } else {
                Text("timeline visible \(performance.visibleTimelineAssets)  loaded \(performance.loadedTimelineAssets)")
                Text("months \(performance.loadedTimelineMonths)/\(performance.totalTimelineMonths)  largest \(performance.largestLoadedMonth)")
                Text("paging \(performance.isTimelinePaging ? "loading" : "idle")")
            }
            Text("network \(performance.activeNetworkRequests) active  \(Self.byteRate(sample.networkBytesPerSecond))")
            Text("cpu \(sample.cpuPercent, specifier: "%.0f")%  UI delay \(sample.currentMainTimerDelay, specifier: "%.1f")s peak \(sample.peakMainTimerDelay, specifier: "%.1f")s")
            Text("footprint \(sample.footprintMB, specifier: "%.0f") MB  peak \(sample.peakFootprintMB, specifier: "%.0f") MB")
            HStack(alignment: .top, spacing: 12) {
                historyGraph("CPU", values: sample.cpuHistory, minimumScale: 100, color: .cyan)
                historyGraph("Memory", values: sample.footprintHistory, minimumScale: 100, color: .green)
            }
        }
        .font(.system(.caption, design: .monospaced))
        .foregroundColor(.white)
        .padding(10)
        .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
        .padding(40)
    }

    private func historyGraph(_ title: String, values: [Double], minimumScale: Double, color: Color) -> some View {
        let upperBound = max(minimumScale, values.max() ?? 0)
        return VStack(alignment: .leading, spacing: 2) {
            Text(title + " · 60s")
            Canvas { context, size in
                guard values.count > 1 else { return }
                var path = Path()
                for (index, value) in values.enumerated() {
                    // Keep samples at a fixed one-second spacing as history fills.
                    let x = size.width * CGFloat(Self.graphHistoryLimit - values.count + index) / CGFloat(Self.graphHistoryLimit - 1)
                    let y = size.height * (1 - CGFloat(min(max(value / upperBound, 0), 1)))
                    if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.stroke(path, with: .color(color), lineWidth: 2)
            }
            .frame(width: 180, height: 42)
            .background(Color.white.opacity(0.08))
        }
    }

    private static let graphHistoryLimit = 60

    private static func byteRate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond >= 1_000_000 {
            return String(format: "%.1f MB/s", bytesPerSecond / 1_000_000)
        }
        if bytesPerSecond >= 1_000 {
            return String(format: "%.0f KB/s", bytesPerSecond / 1_000)
        }
        return String(format: "%.0f B/s", bytesPerSecond)
    }
}

/// Shows the overlay only when the setting is on. The condition lives INSIDE the
/// always-applied overlay (an empty overlay builder costs nothing) rather than
/// branching around `content`: an if/else here would give the two branches
/// different view identities, so flipping the toggle would reset all state in
/// the subtree it wraps — for ContentView, the entire main interface.
private struct DiagnosticsOverlayModifier: ViewModifier {
    var slideshow: SlideshowDiagnostics? = nil
    var enabled = true
    @AppStorage(UserDefaultsKeys.showDiagnosticsOverlay) private var showDiagnosticsOverlay = false
    @ObservedObject private var monitor = DiagnosticsMonitor.shared

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            if showDiagnosticsOverlay && enabled {
                DiagnosticsOverlay(slideshow: slideshow)
                    // Must stay invisible to the focus engine it is measuring.
                    .allowsHitTesting(false)
                    .focusable(false)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: showDiagnosticsOverlay) { _, isEnabled in
            monitor.setEnabled(isEnabled)
        }
    }
}

extension View {
    func diagnosticsOverlay(slideshow: SlideshowDiagnostics? = nil, enabled: Bool = true) -> some View {
        modifier(DiagnosticsOverlayModifier(slideshow: slideshow, enabled: enabled))
    }
}
