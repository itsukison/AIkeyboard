import JapaneseKeyboardCore
import SwiftUI
import UIKit

@MainActor
public final class RomajiTouchSession {
    public var wordSwipeEnabled = false
    private weak var surface: RomajiRowView?
    private weak var finger: UITouch?
    private var origin: RomajiKey?
    private var destination: RomajiKey?
    private var points: [CGPoint] = []
    private var hold: Timer?
    private var alternate = false
    private var secondary = false
    let toolbarOcclusion = RomajiToolbarOcclusion()
    private lazy var previewView = RomajiKeyPreview(toolbarOcclusion: toolbarOcclusion)
    private var padPreview: RomajiPadKeyPreview?
    private var selectedLiteral: String?
    private var choices: [String] = []

    public init() {}

    fileprivate func begin(_ touch: UITouch, in surface: RomajiRowView) {
        if let finger { move(finger) }
        settle()
        let point = surface.location(of: touch)
        guard let target = surface.key(at: point) else { return }
        self.surface = surface
        finger = touch
        origin = target
        destination = target
        points = [point]
        surface.feedback?()
        choices = RomajiKeyLegend.choices(for: target.letter, alphabetic: target.isRomaji)
        preview()
        if case let .largePad(page) = target.appearance {
            guard RomajiPadKeyPreview.hasMenu(page: page, key: target.letter) else { return }
        } else if choices.count < 2 { return }
        hold = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.alternate = true
                self?.preview()
            }
        }
    }

    fileprivate func move(_ touch: UITouch) {
        guard touch === finger, let origin, let surface, let start = points.first else { return }
        let point = surface.location(of: touch)
        if let last = points.last, hypot(point.x - last.x, point.y - last.y) >= 2 {
            points.append(point)
        }
        if !alternate && hypot(point.x - start.x, point.y - start.y) > 8 {
            hold?.invalidate()
        }
        if !alternate {
            let dy = point.y - start.y
            secondary = origin.secondary != nil && dy > origin.frame.height * 0.4 && dy > abs(point.x - start.x)
            destination = secondary ? origin : surface.key(at: point)
            if secondary || destination?.frame != origin.frame { hold?.invalidate() }
        }
        preview()
    }

    fileprivate func end(_ touch: UITouch) {
        guard touch === finger else { return }
        move(touch)
        settle()
    }

    fileprivate func cancel(_ touch: UITouch) {
        if touch === finger { cancel() }
    }

    public func cancel() {
        hold?.invalidate()
        hold = nil
        surface = nil
        finger = nil
        origin = nil
        destination = nil
        points.removeAll(keepingCapacity: true)
        alternate = false
        secondary = false
        selectedLiteral = nil
        choices.removeAll(keepingCapacity: true)
        previewView.removeFromSuperview()
        padPreview?.removeFromSuperview()
    }

    public func settle() {
        guard let key = destination, let origin, let surface else { return }
        let literal: String?
        if let selectedLiteral {
            literal = selectedLiteral
        } else if secondary {
            literal = origin.secondary
        } else {
            literal = key.isRomaji ? nil : key.letter
        }
        var letters = key.letter
        if literal == nil, wordSwipeEnabled, points.count >= 3 {
            let centers = surface.keys.reduce(into: [Character: CGPoint]()) { result, key in
                if let letter = key.letter.lowercased().first {
                    result[letter] = CGPoint(x: key.frame.midX, y: key.frame.midY)
                }
            }
            letters = RomajiSwipeDecoder.decode(points, centers: centers, keyWidth: origin.frame.width) ?? letters
        }
        cancel()
        if let literal { surface.literal?(literal) } else { surface.stroke?(letters) }
    }

    private func preview() {
        guard let key = destination, let surface, let window = surface.window, let start = points.first, let current = points.last else { return }
        let frame = surface.windowFrame(key)
        if case let .largePad(page) = key.appearance {
            let view = padPreview ?? RomajiPadKeyPreview()
            padPreview = view
            selectedLiteral = view.show(key: key, page: page, cell: frame, window: window, held: alternate,
                                        travel: CGPoint(x: current.x - start.x, y: current.y - start.y))
            return
        }
        selectedLiteral = previewView.show(key: key, choices: choices, cell: frame, in: window,
                                           menu: alternate, secondary: secondary,
                                           topRow: key.frame.minY == surface.keys.map(\.frame.minY).min(),
                                           travel: CGPoint(x: current.x - start.x, y: current.y - start.y))
    }
}

struct RomajiKey {
    let letter: String
    let secondary: String?
    let isRomaji: Bool
    let fieldLegend: String?
    let appearance: RomajiKeyAppearance
    let capInsets: UIEdgeInsets
    let frame: CGRect
}

final class RomajiRowView: UIView {
    var keys: [RomajiKey] = []
    var origin = CGPoint.zero
    var stroke: ((String) -> Void)?
    var literal: ((String) -> Void)?
    var feedback: (() -> Void)?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let location = CGPoint(x: point.x + origin.x, y: point.y + origin.y)
        return keys.contains { $0.frame.contains(location) }
    }

    func location(of touch: UITouch) -> CGPoint {
        let local = touch.location(in: self)
        return CGPoint(x: local.x + origin.x, y: local.y + origin.y)
    }

    func windowFrame(_ key: RomajiKey) -> CGRect {
        convert(key.frame.offsetBy(dx: -origin.x, dy: -origin.y), to: window)
    }

    func key(at point: CGPoint) -> RomajiKey? {
        let x = point.x + (keys.first?.appearance == .modernPhone ? 0 : 2)
        return keys.min { lhs, rhs in
            hypot(lhs.frame.midX - x, lhs.frame.midY - point.y) < hypot(rhs.frame.midX - x, rhs.frame.midY - point.y)
        }
    }
}

private final class RomajiContactRecognizer: UIGestureRecognizer {
    weak var session: RomajiTouchSession?
    private var active = Set<UITouch>()
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let session, let surface = view as? RomajiRowView else { return }
        active.formUnion(touches)
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            session.begin(touch, in: surface)
        }
        state = state == .possible ? .began : .changed
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches { session?.move(touch) }
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches { session?.end(touch) }
        active.subtract(touches)
        state = active.isEmpty ? .ended : .changed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches { session?.cancel(touch) }
        active.subtract(touches)
        state = active.isEmpty ? .cancelled : .changed
    }

    override func reset() {
        super.reset()
        for touch in active { session?.cancel(touch) }
        active.removeAll()
    }
}

struct RomajiKeyAnchor {
    let letter: String
    let secondary: String?
    let isRomaji: Bool
    let fieldLegend: String?
    let appearance: RomajiKeyAppearance
    let capInsets: UIEdgeInsets
    let bounds: Anchor<CGRect>
}

struct RomajiKeyAnchors: PreferenceKey {
    static var defaultValue: [RomajiKeyAnchor] { [] }
    static func reduce(value: inout [RomajiKeyAnchor], nextValue: () -> [RomajiKeyAnchor]) {
        value.append(contentsOf: nextValue())
    }
}

struct RomajiRowSurface: UIViewRepresentable {
    let session: RomajiTouchSession

    let keys: [RomajiKey]
    let origin: CGPoint
    let stroke: (String) -> Void
    let literal: (String) -> Void
    let feedback: () -> Void

    func makeUIView(context: Context) -> RomajiRowView {
        let view = RomajiRowView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        let recognizer = RomajiContactRecognizer(target: nil, action: nil)
        recognizer.session = session
        view.addGestureRecognizer(recognizer)
        return view
    }

    func updateUIView(_ view: RomajiRowView, context: Context) {
        view.keys = keys
        view.origin = origin
        view.stroke = stroke
        view.literal = literal
        view.feedback = feedback
    }
}
