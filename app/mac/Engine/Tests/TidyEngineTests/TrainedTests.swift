import XCTest
@testable import TidyEngine

/// The trained reader inside the whole decision. All texts are made up.
final class TrainedTests: XCTestCase {
    private func ctx(_ on: Bool = true) -> Context { var c = Context(); c.bayes = Bayes(); c.trained = on ? PaperReader.shared : nil; return c }
    private func say(_ n: String, _ t: String, _ c: Context, _ m: ModelSays? = nil) -> Suggestion { var r = Reading(); r.text = t; return decide(FileInfo(path: "/r/\(n)"), r, c, model: m) }
    private let letter = "14 Mill Lane\nHarrowby\n3 November 2026\n\nDear Mr Pell,\n\nThank you for coming to look at the garden wall last week. I have thought about what you said and I would like you to go ahead before the frost comes. My neighbour is happy for you to use her gate.\n\nPlease let me know which morning suits you. I am at home most days except Thursday.\n\nWith kind regards,\nEdith Marlow"

    func testItIsInTheAppAndReads() throws {
        let r = try XCTUnwrap(PaperReader.shared, "the model must be part of the package"), g = try XCTUnwrap(r.guess(letter)); XCTAssertEqual(g.kind, "letter"); XCTAssertGreaterThan(g.p, PaperReader.limit)
        XCTAssertNil(r.guess("Too short")); XCTAssertNotNil(Prefs().context(Bayes()).trained, "the app must use it")
    }
    func testAPaperWithoutTellingWordsNoLongerWaits() {
        let before = say("scan0003.pdf", letter, ctx(false)), s = say("scan0003.pdf", letter, ctx()); XCTAssertFalse(before.sure); XCTAssertTrue(s.sure); XCTAssertEqual(s.kind, "letter"); XCTAssertEqual(s.folder, "Documents")
        XCTAssertTrue(s.why.contains { $0.hasPrefix("It reads like other") }); XCTAssertFalse(s.proved, "nothing is learned from the model alone")
    }
    func testANameOrAppleCanHoldItBack() {
        XCTAssertFalse(say("boarding pass.pdf", letter, ctx()).sure && say("boarding pass.pdf", letter, ctx()).kind == "letter")
        let s = say("scan0003.pdf", letter, ctx(), ModelSays(kind: "ticket")); XCTAssertFalse(s.sure, "\(s.kind) \(s.why)")
    }
    func testNotesPicturesAndTablesStayWhatTheyAre() {
        XCTAssertEqual(say("ideas.txt", letter, ctx()).kind, say("ideas.txt", letter, ctx(false)).kind); XCTAssertEqual(say("IMG_2087.jpg", letter, ctx()).kind, "photo"); XCTAssertEqual(say("table.xlsx", letter, ctx()).kind, "spreadsheet")
    }
    func testYourRuleComesFirst() throws { var c = ctx(); c.rules = [try parseRule("letters go to Post")]; XCTAssertEqual(say("scan0003.pdf", letter, c).folder, "Post") }
    func testManyAtTheSameTime() { DispatchQueue.concurrentPerform(iterations: 200) { _ in XCTAssertEqual(PaperReader.shared?.guess(letter)?.kind, "letter") } }
    /// The words and Apple's model see one folder. The trained reader names another, but is not sure of it.
    func testAWeakGuessDoesNotOutweighTwoReadersThatAgree() throws {
        let t = String(repeating: "I hope you are well. The pond behind our house has frogs on the left side now, and your old pump is loud, but we think of you each summer. ", count: 9) + "The project needs a new pump, a longer pipe and one free weekend. The workflow is simple."
        let g = try XCTUnwrap(PaperReader.shared?.guess(t)), j = judge(t, bayes: Bayes()); XCTAssertLessThan(g.p, PaperReader.limit); XCTAssertNotEqual(try XCTUnwrap(KINDS[g.kind], "\(g)").folder, "Work"); XCTAssertEqual(j.kind, "plan"); XCTAssertLessThan(j.conf, 0.4)
        XCTAssertFalse(say("scan0008.pdf", t, ctx()).sure)
        for m in ["plan", "report"] { let s = say("scan0008.pdf", t, ctx(), ModelSays(kind: m)); XCTAssertTrue(s.sure, "\(s.why)"); XCTAssertEqual(s.folder, "Work"); XCTAssertFalse(s.proved, "nothing is learned from a weak sign"); XCTAssertFalse(s.why.contains { $0.contains("please check") }, "\(s.why)") }
        XCTAssertFalse(say("scan0008.pdf", t, ctx(), ModelSays(kind: "medical")).sure); XCTAssertFalse(say("scan0008.pdf", letter, ctx(), ModelSays(kind: "plan")).sure, "a sure trained reader still holds it back")
    }
    func testOneSharedWordAndImportantPapersNeedMore() {
        let long = String(repeating: "I hope you are well. The pond behind our house has frogs on the left side now, and your old pump is loud, but we think of you each summer. ", count: 9)
        XCTAssertFalse(say("scan0009.pdf", long + "This is a report.", ctx(), ModelSays(kind: "report")).sure, "both saw the same word")
        for (w, m) in [("Wait at the gate.", "ticket"), ("The total is nine frogs.", "bill")] { let s = say("scan0009.pdf", long + w, ctx(), ModelSays(kind: m)); XCTAssertFalse(s.sure, "\(m) \(s.why)") }
    }
}
