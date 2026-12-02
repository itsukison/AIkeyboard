import ImageIO
import SwiftUI
import UIKit

/// Monochrome legends measured on the iOS 26.5 Japanese keyboard (@3x iPhone, @2x JIS iPad). Bearings are relative
/// to the cap (or the preview head), so resizing a key preserves its optical center.
@MainActor
struct RomajiLegendArt {
    enum Role: String { case face, press, field, fieldPress, option, pad, padOption }

    let image: UIImage
    let origin: CGPoint

    private struct Entry: Decodable {
        let rect: CGRect
        let bearing: CGPoint

        init(from decoder: Decoder) throws {
            var values = try decoder.unkeyedContainer()
            rect = try CGRect(x: values.decode(CGFloat.self), y: values.decode(CGFloat.self),
                              width: values.decode(CGFloat.self), height: values.decode(CGFloat.self))
            bearing = try CGPoint(x: values.decode(CGFloat.self), y: values.decode(CGFloat.self))
        }
    }

    private static let entries: [String: Entry] = {
        guard let url = Bundle.module.url(forResource: "RomajiLegends", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Entry].self, from: data)) ?? [:]
    }()

    private static let atlas: CGImage? = {
        guard let url = Bundle.module.url(forResource: "RomajiLegends", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        // A single eight-bit plane backs every tinted slice, including the preview glyphs.
        guard let gray = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              gray.bitsPerPixel == 8, let pixels = gray.dataProvider else { return nil }
        return CGImage(maskWidth: gray.width, height: gray.height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: gray.bytesPerRow, provider: pixels, decode: nil, shouldInterpolate: true)
    }()

    private static var cache: [String: Self] = [:]

    static func get(_ role: Role, _ value: String) -> Self? {
        let key = role.rawValue + " " + value
        if let glyph = cache[key] { return glyph }
        guard let entry = entries[key], let crop = atlas?.cropping(to: entry.rect) else { return nil }
        let scale: CGFloat = role == .pad || role == .padOption ? 2 : 3
        let glyph = Self(image: UIImage(cgImage: crop, scale: scale, orientation: .up),
                         origin: CGPoint(x: entry.bearing.x / scale, y: entry.bearing.y / scale))
        cache[key] = glyph
        return glyph
    }

    func label(_ value: String) -> some View {
        Image(uiImage: image).renderingMode(.template)
            .offset(x: origin.x + image.size.width / 2, y: origin.y + image.size.height / 2)
            .accessibilityLabel(value)
    }

    func draw(center: CGPoint, color: UIColor, scale: CGFloat) {
        guard let mask = image.cgImage, let context = UIGraphicsGetCurrentContext() else { return }
        let x = ((center.x + origin.x) * scale).rounded() / scale
        let y = ((center.y + origin.y) * scale).rounded() / scale
        context.saveGState()
        context.translateBy(x: x, y: y + image.size.height)
        context.scaleBy(x: 1, y: -1)
        let rect = CGRect(origin: .zero, size: image.size)
        context.clip(to: rect, mask: mask)
        color.setFill()
        context.fill(rect)
        context.restoreGState()
    }
}
