import JapaneseKeyboardCore
import SwiftUI
import UIKit

private struct FlickKeyCapInsetEnvironmentKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private struct FlickBottomTrimKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private struct FlickGuideEnvironmentKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var flickBottomTrim: CGFloat {
        get { self[FlickBottomTrimKey.self] }
        set { self[FlickBottomTrimKey.self] = newValue }
    }

    var flickShowsGuide: Bool {
        get { self[FlickGuideEnvironmentKey.self] }
        set { self[FlickGuideEnvironmentKey.self] = newValue }
    }

    var flickKeyCapInset: CGFloat {
        get { self[FlickKeyCapInsetEnvironmentKey.self] }
        set { self[FlickKeyCapInsetEnvironmentKey.self] = newValue }
    }
}

/// Capture the key's role and center preview after the preceding touch settles.
struct FlickStroke {
    let key: FlickKanaTable.FlickKey
    let apply: (FlickKanaTable.FlickDirection?) -> Void
}

struct FlickKanaKeyView: View {
    let key: FlickKanaTable.FlickKey
    var settlesOnNextTouch = false
    let beginStroke: () -> FlickStroke
    let onTriggerHaptic: () -> Void

    @State private var stroke: FlickStroke?
    @State private var interaction = FlickInteractionState()
    @State private var guideTimer: Timer?
    @EnvironmentObject private var router: FlickTouchRouter
    @Environment(\.flickKeyCapInset) private var keyCapInset

    @Environment(\.flickShowsGuide) private var showingGuide

    private let guideDelay: TimeInterval = 0.35

    var body: some View {
        ZStack {
            FlickCap(pressed: interaction.isPressed)
                .padding(keyCapInset)
            FlickKeyFace(key: key, preview: interaction.isPressed ? stroke?.key.center : nil)
                .opacity(hidesClassicLabel ? 0 : showingGuide ? 0.55 : 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Publish the pressed key + its frame so FlickKeyboardView can draw
        // the flick cross in one top-level overlay (never clipped by other
        // keys or the rows below).
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: FlickPopupKey.self,
                    value: interaction.showsPopup && hasAlternatives
                        ? FlickPopup(
                            key: stroke?.key ?? key,
                            phase: interaction.phase,
                            frame: geo.frame(in: .named(FlickPopupKey.space)).insetBy(
                                dx: keyCapInset,
                                dy: keyCapInset
                            )
                        )
                        : nil
                )
            }
        )
        .overlay {
            FlickGesture(
                settlesOnNextTouch: settlesOnNextTouch,
                onTouchDown: {
                    stroke = beginStroke()
                    interaction.touchDown()
                    if hasAlternatives { scheduleGuide() }
                    onTriggerHaptic()
                },
                onTouchMove: { dx, dy in
                    track(dx: dx, dy: dy)
                },
                onTouchUp: { dx, dy in
                    let direction = track(dx: dx, dy: dy)
                    let finished = stroke
                    resetInteraction()
                    finished?.apply(direction)
                },
                onTouchCancel: { resetInteraction() }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(key.face))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            router.settle()
            onTriggerHaptic()
            beginStroke().apply(nil)
        }
        .onDisappear {
            resetInteraction()
        }
    }

    private var hidesClassicLabel: Bool {
        if case .quick(.some) = interaction.phase { return !FlickKeyPalette.modern }
        return false
    }

    private var hasAlternatives: Bool {
        key.left != nil || key.top != nil || key.right != nil || key.bottom != nil
    }

    private func scheduleGuide() {
        cancelGuide()
        let timer = Timer(timeInterval: guideDelay, repeats: false) { _ in
            MainActor.assumeIsolated {
                guideTimer = nil
                interaction.longPressElapsed()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        guideTimer = timer
    }

    private func cancelGuide() {
        guideTimer?.invalidate()
        guideTimer = nil
    }

    private func resetInteraction() {
        cancelGuide()
        stroke = nil
        interaction.reset()
    }

    @discardableResult
    private func track(dx: CGFloat, dy: CGFloat) -> FlickKanaTable.FlickDirection? {
        let direction = FlickDirectionResolver.resolve(
            dx: dx,
            dy: dy,
            latched: interaction.direction,
            key: stroke?.key ?? key
        )
        guard direction != interaction.direction else { return direction }
        interaction.move(to: direction)
        if direction != nil {
            cancelGuide()
        }
        return direction
    }
}

/// Resolves a drag vector to a flick direction the way the native keyboard
/// does: one threshold for all four directions, small enough that the 45°
/// cone — not the distance — is what rejects a flick. Distance stops binding
/// once a flick is longer than `threshold * √2` (25 pt, the cone edge), which
/// every deliberate flick is.
///
/// The per-direction thresholds this replaced (left 24, top 44, right 64,
/// bottom 24 pt) made 上 and 右 unreachable at normal flick lengths, so those
/// flicks silently fell back to the center character.
enum FlickDirectionResolver {
    static let threshold: CGFloat = 18
    /// Hysteresis: a latched direction survives until the finger comes back
    /// inside this radius, so the small reverse slide a finger makes on
    /// lift-off can't drop the flick back to the center character.
    static let releaseRadius: CGFloat = 10

    static func resolve(
        dx: CGFloat,
        dy: CGFloat,
        latched: FlickKanaTable.FlickDirection?,
        key: FlickKanaTable.FlickKey
    ) -> FlickKanaTable.FlickDirection? {
        let absX = abs(dx)
        let absY = abs(dy)
        let travel = max(absX, absY)

        if latched != nil && travel < releaseRadius { return nil }
        guard travel >= threshold else { return latched }

        let direction: FlickKanaTable.FlickDirection = absX > absY
            ? (dx < 0 ? .left : .right)
            : (dy < 0 ? .top : .bottom)
        return key.character(for: direction) != nil ? direction : nil
    }
}

/// A simple (non-flick) utility key: delete, space, return, tab switches.
/// Renders as a tappable button with the native iOS keyboard key style.
struct FlickUtilityKeyView: View {
    let label: AnyView
    let action: () -> Void
    let onTriggerHaptic: () -> Void
    /// When true (the delete key), the action fires on touch-down and then
    /// repeats while held, like the native iOS keyboard. Other utility keys
    /// fire once on touch-up.
    let selected: Bool
    let autoRepeat: Bool

    @EnvironmentObject private var router: FlickTouchRouter
    @State private var isPressed = false
    @Environment(\.flickShowsGuide) private var showingGuide
    @State private var repeatTimer: Timer?
    @Environment(\.flickKeyCapInset) private var keyCapInset

    init<Label: View>(
        @ViewBuilder label: () -> Label,
        action: @escaping () -> Void,
        onTriggerHaptic: @escaping () -> Void = {},
        autoRepeat: Bool = false,
        selected: Bool = false
    ) {
        self.label = AnyView(label())
        self.action = action
        self.onTriggerHaptic = onTriggerHaptic
        self.autoRepeat = autoRepeat
        self.selected = selected
    }

    var body: some View {
        ZStack {
            FlickCap(pressed: selected || isPressed, function: true)
                .padding(keyCapInset)
            label
                .font(.system(size: 17))
                .foregroundStyle(.primary)
                .opacity(showingGuide ? 0.55 : 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            FlickGesture(
                onTouchDown: {
                    isPressed = true
                    onTriggerHaptic()
                    if autoRepeat {
                        action()
                        startRepeat()
                    }
                },
                onTouchMove: { _, _ in },
                onTouchUp: { _, _ in
                    stopRepeat()
                    if !autoRepeat {
                        action()
                    }
                    isPressed = false
                },
                onTouchCancel: {
                    stopRepeat()
                    isPressed = false
                }
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            router.settle()
            onTriggerHaptic()
            action()
        }
    }

    // Native cadence: ~0.45 s hold before the first repeat, then ~0.09 s steps.
    // The timers are scheduled on RunLoop.main, so their callbacks always fire
    // on the main actor — assume that isolation to touch the view's state.
    private func startRepeat() {
        let delay = Timer(timeInterval: 0.45, repeats: false) { _ in
            MainActor.assumeIsolated {
                let fast = Timer(timeInterval: 0.09, repeats: true) { _ in
                    MainActor.assumeIsolated {
                        onTriggerHaptic()
                        action()
                    }
                }
                RunLoop.main.add(fast, forMode: .common)
                repeatTimer = fast
            }
        }
        RunLoop.main.add(delay, forMode: .common)
        repeatTimer = delay
    }

    private func stopRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }
}

struct FlickInteractionState: Equatable {
    private(set) var isPressed = false
    private(set) var phase: FlickPopupPhase = .hidden

    var showsPopup: Bool {
        phase != .hidden
    }

    /// The direction under the finger — what the popup is showing, and so what
    /// touch-up commits. Display and commit read the same value, they are never
    /// computed separately.
    var direction: FlickKanaTable.FlickDirection? {
        switch phase {
        case .hidden: return nil
        case .quick(let direction), .guide(let direction): return direction
        }
    }

    mutating func touchDown() {
        isPressed = true
        phase = .quick(nil)
    }

    mutating func move(to direction: FlickKanaTable.FlickDirection?) {
        guard isPressed else { return }
        switch phase {
        case .hidden:
            break
        case .quick:
            phase = .quick(direction)
        case .guide:
            phase = .guide(direction)
        }
    }

    mutating func longPressElapsed() {
        guard isPressed, phase == .quick(nil) else { return }
        phase = .guide(nil)
    }

    mutating func reset() {
        isPressed = false
        phase = .hidden
    }
}

private struct FlickKeyFace: View {
    let key: FlickKanaTable.FlickKey
    let preview: String?

    @ViewBuilder var body: some View {
        if let preview, preview != key.center {
            Text(verbatim: preview).font(.system(size: 23)).offset(y: -1)
        } else {
            switch key.center {
            case "^_^":
                ZStack {
                    Text("^^").font(.system(size: 17)).tracking(-1).offset(y: -0.5)
                    Rectangle().frame(width: 9, height: 1.5).offset(y: 5)
                }
            case "小ﾞﾟ":
                ZStack {
                    Text("ﾞ ﾟ").font(.system(size: 23)).offset(x: 2, y: 0)
                    Text("小").font(.system(size: 14)).offset(y: 5)
                }
            case "わ":
                ZStack {
                    Text("わ").font(.system(size: 23)).offset(y: -1)
                    Rectangle().frame(width: 11, height: 1.3).offset(x: 8, y: 12.5)
                }
            case "、":
                Text(verbatim: "､｡?!").font(.system(size: 22)).tracking(0.45).offset(y: -1.5)
            case "0"..."9":
                VStack(spacing: -2) {
                    Text(verbatim: key.center).font(.system(size: 20))
                    Text(verbatim: [key.left, key.top, key.right].compactMap { $0 }.joined())
                        .font(.system(size: 12)).tracking(1)
                }
            default:
                Text(verbatim: key.face)
                    .font(.system(size: key.display == nil ? 23 : key.center == "(" || key.face == ".,-/" ? 13 : 16))
                    .tracking(key.display == nil ? 0 : 1.8)
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .offset(y: key.display == nil ? -1 : 0)
            }
        }
    }
}

private struct FlickCap: View {
    let pressed: Bool
    var function = false
    @Environment(\.flickBottomTrim) private var bottomTrim

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FlickKeyPalette.modern ? 10 : 5, style: .continuous)
        shape.fill(pressed ? FlickKeyPalette.pressed : function ? FlickKeyPalette.functionKey : FlickKeyPalette.cap)
            .background {
                if !FlickKeyPalette.modern {
                    shape.fill(.black.opacity(0.35))
                        .overlay { shape.offset(y: -1).blendMode(.destinationOut) }
                        .compositingGroup()
                        .offset(y: 1)
                }
            }
            .padding(.bottom, bottomTrim)
    }
}

enum FlickKeyPalette {
    static var modern: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }

    static let kanaKey = dynamic(.white, modern ? rgb(96, 96, 97) : rgb(150, 150, 150))
    static let guide = dynamic(modern ? .white : rgb(253, 253, 253), modern ? rgb(106, 106, 106) : rgb(153, 153, 153))
    static let gutter = dynamic(modern ? rgb(226, 228, 232) : rgb(209, 212, 217),
                                modern ? rgb(66, 66, 67) : rgb(105, 105, 105)).opacity(0.025)
    static let cap = dynamic(.white, UIColor.white.withAlphaComponent(modern ? 0.16 : 0.30))
    static let functionKey = modern ? cap : dynamic(rgb(171, 177, 186), UIColor.white.withAlphaComponent(0.075))
    static let pressed = dynamic(modern ? rgb(231, 232, 236) : rgb(171, 177, 186), rgb(78, 78, 79))
    static let selection = modern ? dynamic(rgb(0, 136, 255), rgb(0, 145, 255)) : Color(red: 0, green: 122/255, blue: 1)

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: 1)
    }

    private static func dynamic(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}
