import XCTest
@testable import TidyEngine

/// The log of a decision only listens: the answer is the same with it and without it. All texts are made up.
final class DecisionLogTests: XCTestCase {
    private let texts = ["", "Bluefern Power Company\nElectricity bill\nUnits consumed 214 kWh\nBill date 3 Dec 2026\nTotal amount due Rs 1,840.00", "Hello Meera,\nWe look forward to welcoming you on 14 January 2027. Your room with a garden view is held for three nights.\nThe front desk", "Quotation\nTidewell Interiors\nDate 21 Nov 2026\nTotal Rs 42,500.00", "Minutes of the meeting\nGarden Wall Redesign\nAttendees: Ila, Ravi\nAction items: Ila draws the plan."]
    private func contexts() throws -> [Context] {
        var a = Context(); a.bayes = Bayes(); a.today = "2026-12-23"; var b = a; b.trained = .shared; var c = b; c.rules = [try parseRule("bills go to Home"), try parseRule("leave .csv files alone")]; c.rename = .all
        var d = b; for _ in 0..<2 { d.learned.learn([Taught(sender: nil, kind: "hotel", folder: "Trips", was: "Travel")]) }; return [a, b, c, d]
    }
    func testTheLogChangesNoDecision() throws {
        for c in try contexts() { for t in texts { for n in ["scan0003.pdf", "Lab report.docx", "IMG_2087.jpg", "a.txt", "b.csv", "c.dmg", "nothing"] { for m in [nil, ModelSays(kind: "bill"), ModelSays(kind: "other"), ModelSays()] as [ModelSays?] {
            var r = Reading(); r.text = t; r.pages = 1; let f = FileInfo(path: "/r/\(n)"), log = DecisionLog(), s = decide(f, r, c, model: m, log: log)
            // Two types with the same points may change places between two calls, with or without a log.
            let plain = (0..<3).map { _ in decide(f, r, c, model: m) }; XCTAssertTrue(plain.contains(s), "\(n)")
            XCTAssertEqual(log.trace.stages.last?.kind, s.kind); XCTAssertEqual(log.trace.stages.last!.conf, s.conf, accuracy: 0.006, "the last step is the answer")
        } } } }
    }
    func testItSaysWhoDecidedAndWhereTheNameIsFrom() throws {
        let l = try contexts(); func trace(_ t: String, _ c: Context, _ n: String = "scan0003.pdf") -> DecisionTrace { var r = Reading(); r.text = t; let log = DecisionLog(); _ = decide(FileInfo(path: "/r/\(n)"), r, c, log: log); return log.trace }
        let bill = trace(texts[1], l[1]); XCTAssertEqual(bill.folderBy, "normal"); XCTAssertTrue(bill.unclear); XCTAssertEqual(bill.nameWhy, "made"); XCTAssertEqual(bill.points.first?.kind, "bill"); XCTAssertFalse(bill.trained.isEmpty)
        XCTAssertEqual(bill.parts.first { $0.what == "amount" }?.value, "₹1,840"); XCTAssertEqual(bill.parts.first { $0.what == "date" }?.value, "2026-12-03"); XCTAssertEqual(bill.parts.first { $0.what == "date" }?.from, "text")
        XCTAssertEqual(trace(texts[1], l[2]).folderBy, "rule"); XCTAssertEqual(trace(texts[2], l[3]).folderBy, "normal", "a habit asks, and decides nothing"); XCTAssertEqual(trace("a,b", l[2], "b.csv").folderBy, "leave"); XCTAssertEqual(trace(texts[1], l[1], "Power bill December.pdf").nameWhy, "clear")
    }
}
