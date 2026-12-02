import SwiftUI
import UIKit

/// A system key can lift over the host's content. An extension has an input-view
/// backdrop there instead. Preserve its host-dependent luminance when drawing the head.
struct RomajiPreviewMaterial: View {
    let outline: Path
    let menu: Bool

    private struct Sample {
        let position: CGFloat
        let black: CGFloat
        let white: CGFloat

        init(_ position: CGFloat, _ black: CGFloat, _ white: CGFloat) {
            self.position = position
            self.black = black
            self.white = white
        }

        var stop: Gradient.Stop {
            // The two blend passes below map the dark keyboard backgrounds (23 and 66)
            // to 32 and 204. Interpolate between the measured menu/press colors.
            let opacity = 1 - (white - black) / 172
            let level = (black - (1 - opacity) * 32) / (255 * opacity)
            return .init(color: Color(.sRGB, white: level, opacity: opacity), location: position)
        }
    }

    private static let pressed = [
        Sample(0, 51, 159), Sample(0.15, 53, 144), Sample(0.35, 56, 120),
        Sample(0.58, 60, 103), Sample(0.76, 64, 98), Sample(1, 74, 103)
    ].map(\.stop)
    private static let held = [
        Sample(0, 47, 192), Sample(0.15, 49, 174), Sample(0.33, 52, 147),
        Sample(0.55, 57, 116), Sample(0.78, 64, 102), Sample(1, 72, 103)
    ].map(\.stop)

    var body: some View {
        ZStack {
            outline.fill(Color(.sRGB, white: 240 / 255, opacity: 1)).blendMode(.plusDarker)
            outline.fill(Color(.sRGB, white: 0.75, opacity: 1)).blendMode(.colorDodge)
            outline.fill(LinearGradient(stops: menu ? Self.held : Self.pressed,
                                        startPoint: .top, endPoint: .bottom))
        }
        .accessibilityHidden(true)
    }
}

@MainActor
final class RomajiToolbarOcclusion: ObservableObject {
    @Published private(set) var path: CGPath?

    func update(_ path: CGPath?) {
        if self.path != path { self.path = path }
    }
}

struct RomajiToolbarMask: View {
    @ObservedObject var occlusion: RomajiToolbarOcclusion

    var body: some View {
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            Path { mask in
                mask.addRect(CGRect(origin: .zero, size: geometry.size))
                if let path = occlusion.path {
                    mask.addPath(Path(path), transform: .init(translationX: -origin.x, y: -origin.y))
                }
            }
            .fill(.white, style: FillStyle(eoFill: true))
        }
    }
}

@MainActor
final class RomajiBlurBackdrop: UIVisualEffectView {
    private var animator: UIViewPropertyAnimator?
    private let outlineLayer = CAShapeLayer()

    func show(frame: CGRect, outline: CGPath?, below view: UIView, in window: UIWindow) {
        if animator == nil {
            let blur = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
                self?.effect = UIBlurEffect(style: .light)
            }
            blur.fractionComplete = 0.7
            animator = blur
        }
        self.frame = frame
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        let shape = mask ?? UIView()
        shape.frame = bounds
        outlineLayer.frame = bounds
        outlineLayer.path = outline
        if outlineLayer.superlayer !== shape.layer { shape.layer.addSublayer(outlineLayer) }
        mask = shape
        if superview !== window { window.insertSubview(self, belowSubview: view) }
    }

    override func removeFromSuperview() {
        animator?.stopAnimation(true)
        animator = nil
        effect = nil
        super.removeFromSuperview()
    }
}
