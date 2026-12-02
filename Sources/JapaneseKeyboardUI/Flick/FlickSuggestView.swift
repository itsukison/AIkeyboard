import JapaneseKeyboardCore
import SwiftUI

enum FlickPopupPhase: Equatable {
    case hidden
    case quick(FlickKanaTable.FlickDirection?)
    case guide(FlickKanaTable.FlickDirection?)
}

/// The popup that appears when a flick key is held. Renders the native iOS
/// "flick cross": five tiles in a plus, the selected tile filled blue with
/// white text. Tiles are sized to the pressed key (passed in) so each option
/// is the same footprint as the original key, matching native.
struct FlickSuggestView: View {
    let key: FlickKanaTable.FlickKey
    let selectedDirection: FlickKanaTable.FlickDirection?
    let tileWidth: CGFloat
    let tileHeight: CGFloat

    private enum Role { case center, top, bottom, left, right }
    private enum Corner { case topLeading, topTrailing, bottomLeading, bottomTrailing }
    private let cornerRadius: CGFloat = 7

    var body: some View {
        ZStack {
            if let top = key.top {
                tile(top, role: .top, isOn: selectedDirection == .top).offset(y: -tileHeight)
            }
            if let bottom = key.bottom {
                tile(bottom, role: .bottom, isOn: selectedDirection == .bottom).offset(y: tileHeight)
            }
            if let left = key.left {
                tile(left, role: .left, isOn: selectedDirection == .left).offset(x: -tileWidth)
            }
            if let right = key.right {
                tile(right, role: .right, isOn: selectedDirection == .right).offset(x: tileWidth)
            }
            tile(key.center, role: .center, isOn: selectedDirection == nil)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(FlickKeyPalette.modern ? 0 : 0.25), radius: 2, y: 1)
    }

    private func tile(_ text: String, role: Role, isOn: Bool) -> some View {
        Text(text)
            .font(.system(size: 26, weight: .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .offset(y: -1)
            .frame(width: tileWidth, height: tileHeight)
            .background(
                // Only the cross's outer corners are rounded; the edges where
                // tiles meet stay square so the plus reads as one connected shape.
                UnevenRoundedRectangle(
                    topLeadingRadius: radius(role, .topLeading),
                    bottomLeadingRadius: radius(role, .bottomLeading),
                    bottomTrailingRadius: radius(role, .bottomTrailing),
                    topTrailingRadius: radius(role, .topTrailing),
                    style: .continuous
                )
                .fill(isOn ? FlickKeyPalette.selection : FlickKeyPalette.guide)
            )
    }

    private func radius(_ role: Role, _ corner: Corner) -> CGFloat {
        switch role {
        case .top:
            return corner == .topLeading || corner == .topTrailing ? cornerRadius : 0
        case .bottom:
            return corner == .bottomLeading || corner == .bottomTrailing ? cornerRadius : 0
        case .left:
            return corner == .topLeading || corner == .bottomLeading ? cornerRadius : 0
        case .right:
            return corner == .topTrailing || corner == .bottomTrailing ? cornerRadius : 0
        case .center:
            // A center corner is outer (rounded) only when neither adjacent
            // direction has a tile to connect to.
            switch corner {
            case .topLeading: return key.top == nil && key.left == nil ? cornerRadius : 0
            case .topTrailing: return key.top == nil && key.right == nil ? cornerRadius : 0
            case .bottomLeading: return key.bottom == nil && key.left == nil ? cornerRadius : 0
            case .bottomTrailing: return key.bottom == nil && key.right == nil ? cornerRadius : 0
            }
        }
    }
}

struct FlickQuickPreviewMetrics {
    static func body(for tile: CGSize, direction: FlickKanaTable.FlickDirection) -> CGSize {
        if FlickKeyPalette.modern {
            switch direction {
            case .left, .right: return tile
            case .top, .bottom: return CGSize(width: tile.width, height: tile.height + 2)
            }
        }
        switch direction {
        case .left, .right: return CGSize(width: tile.width, height: tile.height * 1.25)
        case .top, .bottom: return CGSize(width: tile.width * 1.25, height: tile.height)
        }
    }

    static func center(for frame: CGRect, tile: CGSize, direction: FlickKanaTable.FlickDirection) -> CGPoint {
        let distance = tip(for: tile, direction: direction) / 2
        switch direction {
        case .left: return CGPoint(x: frame.midX - tile.width + distance, y: frame.midY)
        case .right: return CGPoint(x: frame.midX + tile.width - distance, y: frame.midY)
        case .top: return CGPoint(x: frame.midX, y: frame.midY - tile.height)
        case .bottom: return CGPoint(x: frame.midX, y: frame.midY + tile.height)
        }
    }

    static func tip(for tile: CGSize, direction: FlickKanaTable.FlickDirection) -> CGFloat {
        guard FlickKeyPalette.modern else { return tile.height * 0.4 }
        switch direction {
        case .left, .right: return min(17, tile.height / 3)
        case .top, .bottom: return min(20, tile.width / 4)
        }
    }
}

struct FlickQuickPreviewView: View {
    let key: FlickKanaTable.FlickKey
    let direction: FlickKanaTable.FlickDirection
    let tile: CGSize

    var body: some View {
        let size = FlickQuickPreviewMetrics.body(for: tile, direction: direction)
        let tip = FlickQuickPreviewMetrics.tip(for: tile, direction: direction)
        let horizontal = direction == .left || direction == .right
        ZStack {
            FlickQuickPreviewShape(direction: direction, tip: tip)
                .fill(FlickKeyPalette.kanaKey)
                .shadow(color: .black.opacity(FlickKeyPalette.modern ? 0 : 0.3), radius: 2, y: 1)
            Text(verbatim: key.character(for: direction) ?? key.center)
                .font(.system(size: 30))
                .offset(x: direction == .left ? -tip / 2 : direction == .right ? tip / 2 : 0,
                        y: (direction == .top ? -tip / 2 : direction == .bottom ? tip / 2 : 0) - 1)
        }
        .frame(width: size.width + (horizontal ? tip : 0), height: size.height + (horizontal ? 0 : tip))
    }
}

private struct FlickQuickPreviewShape: Shape {
    let direction: FlickKanaTable.FlickDirection
    let tip: CGFloat

    func path(in rect: CGRect) -> Path {
        // Draw once with the point facing right, then orient the finished bubble.
        let horizontal = direction == .left || direction == .right
        let w = horizontal ? rect.width : rect.height
        let h = horizontal ? rect.height : rect.width
        let vertices = [CGPoint(x: 0, y: 0), CGPoint(x: w - tip, y: 0),
                        CGPoint(x: w, y: h / 2), CGPoint(x: w - tip, y: h), CGPoint(x: 0, y: h)]
        var path = Path()
        path.move(to: CGPoint(x: 0, y: h / 2))
        for index in vertices.indices {
            path.addArc(tangent1End: vertices[index], tangent2End: vertices[(index + 1) % vertices.count],
                        radius: index == 2 ? 4 : 8)
        }
        path.closeSubpath()
        switch direction {
        case .left: return path
        case .right: return path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0))
        case .top: return path.applying(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0))
        case .bottom: return path.applying(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w))
        }
    }
}

/// Describes the flick popup to render at the keyboard level: which key, the
/// selected direction, and the pressed key's frame in the keyboard coordinate
/// space. Published via `FlickPopupKey` so the popup is drawn in a single
/// top-level overlay — above every key, so it is never clipped or hidden.
struct FlickPopup: Equatable {
    let key: FlickKanaTable.FlickKey
    let phase: FlickPopupPhase
    let frame: CGRect
}

struct FlickPopupKey: PreferenceKey {
    static let space = "flickKeyboard"
    static let defaultValue: FlickPopup? = nil
    static func reduce(value: inout FlickPopup?, nextValue: () -> FlickPopup?) {
        value = value ?? nextValue()
    }
}
