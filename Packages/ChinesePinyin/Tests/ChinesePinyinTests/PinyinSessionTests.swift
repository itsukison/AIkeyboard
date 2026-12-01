import ChinesePinyin
import Testing

@MainActor
struct PinyinSessionTests {
    @Test func continuousPinyinAndCorrection() {
        let session = PinyinSession()
        defer { session.close() }
        #expect(session.isAvailable)
        let samples = [
            ("womenmingtianjianmian", ["我们明天见面", "我们明天见面再说", "我们明天"]),
            ("womem", ["我们", "我们的", "我门"]),
            ("jianmain", ["捡main", "见", "件"]),
            ("nishi", ["不是", "你是", "你试"]),
            ("mingtin", ["铭庭", "名印", "明引"])
        ]
        for (input, expected) in samples {
            for letter in input { #expect(session.type(letter) == nil) }
            #expect(Array(session.candidates.prefix(3)) == expected)
            #expect(session.acceptHighlighted() == expected[0])
            #expect(session.acceptHighlighted() == nil)
        }
        for letter in "nishi" { _ = session.type(letter) }
        let firstPage = session.candidates
        session.expandCandidates()
        #expect(session.candidates.starts(with: firstPage))
        #expect(session.candidates.count > firstPage.count)
        #expect(session.choose("你是", at: 1) == "你是")
    }

    @Test func returnCommitsSpellingAndSpaceCommitsCandidate() {
        let session = PinyinSession()
        defer { session.close() }
        for letter in "nihao" { _ = session.type(letter) }
        #expect(session.confirmSpelling() == "nihao")
        #expect(session.preedit.isEmpty)
        for letter in "nihao" { _ = session.type(letter) }
        #expect(session.acceptHighlighted() == "你好")
        for letter in "nihaoA" { _ = session.type(letter) }
        #expect(session.acceptHighlighted() == "你好A")
    }

    @Test func partialSelectionAndBackspace() throws {
        let session = PinyinSession()
        defer { session.close() }
        for letter in "womenmingtianjianmian" { _ = session.type(letter) }
        let index = try #require(session.candidates.firstIndex(of: "我们"))
        #expect(session.choose("我们", at: index) == nil)
        #expect(session.acceptHighlighted() == "我们明天见面")
        for letter in "women" { _ = session.type(letter) }
        _ = session.backspace()
        _ = session.type("m")
        #expect(session.acceptHighlighted() == "我们")
        for letter in "mingtin" { _ = session.type(letter) }
        #expect(session.candidates.first == "铭庭")
    }
}
