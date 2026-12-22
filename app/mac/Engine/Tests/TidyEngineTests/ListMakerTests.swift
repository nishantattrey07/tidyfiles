import XCTest
@testable import TidyEngine

final class ListMakerTests: XCTestCase {
    private let bill = "Nimbus Broadband Pvt Ltd\nBroadband bill\nBill date: 04 Dec 2026\nAmount payable ₹1,178.00", vague = "Some words about nothing special that are long enough to be read by the app today."
    private func card(_ i: Int, _ text: String, _ ext: String = "pdf") -> Card { var c = Card(FileInfo(path: "/r/scan\(1000 + i).\(ext)"), root: "/r"), r = Reading(); r.text = text; c.keep(r); c.mtime = Double(i); return c }
    private func order(_ l: [Card], _ c: Context, _ n: Int, before: [TrayItem] = []) -> ListMaker.Order { .init(root: "/r", cards: l, context: c, number: n, before: before) }
    private func context() -> Context { var p = Prefs(); p.rename = .unclear; return p.context(Bayes()) }
    private func fresh(_ l: [Card], _ c: Context, _ before: [TrayItem] = []) -> [TrayItem] { settle(makeTray(l.sorted { $0.mtime > $1.mtime }, ctx: c, before: before), root: "/r", existing: []) }

    func testAFileTheModelClearedIsSorted() {
        let c = context(); var l = [card(0, "Cash memo for the kitchen shelf that came on Monday morning."), card(1, bill)]; var t = makeTray(l, ctx: c); XCTAssertTrue(t[0].waits); XCTAssertFalse(t[0].on)
        l[0].says = ModelSays(kind: "receipt"); t = makeTray(l, ctx: c, before: t); XCTAssertFalse(t[0].waits); XCTAssertTrue(t[0].on, "it is clear now, so it goes with the others")
        t[1].folder = "Mine"; t[1].stem = "My name"; t[1].byHand = true; t[1].on = true; t = makeTray(l, ctx: c, before: t); XCTAssertEqual(t[1].folder, "Mine"); XCTAssertEqual(t[1].stem, "My name"); XCTAssertTrue(t[1].on)
    }
    func testOneDecisionForOneChange() async throws {
        let m = ListMaker(), c = context(); var l: [Card] = []
        for i in 0..<440 { l.append(card(i, i % 3 == 0 ? vague : bill)); if i % 40 == 0 || i == 439 { _ = try await m.list(order(l, c, 1)) } }
        var n = await m.decided; XCTAssertEqual(n, 440, "one for each file while they are read")
        l[0].says = ModelSays(kind: "invoice"); let made = try await m.list(order(l, c, 1)); n = await m.decided; XCTAssertEqual(n, 441, "one for one answer"); XCTAssertEqual(made.items, fresh(l, c))
        for i in l.indices { l[i].vecs = [[1, 2]]; l[i].label(made.decisions[l[i].path]!) }; _ = try await m.list(order(l, c, 1)); n = await m.decided; XCTAssertEqual(n, 441, "results are not a reason to decide again")
        _ = try await m.list(order(l, c, 2)); n = await m.decided; XCTAssertEqual(n, 881, "a new context decides everything again")
        _ = try await m.list(order(Array(l.prefix(5)), c, 2)); let k = await m.count; XCTAssertEqual(k, 5, "files that left are forgotten")
        await m.forget(); let z = await m.count; XCTAssertEqual(z, 0)
    }
    /// Whatever happens, in whatever order, the list is the one that a new start would give.
    func testAlwaysTheSameAsANewList() async throws {
        let m = ListMaker(); var p = Prefs(), number = 0, g = SystemRandomNumberGenerator(), shown: [TrayItem] = []; let b = Bayes(); var l = (0..<30).map { card($0, $0 % 3 == 0 ? vague : bill, $0 % 7 == 0 ? "psd" : "pdf") }, c = p.context(b)
        for step in 0..<120 {
            let i = Int.random(in: l.indices, using: &g)
            switch Int.random(in: 0..<9, using: &g) {
            case 0: l[i].says = ModelSays(kind: ["invoice", "letter", "ticket"].randomElement(using: &g)); case 1: l[i].text = "\(bill)\nNumber \(step)"; case 2: l[i].text = vague
            case 3: p.memory.learn([Taught(sender: nil, kind: "bill", folder: "Home \(step % 3)", was: "Finance")]); number += 1
            case 4: p.rules = p.rules.isEmpty ? [try parseRule("leave .psd files alone")] : []; number += 1
            case 5: p.rename = [.unclear, .all, .never].randomElement(using: &g)!; number += 1
            case 6: p.folderNames = p.folderNames.isEmpty ? ["Finance": "Money"] : [:]; number += 1
            case 7: if let k = shown.indices.randomElement(using: &g) { shown[k].folder = "By hand"; shown[k].byHand = true; shown[k].on = true }
            default: l[i].event = "Trip \(step)"
            }
            c = p.context(b); let made = try await m.list(order(l, c, number, before: shown)); XCTAssertEqual(made.items, fresh(l, c, shown), "step \(step)"); XCTAssertEqual(made.decisions.count, l.count); shown = made.items
        }
        let n = await m.decided; XCTAssertLessThan(n, 120 * 30 * 3 / 4)
    }
    func testALeaveAloneRuleCanBeTakenBack() async throws {
        let m = ListMaker(), l = [card(0, "", "psd"), card(1, bill)]; var p = Prefs(); let b = Bayes(), first = try await m.list(order(l, p.context(b), 0)).items; XCTAssertEqual(first.count, 2)
        p.rules = [try parseRule("leave .psd files alone")]; let without = try await m.list(order(l, p.context(b), 1, before: first)).items; XCTAssertEqual(without.map(\.card.ext), ["pdf"])
        p.rules = []; let again = try await m.list(order(l, p.context(b), 2, before: without)).items; XCTAssertEqual(again, first)
    }
    func testANewDayDecidesAgain() async throws {
        let m = ListMaker(), l = [card(0, "Invoice\nDate: 04 Dec 2027\nTotal 90.00")]; var c = context(); c.today = "2026-06-01"; let a = try await m.list(order(l, c, 0)).items[0].plan.date
        c.today = "2027-06-01"; let b = try await m.list(order(l, c, 1)).items[0].plan.date; XCTAssertNotEqual(a, b)
    }
    func testACancelledListGivesNothing() async throws {
        let m = ListMaker(), c = context(), l = (0..<2000).map { card($0, bill + "\n\($0)") }, o = order(l, c, 0), t = Task { try await m.list(o) }
        try await Task.sleep(for: .milliseconds(30)); t.cancel(); do { _ = try await t.value; XCTFail("it should have stopped") } catch is CancellationError {}
    }
    func testAShortRequestDoesNotWaitForALongOne() async throws {
        let m = ListMaker(), c = context(), long = order((0..<3000).map { card($0, bill + String(repeating: "\nmore words here", count: 100) + "\($0)") }, c, 0), t = Task(priority: .background) { try await m.list(long) }
        try await Task.sleep(for: .milliseconds(100)); _ = try await m.decide([card(9999, bill)], c, 0); let n = await m.decided; XCTAssertLessThan(n, 2500, "the long one still had work to do"); t.cancel(); _ = try? await t.value
    }
    func testLateResultsNeverBringAFileBack() {
        var s = Shelf([card(0, vague)]); let p = "/r/scan1000.pdf", i = DecisionInput(s.cards[p]!)
        XCTAssertTrue(s.update(p, ifSame: i) { $0.kind = "bill" }); XCTAssertEqual(s.cards[p]?.kind, "bill"); XCTAssertTrue(s.update(p, ifSame: i) { $0.says = ModelSays(kind: "bill") }, "a label is not a change")
        XCTAssertFalse(s.update(p, ifSame: i) { $0.says = nil }, "there is a newer answer"); XCTAssertEqual(s.cards[p]?.says?.kind, "bill"); s.drop(p); XCTAssertFalse(s.update(p, ifSame: i) { _ in }); XCTAssertNil(s.cards[p])
    }
}
