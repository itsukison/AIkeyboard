import Foundation

public struct PinyinCommitAnchor: Sendable {
    public let before: String
    public let after: String

    public init(before: String, after: String) {
        self.before = before
        self.after = after
    }

    func isVisible(before left: String, after right: String) -> Bool {
        !left.isEmpty && (before.hasSuffix(left) || left.hasSuffix(before))
            && (after.hasPrefix(right) || right.hasPrefix(after))
    }
}

public enum PinyinCaptureError: Error { case incomplete }

@MainActor
public enum PinyinRewriteCapture {
    public static func capture(
        from proxy: TextDocumentProxying,
        afterCommit anchor: PinyinCommitAnchor?,
        settle: @escaping () async -> Void = { try? await Task.sleep(nanoseconds: 50_000_000) }
    ) async throws -> WholeInputCapture {
        let document = proxy.documentIdentifier
        if let anchor {
            var ready = false
            for _ in 0..<12 {
                try Task.checkCancellation()
                guard proxy.documentIdentifier == document else { throw PinyinCaptureError.incomplete }
                if anchor.isVisible(before: proxy.documentContextBeforeInput ?? "", after: proxy.documentContextAfterInput ?? "") {
                    ready = true
                    break
                }
                await settle()
            }
            guard ready else { throw PinyinCaptureError.incomplete }
        }
        let reader = FullDocumentReader(proxy: proxy, maxIterationsPerDirection: InputCapture.maxCharacters + 1,
                                        requiresExactHops: true, settle: settle)
        switch await reader.read() {
        case .tooLong: throw WholeInputCaptureError.tooLong
        case .failed: throw PinyinCaptureError.incomplete
        case .snapshot(let left, let right):
            guard document == proxy.documentIdentifier else { throw PinyinCaptureError.incomplete }
            if let anchor {
                guard left.hasSuffix(anchor.before), right.hasPrefix(anchor.after) else {
                    throw PinyinCaptureError.incomplete
                }
            }
            return try WholeInputCapture.makeFullDocument(beforeCursor: left, afterCursor: right,
                documentIdentifierString: document?.uuidString, maxCharacters: InputCapture.maxCharacters)
        }
    }
}

/// Keeps the tap synchronous through candidate selection. A cancelled cursor walk
/// still owns the proxy until the reader has restored the original position.
@MainActor
public final class PinyinRewriteAction {
    private var busy = false

    public init() {}

    public func begin(
        from proxy: TextDocumentProxying,
        prepare: () -> Bool,
        anchor: () -> PinyinCommitAnchor?,
        settle: @escaping () async -> Void = { try? await Task.sleep(nanoseconds: 50_000_000) },
        complete: @escaping (Result<WholeInputCapture, Error>) -> Void
    ) -> Task<Void, Never>? {
        guard !busy else { return nil }
        busy = true
        guard prepare() else { busy = false; return nil }
        let committed = anchor()
        return Task {
            defer { busy = false }
            do {
                let capture = try await PinyinRewriteCapture.capture(from: proxy, afterCommit: committed, settle: settle)
                if !Task.isCancelled { complete(.success(capture)) }
            } catch {
                if !Task.isCancelled { complete(.failure(error)) }
            }
        }
    }
}
