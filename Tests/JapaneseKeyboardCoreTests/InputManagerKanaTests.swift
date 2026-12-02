import XCTest
import KeyboardPreferences
@testable import JapaneseKeyboardCore

@MainActor
final class InputManagerKanaTests: XCTestCase {

    private func makeManagerWithAdapter() -> InputManager {
        let im = InputManager(buffer: KanaInputBuffer())
        im.setAdapter(KanaKanjiAdapter())
        return im
    }

    private func tap(_ im: InputManager, _ key: FlickKanaTable.FlickKey, now: Date) {
        im.applyFlick(key, direction: nil, startedAt: now)
    }

    func testAppendKanaBuildsComposition() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.appendKana("あ")
        XCTAssertTrue(im.isComposing)
        XCTAssertEqual(im.displayKana, "あ")
    }

    func testAppendMultipleKana() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.appendKana("き")
        im.appendKana("ょ")
        im.appendKana("う")
        XCTAssertEqual(im.displayKana, "きょう")
    }

    func testTapCycleReplacesLastKanaWithinTimeout() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        tap(im, FlickKanaTable.a, now: start)
        XCTAssertEqual(im.displayKana, "あ")
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.2))
        XCTAssertEqual(im.displayKana, "い")
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.4))
        XCTAssertEqual(im.displayKana, "う")
    }

    func testTapCycleAfterTimeoutStartsNewKana() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        tap(im, FlickKanaTable.a, now: start)
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.9))
        XCTAssertEqual(im.displayKana, "ああ")
    }

    func testTapCycleDifferentKeyAppends() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        tap(im, FlickKanaTable.a, now: start)
        tap(im, FlickKanaTable.ka, now: start.addingTimeInterval(0.2))
        XCTAssertEqual(im.displayKana, "あか")
    }

    func testTapCycleWraps() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        for offset in stride(from: 0.0, through: 1.0, by: 0.2) {
            tap(im, FlickKanaTable.a, now: start.addingTimeInterval(offset))
        }
        XCTAssertEqual(im.displayKana, "あ")
    }

    func testDirectKanaAppendResetsTapCycle() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        tap(im, FlickKanaTable.a, now: start)
        im.appendKana("お")
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.2))
        XCTAssertEqual(im.displayKana, "あおあ")
    }

    func testBackspaceResetsTapCycle() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        tap(im, FlickKanaTable.a, now: start)
        XCTAssertTrue(im.backspace())
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.2))
        XCTAssertEqual(im.displayKana, "あ")
    }

    func testToggleLastKanaResetsTapCycle() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        tap(im, FlickKanaTable.ta, now: start)
        tap(im, FlickKanaTable.ta, now: start.addingTimeInterval(0.2))
        XCTAssertEqual(im.displayKana, "ち")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "ぢ")
        tap(im, FlickKanaTable.ta, now: start.addingTimeInterval(0.4))
        XCTAssertEqual(im.displayKana, "ぢた")
    }

    func testPreviewLeavesMarkedTextAndConversionAlone() async {
        let im = makeManagerWithAdapter()
        var notified: [String] = []
        im.onMarkedTextDidChange = { notified.append($0) }
        let time = Date()
        XCTAssertEqual(im.flickCenterPreview(for: FlickKanaTable.ka, at: time), "か")
        XCTAssertFalse(im.isComposing)
        XCTAssertTrue(notified.isEmpty)
        XCTAssertNil(im.currentConversionTask())

        im.applyFlick(FlickKanaTable.ka, direction: .left, startedAt: time)
        XCTAssertEqual(notified, ["き"])
        await im.currentConversionTask()?.value
        XCTAssertFalse(im.candidates.isEmpty)
    }

    func testTapThenDirectionalFlickAlwaysAppendsIncludingWhenItMatchesCyclePreview() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date()
        tap(im, FlickKanaTable.a, now: start)
        let next = start.addingTimeInterval(0.12)
        XCTAssertEqual(im.flickCenterPreview(for: FlickKanaTable.a, at: next), "い")
        XCTAssertEqual(im.displayKana, "あ")
        im.applyFlick(FlickKanaTable.a, direction: .left, startedAt: next)
        XCTAssertEqual(im.displayKana, "あい")
        tap(im, FlickKanaTable.a, now: next.addingTimeInterval(0.12))
        XCTAssertEqual(im.displayKana, "あいあ")
    }

    func testFlickOnlyKeepsTheCompositionAndClearsTapHistory() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date()
        tap(im, FlickKanaTable.a, now: start)
        im.flickOnly = true
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.12))
        im.applyFlick(FlickKanaTable.a, direction: .left, startedAt: start.addingTimeInterval(0.24))
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "ああぃ")
        im.flickOnly = false
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.36))
        XCTAssertEqual(im.displayKana, "ああぃあ")
    }

    func testTwoPunctuationTapsInBothModes() {
        for flickOnly in [false, true] {
            let im = InputManager(buffer: KanaInputBuffer())
            im.flickOnly = flickOnly
            let start = Date()
            tap(im, FlickKanaTable.kutoten, now: start)
            tap(im, FlickKanaTable.kutoten, now: start.addingTimeInterval(0.12))
            XCTAssertEqual(im.displayKana, flickOnly ? "、、" : "。")
        }
    }

    func testTypingKyouProducesCandidates() async {
        let im = makeManagerWithAdapter()
        im.appendKana("き")
        im.appendKana("ょ")
        im.appendKana("う")
        await im.currentConversionTask()?.value
        XCTAssertFalse(im.candidates.isEmpty)
        XCTAssertTrue(im.candidates.map(\.text).contains("今日"))
    }

    func testCommitTextIsKanaWhenNoSelection() async {
        let im = makeManagerWithAdapter()
        im.appendKana("き")
        im.appendKana("ょ")
        im.appendKana("う")
        await im.currentConversionTask()?.value
        XCTAssertEqual(im.commitText, "きょう")
    }

    func testBackspaceShortensComposition() async {
        let im = makeManagerWithAdapter()
        im.appendKana("き")
        im.appendKana("ょ")
        im.appendKana("う")
        await im.currentConversionTask()?.value
        XCTAssertTrue(im.backspace())
        XCTAssertEqual(im.displayKana, "きょ")
    }

    func testBackspaceOnEmptyReturnsFalse() {
        let im = InputManager(buffer: KanaInputBuffer())
        XCTAssertFalse(im.backspace())
    }

    func testResetClearsState() async {
        let im = makeManagerWithAdapter()
        im.appendKana("あ")
        await im.currentConversionTask()?.value
        im.reset()
        XCTAssertFalse(im.isComposing)
        XCTAssertEqual(im.displayKana, "")
        XCTAssertTrue(im.candidates.isEmpty)
    }

    func testSelectNextCandidateCycles() async {
        let im = makeManagerWithAdapter()
        im.appendKana("き")
        im.appendKana("ょ")
        im.appendKana("う")
        await im.currentConversionTask()?.value
        XCTAssertNil(im.selectedCandidateIndex)
        im.selectNextCandidate()
        XCTAssertEqual(im.selectedCandidateIndex, 0)
        XCTAssertEqual(im.markedText, im.candidates[0].text)
    }

    func testToggleDakutenOnKa() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.appendKana("か")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "が")
    }

    func testToggleHaRowCycles() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.appendKana("は")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "ば")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "ぱ")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "は")
    }

    func testToggleSmallKana() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.appendKana("つ")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "っ")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "づ")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "つ")
    }

    func testToggleOnEmptyIsNoOp() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "")
    }

    func testToggleOnKanaWithNoAlternateIsNoOp() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.appendKana("ん")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "ん")
    }

    func testToggleAfterMultipleKanaTogglesLastOnly() {
        let im = InputManager(buffer: KanaInputBuffer())
        im.appendKana("き")
        im.appendKana("ょ")
        im.appendKana("う")
        im.toggleLastKanaCharacterType()
        XCTAssertEqual(im.displayKana, "きょう".dropLast() + "ぅ")
    }

    func testCallbackFiresOnKanaInput() {
        let im = InputManager(buffer: KanaInputBuffer())
        var notified: [String] = []
        im.onMarkedTextDidChange = { notified.append($0) }
        im.appendKana("あ")
        XCTAssertEqual(notified, ["あ"])
        im.appendKana("い")
        XCTAssertEqual(notified, ["あ", "あい"])
    }

    func testCallbackFiresOnTapCycleReplacement() {
        let im = InputManager(buffer: KanaInputBuffer())
        let start = Date(timeIntervalSince1970: 1_000)
        var notified: [String] = []
        im.onMarkedTextDidChange = { notified.append($0) }
        tap(im, FlickKanaTable.a, now: start)
        tap(im, FlickKanaTable.a, now: start.addingTimeInterval(0.2))
        XCTAssertEqual(notified, ["あ", "い"])
    }
}
