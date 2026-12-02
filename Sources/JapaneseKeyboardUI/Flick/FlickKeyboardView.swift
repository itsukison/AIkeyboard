import JapaneseKeyboardCore
import KeyboardKit
import KeyboardPreferences
import SwiftUI

/// Japanese ten-key input with a candidate strip in portrait and a side panel in landscape.
public struct FlickKeyboardView: View {
    public let inputManager: InputManager
    public let onSelectCandidate: (Candidate) -> Void
    public let onSelectPrediction: (Candidate) -> Void
    public let onTriggerHaptic: () -> Void
    public let onBackspace: () -> Void
    public let onSpace: () -> Void
    public let onReturn: () -> Void
    public let onMoveCursorRight: () -> Void
    public let onUndo: () -> Void
    public let needsInputModeSwitchKey: Bool
    public let onNextKeyboard: () -> Void
    public let onInsertText: (String) -> Void
    public let toolbarContent: AnyView?
    public let overlayContent: AnyView?

    @StateObject private var touchRouter = FlickTouchRouter()
    @State private var flickOnly: Bool
    @State private var page: Page = .kana
    @State private var uppercaseLetters = false
    // Injected (not @AppStorage): the host refreshes it on appearance because
    // iOS never notifies this process of the container app's App Group writes.
    @ObservedObject private var keySizeObserver: KeyboardKeySizeObserver

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var showingGuide = false

    private var landscape: Bool { verticalSizeClass == .compact }
    @State private var widePhone = false

    private var rowHeight: CGFloat {
        if landscape { return 33 }
        if FlickKeyPalette.modern { return widePhone ? 49 : 47 }
        return 46.25
    }
    private var rowGap: CGFloat { landscape ? 6.667 : 7 }
    private var columnGap: CGFloat { FlickKeyPalette.modern ? 6.333 : 6 }

    private enum Page {
        case kana, abc, number

        var label: String {
            switch self {
            case .kana: "あいう"
            case .abc: "ABC"
            case .number: "☆123"
            }
        }

        var next: Self {
            switch self {
            case .kana: .abc
            case .abc: .number
            case .number: .kana
            }
        }
    }

    private var keyCapInset: CGFloat {
        CGFloat(keySizeObserver.preset.keyCapInsetAdjustment)
    }

    public init(
        inputManager: InputManager,
        keySizeObserver: KeyboardKeySizeObserver,
        onSelectCandidate: @escaping (Candidate) -> Void,
        onSelectPrediction: @escaping (Candidate) -> Void = { _ in },
        onTriggerHaptic: @escaping () -> Void = {},
        onBackspace: @escaping () -> Void = {},
        onSpace: @escaping () -> Void = {},
        onReturn: @escaping () -> Void = {},
        onMoveCursorRight: @escaping () -> Void = {},
        onUndo: @escaping () -> Void = {},
        needsInputModeSwitchKey: Bool = false,
        onNextKeyboard: @escaping () -> Void = {},
        onInsertText: @escaping (String) -> Void = { _ in },
        toolbarContent: AnyView? = nil,
        overlayContent: AnyView? = nil
    ) {
        self.inputManager = inputManager
        self._flickOnly = State(initialValue: inputManager.flickOnly)
        self.keySizeObserver = keySizeObserver
        self.onSelectCandidate = onSelectCandidate
        self.onSelectPrediction = onSelectPrediction
        self.onTriggerHaptic = onTriggerHaptic
        self.onBackspace = onBackspace
        self.onSpace = onSpace
        self.onReturn = onReturn
        self.onMoveCursorRight = onMoveCursorRight
        self.onUndo = onUndo
        self.needsInputModeSwitchKey = needsInputModeSwitchKey
        self.onNextKeyboard = onNextKeyboard
        self.onInsertText = onInsertText
        self.toolbarContent = toolbarContent
        self.overlayContent = overlayContent
    }

    public var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                if !landscape { toolbar }
                keyGrid
            }
            // Same adaptive surface KeyboardKit paints for the QWERTY layout,
            // so flick's background tracks light/dark identically to romaji.
            .background { Keyboard.Background.standard }
            if let overlayContent {
                overlayContent
            }
        }
        .coordinateSpace(name: FlickPopupKey.space)
        .onPreferenceChange(FlickPopupKey.self) { popup in
            if case .guide = popup?.phase { showingGuide = true } else { showingGuide = false }
        }
        .overlayPreferenceValue(FlickPopupKey.self) { popup in
            if let popup {
                let tile = CGSize(width: popup.frame.width + columnGap, height: popup.frame.height + rowGap)
                switch popup.phase {
                case .guide(let direction):
                    FlickSuggestView(key: popup.key, selectedDirection: direction,
                                     tileWidth: tile.width, tileHeight: tile.height)
                        .position(x: popup.frame.midX, y: popup.frame.midY)
                        .allowsHitTesting(false)
                case .quick(let direction?):
                    FlickQuickPreviewView(key: popup.key, direction: direction, tile: tile)
                        .position(FlickQuickPreviewMetrics.center(for: popup.frame, tile: tile, direction: direction))
                        .allowsHitTesting(false)
                default:
                    EmptyView()
                }
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 414 } action: { widePhone = $0 }
        .onReceive(inputManager.$flickOnly.removeDuplicates()) { flickOnly = $0 }
        .environmentObject(touchRouter)
        .environment(\.flickKeyCapInset, keyCapInset)
    }

    @ViewBuilder
    private var toolbar: some View {
        if let toolbarContent {
            toolbarContent
        } else {
            CandidateBar(
                inputManager: inputManager,
                onTriggerHaptic: onTriggerHaptic,
                onSelect: onSelectCandidate,
                onSelectPrediction: onSelectPrediction
            )
        }
    }

    private var keyGrid: some View {
        GeometryReader { geo in
            let width = landscape ? (geo.size.width - 7 * columnGap) / 9 : (geo.size.width - 4 * columnGap) / 5
            let panelWidth = 4 * width + 2 * columnGap
            HStack(spacing: columnGap) {
                VStack(spacing: rowGap) { modeKeys }
                    .frame(width: width)
                if landscape { Color.clear.frame(width: panelWidth) }
                VStack(spacing: rowGap) {
                    ForEach(0..<4) { row in
                        HStack(spacing: columnGap) { characterRow(row) }
                            .frame(height: rowHeight)
                            .environment(\.flickBottomTrim, row == 3 ? bottomTrim : 0)
                    }
                }
                VStack(spacing: rowGap) {
                    utilityKey(AnyView(Image(systemName: "delete.left").font(.system(size: 22, weight: .light))
                        .accessibilityLabel("削除")), action: onBackspace, autoRepeat: true)
                        .frame(height: rowHeight)
                    utilityKey(AnyView(FlickActionLabel(manager: inputManager, isReturn: false, converts: page == .kana)),
                               action: page == .kana ? onSpace : { onInsertText(" ") })
                        .frame(height: rowHeight)
                    utilityKey(AnyView(FlickActionLabel(manager: inputManager, isReturn: true, converts: true)), action: onReturn)
                        .environment(\.flickBottomTrim, bottomTrim)
                }
                .frame(width: width)
            }
            // Paint the gutters so the remote keyboard also receives contacts between caps.
            .background(FlickKeyPalette.gutter)
            .contentShape(Rectangle())
            .overlay { FlickGridGesture(router: touchRouter).accessibilityHidden(true) }
            .overlay(alignment: .leading) {
                if landscape {
                    VStack(spacing: 0) {
                        toolbar.frame(height: (4 * rowHeight + 3 * rowGap) / 4)
                        FlickPanelCandidates(manager: inputManager, onSelect: onSelectCandidate,
                                            onPrediction: onSelectPrediction, onTriggerHaptic: onTriggerHaptic)
                    }
                    .frame(width: panelWidth)
                    .background(FlickKeyPalette.kanaKey, in: RoundedRectangle(cornerRadius: 5))
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .offset(x: width + columnGap)
                }
            }
        }
        .frame(height: rowHeight * 4 + rowGap * 3)
        .environment(\.flickShowsGuide, showingGuide)
        .onDisappear { touchRouter.cancelActive() }
        .padding(.horizontal, landscape ? 3 : FlickKeyPalette.modern ? 7.667 : 3)
        .padding(.top, landscape ? 5 : FlickKeyPalette.modern ? 9 : 5)
        .padding(.bottom, landscape ? 2 : FlickKeyPalette.modern ? -bottomTrim : 4)
    }

    // The system globe strip begins slightly higher for an extension than for Apple Kana.
    private var bottomTrim: CGFloat {
        guard FlickKeyPalette.modern && !landscape else { return 0 }
        return widePhone ? 2 : 3
    }

    @ViewBuilder private var modeKeys: some View {
        if flickOnly {
            modeKey(.number).frame(height: rowHeight)
            modeKey(.abc).frame(height: rowHeight)
        } else {
            utilityKey(AnyView(FlickCycleLabel(manager: inputManager, reverse: false, numberPage: page == .number)),
                       action: onMoveCursorRight).frame(height: rowHeight)
            utilityKey(AnyView(FlickCycleLabel(manager: inputManager, reverse: true, numberPage: page == .number)),
                       action: onUndo).frame(height: rowHeight)
        }
        modeKey(flickOnly ? .kana : page.next)
            .environment(\.flickBottomTrim, needsInputModeSwitchKey ? 0 : bottomTrim)
        if needsInputModeSwitchKey {
            utilityKey(AnyView(Image(systemName: "globe").accessibilityLabel("次のキーボード")), action: onNextKeyboard)
                .environment(\.flickBottomTrim, bottomTrim)
                .frame(height: rowHeight)
        }
    }

    private func modeKey(_ target: Page) -> some View {
        FlickUtilityKeyView(label: { Text(verbatim: target.label) }, action: { page = target },
                            onTriggerHaptic: onTriggerHaptic, selected: page == target)
    }

    @ViewBuilder private func characterRow(_ row: Int) -> some View {
        switch (page, row) {
        case (.kana, 0): kanaKey(FlickKanaTable.a); kanaKey(FlickKanaTable.ka); kanaKey(FlickKanaTable.sa)
        case (.kana, 1): kanaKey(FlickKanaTable.ta); kanaKey(FlickKanaTable.na); kanaKey(FlickKanaTable.ha)
        case (.kana, 2): kanaKey(FlickKanaTable.ma); kanaKey(FlickKanaTable.ya); kanaKey(FlickKanaTable.ra)
        case (.kana, _):
            DakutenKaomojiKey(inputManager: inputManager, onInsertText: onInsertText, onTriggerHaptic: onTriggerHaptic)
            kanaKey(FlickKanaTable.wa); kanaKey(FlickKanaTable.kutoten)
        case (.abc, 0): directKey(FlickKanaTable.abcSymbols); directKey(FlickKanaTable.abcABC); directKey(FlickKanaTable.abcDEF)
        case (.abc, 1): directKey(FlickKanaTable.abcGHI); directKey(FlickKanaTable.abcJKL); directKey(FlickKanaTable.abcMNO)
        case (.abc, 2): directKey(FlickKanaTable.abcPQRS); directKey(FlickKanaTable.abcTUV); directKey(FlickKanaTable.abcWXYZ)
        case (.abc, _):
            utilityKey(AnyView(Text("a/A").tracking(2)), action: { uppercaseLetters.toggle() })
            directKey(FlickKanaTable.abcQuotes); directKey(FlickKanaTable.abcPunct)
        case (.number, 0): directKey(FlickKanaTable.num1); directKey(FlickKanaTable.num2); directKey(FlickKanaTable.num3)
        case (.number, 1): directKey(FlickKanaTable.num4); directKey(FlickKanaTable.num5); directKey(FlickKanaTable.num6)
        case (.number, 2): directKey(FlickKanaTable.num7); directKey(FlickKanaTable.num8); directKey(FlickKanaTable.num9)
        case (.number, _): directKey(FlickKanaTable.numParens); directKey(FlickKanaTable.num0); directKey(FlickKanaTable.numPunct)
        }
    }

    /// A flick key on the ABC/number pages: inserts characters literally (no
    /// kana conversion); letters honor the a/A case toggle.
    private func directKey(_ key: FlickKanaTable.FlickKey) -> some View {
        FlickKanaKeyView(
            key: key,
            beginStroke: {
                let preview = uppercaseLetters ? FlickKanaTable.FlickKey(
                    center: key.center.uppercased(), left: key.left?.uppercased(), top: key.top?.uppercased(),
                    right: key.right?.uppercased(), bottom: key.bottom?.uppercased()
                ) : key
                return FlickStroke(key: preview) { direction in
                    onInsertText(direction.flatMap(preview.character(for:)) ?? preview.center)
                }
            },
            onTriggerHaptic: onTriggerHaptic
        )
    }

    private func kanaKey(_ key: FlickKanaTable.FlickKey) -> some View {
        FlickKanaKeyView(
            key: key,
            settlesOnNextTouch: true,
            beginStroke: {
                let start = Date()
                let center = inputManager.flickCenterPreview(for: key, at: start)
                let preview = FlickKanaTable.FlickKey(center: center, left: key.left, top: key.top, right: key.right, bottom: key.bottom)
                return FlickStroke(key: preview) { direction in
                    inputManager.applyFlick(key, direction: direction, startedAt: start)
                }
            },
            onTriggerHaptic: onTriggerHaptic
        )
    }

    private func utilityKey(_ label: AnyView, action: @escaping () -> Void, autoRepeat: Bool = false) -> some View {
        FlickUtilityKeyView(
            label: { label },
            action: action,
            onTriggerHaptic: onTriggerHaptic,
            autoRepeat: autoRepeat
        )
    }
}

private struct FlickPanelCandidates: View {
    @ObservedObject var manager: InputManager
    let onSelect: (Candidate) -> Void
    let onPrediction: (Candidate) -> Void
    let onTriggerHaptic: () -> Void

    var body: some View {
        GeometryReader { geo in
            let predictions = !manager.isComposing
            let candidates = predictions ? manager.predictionSuggestions : manager.candidates
            CandidateGrid(candidates: candidates,
                          rowHeight: geo.size.height / 3,
                          onSelect: predictions ? onPrediction : onSelect, onTriggerHaptic: onTriggerHaptic)
                .background {
                    if candidates.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(0..<3) { _ in
                                Divider()
                                Spacer()
                            }
                        }
                    }
                }
        }
    }
}

private struct FlickActionLabel: View {
    @ObservedObject var manager: InputManager
    let isReturn: Bool
    let converts: Bool

    var body: some View {
        if FlickKeyPalette.modern && isReturn && !manager.isComposing {
            Image(systemName: "return").font(.system(size: 22, weight: .light)).accessibilityLabel("改行")
        } else {
            Text(verbatim: manager.isComposing && converts ? (isReturn ? "確定" : "次候補") : (isReturn ? "改行" : "空白"))
                .font(.system(size: 16)).tracking(1)
        }
    }
}

private struct FlickCycleLabel: View {
    @ObservedObject var manager: InputManager
    let reverse: Bool
    let numberPage: Bool

    var body: some View {
        Group {
            if reverse || numberPage {
                Image(systemName: reverse ? "arrow.counterclockwise" : "arrow.clockwise")
                    .font(.system(size: 19, weight: .light))
            } else {
                Image(systemName: "arrow.right").resizable().frame(width: 20, height: 8)
            }
        }
        .opacity(manager.isComposing ? 1 : 0.35)
        .accessibilityLabel(reverse ? "逆送り" : "送り")
    }
}

/// The bottom-row slot under あ/た/ま. Native swaps it with composition state:
/// `^_^` (insert kaomoji) when idle, the 小書き/濁点 key when composing. Observed
/// so the swap re-renders without rebuilding the whole grid. The two states are
/// one view with swapped inputs, not an if/else over two views: a branch change
/// would give the key a new identity and tear its gesture view down mid-press,
/// and this key re-renders on every conversion result (it observes the manager)
/// — which is exactly when the next finger is landing.
private struct DakutenKaomojiKey: View {
    @ObservedObject var inputManager: InputManager
    let onInsertText: (String) -> Void
    let onTriggerHaptic: () -> Void

    var body: some View {
        let composing = inputManager.isComposing
        FlickKanaKeyView(
            key: composing ? FlickKanaTable.kogaki : FlickKanaTable.kaomoji,
            settlesOnNextTouch: true,
            beginStroke: {
                if inputManager.isComposing {
                    return FlickStroke(key: FlickKanaTable.kogaki) { _ in
                        inputManager.toggleLastKanaCharacterType()
                    }
                }
                return FlickStroke(key: FlickKanaTable.kaomoji) { _ in onInsertText("^_^") }
            },
            onTriggerHaptic: onTriggerHaptic
        )
    }
}
