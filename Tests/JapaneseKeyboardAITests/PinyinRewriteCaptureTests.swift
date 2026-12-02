import Foundation
import Testing
@testable import JapaneseKeyboardAI

@MainActor
struct PinyinRewriteCaptureTests {
    @Test func waitsForHostCommitInMiddleOfMessage() async throws {
        let proxy = WindowedFakeProxy(text: "我们明天好吗？", cursor: 4, maxWindow: 4)
        let anchor = PinyinCommitAnchor(before: "我们明天见面", after: "好吗？")
        var ticks = 0
        let capture = try await PinyinRewriteCapture.capture(from: proxy, afterCommit: anchor) {
            ticks += 1
            if ticks == 3 { proxy.insertText("见面") }
        }
        let request = RewriteRequest(prompt: "rewrite", text: capture.targetText, locale: "ja-JP", appVersion: "test")
        #expect(request.text == "我们明天见面好吗？")
        #expect(proxy.insertCalls == 1)
        #expect(proxy.cursor == 6)
        #expect(proxy.text == request.text)
        try await WholeInputReplacementEngine.replaceFullDocument(capture: capture, with: "明天见！", proxy: proxy, settle: {})
        #expect(proxy.text == "明天见！")
        #expect(proxy.insertCalls == 2)
    }

    @Test func doubleTapCommitsAndSubmitsOnce() async {
        let proxy = WindowedFakeProxy(text: "")
        let action = PinyinRewriteAction()
        var requests: [RewriteRequest] = []
        func tap() -> Task<Void, Never>? {
            action.begin(from: proxy, prepare: {
                proxy.insertText("见面")
                return true
            }, anchor: { PinyinCommitAnchor(before: "见面", after: "") }, settle: {}) { result in
                if case .success(let capture) = result {
                    requests.append(RewriteRequest(prompt: "rewrite", text: capture.targetText, locale: "ja-JP", appVersion: "test"))
                }
            }
        }
        let first = tap()
        let second = tap()
        #expect(second == nil)
        await first?.value
        #expect(requests.map(\.text) == ["见面"])
        #expect(proxy.text == "见面")
        #expect(proxy.insertCalls == 1)
    }

    @Test func postConversionLimit() async throws {
        for count in [1999, 2000, 2001] {
            let body = String((0..<(count - 2)).compactMap { UnicodeScalar(0x4e00 + $0).map(Character.init) })
            let text = body + "见面"
            let proxy = WindowedFakeProxy(text: text, maxWindow: 64)
            let anchor = PinyinCommitAnchor(before: String(body.suffix(64)) + "见面", after: "")
            var requests: [String] = []
            do {
                let capture = try await PinyinRewriteCapture.capture(from: proxy, afterCommit: anchor, settle: {})
                requests.append(capture.targetText)
            } catch WholeInputCaptureError.tooLong {
                #expect(count == 2001)
            }
            #expect(requests == (count <= 2000 ? [text] : []))
            #expect(proxy.text == text)
            #expect(proxy.cursor == count)
        }
    }

    @Test func rejectsStaleCommitAndIncompleteWalk() async {
        let stale = WindowedFakeProxy(text: "我们明天jianmian")
        let anchor = PinyinCommitAnchor(before: "我们明天见面", after: "")
        await #expect(throws: PinyinCaptureError.self) {
            try await PinyinRewriteCapture.capture(from: stale, afterCommit: anchor, settle: {})
        }
        #expect(stale.text == "我们明天jianmian")
        let partial = WindowedFakeProxy(text: "我们明天见面好吗？", cursor: 4, maxWindow: 2, adjustBehavior: .ignore)
        await #expect(throws: PinyinCaptureError.self) {
            try await PinyinRewriteCapture.capture(from: partial, afterCommit: nil, settle: {})
        }
        #expect(partial.deleteCalls == 0)
        #expect(partial.cursor == 4)
    }

    @Test func readsLongDraftWhenHostBatchesCursorUpdatesAndResizesWindows() async throws {
        let text = String((0..<2000).map { Character(UnicodeScalar(0x4E00 + $0)!) })
        let proxy = WindowedFakeProxy(text: text, cursor: 1996, maxWindow: 302)
        var pending: [Int] = []
        var ticks = 0
        proxy.deferAdjustment = { pending.append($0) }
        let capture = try await PinyinRewriteCapture.capture(from: proxy, afterCommit: nil) {
            ticks += 1
            if ticks.isMultiple(of: 4) {
                pending.forEach(proxy.applyAdjustment)
                pending.removeAll()
                proxy.maxWindow = 300
            }
        }
        #expect(capture.targetText == text)
        #expect(proxy.cursor == 1996)
    }

    @Test func preservesDuplicateTextAcrossWindows() async throws {
        let proxy = WindowedFakeProxy(text: "明天见见你", maxWindow: 3)
        let capture = try await PinyinRewriteCapture.capture(from: proxy, afterCommit: nil, settle: {})
        #expect(capture.targetText == proxy.text)
    }
}
