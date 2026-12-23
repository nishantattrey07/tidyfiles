import XCTest
@testable import TidyEngine

/// macOS refuses Apple's model while memory is short. That says nothing about the file, so it must be asked about again, but never for ever.
final class AskAgainTests: XCTestCase {
    private func card(_ s: ModelSays?) -> Card { var c = Card(FileInfo(path: "/r/scan 4.pdf"), root: "/r"); c.says = s; return c }

    func testABusyMacIsNeverCounted() {
        var s: ModelSays? = nil; for _ in 0..<50 { s = .after(nil, was: s, busy: true) }
        XCTAssertNil(s); XCTAssertTrue(card(s).unasked)
        let once = ModelSays.after(nil, was: nil, busy: false); XCTAssertEqual(ModelSays.after(nil, was: once, busy: true), once)
    }
    func testAFileWithoutAnAnswerIsAskedAboutTwice() {
        var s: ModelSays? = nil, n = 0; while card(s).unasked, n < 10 { s = .after(nil, was: s, busy: false); n += 1 }
        XCTAssertEqual(n, 2)
    }
    func testAnAnswerEndsIt() {
        let s = ModelSays.after(ModelSays(kind: "bill"), was: .after(nil, was: nil, busy: false), busy: false); XCTAssertEqual(s?.kind, "bill"); XCTAssertFalse(card(s).unasked)
    }
    func testEmptyAnswersSavedBeforeThisAreAskedAboutAgain() throws {
        let old = try JSONDecoder().decode(ModelSays.self, from: Data(#"{"list":2}"#.utf8)); XCTAssertTrue(card(old).unasked)
        var s: ModelSays? = old; s = .after(nil, was: s, busy: false); XCTAssertTrue(card(s).unasked); s = .after(nil, was: s, busy: false); XCTAssertFalse(card(s).unasked)
        XCTAssertEqual(try JSONDecoder().decode(ModelSays.self, from: JSONEncoder().encode(s)), s, "the count is kept")
    }
    func testAnOlderListIsAskedAboutAgain() { XCTAssertTrue(card(ModelSays(kind: "bill", list: 1)).unasked) }
    func testThePausesGrowAndEnd() { XCTAssertEqual(ModelSays.pauses, ModelSays.pauses.sorted()); XCTAssertEqual(ModelSays.pauses.count, 3) }
}
