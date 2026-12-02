import XCTest
import KeyboardPreferences
@testable import JapaneseKeyboardCore

@MainActor
final class InputManagerTests: XCTestCase {

    private func makeManagerWithAdapter() -> InputManager {
        let im = InputManager()
        im.setAdapter(KanaKanjiAdapter())
        return im
    }

    func testInitialEmpty() {
        let im = InputManager()
        XCTAssertFalse(im.isComposing)
        XCTAssertEqual(im.displayKana, "")
        XCTAssertEqual(im.candidates.count, 0)
        XCTAssertEqual(im.markedText, "")
    }

    func testTypingKyouProducesCandidates() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        XCTAssertTrue(im.isComposing)
        XCTAssertEqual(im.displayKana, "きょう")
        // Wait for async conversion
        await im.currentConversionTask()?.value
        XCTAssertFalse(im.candidates.isEmpty)
        XCTAssertTrue(im.candidates.map(\.text).contains("今日"))
    }

    func testTypingPartialRomajiHasNoCandidates() async {
        let im = makeManagerWithAdapter()
        im.appendRomaji("k")
        XCTAssertTrue(im.isComposing)
        XCTAssertEqual(im.displayKana, "k")
        await im.currentConversionTask()?.value
        XCTAssertTrue(im.candidates.isEmpty)
    }

    func testBackspaceShortensComposition() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        XCTAssertEqual(im.displayKana, "きょう")
        XCTAssertTrue(im.backspace())
        XCTAssertEqual(im.displayKana, "きょ")
    }

    func testBackspaceShortensSmallYoonKanaComposition() async {
        let im = makeManagerWithAdapter()
        for ch in "nya" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        XCTAssertEqual(im.displayKana, "にゃ")
        XCTAssertTrue(im.backspace())
        XCTAssertEqual(im.displayKana, "に")
    }

    func testResetClearsState() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        im.reset()
        XCTAssertFalse(im.isComposing)
        XCTAssertEqual(im.displayKana, "")
        XCTAssertTrue(im.candidates.isEmpty)
        XCTAssertEqual(im.markedText, "")
    }

    func testMarkedTextStaysAsKanaAfterConversion() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        XCTAssertEqual(im.markedText, "きょう")
        await im.currentConversionTask()?.value
        XCTAssertFalse(im.candidates.isEmpty)
        XCTAssertEqual(im.markedText, "きょう")
    }

    func testCallbackFiresOnTyping() {
        let im = InputManager()
        var notified: [String] = []
        im.onMarkedTextDidChange = { notified.append($0) }
        im.appendRomaji("k")
        XCTAssertEqual(notified, ["k"])
        im.appendRomaji("o")
        XCTAssertEqual(notified, ["k", "こ"])
    }

    // External document change (e.g. a chat app's send button clearing the
    // field): the composition is dropped silently — no marked-text emission
    // into the host's fresh document — and the next composition notifies
    // from a clean slate.
    func testAbandonCompositionResetsSilentlyAndNextCompositionNotifies() {
        let im = InputManager()
        var notified: [String] = []
        im.onMarkedTextDidChange = { notified.append($0) }
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        XCTAssertTrue(im.isComposing)
        let notifiedBeforeAbandon = notified

        im.abandonComposition()
        XCTAssertFalse(im.isComposing)
        XCTAssertEqual(im.displayKana, "")
        XCTAssertEqual(im.candidates.count, 0)
        XCTAssertEqual(notified, notifiedBeforeAbandon)

        im.appendRomaji("a")
        XCTAssertEqual(notified.last, "あ")
    }

    // Space (次候補): selects the first candidate, then advances.
    func testSelectNextCandidateCycles() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        XCTAssertNil(im.selectedCandidateIndex)
        XCTAssertEqual(im.markedText, "きょう")

        im.selectNextCandidate()
        XCTAssertEqual(im.selectedCandidateIndex, 0)
        XCTAssertEqual(im.markedText, im.candidates[0].text)

        im.selectNextCandidate()
        XCTAssertEqual(im.selectedCandidateIndex, 1)
        XCTAssertEqual(im.markedText, im.candidates[1].text)
    }

    // Return when no candidate cycled: commit text is the raw kana, not the
    // top kanji guess. Matches native 確定 behavior.
    func testCommitTextIsKanaWhenNoSelection() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        XCTAssertFalse(im.candidates.isEmpty)
        XCTAssertNil(im.selectedCandidateIndex)
        XCTAssertEqual(im.commitText, "きょう")
    }

    // Return after cycling: commit text is the selected candidate.
    func testCommitTextIsSelectedCandidate() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        im.selectNextCandidate()
        XCTAssertEqual(im.commitText, im.candidates[0].text)
    }

    // Backspace first cancels candidate selection (reverts marked text to
    // kana); only a second backspace shrinks the buffer.
    func testBackspaceCancelsSelectionFirst() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        im.selectNextCandidate()
        XCTAssertNotNil(im.selectedCandidateIndex)

        XCTAssertTrue(im.backspace())
        XCTAssertNil(im.selectedCandidateIndex)
        XCTAssertEqual(im.markedText, "きょう")
        XCTAssertEqual(im.displayKana, "きょう")

        XCTAssertTrue(im.backspace())
        XCTAssertEqual(im.displayKana, "きょ")
    }

    // Typing more romaji clears selection; new keystrokes are not committed
    // against a stale candidate.
    func testAppendRomajiResetsSelection() async {
        let im = makeManagerWithAdapter()
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        im.selectNextCandidate()
        XCTAssertNotNil(im.selectedCandidateIndex)

        im.appendRomaji("a")
        XCTAssertNil(im.selectedCandidateIndex)
    }

    // A typo (unresolvable letter) mid-composition must not cut conversion
    // short: the convertible input keeps covering the full string with the
    // stray letter passed through, so the candidate bar shows the typo
    // instead of silently dropping everything after it.
    func testTypoMidCompositionKeepsConvertingFullInput() async {
        let im = makeManagerWithAdapter()
        for ch in "tabmono" {
            im.appendRomaji(ch)
        }
        XCTAssertEqual(im.displayKana, "たbもの")
        XCTAssertEqual(im.currentConversionInput, "たbもの")
        await im.currentConversionTask()?.value
        XCTAssertTrue(
            im.candidates.contains(where: { $0.text == "たbもの" }),
            "Expected raw input incl. typo in candidates: \(im.candidates.map(\.text))"
        )
    }

    // A trailing letter run is a partial syllable still being typed, not a
    // typo; it stays out of the conversion input.
    func testTrailingPartialRomajiExcludedFromConversion() {
        let im = InputManager()
        for ch in "kyouk" {
            im.appendRomaji(ch)
        }
        XCTAssertEqual(im.displayKana, "きょうk")
        XCTAssertEqual(im.currentConversionInput, "きょう")
    }

    func testPunctuationStaysInComposition() {
        let im = InputManager()
        for ch in "kyou？" {
            im.appendRomaji(ch)
        }

        XCTAssertTrue(im.isComposing)
        XCTAssertEqual(im.displayKana, "きょう？")
        XCTAssertEqual(im.currentConversionInput, "きょう？")
        XCTAssertEqual(im.commitText, "きょう？")
    }

    func testPendingNUsesSeparateReturnFlushAndSpaceValues() {
        let im = InputManager(learnedChoice: { _ in nil })
        im.appendRomaji("n")
        XCTAssertEqual(im.returnText, "n")
        XCTAssertEqual(im.commitText, "ん")
        im.selectNextCandidate()
        XCTAssertEqual(im.markedText, "n")
        XCTAssertEqual(im.returnText, "に")
        var accepted: [String] = []
        im.onAcceptRomajiCandidate = { accepted.append($0.text) }
        im.appendRomaji("a")
        XCTAssertEqual(accepted, ["に"])
        XCTAssertEqual(im.markedText, "あ")
    }

    func testFirstSpaceFreezesFreshOrLearnedChoiceDuringConversion() async {
        for preference in [nil, "から"] as [String?] {
            let im = InputManager(learnedChoice: { _ in preference })
            im.setAdapter(KanaKanjiAdapter())
            im.appendRomajiStroke("ka")
            im.selectNextCandidate()
            await im.currentConversionTask()?.value
            XCTAssertEqual(im.returnText, preference ?? "か")
            var updates: [String] = []
            im.onAcceptRomajiCandidate = { updates.append("commit " + $0.text) }
            im.onMarkedTextDidChange = { updates.append($0) }
            im.appendRomaji("a")
            XCTAssertEqual(updates, ["commit " + (preference ?? "か"), "あ"])
        }
    }

    func testKeyboardStylesWithLegacySelectionKeepTheirSpaceBehavior() {
        let im = InputManager(usesRomajiSelection: false)
        im.appendRomaji("n")
        im.selectNextCandidate()
        XCTAssertNil(im.selectedCandidateIndex)
        XCTAssertEqual(im.returnText, "ん")
    }

    func testSwipeDecoderSeparatesShortCorrectionsFromWordsAndLoops() {
        var centers: [Character: CGPoint] = [:]
        for (row, leading, y) in [("qwertyuiop", 20, 0), ("asdfghjkl-", 20, 54), ("zxcvbnm", 80, 108)] {
            for (index, letter) in row.enumerated() {
                centers[letter] = CGPoint(x: CGFloat(leading + 40 * index), y: CGFloat(y))
            }
        }
        func decode(_ path: String) -> String? {
            RomajiSwipeDecoder.decode(path.compactMap { centers[$0] }, centers: centers, keyWidth: 40)
        }
        XCTAssertNil(decode("kl"))
        XCTAssertNil(decode("ko"))
        XCTAssertEqual(decode("klk"), "kko")
        XCTAssertEqual(decode("arigatou"), "arigatou")
        XCTAssertEqual(decode("sushi"), "sushi")
    }

    // Learned next-word history surfaces in the prediction bar after a commit.
    // With no adapter set, requestPrediction takes the synchronous learned-only
    // path, so we can assert without awaiting azooKey.
    func testRequestPredictionShowsLearnedSuggestions() {
        let im = InputManager(nextWordSuggestions: { committed in
            committed == "食べたい"
                ? [Candidate(text: "ラーメン", reading: ""), Candidate(text: "そば", reading: "")]
                : []
        })
        im.requestPrediction(after: "食べたい")
        XCTAssertEqual(im.predictionSuggestions.map(\.text), ["ラーメン", "そば"])

        im.requestPrediction(after: "知らない")
        XCTAssertTrue(im.predictionSuggestions.isEmpty)
    }

    // The prediction bar scrolls horizontally, so the merge cap is 10 (was 4).
    func testPredictionBarCapsAtTen() {
        let many = (0..<12).map { Candidate(text: "語\($0)", reading: "") }
        let im = InputManager(nextWordSuggestions: { _ in many })
        im.requestPrediction(after: "何か")
        XCTAssertEqual(im.predictionSuggestions.count, 10)
    }

    func testExpandCandidateListNoOpWithoutCandidates() async {
        let im = InputManager()
        im.setAdapter(KanaKanjiAdapter())
        im.expandCandidateList()
        XCTAssertFalse(im.isCandidateListExpanded)
    }

    func testExpandAndCollapseCandidateList() async {
        let im = InputManager()
        im.setAdapter(KanaKanjiAdapter())
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        XCTAssertFalse(im.candidates.isEmpty)

        im.expandCandidateList()
        XCTAssertTrue(im.isCandidateListExpanded)

        im.collapseCandidateList()
        XCTAssertFalse(im.isCandidateListExpanded)
    }

    func testResetAutoCollapsesCandidateList() async {
        let im = InputManager()
        im.setAdapter(KanaKanjiAdapter())
        for ch in "kyou" {
            im.appendRomaji(ch)
        }
        await im.currentConversionTask()?.value
        im.expandCandidateList()
        XCTAssertTrue(im.isCandidateListExpanded)

        im.reset()
        XCTAssertFalse(im.isCandidateListExpanded)
    }
}
