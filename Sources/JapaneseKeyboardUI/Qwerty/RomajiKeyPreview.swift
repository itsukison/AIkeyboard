import SwiftUI
import UIKit

enum RomajiKeyAppearance: Equatable {
    case modernPhone, classicPhone, pad, largePad(RomajiPadPage)
}

/// Geometry is in extension-window points so the preview can cross key rows.
final class RomajiKeyPreview: UIView {
    private var appearance = RomajiKeyAppearance.modernPhone
    private var cap = CGRect.zero
    private var head = CGRect.zero
    private var titles: [String] = []
    private var badges: [String?] = []
    private var legends: [String] = []
    private var previewRole = RomajiLegendArt.Role.press
    private let toolbarOcclusion: RomajiToolbarOcclusion
    private var topMaterial: UIHostingController<RomajiPreviewMaterial>?
    private var materialHeight: CGFloat = 0
    private let backdrop = RomajiBlurBackdrop()
    private var selected = 0
    private var domainMenu = false
    private var previewTextY: CGFloat = 0
    private var menuCellWidth: CGFloat = 0
    private var menuContentOffsetX: CGFloat = 0
    private var menuVerticalInsetReduction: CGFloat = 0

    init(toolbarOcclusion: RomajiToolbarOcclusion) {
        self.toolbarOcclusion = toolbarOcclusion
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    func show(key: RomajiKey, choices: [String], cell: CGRect, in window: UIWindow, menu: Bool, secondary: Bool, topRow: Bool, travel: CGPoint) -> String? {
        appearance = key.appearance
        previewRole = key.fieldLegend == nil ? .press : .fieldPress
        let keyCap = cell.inset(by: key.capInsets)
        domainMenu = menu && key.letter == ".jp"
        let columns = domainMenu ? 5 : max(1, choices.count)
        let columnWidth = (window.bounds.width - 7) / 10 - key.capInsets.left - key.capInsets.right
        let uniformColumn = appearance == .modernPhone && abs(keyCap.width - columnWidth) <= 1 / window.screen.scale
        let itemWidth = min((uniformColumn ? columnWidth : keyCap.width) + 4, (window.bounds.width - 28) / CGFloat(columns))
        let count = menu ? choices.count : 1
        if appearance == .pad && !menu {
            backdrop.removeFromSuperview()
            frame = keyCap
            titles = []
            backgroundColor = UIColor.label.withAlphaComponent(0.13)
            layer.cornerRadius = 10
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            if superview !== window { window.addSubview(self) }
            setNeedsDisplay()
            return nil
        }
        backgroundColor = .clear
        layer.cornerRadius = 0
        let isMenu = menu && count > 1
        let expansion: CGFloat = keyCap.minX < 12 ? 22 : window.bounds.maxX - keyCap.maxX < 12 ? 20 : 24
        let width = isMenu ? 20 + itemWidth * CGFloat(columns) : keyCap.width + expansion
        let leftLimit = isMenu ? (domainMenu ? 5 : 4.5) : min(keyCap.minX, 6.5)
        let menuRightInset: CGFloat = uniformColumn && !domainMenu ? 2.5 : 2
        let rightLimit = isMenu ? window.bounds.width - menuRightInset : max(keyCap.maxX, window.bounds.width - 6.5)
        let leftward = key.letter != "*" && keyCap.midX > window.bounds.midX + 0.25
        let idealX = isMenu ? keyCap.midX - 10 - itemWidth * (leftward ? CGFloat(count) - 0.5 : 0.5)
                            : keyCap.midX - width / 2
        let x = min(max(leftLimit, idealX), rightLimit - width)
        let desiredTop = keyCap.minY - (domainMenu ? 128 : isMenu ? 75 : 66)
        let top = max(window.bounds.minY, desiredTop)
        let pressedExtension: CGFloat = appearance == .modernPhone ? 1 : 2
        let bottom = isMenu ? keyCap.minY - 5 : keyCap.maxY + pressedExtension
        menuVerticalInsetReduction = appearance == .modernPhone ? min(8, (top - desiredTop) / 2) : 0
        let scale = window.screen.scale
        func pixel(_ point: CGFloat) -> CGFloat { (point * scale).rounded() / scale }
        frame = CGRect(x: pixel(x), y: pixel(top), width: pixel(x + width) - pixel(x), height: max(1, pixel(bottom) - pixel(top)))
        cap = keyCap.offsetBy(dx: -frame.minX, dy: -frame.minY)
        if !isMenu { cap.size.height += pressedExtension }
        head = CGRect(x: 0, y: 0, width: width, height: isMenu ? bounds.height : cap.minY - 12)
        previewTextY = max(15, (keyCap.minY - top) / 2)
        menuCellWidth = itemWidth
        menuContentOffsetX = 0
        let values: [String]
        if domainMenu {
            values = choices
            selected = travel.y < -keyCap.height * 1.5 ? 5 : min(4, max(0, 2 + Int((travel.x / itemWidth).rounded())))
        } else if isMenu {
            let home = min(count - 1, max(0, Int((keyCap.midX - x - 10) / itemWidth)))
            if uniformColumn {
                // Align the options from the unrounded menu origin. Snapping the
                // balloon first displaces every option on alternating columns.
                let center = 10 + (CGFloat(home) + 0.5) * itemWidth
                let target = floor((x + center) * scale + 0.25)
                let snapped = ((frame.minX + center) * scale).rounded()
                menuContentOffsetX = (target - snapped) / scale
            }
            // Keep the default under the finger even when a wide menu hits an edge.
            let right = Array((home + 1)..<count)
            let left = Array((0..<home).reversed())
            let slots = [home] + (leftward ? left + right : right + left)
            var ordered = choices
            for (index, slot) in slots.enumerated() { ordered[slot] = choices[index] }
            if let digit = Int(key.letter), choices.count == 9,
               let indices = RomajiKeyLegend.digitMenuOrder(digit, home: home) {
                ordered = indices.map { choices[$0] }
            }
            values = ordered
            selected = min(count - 1, max(0, home + Int((travel.x / itemWidth).rounded())))
        } else {
            values = [secondary ? key.secondary ?? key.letter : key.letter]
            selected = 0
        }
        legends = values.map { key.isRomaji && $0 == "-" ? "ー" : $0 }
        if !isMenu, let field = key.fieldLegend { legends = [field] }
        titles = values.map { RomajiKeyLegend.title($0, alphabetic: key.isRomaji) }
        badges = isMenu ? values.map { RomajiKeyLegend.badge(for: $0, base: key.letter) } : []
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        if superview !== window { window.addSubview(self) }
        let portrait = window.screen.bounds.height > window.screen.bounds.width
        updateBackdrop(in: window, menu: isMenu, overToolbar: topRow && portrait)
        setNeedsDisplay()
        return isMenu ? values[selected] : nil
    }

    override func removeFromSuperview() {
        backdrop.removeFromSuperview()
        topMaterial?.view.removeFromSuperview()
        toolbarOcclusion.update(nil)
        super.removeFromSuperview()
    }

    private func updateBackdrop(in window: UIWindow, menu: Bool, overToolbar: Bool) {
        materialHeight = 0
        let path = menu ? UIBezierPath(roundedRect: bounds, cornerRadius: 10) : keyOutline()
        if overToolbar && appearance == .modernPhone && traitCollection.userInterfaceStyle == .dark {
            materialHeight = menu ? bounds.height : cap.minY
            let material = RomajiPreviewMaterial(outline: Path(path.cgPath), menu: menu)
            if let topMaterial { topMaterial.rootView = material } else {
                topMaterial = UIHostingController(rootView: material)
            }
            if let view = topMaterial?.view {
                view.backgroundColor = .clear
                view.isUserInteractionEnabled = false
                view.clipsToBounds = true
                view.frame = CGRect(origin: frame.origin, size: CGSize(width: bounds.width, height: materialHeight))
                if view.superview !== window { window.insertSubview(view, belowSubview: self) }
            }
            var transform = CGAffineTransform(translationX: frame.minX, y: frame.minY)
            toolbarOcclusion.update(path.cgPath.copy(using: &transform))
        } else {
            topMaterial?.view.removeFromSuperview()
            toolbarOcclusion.update(nil)
        }
        guard appearance == .modernPhone, traitCollection.userInterfaceStyle == .dark, materialHeight < bounds.height else {
            backdrop.removeFromSuperview()
            return
        }
        let blurFrame = CGRect(x: frame.minX, y: frame.minY + materialHeight, width: bounds.width,
                               height: bounds.height - materialHeight)
        var transform = CGAffineTransform(translationX: 0, y: -materialHeight)
        backdrop.show(frame: blurFrame, outline: path.cgPath.copy(using: &transform), below: self, in: window)
    }

    override func draw(_ rect: CGRect) {
        guard !titles.isEmpty, let context = UIGraphicsGetCurrentContext() else { return }
        let dark = traitCollection.userInterfaceStyle == .dark
        let menu = titles.count > 1
        let path = menu ? UIBezierPath(roundedRect: bounds, cornerRadius: 10) : keyOutline()
        if appearance == .classicPhone {
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: 1), blur: 2, color: UIColor.black.withAlphaComponent(0.36).cgColor)
            (dark ? UIColor.darkGray : UIColor.white).setFill()
            path.fill()
            context.restoreGState()
        }
        context.saveGState()
        path.addClip()
        if dark && appearance == .modernPhone {
            context.clip(to: CGRect(x: 0, y: materialHeight, width: bounds.width, height: bounds.height - materialHeight))
            UIColor.black.withAlphaComponent(0.134).setFill()
            path.fill()
            if materialHeight > 0, !menu {
                // The stock top-row stem brightens gradually where it meets the cap.
                let colors = [0.12, 0.04, 0.015, 0.01].map { UIColor(white: 0, alpha: $0).cgColor }
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(),
                                             colors: colors as CFArray, locations: [0, 0.4, 0.62, 1]) {
                    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: materialHeight),
                                               end: CGPoint(x: 0, y: bounds.maxY), options: [])
                }
            }
        } else if dark {
            let colors = [UIColor(white: 0.40, alpha: 1).cgColor, UIColor(white: 0.43, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors as CFArray, locations: nil) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: bounds.height), options: [])
            }
        } else {
            UIColor.white.setFill()
            path.fill()
        }
        context.restoreGState()
        if menu {
            for index in titles.indices {
                let column = domainMenu && index == 5 ? 2 : index
                let height = domainMenu ? (bounds.height - 40) / 2 : bounds.height - 22 + 2 * menuVerticalInsetReduction
                let y = domainMenu ? (index < 5 ? bounds.height - height - 10 : 12) : 12 - menuVerticalInsetReduction
                let cell = CGRect(x: 10 + menuContentOffsetX + CGFloat(column) * menuCellWidth, y: y,
                                  width: menuCellWidth, height: height)
                if index == selected {
                    UIColor.systemBlue.setFill()
                    UIBezierPath(roundedRect: cell, cornerRadius: 10).fill()
                }
                drawLegend(index, role: .option, center: CGPoint(x: cell.midX, y: cell.midY),
                           size: domainMenu ? 17 : 22, color: index == selected ? .white : .label)
                if let badge = badges[index] {
                    drawText(badge, center: CGPoint(x: cell.maxX - 7, y: cell.minY + 6),
                             size: 10, color: index == selected ? .white : .secondaryLabel)
                }
            }
        } else {
            drawLegend(0, role: previewRole, center: CGPoint(x: head.midX, y: previewTextY),
                       size: titles[0].count > 1 ? 24 : 36, color: .label)
        }
    }

    private func drawLegend(_ index: Int, role: RomajiLegendArt.Role, center: CGPoint, size: CGFloat, color: UIColor) {
        if appearance == .modernPhone, traitCollection.legibilityWeight != .bold,
           let glyph = RomajiLegendArt.get(role, legends[index]) {
            glyph.draw(center: center, color: color, scale: contentScaleFactor)
        } else {
            drawText(titles[index], center: center, size: size, color: color)
        }
    }

    private func drawText(_ text: String, center: CGPoint, size: CGFloat, color: UIColor) {
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size), .foregroundColor: color]
        let string = text as NSString
        let size = string.size(withAttributes: attributes)
        string.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), withAttributes: attributes)
    }

    private func keyOutline() -> UIBezierPath {
        let p = UIBezierPath()
        let w = head.width, shoulder = head.maxY, l = cap.minX, r = cap.maxX, b = cap.maxY
        let radius = min(12, head.height / 2)
        p.move(to: CGPoint(x: radius, y: 0))
        p.addLine(to: CGPoint(x: w - radius, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: radius), controlPoint: CGPoint(x: w, y: 0))
        p.addLine(to: CGPoint(x: w, y: shoulder - 2))
        p.addCurve(to: CGPoint(x: r, y: cap.minY + 6),
                   controlPoint1: CGPoint(x: w, y: shoulder + 6), controlPoint2: CGPoint(x: r, y: cap.minY - 3))
        p.addLine(to: CGPoint(x: r, y: b - 8))
        p.addQuadCurve(to: CGPoint(x: r - 8, y: b), controlPoint: CGPoint(x: r, y: b))
        p.addLine(to: CGPoint(x: l + 8, y: b))
        p.addQuadCurve(to: CGPoint(x: l, y: b - 8), controlPoint: CGPoint(x: l, y: b))
        p.addLine(to: CGPoint(x: l, y: cap.minY + 6))
        p.addCurve(to: CGPoint(x: 0, y: shoulder - 2),
                   controlPoint1: CGPoint(x: l, y: cap.minY - 3), controlPoint2: CGPoint(x: 0, y: shoulder + 6))
        p.addLine(to: CGPoint(x: 0, y: radius))
        p.addQuadCurve(to: CGPoint(x: radius, y: 0), controlPoint: .zero)
        p.close()
        return p
    }
}

enum RomajiKeyLegend {
    // Key faces show primes while the actions carry quote characters.
    static func title(_ value: String, alphabetic: Bool) -> String {
        switch value {
        case "-" where alphabetic: "–"
        case "！": "!"
        case "？": "?"
        case "\"": "″"
        case "'": "′"
        default: value
        }
    }

    // Crowded digit menus distribute the circled forms to both sides of the touched digit.
    static func digitMenuOrder(_ digit: Int, home: Int) -> [Int]? {
        switch (digit, home) {
        case (3, 1): [2, 0, 1, 4, 3, 6, 5, 8, 7]
        case (4, 2): [4, 2, 0, 1, 3, 6, 5, 8, 7]
        case (5, 3): [6, 4, 2, 0, 1, 3, 5, 8, 7]
        case (6, 5): [8, 6, 4, 2, 1, 0, 3, 5, 7]
        case (7, 6): [8, 6, 4, 3, 2, 1, 0, 5, 7]
        case (8, 7): [8, 7, 6, 4, 3, 2, 1, 0, 5]
        default: nil
        }
    }

    static func badge(for value: String, base: String) -> String? {
        guard value != base, Int(base) == nil else { return nil }
        if value == base.applyingTransform(.fullwidthToHalfwidth, reverse: true) { return "全" }
        if value == base.applyingTransform(.fullwidthToHalfwidth, reverse: false) { return "半" }
        return nil
    }

    static func choices(for value: String, alphabetic: Bool) -> [String] {
        if let digit = Int(value), (1...9).contains(digit) {
            let kanji = Array("一二三四五六七八九")[digit - 1]
            let alternates = [0xFF10, 0x245F, 0x2473, 0x2487, 0x2775].compactMap { UnicodeScalar($0 + digit).map(String.init) }
            return [value] + alternates + [String(kanji), String(UnicodeScalar(0x327F + digit)!), String(UnicodeScalar(0x321F + digit)!)]
        }
        switch value {
        case ".jp": return [".org", ".com", ".jp", ".co.jp", ".net", ".edu"]
        case "0": return ["0", "０", "⓪", "°"]
        case "-" where alphabetic: return [value]
        case "-": return ["-", "—", "－", "–", "•"]
        case "/": return ["/", "／", "\\"]
        case "「": return ["「", "『", "【", "《", "〔"]
        case "」": return ["」", "』", "】", "》", "〕"]
        case "¥": return ["¥", "￥", "$", "€", "£", "₩", "₽", "＄"]
        case "&": return ["&", "＆", "§"]
        case "%": return ["%", "％", "‰"]
        case "=": return ["=", "＝", "≠", "≈"]
        case "\"": return ["\"", "＂", "“", "”", "„", "»", "«"]
        case "'": return ["'", "＇", "‘", "’", "`"]
        case ".": return [".", "…"]
        case "？": return ["？", "?"]
        case "！": return ["！", "!"]
        case "。", "、", ",", "・", "^_^", "$", "€": return [value]
        default:
            guard value.unicodeScalars.count == 1, let scalar = value.unicodeScalars.first,
                  (0x21...0x7E).contains(scalar.value),
                  let wide = UnicodeScalar(scalar.value + 0xFEE0) else { return [value] }
            return [value, String(wide)]
        }
    }
}
