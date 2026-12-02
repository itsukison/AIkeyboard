import ChinesePinyin
import JapaneseKeyboardUI
import KeyboardKit
import SwiftUI

enum PinyinKey {
    case letter(Character), candidate(String, Int), literal(String), backspace, space, enter, globe, faces, emoji
}

struct PinyinKeyboardView: View {
    @ObservedObject var session: PinyinSession
    @ObservedObject var ai: AIKeyboardController
    let toolbar: (AnyView) -> AIKeyboardToolbarView
    let feedback: () -> Void
    let selectFeedback: () -> Void
    let needsGlobe: Bool
    let emojiEnabled: Bool
    let returnType: UIReturnKeyType
    let precedingCharacter: () -> Character?
    let press: (PinyinKey) -> Void
    @State private var expanded = false
    @State private var headerCount = 0
    @State private var showingEmoji = false
    @State private var showingFaces = false
    @State private var lastCharacter: Character?
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var compact: Bool { verticalSizeClass == .compact }
    private var rowHeight: CGFloat {
        if #available(iOS 26, *), compact { return 35.25 }
        return compact ? 40 : 54
    }

    private var showingPunctuation: Bool {
        guard !showingFaces, session.preedit.isEmpty, let c = lastCharacter else { return false }
        return !c.isWhitespace && !"。！？，；".contains(c)
    }

    private var stripItems: [String] {
        if showingFaces { return ["^_^", "＾＾", "＾_＾", "＾-＾", "^-^", "(^^)", "(^_^)"] }
        if !session.preedit.isEmpty { return session.candidates }
        if showingPunctuation {
            return ["，","。","？","！","、","……"]
        }
        return ["我","你","在","这","不","是","一","好","他","那","有","今天","就","也","但"]
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar(AnyView(candidateStrip))
            ZStack(alignment: .top) {
                PinyinKeyplane(compact: compact, needsGlobe: needsGlobe, emojiEnabled: emojiEnabled,
                               composing: !session.preedit.isEmpty, returnType: returnType,
                               feedback: feedback, press: handle)
                    .disabled(ai.isActive && !isOverflow || expanded || showingEmoji)
                    .opacity(expanded || showingEmoji ? 0 : 1)
                    .accessibilityHidden(expanded || showingEmoji)
                if showingEmoji {
                    EmojiKeyboard(didPressBackspace: { handle(.backspace) }, didPressChangeKeyboard: { showingEmoji = false },
                                  didSelectEmoji: { handle(.literal($0.char)) })
                } else if expanded && !ai.isActive {
                    GeometryReader { geometry in
                        let items = stripItems
                        ScrollView {
                            VStack(spacing: 0) {
                                ForEach(candidateRows(items, width: geometry.size.width), id: \.lowerBound) { row in
                                    HStack(spacing: 0) {
                                        ForEach(row, id: \.self) { index in
                                            candidateButton(items[index], at: index)
                                                .frame(minWidth: min(geometry.size.width, itemWidth(items[index], minimum: 55)),
                                                       maxWidth: .infinity)
                                        }
                                    }
                                    .frame(height: 44)
                                    Divider()
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: 4 * rowHeight)
        }
        .overlay {
            AIResultOverlayView(aiController: ai, onTriggerHaptic: feedback, onSelectionHaptic: selectFeedback)
        }
        .onAppear { lastCharacter = precedingCharacter() }
        .onChange(of: session.preedit) { if $0.isEmpty { expanded = false; lastCharacter = precedingCharacter() } }
        .onChange(of: ai.isActive) { if $0 { expanded = false; showingFaces = false; showingEmoji = false } }
    }

    private func handle(_ key: PinyinKey) {
        if case .emoji = key { showingEmoji = true; return }
        if case .faces = key { showingFaces = true; return }
        if showingFaces {
            showingFaces = false
            switch key {
            case .space, .enter: press(.literal("^_^")); lastCharacter = precedingCharacter(); return
            default: break
            }
        }
        press(key)
        if session.preedit.isEmpty { lastCharacter = precedingCharacter() }
    }

    private var isOverflow: Bool {
        if case .overflow = ai.state { return true }
        return false
    }

    private var candidateStrip: some View {
        let items = stripItems
        return GeometryReader { geometry in
            HStack(spacing: 0) {
                ScrollViewReader { scroll in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(0..<(expanded ? min(headerCount, items.count) : items.count), id: \.self) { index in
                                candidateButton(items[index], at: index)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .clipped()
                    .onChange(of: session.preedit) { _ in scroll.scrollTo(0, anchor: .leading) }
                    .onChange(of: expanded) { if $0 { scroll.scrollTo(0, anchor: .leading) } }
                }
                if !session.isAvailable {
                    Text("拼音词库不可用").font(.caption)
                } else if stripItems.count > 1 && !showingPunctuation && !showingEmoji {
                    Divider().frame(height: 34)
                    PinyinExpandButton(expanded: expanded) {
                        selectFeedback()
                        if !expanded {
                            if !session.preedit.isEmpty { session.expandCandidates() }
                            var width: CGFloat = 0
                            headerCount = stripItems.prefix { item in
                                width += itemWidth(item, minimum: 38)
                                return width <= geometry.size.width - 39
                            }.count
                        }
                        expanded.toggle()
                    }
                    .frame(width: 38, height: 40)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.primary)
    }

    private func itemWidth(_ text: String, minimum: CGFloat) -> CGFloat {
        max(minimum, ceil((text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 20)]).width) + 12)
    }

    private func candidateRows(_ items: [String], width: CGFloat) -> [Range<Int>] {
        var start = min(headerCount, items.count)
        var used: CGFloat = 0
        var rows: [Range<Int>] = []
        for index in start..<items.count {
            let next = itemWidth(items[index], minimum: 55)
            if index > start && used + next > width {
                rows.append(start..<index)
                start = index
                used = 0
            }
            used += next
        }
        if start < items.count { rows.append(start..<items.count) }
        return rows
    }

    private func candidateButton(_ text: String, at index: Int) -> some View {
        let selected = index == 0 && (!session.preedit.isEmpty || showingFaces)
        return Button {
            selectFeedback()
            if !session.preedit.isEmpty && !showingFaces { press(.candidate(text, index)) }
            else { press(.literal(text)) }
            showingFaces = false
            lastCharacter = precedingCharacter()
            expanded = false
        } label: {
            Text(text)
                .font(.system(size: 20))
                .lineLimit(1)
                .padding(.horizontal, 6)
                .frame(minWidth: 38, minHeight: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(PinyinCandidateStyle(selected: selected))
        .accessibilityIdentifier("pinyin.candidate.\(index)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .id(index)
    }
}

private struct PinyinCandidateStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(selected || configuration.isPressed ? KeyboardPalette.pillBackground : .clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .transaction {
                $0.animation = nil
                $0.disablesAnimations = true
            }
    }
}

// Use a UIKit hit target for the fixed control beside the candidate scroll view.
private struct PinyinExpandButton: UIViewRepresentable {
    let expanded: Bool
    let toggle: () -> Void

    final class Coordinator {
        var toggle: () -> Void
        init(_ toggle: @escaping () -> Void) { self.toggle = toggle }
        @objc func tapped() { toggle() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(toggle) }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.tintColor = .label
        button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.toggle = toggle
        let configuration = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        button.setImage(UIImage(systemName: expanded ? "chevron.up" : "chevron.down",
                                withConfiguration: configuration), for: .normal)
        button.accessibilityLabel = expanded ? "收起候选词" : "展开候选词"
    }
}
