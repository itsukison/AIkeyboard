import CRimeBridge
import Foundation

@MainActor
public final class PinyinSession: ObservableObject {
    @Published public private(set) var preedit = ""
    @Published public private(set) var candidates: [String] = []
    private var session: UInt = 0
    public var isAvailable: Bool { session != 0 }

    public init() {
        guard let data = Bundle.module.url(forResource: "Rime", withExtension: nil) else { return }
        let user = FileManager.default.temporaryDirectory.appendingPathComponent("keigo-rime", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
            session = pinyin_open(data.path, user.path)
        } catch { return }
    }

    // The controller closes the session on disappearance before opening another language.
    public func close() {
        guard session != 0 else { return }
        pinyin_close(session)
        session = 0
        preedit = ""
        candidates = []
    }

    public func type(_ letter: Character) -> String? {
        guard let key = letter.asciiValue, session != 0 else { return nil }
        guard pinyin_key(session, Int32(key)) else { return nil }
        return refresh()
    }

    public func confirmSpelling() -> String? {
        guard session != 0, !preedit.isEmpty, pinyin_key(session, 0xff0d) else { return nil }
        return refresh()
    }

    public func backspace() -> String? {
        guard session != 0, !preedit.isEmpty else { return nil }
        _ = pinyin_key(session, 0xff08)
        return refresh()
    }

    public func choose(_ text: String, at index: Int) -> String? {
        guard session != 0, candidates.indices.contains(index), candidates[index] == text,
              pinyin_select(session, Int32(index)) else { return nil }
        return refresh()
    }

    // Rime can select a prefix and leave the rest composing. Finish each remaining
    // segment before inserting anything into the host.
    public func acceptHighlighted() -> String? {
        var previous = ""
        while !preedit.isEmpty, previous != preedit, let first = candidates.first {
            previous = preedit
            if let commit = choose(first, at: 0) { return commit }
        }
        return nil
    }

    public func expandCandidates() {
        guard session != 0, !candidates.isEmpty else { return }
        var expanded: [String] = []
        withUnsafeMutablePointer(to: &expanded) { buffer in
            pinyin_list(session, 60, { text, context in
                guard let text, let context else { return }
                context.assumingMemoryBound(to: [String].self).pointee.append(String(cString: text))
            }, buffer)
        }
        if !expanded.isEmpty { candidates = expanded }
    }

    public func reset() {
        guard session != 0 else { return }
        pinyin_clear(session)
        _ = refresh()
    }

    private func refresh() -> String? {
        if let snapshot = pinyin_snapshot(session) {
            preedit = pinyin_preedit(snapshot).map { String(cString: $0) } ?? ""
            candidates = (0..<pinyin_count(snapshot)).compactMap { index in
                pinyin_candidate(snapshot, index).map { String(cString: $0) }
            }
            pinyin_free_snapshot(snapshot)
        }
        guard let commit = pinyin_take_commit(session) else { return nil }
        defer { free(commit) }
        return String(cString: commit)
    }
}
