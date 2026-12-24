import XCTest
import Foundation
@testable import TidyEngine

/// How a Markdown file becomes the blocks of a page, and when it is shown as it is written instead.
final class MarkdownTests: XCTestCase {
    private func one(_ t: String) -> MarkBlock? { let b = readMarkdown(t); XCTAssertEqual(b?.count, 1, t); return b?.first }
    private func words(_ b: [MarkBlock]?) -> String { (b ?? []).map { $0.text + $0.rows.map { $0.map { $0.map(\.text).joined() }.joined(separator: " ") }.joined(separator: " ") }.joined(separator: " ") }

    func testTheKindsOfBlocks() {
        let b = readMarkdown("# Garden\n\nWords\n\n```swift\nlet a = 1\n  b\n```\n\n---\n\n<div>raw</div>\n\n###### Small\n")
        XCTAssertEqual(b?.map(\.kind), [.heading(1), .text, .code, .rule, .code, .heading(6)]); XCTAssertEqual(b?[2].text, "let a = 1\n  b"); XCTAssertEqual(b?[4].text, "<div>raw</div>", "HTML is only text")
        XCTAssertEqual(readMarkdown("a\r\n\r\nb\r\n")?.map(\.text), ["a", "b"]); XCTAssertNil(readMarkdown("")); XCTAssertNil(readMarkdown("\n \n"))
    }
    func testTheLetters() {
        XCTAssertEqual(one("**kettle** *ladder* ~~river~~ `pencil` [station](https://garden.example/x) ![a red kettle](kettle.png) ![](window.png)")?.pieces.filter { $0.text != " " },
                       [MarkPiece(text: "kettle", style: .bold), MarkPiece(text: "ladder", style: .italic), MarkPiece(text: "river", style: .strike), MarkPiece(text: "pencil", style: .code), MarkPiece(text: "station", style: .link), MarkPiece(text: "a red kettle", style: .picture), MarkPiece(text: "window.png", style: .picture)])
        XCTAssertEqual(one("***both***")?.pieces, [MarkPiece(text: "both", style: [.bold, .italic])]); XCTAssertEqual(one("one  \ntwo\nthree")?.text, "one\u{2028}two three")
    }
    func testListsAndQuotes() {
        func marks(_ t: String) -> [[String]] { (readMarkdown(t) ?? []).map { $0.frames.map { switch $0 { case .quote: ">"; case .point(_, let m): m ?? "" } } } }
        XCTAssertEqual(marks("- a\n  1. b\n  2. c\n\n  d\n"), [["•"], ["", "1."], ["", "2."], [""]]); XCTAssertEqual(marks("3. a\n4. b\n"), [["3."], ["4."]]); XCTAssertEqual(marks("> a\n>\n> > b\n>\n> - c\n"), [[">"], [">", ">"], [">", "•"]])
        let t = readMarkdown("- [ ] to do\n- [x] done\n- [X] done too\n- [x](https://garden.example)\n"); XCTAssertEqual(t?.map(\.text), ["to do", "done", "done too", "x"]); XCTAssertEqual(marks("- [ ] to do\n- [x] done\n- [X] also\n- [x](https://garden.example)\n"), [["☐"], ["☑"], ["☑"], ["•"]])
    }
    func testTables() {
        let b = one("| Name | Amount | Where |\n|:--|--:|:-:|\n| **Kettle** | 12.50 | |\n| Ladder |\n"); XCTAssertEqual(b?.kind, .table([.left, .right, .middle])); XCTAssertEqual(b?.rows.count, 3); XCTAssertEqual(b?.rows.map(\.count), [3, 3, 3])
        XCTAssertEqual(b?.rows[1][0], [MarkPiece(text: "Kettle", style: .bold)]); XCTAssertEqual(b?.rows[1][2], []); XCTAssertEqual(b?.rows[2][0].first?.text, "Ladder")
    }
    /// macOS's reader leaves out the cells that have no column. Then the file is shown as it is written.
    func testNothingGetsLost() {
        XCTAssertNil(readMarkdown("| a | b |\n|---|---|\n| c | d | extra |\n")); XCTAssertNil(readMarkdown("| a | b |\n|---|---|\n| c | d | 99 |\n"), "an amount"); XCTAssertNil(readMarkdown("Text\n\n[^1]: Remark\n"), "a note of one word")
        XCTAssertTrue(keepsLetters("# One 12\n\n- [x] two", in: "One 12\n☑ two")); XCTAssertFalse(keepsLetters("# One 12", in: "One 1")); XCTAssertFalse(keepsLetters("---\ntitle: Kettle\n---\nLadder", in: "title: Kettle Ladde")); XCTAssertTrue(keepsLetters("---\ntitle: Kettle\n---\nLadder", in: "title: Kettle\nLadder"))
    }
    /// What is left out on purpose must not make an ordinary file look as if something were lost.
    func testOrdinaryFilesAreAPage() {
        for t in ["1. Install\n\n    ```bash\n    kettle 12\n    ```\n2. Run\n", "> ```json\n> {}\n> ```\n", "- ```sh\n  ladder\n  ```\n", "- a\n    - b\n\n        ```python\n        c\n        ```\n", "See [the river][r1] and [it][].\n\n[r1]: https://garden.example/river \"The river\"\n[it]: <kettle.md>\n",
                  "[a](https://garden.example/a_(b)?c=9 \"Title 7\")", "[![badge 5](https://garden.example/9.svg)](https://garden.example/8)", "Fish &amp; chips &#8377; 5 &copy;", "<https://garden.example/7>", "7. a\n7. b\n1. c\n", "1. 2. 3. x\n", "- 5\n- 6. a\n", "in\n2026. Then more\n", "Title 1\n=======\n\nTitle 2\n---\n",
                  "\\*5\\* \\[x\\]", "~~~kettle\n5\n~~~\n", "<!-- a comment 5 -->\n\nText\n", "Line with `[x](5)` and [] and ()", "* [x] a\n  + [ ] b\n1. [x] c\n", "Text[^1]\n\n[^1]: A note of several words, 12.\n"] { XCTAssertNotNil(readMarkdown(t), t) }
    }
    func testBrokenMarkupStaysText() {
        let b = readMarkdown("**never closed *and `not this\n\n[no address](\n\n![\n\n> - > 1.\n\n```\nnever closed 12"); XCTAssertNotNil(b); for w in ["**never", "*and", "`not", "[no address](", "!["] { XCTAssertTrue(words(b).contains(w), w) }; XCTAssertEqual(b?.last?.kind, .code)
    }
    func testFactsAtTheTop() {
        let b = readMarkdown("---\ntitle: Kettle\ntags: [a, b]\n---\n\n# Garden\n"); XCTAssertEqual(b?.map(\.kind), [.code, .heading(1)]); XCTAssertEqual(b?.first?.text, "title: Kettle\ntags: [a, b]"); XCTAssertEqual(readMarkdown("---\na: 1\n---")?.map(\.text), ["a: 1"])
        XCTAssertEqual(readMarkdown("---\n\nText\n\n---\n")?.map(\.kind), [.rule, .text, .rule]); XCTAssertEqual(readMarkdown("---\nnever: closed\n")?.first?.kind, .rule)
    }
    func testWhatIsTooMuchForAPage() {
        XCTAssertNil(readMarkdown(String(repeating: "a ", count: 100), cap: 199)); XCTAssertNotNil(readMarkdown(String(repeating: "a ", count: 100), cap: 200)); XCTAssertNil(readMarkdown(String(repeating: ">", count: 5000) + " deep"))
        XCTAssertNil(readMarkdown(String(repeating: "garden kettle\n", count: 1000)), "lines that make one endless paragraph"); XCTAssertNotNil(readMarkdown("```\n" + String(repeating: "garden kettle\n", count: 1000) + "```\n"))
    }
    func testOtherAlphabets() {
        let t = "# बगीचा\n\nالغلاية **على** السلم 🎉 👩‍👩‍👧\n\n| केतली | १२ |\n|---|---|\n| नदी | ३ |\n", b = readMarkdown(t); XCTAssertEqual(b?.first?.text, "बगीचा"); XCTAssertEqual(b?[1].text, "الغلاية على السلم 🎉 👩‍👩‍👧"); XCTAssertEqual(b?[2].rows[1][1].first?.text, "३")
    }
}
