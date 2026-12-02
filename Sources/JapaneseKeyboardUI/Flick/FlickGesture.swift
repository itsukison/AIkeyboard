import SwiftUI
import UIKit

/// Keys supply their actual laid-out frames and actions. The grid receives
/// the contacts, including a second thumb starting on an already-held key.
@MainActor
final class FlickTouchRouter: ObservableObject {
    private let keys = NSHashTable<FlickTouchView>.weakObjects()
    private struct Contact {
        let key: FlickTouchView
        let origin: CGPoint
        var latest: CGPoint
    }
    private var contacts: [ObjectIdentifier: Contact] = [:]
    private var pendingKana: ObjectIdentifier?

    func register(_ key: FlickTouchView) {
        keys.add(key)
    }

    func key(at point: CGPoint, in surface: UIView) -> FlickTouchView? {
        // Split gutters between neighboring caps. The native horizontal
        // boundary falls slightly to the left of the geometric midpoint.
        let hit = CGPoint(x: point.x + 1.5, y: point.y - 0.5)
        var closest: FlickTouchView?
        var best = CGFloat.infinity
        for key in keys.allObjects where key.window === surface.window && key.superview != nil {
            let rect = key.convert(key.bounds, to: surface)
            let dx = max(rect.minX - hit.x, 0, hit.x - rect.maxX)
            let dy = max(rect.minY - hit.y, 0, hit.y - rect.maxY)
            let distance = dx * dx + dy * dy
            if distance < best {
                closest = key
                best = distance
            }
        }
        return closest
    }

    func begin(_ id: ObjectIdentifier, on key: FlickTouchView, at point: CGPoint) {
        settle()
        guard !contacts.values.contains(where: { $0.key === key }) else { return }
        contacts[id] = Contact(key: key, origin: point, latest: point)
        if key.settlesOnNextTouch { pendingKana = id }
        key.onDown?()
    }

    func move(_ id: ObjectIdentifier, to point: CGPoint) {
        guard let stroke = contacts[id] else { return }
        contacts[id]?.latest = point
        stroke.key.onMove?(point.x - stroke.origin.x, point.y - stroke.origin.y)
    }

    func end(_ id: ObjectIdentifier, at point: CGPoint) {
        guard let stroke = contacts.removeValue(forKey: id) else { return }
        if pendingKana == id { pendingKana = nil }
        stroke.key.onUp?(point.x - stroke.origin.x, point.y - stroke.origin.y)
    }

    func settle() {
        guard let id = pendingKana, let stroke = contacts[id] else { return }
        end(id, at: stroke.latest)
    }

    func cancel(_ id: ObjectIdentifier) {
        if pendingKana == id { pendingKana = nil }
        contacts.removeValue(forKey: id)?.key.onCancel?()
    }

    func remove(_ key: FlickTouchView) {
        if let id = contacts.first(where: { $0.value.key === key })?.key { cancel(id) }
        keys.remove(key)
    }

    func cancelActive() {
        for id in contacts.keys { cancel(id) }
    }
}

final class FlickTouchView: UIView {
    var settlesOnNextTouch = false
    var onDown: (() -> Void)?
    var onMove: ((CGFloat, CGFloat) -> Void)?
    var onUp: ((CGFloat, CGFloat) -> Void)?
    var onCancel: (() -> Void)?
}

struct FlickGesture: UIViewRepresentable {
    @EnvironmentObject private var router: FlickTouchRouter
    var settlesOnNextTouch = false
    let onTouchDown: () -> Void
    let onTouchMove: (CGFloat, CGFloat) -> Void
    let onTouchUp: (CGFloat, CGFloat) -> Void
    let onTouchCancel: () -> Void

    func makeCoordinator() -> FlickTouchRouter { router }

    func makeUIView(context: Context) -> FlickTouchView {
        let key = FlickTouchView()
        key.isUserInteractionEnabled = false
        router.register(key)
        return key
    }

    func updateUIView(_ view: FlickTouchView, context: Context) {
        view.settlesOnNextTouch = settlesOnNextTouch
        view.onDown = onTouchDown
        view.onMove = onTouchMove
        view.onUp = onTouchUp
        view.onCancel = onTouchCancel
    }

    static func dismantleUIView(_ view: FlickTouchView, coordinator: FlickTouchRouter) {
        coordinator.remove(view)
    }
}

struct FlickGridGesture: UIViewRepresentable {
    let router: FlickTouchRouter

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isMultipleTouchEnabled = true
        let recognizer = GridRecognizer(target: nil, action: nil)
        recognizer.router = router
        view.addGestureRecognizer(recognizer)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}

    private final class GridRecognizer: UIGestureRecognizer {
        weak var router: FlickTouchRouter?
        private var contacts = Set<UITouch>()

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let view, let router else { return }
            // UIKit can report movement of the first finger in the same
            // event as the second finger landing.
            for touch in contacts where touch.phase == .moved || touch.phase == .ended {
                router.move(ObjectIdentifier(touch), to: touch.location(in: nil))
            }
            for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
                if let key = router.key(at: touch.location(in: view), in: view) {
                    router.begin(ObjectIdentifier(touch), on: key, at: touch.location(in: nil))
                }
            }
            contacts.formUnion(touches)
            state = state == .possible ? .began : .changed
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches { router?.move(ObjectIdentifier(touch), to: touch.location(in: nil)) }
            state = .changed
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches { router?.end(ObjectIdentifier(touch), at: touch.location(in: nil)) }
            contacts.subtract(touches)
            state = contacts.isEmpty ? .ended : .changed
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            for touch in touches { router?.cancel(ObjectIdentifier(touch)) }
            contacts.subtract(touches)
            state = contacts.isEmpty ? .cancelled : .changed
        }

        override func reset() {
            super.reset()
            for touch in contacts { router?.cancel(ObjectIdentifier(touch)) }
            contacts.removeAll()
        }
    }
}
