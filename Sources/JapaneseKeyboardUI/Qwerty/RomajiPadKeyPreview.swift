import UIKit

enum RomajiPadPage: String { case alpha, shift, num }

/// The JIS keyboard's hold menu is centered around the touched key, with up to
/// two rows of alternatives. A single alternative is chosen by sliding into it.
@MainActor
final class RomajiPadKeyPreview: UIView {
    private struct Choice: Decodable {
        let text: String
        let x, y: CGFloat
    }

    private struct Layout: Decodable {
        let width, height, offset, cellWidth, cellHeight: CGFloat
        let home: Int
        let choices: [Choice]
    }

    private static let layouts: [String: Layout] = {
        guard let url = Bundle.module.url(forResource: "RomajiPadMenus", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Layout].self, from: data)) ?? [:]
    }()

    static func hasMenu(page: RomajiPadPage, key: String) -> Bool {
        layouts[page.rawValue + key] != nil
    }

    private let shade = UIView()
    private let backdrop = RomajiBlurBackdrop()
    private var menu: Layout?
    private var menuKey = ""
    private var selected = -1

    func show(key: RomajiKey, page: RomajiPadPage, cell: CGRect, window: UIWindow, held: Bool, travel: CGPoint) -> String? {
        let cap = cell.inset(by: key.capInsets)
        shade.frame = cap
        shade.backgroundColor = window.traitCollection.userInterfaceStyle == .dark
            ? UIColor.black.withAlphaComponent(0.185)
            : UIColor(red: 0, green: 0.09, blue: 0.20, alpha: 0.095)
        shade.layer.cornerRadius = 12
        shade.layer.cornerCurve = .continuous
        shade.isUserInteractionEnabled = false
        shade.accessibilityElementsHidden = true
        if shade.superview !== window { window.addSubview(shade) }
        menuKey = page.rawValue + key.letter
        guard held, let layout = Self.layouts[menuKey] else { return nil }
        menu = layout
        let x = min(max(window.bounds.minX, cap.midX + layout.offset), window.bounds.maxX - layout.width)
        let y = max(window.bounds.minY, cap.minY - 5 - layout.height)
        frame = CGRect(x: x, y: y, width: layout.width, height: layout.height)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        if superview !== window { window.addSubview(self) }
        if traitCollection.userInterfaceStyle == .dark {
            backdrop.show(frame: frame, outline: UIBezierPath(roundedRect: bounds, cornerRadius: 10).cgPath, below: self, in: window)
        } else { backdrop.removeFromSuperview() }
        selected = layout.home
        if abs(travel.x) > 8 || travel.y < -8 {
            let home = layout.choices[max(0, layout.home)]
            let entered = travel.y <= frame.maxY - cap.midY
            if entered || layout.home >= 0 {
                let point = CGPoint(x: entered ? cap.midX + travel.x - frame.minX : home.x + travel.x,
                                    y: entered ? cap.midY + travel.y - frame.minY : home.y)
                selected = layout.choices.indices.min { lhs, rhs in
                    let a = layout.choices[lhs], b = layout.choices[rhs]
                    return hypot(a.x - point.x, a.y - point.y) < hypot(b.x - point.x, b.y - point.y)
                } ?? layout.home
            }
        }
        setNeedsDisplay()
        return selected >= 0 ? layout.choices[selected].text : nil
    }

    override func removeFromSuperview() {
        backdrop.removeFromSuperview()
        shade.removeFromSuperview()
        super.removeFromSuperview()
    }

    override func draw(_ rect: CGRect) {
        guard let menu else { return }
        (traitCollection.userInterfaceStyle == .dark ? UIColor.black.withAlphaComponent(0.134) : .white).setFill()
        UIBezierPath(roundedRect: bounds, cornerRadius: 10).fill()
        for (index, option) in menu.choices.enumerated() {
            let center = CGPoint(x: option.x, y: option.y)
            if selected == index {
                let tile = CGRect(x: center.x - menu.cellWidth / 2, y: center.y - menu.cellHeight / 2,
                                  width: menu.cellWidth, height: menu.cellHeight)
                UIColor.systemBlue.setFill()
                UIBezierPath(roundedRect: tile, cornerRadius: 10).fill()
            }
            let color = selected == index ? UIColor.white : .label
            if traitCollection.legibilityWeight != .bold,
               let glyph = RomajiLegendArt.get(.padOption, menuKey + String(index)) {
                glyph.draw(center: center, color: color, scale: contentScaleFactor)
            } else {
                let text = option.text as NSString
                let style: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 22), .foregroundColor: color]
                let size = text.size(withAttributes: style)
                text.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), withAttributes: style)
            }
        }
    }
}
