import XCTest
@testable import TidyEngine

/// Web pages, Markdown and plain text only hold a text. All pages and texts are made up.
final class WebPageTests: XCTestCase {
    private func ctx() -> Context { var c = Context(); c.bayes = Bayes(); c.trained = PaperReader.shared; return c }
    private func say(_ n: String, _ t: String, _ m: ModelSays? = nil) -> Suggestion { decide(FileInfo(path: "/r/\(n)"), readText(Data(t.utf8), ext: extOf(n)), ctx(), model: m) }
    private let lesson = """
    <!doctype html><html><head><meta charset="utf-8"><title>How bees find home &middot; Lesson 3</title>
    <meta name="description" content="A study page about bees &amp; maps">
    <style>.invoice > p { color: red } /* total amount due */</style><script>const s = "<h1>invoice no 5</h1>"; if (1 < 2) { total() }</script></head>
    <body><!-- <h2>Hidden</h2> --><nav><a>Home</a><a>Invoice archive</a></nav><svg><title>bee icon</title></svg>
    <h1>How bees <em>find</em> home</h1><p data-x="a > b">In this lesson you learn how a bee uses the sun. 3 < 5 is true.</p>
    <h2>Exercise 1</h2><p>Definition: a waggle dance is a dance that shows the way.</p><h2>Homework</h2><p>Draw the dance for a field in the north.</p>
    <footer>Invoice address: Hive Lane 1</footer></body></html>
    """

    func testOnlyWhatAPersonSeesIsRead() {
        let p = webPage(lesson); XCTAssertEqual(p.title, "How bees find home · Lesson 3"); XCTAssertEqual(p.about, "A study page about bees & maps"); XCTAssertEqual(p.heads, ["How bees find home", "Exercise 1", "Homework"])
        XCTAssertTrue(p.text.contains("3 < 5 is true")); XCTAssertTrue(p.text.hasPrefix("How bees find home\nIn this lesson"), p.text)
        for w in ["nvoice", "color", "Hidden", "total", "icon", "a > b"] { XCTAssertFalse(p.told.contains(w), w) }
    }
    func testBrokenPagesDoNotHideTheirText() {
        XCTAssertEqual(webPage("<body><nav>Menu<p>Text after a menu that never ends</p>").text, "Menu\nText after a menu that never ends")
        XCTAssertEqual(webPage("<p>Before</p><script>let a = 1").text, "Before"); XCTAssertEqual(webPage("<p>It's 5 o'clock <b>now</b></p>").text, "It's 5 o'clock now"); XCTAssertEqual(webPage("").text, ""); XCTAssertEqual(webPage("<").text, "<"); XCTAssertEqual(webPage("<p").text, "")
    }
    func testAWebPageGoesWhereItsTextBelongs() {
        XCTAssertEqual(FileInfo(path: "/r/a.html").group, "text"); XCTAssertEqual(FileInfo(path: "/r/a.css").group, "code"); XCTAssertEqual(say("app.js", "let a = 1").folder, "Code")
        let s = say("page (2).html", lesson); XCTAssertEqual(s.kind, "study", "\(s.why)"); XCTAssertEqual(s.folder, "Study"); XCTAssertTrue(s.sure, "\(s.conf) \(s.why)")
        XCTAssertEqual(say("page.txt", lesson).folder, "Study", "a web page with another ending"); XCTAssertEqual(say("page.md", lesson).folder, "Study")
    }
    func testAPageWithoutTextWaits() {
        let s = say("tool.html", "<html><head><title></title><script>draw()</script></head><body><canvas></canvas></body></html>"); XCTAssertFalse(s.sure); XCTAssertNotEqual(s.kind, "code")
    }
    func testLongTextWithoutSignsIsNotASureNote() {
        let long = Array(repeating: "The blue door stays open while the wind moves the grass and nobody minds the noise of it.", count: 8).joined(separator: "\n")
        for n in ["thoughts.txt", "thoughts.md"] { XCTAssertFalse(say(n, long).sure, n) }
        let s = say("list.txt", "Milk, bread, lamp for the hall"); XCTAssertEqual(s.kind, "note"); XCTAssertTrue(s.sure, "a few jotted lines are a note")
    }
    func testAppleAloneMakesNoPageReady() {
        let vague = "<html><body><p>" + Array(repeating: "The blue door stays open while the wind moves the grass.", count: 9).joined(separator: " ") + "</p></body></html>"
        for k in ["plan", "study", "note", "other"] { XCTAssertFalse(say("x.html", vague, ModelSays(kind: k)).sure, k) }
    }
    func testAPageKeptAsCodeIsReadAgain() {
        let f = FileInfo(path: "/r/old.html"); var c = Card(f, root: "/r"); c.readAt = 5; var s = Shelf([c]); XCTAssertNotNil(s.known(f, root: "/r"))
        c.group = "code"; s = Shelf([c]); XCTAssertNil(s.known(f, root: "/r"), "an older version never opened it")
    }
    func testALargePageIsReadQuickly() {
        let big = "<html><body><h1>Garden plan</h1><img src=\"data:image/png;base64," + String(repeating: "QUJD", count: 1_200_000) + "\"><p>Words after the picture</p></body></html>"
        let t = ContinuousClock.now, r = readText(Data(big.utf8), ext: "html"), took = ContinuousClock.now - t; XCTAssertTrue(r.text.contains("Words after the picture")); XCTAssertLessThan(took, .seconds(8)); print("a page of \(big.utf8.count / 1_000_000) MB took \(took)")
    }
    func testResearchForWorkIsNotSurelyAPaper() throws {
        let t = "Abstract\nWe study how small bakeries repair their ovens. Prior work looked at large plants only.\nMethod: 41 owners were asked in a survey. Results: 62% repair an oven only after it stops (p < 0.05).\nDiscussion: the sample is small. Our findings agree with earlier studies of maintenance [3], [7].\nFuture work should follow the same ovens for a year.\nReferences\n[3] A. Moss, Ovens and people, 2019.\n[7] L. Reed, Repair habits, 2021."
        let g = try XCTUnwrap(PaperReader.shared?.guess(t)); XCTAssertEqual(g.kind, "paper"); XCTAssertGreaterThan(g.p, PaperReader.limit)
        let s = say("chat 4.md", "Oven repair in bakeries\n" + t.replacingOccurrences(of: "Abstract\n", with: "").replacingOccurrences(of: "References\n", with: ""), ModelSays(kind: "report")); XCTAssertFalse(s.sure && s.folder == "Study", "\(s.kind) \(s.why)")
    }
}
