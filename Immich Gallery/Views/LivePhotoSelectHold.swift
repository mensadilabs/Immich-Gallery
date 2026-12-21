import SwiftUI
import UIKit

/// Observes the Siri Remote Select press directly, including its release. SwiftUI's
/// long-press completion is not a reliable indication that Select is still held.
struct LivePhotoSelectHold: UIViewRepresentable {
    let isEnabled: Bool
    let onBegin: () -> Void
    let onEnd: () -> Void

    func makeUIView(context: Context) -> HoldView {
        let view = HoldView()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: HoldView, context: Context) {
        context.coordinator.onBegin = onBegin
        context.coordinator.onEnd = onEnd
        context.coordinator.recognizer.isEnabled = isEnabled
        if !isEnabled { context.coordinator.end() }
        view.attachRecognizer()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onBegin: onBegin, onEnd: onEnd)
    }

    static func dismantleUIView(_ view: HoldView, coordinator: Coordinator) {
        coordinator.end()
        coordinator.recognizer.view?.removeGestureRecognizer(coordinator.recognizer)
    }

    final class HoldView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachRecognizer()
        }

        func attachRecognizer() {
            guard let coordinator, window != nil else { return }
            // Attach to the hosting view so presses delivered to SwiftUI's focused
            // element also reach this recognizer, without adding a focus target.
            var ancestor: UIView = self
            while let parent = ancestor.superview, parent !== window {
                ancestor = parent
            }
            if coordinator.recognizer.view !== ancestor {
                coordinator.recognizer.view?.removeGestureRecognizer(coordinator.recognizer)
                ancestor.addGestureRecognizer(coordinator.recognizer)
            }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onBegin: () -> Void
        var onEnd: () -> Void
        var active = false
        lazy var recognizer: UILongPressGestureRecognizer = {
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
            recognizer.minimumPressDuration = 0.4
            recognizer.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            return recognizer
        }()

        init(onBegin: @escaping () -> Void, onEnd: @escaping () -> Void) {
            self.onBegin = onBegin
            self.onEnd = onEnd
        }

        @objc private func handle(_ recognizer: UILongPressGestureRecognizer) {
            switch recognizer.state {
            case .began:
                active = true
                onBegin()
            case .ended, .cancelled, .failed:
                end()
            default:
                break
            }
        }

        func end() {
            guard active else { return }
            active = false
            onEnd()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
