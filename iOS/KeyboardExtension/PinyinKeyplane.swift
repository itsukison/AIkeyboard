import CoreText
import SwiftUI
import UIKit

struct PinyinKeyplane: UIViewRepresentable {
    let compact: Bool
    let needsGlobe: Bool
    let emojiEnabled: Bool
    let composing: Bool
    let returnType: UIReturnKeyType
    let feedback: () -> Void
    let press: (PinyinKey) -> Void

    func makeUIView(context: Context) -> PinyinKeys { PinyinKeys() }

    func updateUIView(_ view: PinyinKeys, context: Context) {
        view.press = press
        view.feedback = feedback
        view.isUserInteractionEnabled = context.environment.isEnabled
        view.accessibilityElementsHidden = !context.environment.isEnabled
        if !context.environment.isEnabled { view.cancelPress() }
        view.configure(compact: compact, globe: needsGlobe, emojiEnabled: emojiEnabled, composing: composing, returnType: returnType)
    }

    static func dismantleUIView(_ view: PinyinKeys, coordinator: ()) { view.cancelPress() }
}

private enum PinyinCap: Equatable {
    case character(String), shift, delete, page, more, space, enter, globe, emoji

    var isCharacter: Bool {
        if case .character = self { return true }
        return false
    }
}

final class PinyinKeys: UIView {
    private enum Page { case letters, numbers, symbols }
    private var page = Page.letters
    private var shifted = false
    private var locked = false
    private var lastShift: TimeInterval = 0
    private var compact = false
    private var globe = false
    private var emojiEnabled = false
    private var composing = false
    private var returnType = UIReturnKeyType.default
    private var caps: [PinyinCap] = []
    private var buttons: [PinyinKeyButton] = []
    private var slots: [CGRect] = []
    private weak var owner: UITouch?
    private var held: Int?
    private var holdTask: Task<Void, Never>?
    private var repeated = false
    private let preview = PinyinKeyPreview()
    var press: (PinyinKey) -> Void = { _ in }
    var feedback: () -> Void = {}
    private var modern: Bool { if #available(iOS 26, *) { return true }; return false }
    private var dark: Bool { traitCollection.userInterfaceStyle == .dark }
    private var capColor: UIColor { dark ? UIColor(white: modern ? 61/255 : 0.42, alpha: 1) : .white }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isOpaque = false
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previous) { refreshButtons() }
    }

    required init?(coder: NSCoder) { nil }

    func configure(compact: Bool, globe: Bool, emojiEnabled: Bool, composing: Bool, returnType: UIReturnKeyType) {
        let changed = buttons.isEmpty || self.compact != compact || self.globe != globe || self.emojiEnabled != emojiEnabled ||
            self.composing != composing || self.returnType != returnType
        self.compact = compact
        self.globe = globe
        self.emojiEnabled = emojiEnabled
        self.composing = composing
        self.returnType = returnType
        if changed { setNeedsLayout() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset: CGFloat = modern ? (compact ? 1 : 3.67) : 0
        let width = bounds.width - 2 * inset
        let unit = width / 10
        let row = bounds.height / 4
        guard row > 0, unit > 0 else { return }
        var next: [PinyinCap] = []
        var frames: [CGRect] = []
        func add(_ cap: PinyinCap, _ x: CGFloat, _ y: Int, _ units: CGFloat = 1) {
            next.append(cap)
            frames.append(CGRect(x: inset + unit * x, y: row * CGFloat(y), width: unit * units, height: row))
        }
        func characters(_ text: String, _ x: CGFloat, _ y: Int, _ units: CGFloat = 1) {
            for (i, ch) in text.enumerated() { add(.character(String(ch)), x + CGFloat(i) * units, y, units) }
        }
        switch page {
        case .letters:
            characters(shifted ? "QWERTYUIOP" : "qwertyuiop", 0, 0)
            characters(shifted ? "ASDFGHJKL" : "asdfghjkl", 0.5, 1)
            add(.shift, 0, 2, 1.3)
            characters(shifted ? "ZXCVBNM" : "zxcvbnm", 1.5, 2)
        case .numbers, .symbols:
            let numbers = page == .numbers
            characters(numbers ? "1234567890" : "【】｛｝#%^*+=", 0, 0)
            characters(numbers ? "-/：；（）¥@“”" : "_—\\｜～《》$&·", 0, 1)
            add(.more, 0, 2, 1.3)
            let punctuation = numbers ? ["。","，","、","？","！","."] : ["…","，","^_^","？","！","'"]
            for (i, mark) in punctuation.enumerated() { add(.character(mark), 1.4 + CGFloat(i) * 1.2, 2, 1.2) }
        }
        add(.delete, 8.7, 2, 1.3)
        let side: CGFloat = compact ? 2 : 2.5
        add(.page, 0, 3, globe || emojiEnabled ? side / 2 : side)
        if globe || emojiEnabled { add(globe ? .globe : .emoji, side / 2, 3, side / 2) }
        add(.space, side, 3, 10 - 2 * side)
        add(.enter, 10 - side, 3, side)
        if next != caps {
            caps = next
            while buttons.count < caps.count {
                let index = buttons.count
                let button = PinyinKeyButton(type: .custom)
                button.addAction(UIAction { [weak self] _ in self?.activate(index) }, for: .touchUpInside)
                addSubview(button)
                buttons.append(button)
            }
            for (i, button) in buttons.enumerated() { button.isHidden = i >= caps.count }
        }
        slots = frames
        let scale = traitCollection.displayScale
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        for i in frames.indices {
            let box = frames[i]
            let top: CGFloat = compact ? (modern ? 4 : 6) : 8
            let bottom: CGFloat = modern ? 3 : (compact ? 2 : 4)
            let left = snap(box.minX + 3), right = snap(box.maxX - 3)
            buttons[i].frame = CGRect(x: left, y: snap(box.minY + top), width: right - left,
                                      height: snap(box.maxY - bottom) - snap(box.minY + top))
        }
        refreshButtons()
    }

    private var returnLabel: String {
        switch returnType {
        case .go: "前往"
        case .search, .google, .yahoo: "搜索"
        case .send: "发送"
        case .done: "完成"
        case .next: "下一项"
        case .join: "加入"
        case .route: "路线"
        default: "换行"
        }
    }

    private func refreshButtons() {
        for (i, cap) in caps.enumerated() { style(buttons[i], cap, down: held == i) }
    }

    private func style(_ b: PinyinKeyButton, _ cap: PinyinCap, down: Bool) {
        var text = "", icon: String?, size: CGFloat = 17
        var system = true
        switch cap {
        case .character(let value):
            text = value
            size = page == .letters && !shifted ? 24 : 22
            if value == "^_^" { size = 15 }
            system = false
        case .shift: icon = locked ? "capslock.fill" : shifted ? "shift.fill" : "shift"; text = "大写"
        case .delete: icon = down ? "delete.left.fill" : "delete.left"; text = "删除"
        case .page:
            text = page == .letters ? "123" : "拼音"
        case .more: text = page == .numbers ? "#+=" : "123"; size = 14
        case .emoji: icon = "face.smiling"; text = "表情符号"
        case .globe: icon = "globe"; text = "下一个键盘"
        case .space: text = modern ? "拼" : "空格"; size = modern ? 13 : 17; system = false
        case .enter:
            text = returnLabel
            if modern && text == "换行" { icon = "return" }
        }
        let markedSpace = cap == .space && modern
        let legacySystem = dark ? UIColor(white: 0.27, alpha: 1) : UIColor(red: 171/255, green: 177/255, blue: 186/255, alpha: 1)
        let accent = cap == .enter && returnLabel != "换行"
        var fill = system && !modern && !(cap == .shift && shifted) ? legacySystem : capColor
        if accent { fill = .systemBlue }
        if down && system { fill = .systemGray2 }
        b.backgroundColor = fill
        b.layer.cornerRadius = modern ? 7 : 5
        b.layer.cornerCurve = modern ? .continuous : .circular
        b.layer.shadowColor = UIColor.black.cgColor
        b.layer.shadowOffset = CGSize(width: 0, height: 1)
        b.layer.shadowOpacity = modern ? 0 : 0.35
        b.layer.shadowRadius = 0
        b.tintColor = accent ? .white : .label
        b.legend.setGlyph(icon == nil ? text : "", size: size, hint: markedSpace,
                   color: markedSpace ? .tertiaryLabel : b.tintColor)
        b.setImage(icon.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18.5, weight: .regular)) }, for: .normal)
        b.accessibilityIdentifier = cap == .space ? "pinyin.space" : "pinyin.key." + text
        b.accessibilityLabel = cap == .space ? (composing ? "选定" : "空格") : text
    }

    private func activate(_ index: Int) {
        guard caps.indices.contains(index) else { return }
        let oldPage = page, oldShifted = shifted, oldLocked = locked
        switch caps[index] {
        case .character(let s):
            if page == .letters {
                if let c = s.first { press(.letter(c)) }
                if !locked { shifted = false }
            } else {
                if s == "^_^" { press(.faces) }
                else if s == "'" && composing { press(.letter("'")) }
                else { press(.literal(s)) }
                if !"0123456789-/：¥.—～$…".contains(s) { page = .letters }
            }
        case .shift:
            let now = ProcessInfo.processInfo.systemUptime
            locked = shifted && !locked && now - lastShift < 0.35
            shifted = locked || !shifted
            lastShift = now
        case .delete: press(.backspace); return
        case .enter: press(.enter)
        case .space: press(.space); page = .letters
        case .emoji: press(.emoji)
        case .globe: press(.globe)
        case .page: page = page == .letters ? .numbers : .letters; shifted = false; locked = false
        case .more: page = page == .numbers ? .symbols : .numbers
        }
        if oldPage != page || oldShifted != shifted || oldLocked != locked {
            setNeedsLayout()
            layoutIfNeeded()
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, bounds.contains(point) else { return nil }
        return self
    }

    private func index(at point: CGPoint) -> Int? {
        guard bounds.insetBy(dx: -6, dy: -6).contains(point) else { return nil }
        if let i = slots.firstIndex(where: { $0.contains(point) }) { return i }
        let row = min(3, max(0, Int(point.y / (bounds.height / 4))))
        let y = (CGFloat(row) + 0.5) * bounds.height / 4
        return slots.indices.filter { slots[$0].minY < y && slots[$0].maxY > y }
            .min { abs(slots[$0].midX - point.x) < abs(slots[$1].midX - point.x) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            if owner != nil { finish() }
            owner = touch
            feedback()
            track(index(at: touch.location(in: self)))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let owner, touches.contains(owner) else { return }
        if preview.hasChoices { preview.select(at: owner.location(in: preview)) }
        else { track(index(at: owner.location(in: self))) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let owner, touches.contains(owner) else { return }
        if preview.hasChoices { preview.select(at: owner.location(in: preview)) }
        finish()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let owner, touches.contains(owner) { cancelPress() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { cancelPress() }
    }

    private func track(_ index: Int?) {
        guard held != index else { return }
        clearHighlight()
        held = index
        guard let i = index else { return }
        let cap = caps[i]
        if !cap.isCharacter { style(buttons[i], cap, down: true) }
        if case .character(let value) = cap, let window {
            let rect = buttons[i].convert(buttons[i].bounds, to: window)
            preview.show(value, from: rect, in: window, fill: capColor, compact: compact)
            if let choices = PinyinKeyPreview.alternates[value] {
                holdTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 460_000_000)
                    guard !Task.isCancelled else { return }
                    self?.preview.showChoices(choices)
                }
            }
        } else if cap == .delete {
            holdTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 400_000_000)
                while !Task.isCancelled {
                    self?.repeated = true
                    self?.press(.backspace)
                    try? await Task.sleep(nanoseconds: 85_000_000)
                }
            }
        }
    }

    private func finish() {
        let index = held, choice = preview.selectedChoice, didRepeat = repeated
        cancelPress()
        if let choice { press(.literal(choice)) }
        else if let index, !didRepeat { activate(index) }
    }

    private func clearHighlight() {
        holdTask?.cancel()
        holdTask = nil
        preview.dismiss()
        if let i = held, caps.indices.contains(i), !caps[i].isCharacter { style(buttons[i], caps[i], down: false) }
        held = nil
        repeated = false
    }

    func cancelPress() { clearHighlight(); owner = nil }
}

private final class PinyinKeyButton: UIButton {
    let legend = PinyinKeyLegend()

    override init(frame: CGRect) {
        super.init(frame: frame)
        legend.isUserInteractionEnabled = false
        legend.backgroundColor = .clear
        legend.isOpaque = false
        legend.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        legend.frame = bounds
        addSubview(legend)
    }

    required init?(coder: NSCoder) { nil }
}

private final class PinyinKeyLegend: UIView {
    private var line: CTLine?
    private var text = ""
    private var hint = false
    private var pointSize: CGFloat = 0
    private var glyphColor: UIColor?

    func setGlyph(_ text: String, size: CGFloat, hint: Bool, color: UIColor) {
        let resolved = color.resolvedColor(with: traitCollection)
        guard self.text != text || pointSize != size || self.hint != hint || glyphColor != resolved else { return }
        glyphColor = resolved
        self.text = text
        self.hint = hint
        pointSize = size
        let font = text.first?.isASCII == true ? UIFont.systemFont(ofSize: size) :
            UIFont(name: "PingFangSC-Regular", size: size) ?? .systemFont(ofSize: size)
        line = text.isEmpty ? nil : CTLineCreateWithAttributedString(NSAttributedString(
            string: text, attributes: [.font: font, .foregroundColor: resolved]
        ))
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard let line, let ctx = UIGraphicsGetCurrentContext() else { return }
        // CJK punctuation has asymmetric side bearings. Center the visible glyph
        // while preserving the baseline shared by commas, quotes and letters.
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.saveGState()
        if let metric = Self.symbolMetrics[text], ink.width > 0, ink.height > 0 {
            let sx = metric.width / ink.width, sy = metric.height / ink.height
            ctx.translateBy(x: bounds.midX - sx * ink.midX, y: bounds.midY + metric.offset + sy * ink.midY)
            ctx.scaleBy(x: sx, y: -sy)
        } else {
            let x = hint ? bounds.maxX - 6 - ink.maxX : bounds.midX - ink.midX
            let baseline = hint ? bounds.maxY - 3 + ink.minY : bounds.midY + pointSize * 0.27
            ctx.translateBy(x: x, y: baseline)
            ctx.scaleBy(x: 1, y: -1)
        }
        ctx.textMatrix = .identity
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // Optical key legends on Apple's Pinyin number and symbol pages. Width, height and
    // vertical center offset are in points, independent of the inserted string.
    private static let symbolMetrics: [String: (width: CGFloat, height: CGFloat, offset: CGFloat)] = [
        "拼音": {
            if #available(iOS 26, *) { return (35.7, 17.2, -1.3) }
            return (29.8, 14.4, 1.2)
        }(),
        "【": (6.5, 20, -1.5), "】": (6.5, 20, -1.5), "｛": (6.5, 19.5, -1), "｝": (6.5, 19.5, -1),
        "#": (15, 18, -1.5), "%": (15, 16, -1.5), "^": (7.5, 6.5, -5.5), "*": (9.5, 10, -1),
        "+": (11, 11, -1), "=": (9.5, 6, -1.5), "_": (12, 1.7, 11.5), "—": (21, 1.7, -1.5),
        "/": (7, 17, -1), "\\": (7, 17, -1), "｜": (1.7, 17, -1), "～": (16, 5.5, -1.5),
        "《": (11, 14, -1.5), "》": (11, 14, -1.5), "·": (2.5, 2.7, 0.5), "-": (7, 1.7, -1.5),
        "：": (3, 13, -0.5), "；": (3, 15, 1.5), "（": (5, 19.5, -1), "）": (5, 19.5, -1),
        "“": (7, 5.5, -6), "”": (7, 5.5, -6), "'": (3, 5.5, -6), "^_^": (17, 14, -0.5),
        "。": (7.5, 7.5, 7), "，": (3.5, 6.5, 9.5), "、": (6.5, 7, 7), "？": (9.5, 16, -2),
        "！": (2.5, 16.5, -1.5), ".": (2.7, 2.7, 8), "…": (12, 2.5, 5.5)
    ]
}
