import SwiftUI

/// Wrap the existing brand icon in HolidayDecorationView. No layout or focus changes.
struct HolidayDecorationView<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let content: Content
    private let enabled: Bool

    static var isHolidaySeason: Bool {
        Calendar.current.component(.month, from: Date()) == 12
    }

    init(enabled: Bool? = nil, @ViewBuilder content: () -> Content) {
        self.enabled = enabled ?? Self.isHolidaySeason
        self.content = content()
    }

    var body: some View {
        content.overlay {
            if enabled {
                SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                    Canvas { context, size in
                        drawDecorations(context, size: size, time: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func drawDecorations(_ context: GraphicsContext, size: CGSize, time: Double) {
        let w = size.width, h = size.height
        guard w > 0, h > 0 else { return }
        let unit = min(w, h)
        // A restrained string of lights across the top of the icon.
        let colors: [Color] = [Color(red: 1, green: 0.76, blue: 0.35), .red, .green, .cyan]
        func wireY(_ x: CGFloat) -> CGFloat { h * 0.035 + sin(x / w * .pi) * h * 0.045 }
        var wire = Path()
        wire.move(to: CGPoint(x: 0, y: wireY(0)))
        for i in 1...40 {
            let x = w * CGFloat(i) / 40
            wire.addLine(to: CGPoint(x: x, y: wireY(x)))
        }
        context.stroke(wire, with: .color(.gray.opacity(0.65)), lineWidth: max(1, unit * 0.003))
        for i in 0..<12 {
            let x = w * (CGFloat(i) + 0.5) / 12
            let y = wireY(x) + unit * 0.012
            let r = unit * 0.009
            let brightness = 0.68 + 0.32 * (0.5 + 0.5 * sin(time * 1.5 + Double(i) * 1.7))
            let color = colors[i % colors.count]
            let glow = Path(ellipseIn: CGRect(x: x-r*2.5, y: y-r*2.5, width: r*5, height: r*5))
            context.fill(glow, with: .radialGradient(Gradient(colors: [color.opacity(brightness * 0.38), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r*2.5))
            context.fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: r*2, height: r*2.6)), with: .color(color.opacity(brightness)))
        }
        // Vector Santa hat, drawn above the upper-right corner of the artwork.
        var hat = context
        hat.translateBy(x: w * 0.76, y: h * 0.025)
        hat.rotate(by: .degrees(14))
        let s = unit * 0.32
        hat.scaleBy(x: s, y: s)
        var cap = Path()
        cap.move(to: CGPoint(x: 0.03, y: 0.48))
        cap.addQuadCurve(to: CGPoint(x: 0.48, y: -0.12), control: CGPoint(x: 0.10, y: -0.16))
        cap.addQuadCurve(to: CGPoint(x: 0.94, y: 0.27), control: CGPoint(x: 0.80, y: -0.12))
        cap.addLine(to: CGPoint(x: 0.76, y: 0.33))
        cap.addQuadCurve(to: CGPoint(x: 0.56, y: 0.18), control: CGPoint(x: 0.65, y: 0.13))
        cap.addLine(to: CGPoint(x: 0.65, y: 0.49))
        cap.closeSubpath()
        hat.fill(cap, with: .color(Color(red: 0.82, green: 0.12, blue: 0.18)))
        hat.fill(Path(roundedRect: CGRect(x: 0, y: 0.43, width: 0.69, height: 0.17), cornerRadius: 0.08), with: .color(.white))
        hat.fill(Path(ellipseIn: CGRect(x: 0.80, y: 0.19, width: 0.22, height: 0.22)), with: .color(.white))
    }

}

/// Covers the full brand panel without affecting layout, focus, or QR scanning.
struct HolidaySnowfallView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if HolidayDecorationView<EmptyView>.isHolidaySeason {
            SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                Canvas { context, size in
                    let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                    let unit = min(size.width, size.height)
                    for i in 0..<64 {
                        let seed = Double(i)
                        let x = fraction(seed * 0.61803398875 + 0.13)
                        let y = fraction(seed * 0.41421356237 + time * (0.025 + Double(i % 7) * 0.006))
                        let radius = unit * (0.0025 + CGFloat(i % 4) * 0.0014)
                        let px = CGFloat(x) * size.width + sin(time * 0.7 + seed) * unit * 0.018
                        let py = CGFloat(y) * size.height
                        context.fill(
                            Path(ellipseIn: CGRect(x: px - radius, y: py - radius, width: 2 * radius, height: 2 * radius)),
                            with: .color(.white.opacity(0.25 + Double(i % 5) * 0.12))
                        )
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func fraction(_ value: Double) -> Double { value - floor(value) }
}

struct HolidayGreetingView: View {
    var body: some View {
        if HolidayDecorationView<EmptyView>.isHolidaySeason {
            VStack(alignment: .leading, spacing: 6) {
                Text("Happy Holidays!")
                    .font(.custom("DancingScript-Bold", size: 34))
                    .foregroundStyle(Color(red: 0.96, green: 0.82, blue: 0.56))
                Text("Wishing you a season full of memories.")
                    .font(.custom("DancingScript-Bold", size: 26))
                    .foregroundStyle(.gray)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
