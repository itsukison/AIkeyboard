import ChinesePinyin
import JapaneseKeyboardUI
import SwiftUI

enum PinyinKey {
    case letter(Character), candidate(String, Int), literal(String), backspace, space, enter, globe
}

struct PinyinKeyboardView: View {
    @ObservedObject var session: PinyinSession
    @ObservedObject var ai: AIKeyboardController
    let toolbar: (AnyView) -> AIKeyboardToolbarView
    let feedback: () -> Void
    let selectFeedback: () -> Void
    let needsGlobe: Bool
    let press: (PinyinKey) -> Void
    @State private var numbers = false
    @State private var shifted = false
    @State private var expanded = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var rowHeight: CGFloat { verticalSizeClass == .compact ? 40 : 54 }

    var body: some View {
        VStack(spacing: 0) {
            toolbar(AnyView(candidateStrip))
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    ForEach(numbers ? ["1234567890", "@#￥%&*-+(", ")？！：；、"] : ["qwertyuiop", "asdfghjkl", "zxcvbnm"], id: \.self) { row in
                        GeometryReader { geometry in
                            HStack(spacing: 0) {
                                if row == "zxcvbnm" {
                                    key("大写", width: geometry.size.width * 0.15) { shifted.toggle() }
                                }
                                ForEach(Array(row), id: \.self) { character in
                                    let value = shifted ? Character(character.uppercased()) : character
                                    key(String(value), width: geometry.size.width / 10, letter: !numbers) {
                                        shifted = false
                                        press(numbers ? .literal(String(value)) : .letter(value))
                                    }
                                }
                                if row == "zxcvbnm" || row == ")？！：；、" {
                                    key("⌫", width: geometry.size.width * 0.15, repeats: true) { press(.backspace) }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    HStack(spacing: 0) {
                        key(numbers ? "拼音" : "123") { shifted = false; numbers.toggle() }
                        if needsGlobe { key("🌐") { press(.globe) } }
                        if session.preedit.isEmpty { key("，") { press(.literal("，")) } }
                        if !numbers && !session.preedit.isEmpty { key("分词") { press(.letter("'")) } }
                        key(session.preedit.isEmpty ? "空格" : "选定", letter: true) { press(.space) }.accessibilityIdentifier("pinyin.space").frame(maxWidth: .infinity)
                            .layoutPriority(1)
                        if session.preedit.isEmpty { key("。") { press(.literal("。")) } }
                        key(session.preedit.isEmpty ? "换行" : "确认") { press(.enter) }
                    }
                    .frame(height: rowHeight)
                }
                .disabled(ai.isActive && !isOverflow)
                if expanded && !session.candidates.isEmpty && !ai.isActive {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72))]) {
                            candidateButtons
                        }
                    }
                    .background(KeyboardPalette.surface)
                }
            }
        }
        .frame(height: KeyboardChromeMetrics.toolbarHeight + 4 * rowHeight)
        .overlay {
            AIResultOverlayView(aiController: ai, onTriggerHaptic: feedback, onSelectionHaptic: selectFeedback)
        }
        .background(KeyboardPalette.surface)
        .onChange(of: session.preedit) { if $0.isEmpty { expanded = false } }
        .onChange(of: ai.isActive) { if $0 { expanded = false } }
    }

    private var isOverflow: Bool {
        if case .overflow = ai.state { return true }
        return false
    }

    private var candidateStrip: some View {
        HStack(spacing: 2) {
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) { candidateButtons }
                }
                .onChange(of: session.preedit) { _ in scroll.scrollTo(0, anchor: .leading) }
            }
            if !session.isAvailable {
                Text("拼音词库不可用").font(.caption)
            } else if session.candidates.count > 1 {
                Button {
                    expanded.toggle()
                    if expanded { session.expandCandidates() }
                } label: {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .frame(width: 32, height: 40)
                }
                .accessibilityLabel(expanded ? "收起候选词" : "展开候选词")
            }
        }
        .foregroundStyle(.primary)
    }

    private var candidateButtons: some View {
        ForEach(Array(session.candidates.enumerated()), id: \.offset) { index, text in
            Button {
                selectFeedback()
                press(.candidate(text, index))
                expanded = false
            } label: {
                Text(text)
                    .font(.system(size: 19, weight: index == 0 ? .semibold : .regular))
                    .padding(.horizontal, 7)
                    .frame(minHeight: 36)
                    .background(index == 0 ? KeyboardPalette.pillBackground : .clear, in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(index == 0 ? .isSelected : [])
            .id(index)
        }
    }

    private func key(_ label: String, width: CGFloat? = nil, letter: Bool = false, repeats: Bool = false,
                     action: @escaping () -> Void) -> some View {
        let fill = letter ? KeyboardPalette.cardBackground : Color(uiColor: .systemGray3)
        return Button(action: action) {
            Group {
                switch label {
                case "大写": Image(systemName: shifted ? "shift.fill" : "shift").font(.system(size: 20))
                case "⌫": Image(systemName: "delete.left").font(.system(size: 20))
                case "🌐": Image(systemName: "globe").font(.system(size: 20))
                case "换行", "确认": Image(systemName: "return").font(.system(size: 19))
                case "选定": Text(label).font(.body)
                case "空格":
                    Text("拼音")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 6)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                default: Text(label)
                }
            }
                .font(.system(size: label.count == 1 && letter ? 23 : 16))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(fill, in: RoundedRectangle(cornerRadius: 5))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.28), radius: 0, y: 1)
                .padding(.horizontal, 2.5)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(PinyinPressStyle(repeating: repeats, feedback: feedback))
        .frame(width: width ?? ((label == "空格" || label == "选定") ? nil : (label == "换行" || label == "确认") ? 56 : 41))
        .accessibilityLabel(label == "⌫" ? "删除" : label == "🌐" ? "下一个键盘" : label)
    }
}

private struct PinyinPressStyle: PrimitiveButtonStyle {
    let repeating: Bool
    let feedback: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        PressSurface(configuration: configuration, repeating: repeating, feedback: feedback)
    }

    private struct PressSurface: View {
        let configuration: PrimitiveButtonStyle.Configuration
        let repeating: Bool
        let feedback: () -> Void
        @GestureState private var down = false

        var body: some View {
            configuration.label
                .opacity(down ? 0.65 : 1)
                .gesture(DragGesture(minimumDistance: 0).updating($down) { _, state, _ in
                    if !state {
                        feedback()
                        configuration.trigger()
                    }
                    state = true
                })
                .task(id: down) {
                    guard repeating, down else { return }
                    do {
                        try await Task.sleep(nanoseconds: 400_000_000)
                        while !Task.isCancelled {
                            configuration.trigger()
                            try await Task.sleep(nanoseconds: 85_000_000)
                        }
                    } catch { return }
                }
                .accessibilityAction { configuration.trigger() }
        }
    }
}
