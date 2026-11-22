import UIKit
import UIKit.UIGestureRecognizerSubclass

final class TrailPinchGesture: UIGestureRecognizer {
    private var fingers: Set<UITouch> = []
    private var initialSpread: CGFloat = 0
    private(set) var scale: CGFloat = 1

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        fingers.formUnion(touches)
        if fingers.count > 2 {
            state = state == .possible ? .failed : .cancelled
        } else {
            measure()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { measure() }

    private func measure() {
        guard fingers.count == 2, let first = fingers.first, let second = fingers.first(where: { $0 !== first }) else { return }
        let a = first.location(in: view), b = second.location(in: view)
        let spread = hypot(a.x-b.x,a.y-b.y)
        if state == .possible {
            guard spread >= 16 else { return }
            initialSpread = spread
            state = .began
        } else if state == .began || state == .changed {
            scale = max(0.01,spread/initialSpread)
            state = .changed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .began || state == .changed { state = .ended }
        else if state == .possible { state = .failed }
        fingers.subtract(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = state == .possible ? .failed : .cancelled
    }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func reset() {
        super.reset()
        fingers.removeAll()
        initialSpread = 0
        scale = 1
    }
}
