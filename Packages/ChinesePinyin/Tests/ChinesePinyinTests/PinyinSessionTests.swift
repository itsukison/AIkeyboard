import ChinesePinyin
import Testing

@MainActor
struct PinyinSessionTests {
    @Test func continuousPinyinAndCorrection() {
        let session = PinyinSession()
        defer { session.close() }
        #expect(session.isAvailable)
        for (input, expected) in [("womenmingtianjianmian", "我们明天见面"),
                                  ("womem", "我们"), ("jianmain", "见面")] {
            for letter in input { #expect(session.type(letter) == nil) }
            #expect(session.candidates.first == expected)
            #expect(session.acceptHighlighted() == expected)
            #expect(session.acceptHighlighted() == nil)
        }
        for letter in "nishi" { _ = session.type(letter) }
        #expect(session.candidates.contains("你是"))
        let firstPage = session.candidates
        session.expandCandidates()
        #expect(session.candidates.starts(with: firstPage))
        #expect(session.candidates.count > firstPage.count)
        #expect(session.choose("不是", at: 1) == "不是")
    }

    @Test func partialSelectionAndBackspace() {
        let session = PinyinSession()
        defer { session.close() }
        for letter in "womenmingtianjianmian" { _ = session.type(letter) }
        #expect(session.choose("我们", at: 1) == nil)
        #expect(session.acceptHighlighted() == "我们明天见面")
        for letter in "women" { _ = session.type(letter) }
        _ = session.backspace()
        _ = session.type("m")
        #expect(session.acceptHighlighted() == "我们")
        for letter in "mingtin" { _ = session.type(letter) }
        #expect(session.candidates.first == "明天")
    }
}
