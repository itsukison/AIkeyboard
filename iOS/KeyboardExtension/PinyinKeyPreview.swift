import UIKit

/// Drawn in the extension window so a top-row press can cover the candidate strip.
final class PinyinKeyPreview: UIView {
    private let bubble = CAShapeLayer()
    private let label = UILabel()
    private let menu = UIStackView()
    private var cap = CGRect.zero
    private var head = CGRect.zero
    private var value = ""
    private var options: [String] = []
    private var primarySelection = 0
    private var selection = 0
    var hasChoices: Bool { !options.isEmpty }
    var selectedChoice: String? { hasChoices ? options[selection] : nil }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        layer.addSublayer(bubble)
        label.textAlignment = .center
        menu.distribution = .fillEqually
        addSubview(label)
        addSubview(menu)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ value: String, from key: CGRect, in window: UIWindow, fill: UIColor, compact: Bool) {
        dismiss()
        self.value = value
        frame = window.bounds
        window.addSubview(self)
        cap = convert(key, from: window)
        let width = max(cap.width, min(64, cap.width + 24))
        let height: CGFloat = compact ? 39 : 50
        let left = min(max(cap.midX - width / 2, 6), bounds.width - width - 6)
        head = CGRect(x: left, y: max(bounds.minY, cap.minY - height - 16), width: width, height: height)
        let path = UIBezierPath(roundedRect: head, cornerRadius: 11)
        let neck = UIBezierPath()
        let y = head.maxY - 10
        neck.move(to: CGPoint(x: head.minX, y: y))
        neck.addQuadCurve(to: CGPoint(x: (head.minX + cap.minX) / 2, y: y + 12),
                          controlPoint: CGPoint(x: head.minX, y: y + 8))
        neck.addQuadCurve(to: CGPoint(x: cap.minX, y: cap.minY + 6),
                          controlPoint: CGPoint(x: cap.minX, y: cap.minY - 2))
        neck.addLine(to: CGPoint(x: cap.minX, y: cap.maxY - 8))
        neck.addLine(to: CGPoint(x: cap.maxX, y: cap.maxY - 8))
        neck.addLine(to: CGPoint(x: cap.maxX, y: cap.minY + 6))
        neck.addQuadCurve(to: CGPoint(x: (head.maxX + cap.maxX) / 2, y: y + 12),
                          controlPoint: CGPoint(x: cap.maxX, y: cap.minY - 2))
        neck.addQuadCurve(to: CGPoint(x: head.maxX, y: y), controlPoint: CGPoint(x: head.maxX, y: y + 8))
        neck.close()
        // Match the winding of the rounded rectangles where the three pieces overlap.
        path.append(neck.reversing())
        path.append(UIBezierPath(roundedRect: cap, cornerRadius: 8))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bubble.path = path.cgPath
        bubble.fillColor = fill.cgColor
        CATransaction.commit()
        label.isHidden = false
        label.font = UIFont(name: "PingFangSC-Regular", size: compact ? 28 : 35)
        label.text = value
        label.textColor = .label
        label.frame = head.offsetBy(dx: 0, dy: 5)
    }

    func showChoices(_ choices: [String]) {
        guard superview != nil, !choices.isEmpty else { return }
        options = choices
        let cell = min(38, (bounds.width - 28) / CGFloat(choices.count))
        let width = cell * CGFloat(choices.count) + 20
        let opensLeft = cap.midX + width - cell / 2 > bounds.maxX - 4
        if !Self.fixedOrder.contains(value), opensLeft { options.reverse() }
        let primary = options.firstIndex(of: value) ?? (opensLeft ? options.count - 1 : 0)
        primarySelection = primary
        let x = min(max(4, cap.midX - cell * (CGFloat(primary) + 0.5) - 10), bounds.width - width - 4)
        let bar = CGRect(x: x, y: max(0, cap.minY - 72), width: width, height: min(68, cap.minY - max(0, cap.minY - 72)))
        label.isHidden = true
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bubble.path = UIBezierPath(roundedRect: bar, cornerRadius: 11).cgPath
        CATransaction.commit()
        menu.frame = bar.insetBy(dx: 10, dy: 10)
        for choice in options {
            let item = UILabel()
            item.text = choice
            item.font = .systemFont(ofSize: 20)
            item.textAlignment = .center
            item.layer.cornerRadius = 8
            item.clipsToBounds = true
            if choice != value, choice.folding(options: .widthInsensitive, locale: nil) == value.folding(options: .widthInsensitive, locale: nil) {
                let widthHint = UILabel()
                widthHint.text = choice.unicodeScalars.first.map { (0xFF01...0xFFEF).contains($0.value) } == true ? "全" : "半"
                widthHint.textColor = .tertiaryLabel
                widthHint.font = .systemFont(ofSize: 10)
                widthHint.frame = CGRect(x: cell - 13, y: 0, width: 12, height: 13)
                item.addSubview(widthHint)
            }
            menu.addArrangedSubview(item)
        }
        updateSelection(primary)
    }

    func select(at point: CGPoint) {
        guard hasChoices, menu.bounds.width > 0 else { return }
        let index = Int(floor((point.x - menu.frame.minX) / menu.bounds.width * CGFloat(options.count)))
        updateSelection(abs(point.x - cap.midX) <= 8 && point.y >= cap.minY ? primarySelection : index)
    }

    private func updateSelection(_ index: Int) {
        selection = min(max(0, index), options.count - 1)
        for (i, view) in menu.arrangedSubviews.enumerated() {
            guard let item = view as? UILabel else { continue }
            item.textColor = i == selection ? .white : .label
            item.backgroundColor = i == selection ? .systemBlue : .clear
        }
    }

    func dismiss() {
        removeFromSuperview()
        options = []
        for item in menu.arrangedSubviews { item.removeFromSuperview() }
    }

    private static let fixedOrder = Set("0123456789aeiouv¥".map(String.init))
    static let alternates: [String: [String]] = [
        "a": ["ā","á","ǎ","à"], "e": ["ē","é","ě","è"], "i": ["ī","í","ǐ","ì"],
        "o": ["ō","ó","ǒ","ò"], "u": ["ū","ú","ǔ","ù"], "v": ["ü","ǖ","ǘ","ǚ","ǜ"],
        "1": ["1","一","壹","１","①","⑴","⒈","❶","㊀","㈠"],
        "2": ["贰","2","二","２","②","⑵","⒉","❷","㊁","㈡"],
        "3": ["③","叁","3","三","３","⑶","⒊","❸","㊂","㈢"],
        "4": ["⒋","④","肆","4","四","４","⑷","❹","㊃","㈣"],
        "5": ["㊄","⒌","⑤","伍","5","五","５","⑸","❺","㈤"],
        "6": ["㊅","⒍","⑥","陆","六","6","６","⑹","❻","㈥"],
        "7": ["㈦","㊆","⒎","⑦","柒","七","7","７","⑺","❼"],
        "8": ["㈧","㊇","❽","⒏","⑧","捌","八","8","８","⑻"],
        "9": ["㈨","㊈","❾","⒐","⑼","⑨","玖","九","9","９"],
        "0": ["。","⓪","零","０","0"],
        "-": ["-","—","－","–","•"], "/": ["/","／","\\"],
        "：": ["：",":"], "；": ["；",";"], "（": ["（","("], "）": ["）",")"],
        "¥": ["₽","₩","£","€","$","￥","¥","＄"], "@": ["@","＠"],
        "“": ["“","＂","\"","「","『"], "”": ["”","＂","\"","」","』"],
        "。": ["。","……","…"], "，": ["，",","], "？": ["？","?"], "！": ["！","!"],
        ".": [".","．","..."], "【": ["【","［","[","〔"], "】": ["】","］","]","〕"],
        "｛": ["｛","{"], "｝": ["｝","}"],
        "#": ["#","＃"], "%": ["%","％","‰"], "^": ["^","＾"], "*": ["*","＊"],
        "+": ["+","＋"], "=": ["=","＝","≠","≈"], "_": ["_","＿"],
        "\\": ["\\","＼"], "｜": ["｜","|"], "～": ["～","~"],
        "《": ["《","〈","<","＜"], "》": ["》","〉",">","＞"],
        "&": ["&","＆","§"], "·": ["·","•","°"], "…": ["…","⋯"],
        "'": ["'","＇","’","‘","`"]
    ]
}
