import Foundation

public enum RomajiSwipeDecoder {
    private static let words: Data? = {
        guard let url = Bundle.module.url(forResource: "romaji_swipe_words", withExtension: "bin") else { return nil }
        return try? Data(contentsOf: url, options: .mappedIfSafe)
    }()

    public static func decode(_ points: [CGPoint], centers: [Character: CGPoint], keyWidth: CGFloat) -> String? {
        guard keyWidth > 0, let first = points.first, let last = points.last,
              let start = nearest(first, in: centers), let end = nearest(last, in: centers) else { return nil }
        let length = pathLength(points)
        guard length > keyWidth * 1.45 else { return nil }
        if start != end, let a = centers[start], let b = centers[end],
           abs(a.x - b.x) <= keyWidth * 1.1, abs(a.y - b.y) <= keyWidth * 1.6,
           length <= distance(first, last) + keyWidth * 0.4 {
            return nil
        }
        if start == end, length < keyWidth * 3, Romaji.consonants.contains(start), start != "n",
           let turn = points.max(by: { distance(first, $0) < distance(first, $1) }),
           distance(first, turn) > keyWidth * 0.65,
           let vowel = nearest(turn, in: centers.filter { Romaji.vowels.contains($0.key) }) {
            return String([start, start, vowel])
        }

        guard let candidates = bucket(start: start, end: end) else { return nil }
        let observed = sample(points, length: length)
        var best: String?
        var bestError = keyWidth * 0.75
        for bytes in candidates.split(separator: 10) {
            let path = bytes.compactMap { centers[Character(UnicodeScalar($0))] }
            let idealLength = pathLength(path)
            guard idealLength > 0, abs(idealLength - length) < max(keyWidth, length * 0.35) else { continue }
            let ideal = sample(path, length: idealLength)
            let error = zip(observed, ideal).reduce(CGFloat.zero) { $0 + distance($1.0, $1.1) }
                / CGFloat(observed.count) + abs(idealLength - length) * 0.08
            // Keep the higher-ranked reading for geometrically equivalent paths.
            if error + keyWidth * 0.015 < bestError {
                bestError = error
                best = String(decoding: bytes, as: UTF8.self)
            }
        }
        return best
    }

    private static func bucket(start: Character, end: Character) -> Data.SubSequence? {
        guard let a = start.asciiValue, let b = end.asciiValue,
              (97...122).contains(a), (97...122).contains(b), let words else { return nil }
        let index = (Int(a) - 97) * 26 + Int(b) - 97
        return words.withUnsafeBytes { raw in
            let lower = raw.loadUnaligned(fromByteOffset: index * 4, as: UInt32.self).littleEndian
            let upper = raw.loadUnaligned(fromByteOffset: (index + 1) * 4, as: UInt32.self).littleEndian
            return words[Int(lower)..<Int(upper)]
        }
    }

    private static func nearest(_ point: CGPoint, in centers: [Character: CGPoint]) -> Character? {
        centers.min { distance($0.value, point) < distance($1.value, point) }?.key
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    private static func pathLength(_ path: [CGPoint]) -> CGFloat {
        zip(path, path.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }

    private static func sample(_ path: [CGPoint], length: CGFloat) -> [CGPoint] {
        var result = [path[0]]
        var index = 1
        var traveled: CGFloat = 0
        for i in 1..<15 {
            let position = CGFloat(i) * length / 15
            while index < path.count {
                let a = path[index - 1], b = path[index]
                let step = distance(a, b)
                if step > 0, traveled + step >= position {
                    let t = (position - traveled) / step
                    result.append(CGPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y)))
                    break
                }
                traveled += step
                index += 1
            }
        }
        result.append(path[path.count - 1])
        return result
    }
}
