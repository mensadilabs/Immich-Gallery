import SwiftUI

struct PlusCardBackground: View {
    var cornerRadius: CGFloat = 12
    var isFocused: Bool = false
    var showsBorder: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let highlight = Color(red: 0.61, green: 0.69, blue: 0.89)

    var body: some View {
        ZStack {
            baseGradient
            ellipticalPattern
            metallicSheen
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .overlay {
            if showsBorder {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                highlight.opacity(isFocused ? 0.85 : 0.45),
                                highlight.opacity(0.08),
                                Color.purple.opacity(0.35)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: isFocused)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var baseGradient: some View {
        LinearGradient(
            stops: [
                .init(color: Color(red: 0.141, green: 0.204, blue: 0.302).opacity(0.70), location: 0),
                .init(color: Color(red: 0.125, green: 0.153, blue: 0.216).opacity(0.70), location: 0.55),
                .init(color: Color(red: 0.188, green: 0.173, blue: 0.271).opacity(0.70), location: 1)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var ellipticalPattern: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.97, y: size.height * 0.98)
            let spacing = size.height * 0.13
            for index in 0..<12 {
                let radiusX = size.height * 0.38 + CGFloat(index) * spacing
                let radiusY = size.height * 0.30 + CGFloat(index) * spacing
                let rect = CGRect(
                    x: center.x - radiusX, y: center.y - radiusY,
                    width: radiusX * 2, height: radiusY * 2
                )
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(highlight.opacity(isFocused ? 0.16 : 0.09)),
                    lineWidth: 1
                )
            }
        }
    }

    private var metallicSheen: some View {
        GeometryReader { geometry in
            LinearGradient(
                colors: [.clear, .white.opacity(isFocused ? 0.14 : 0.06), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: geometry.size.width * 0.22, height: geometry.size.height * 3)
            .rotationEffect(.degrees(35))
            .position(x: geometry.size.width * (isFocused ? 0.78 : 0.58), y: geometry.size.height * 0.5)
        }
    }
}
