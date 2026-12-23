import XCTest
@testable import TidyEngine

final class TrayTests: XCTestCase {
    private func cards(_ w: World, _ text: [String: String]) -> [Card] { try! scan(w.root, disk: w.disk).files.map { f in var c = Card(f, root: w.root), r = Reading(); r.text = text[f.name] ?? ""; c.keep(r); return c } }
    let bill = "Nimbus Broadband Pvt Ltd\nBroadband bill\nBill number 4\nBill date: 04 Dec 2026\nAmount payable ₹1,178.00"
    func testSortLikeTheWindowDoes() throws {
        let w = World(["document (3).pdf": bill, "document (4).pdf": bill, "Trip plan Goa.txt": "x", "mystery": "?", "setup.dmg": "d", "finance/2026-12-04 Nimbus Broadband bill ₹1,178.pdf": "taken"]); w.put("document (3).pdf", bill, age: 60 * 86400); let before = w.tree()
        var ctx = Context(); ctx.bayes = Bayes(); let l = cards(w, ["document (3).pdf": bill, "document (4).pdf": bill]), sets = copies(l.map(\.info), disk: w.disk)
        var t = settle(makeTray(l, ctx: ctx, copies: sets), root: w.root, existing: ["finance"], disk: w.disk); func item(_ n: String) -> TrayItem { t.first { $0.card.name == n }! }
        XCTAssertEqual(item("document (3).pdf").folder, "finance"); XCTAssertEqual(item("document (3).pdf").final, "2026-12-04 Nimbus Broadband bill ₹1,178 2.pdf"); XCTAssertEqual(item("document (4).pdf").folder, "Duplicates"); XCTAssertFalse(item("mystery").on); XCTAssertTrue(item("mystery").waits); XCTAssertEqual(item("Trip plan Goa.txt").final, "Trip plan Goa.txt")
        let i = t.firstIndex { $0.card.name == "mystery" }!; t[i].folder = "Things"; t[i].byHand = true; t[i].on = true; t = settle(makeTray(l, ctx: ctx, copies: sets, before: t), root: w.root, existing: ["finance"], disk: w.disk); XCTAssertEqual(item("mystery").folder, "Things", "your own change stays")
        let r = try w.mover.run(root: w.root, steps: steps(t, root: w.root)); XCTAssertTrue(r.results.allSatisfy { $0.state == "done" }, "\(r)"); XCTAssertEqual(try scan(w.root, disk: w.disk).files, []); XCTAssertEqual(w.tree().values.sorted(), before.values.sorted())
        XCTAssertTrue(w.mover.list()[0].ops.allSatisfy { !($0.note?.why ?? []).isEmpty }, "every move can say why"); w.mover.undo(w.mover.list()[0]); XCTAssertEqual(w.tree(), before)
    }
    func testAnOpenListKeepsItsPlaces() throws {
        let w = World(["blot 1.xyz": "1", "blot 2.xyz": "2"]); func waiting() -> [String] { makeTray(cards(w, [:]).sorted { $0.mtime > $1.mtime }, ctx: Context()).filter(\.waits).map(\.card.name) }
        w.put("blot 1.xyz", "1", age: 9000); w.put("blot 2.xyz", "2", age: 8000); let open = waiting(); XCTAssertEqual(open, ["blot 2.xyz", "blot 1.xyz"])
        w.put("late one.xyz", "3", age: 60); XCTAssertEqual(waiting().first, "late one.xyz", "a new list starts with the newest file")
        XCTAssertEqual(keepPlaces(open, waiting()), ["blot 2.xyz", "blot 1.xyz", "late one.xyz"], "an open one gets it at the end")
        XCTAssertEqual(keepPlaces(open, ["blot 1.xyz"]), open, "a file that has its answer keeps its row"); XCTAssertEqual(keepPlaces([], ["a", "b"]), ["a", "b"])
    }
    func testRenameInPlace() throws {
        let w = World(["document (3).pdf": "x"]); let t = settle(renameTray(cards(w, ["document (3).pdf": bill]), ctx: Context()), root: w.root, existing: [], disk: w.disk); XCTAssertEqual(t[0].final, "2026-12-04 Nimbus Broadband bill ₹1,178.pdf")
        _ = try w.mover.run(root: w.root, steps: steps(t, root: w.root), kind: "rename"); XCTAssertEqual(w.tree().keys.sorted(), ["2026-12-04 Nimbus Broadband bill ₹1,178.pdf"])
    }
    func testTheOriginalKeepsTheCleanName() throws {
        let names = ["scan0001 (1).pdf", "scan0001 copy.pdf", "scan0001.pdf"], w = World(Dictionary(uniqueKeysWithValues: names.map { ($0, "x") })), text = Dictionary(uniqueKeysWithValues: names.map { ($0, bill) }), clean = "2026-12-04 Nimbus Broadband bill ₹1,178"
        for l in [cards(w, text), cards(w, text).reversed()] { // whichever way the list is sorted
            let t = settle(renameTray(l, ctx: Context()), root: w.root, existing: [], disk: w.disk)
            XCTAssertEqual(t.map(\.card.name), l.map(\.name), "the list keeps its order"); XCTAssertEqual(t.first { $0.card.name == "scan0001.pdf" }!.final, clean + ".pdf"); XCTAssertEqual(Set(t.map(\.final)), [clean + ".pdf", clean + " 2.pdf", clean + " 3.pdf"])
        }
    }
    func testAThousandFilesIsQuick() throws {
        var f: [String: String] = [:]; for i in 0..<1000 { f["document (\(i)).pdf"] = "\(i)" }; let w = World(f), text = f.mapValues { bill + "\nInvoice number \($0)" }; var ctx = Context(); ctx.bayes = Bayes(); let l = cards(w, text), a = Date()
        let t = settle(makeTray(l, ctx: ctx), root: w.root, existing: [], disk: w.disk), b = Date(); let r = try w.mover.run(root: w.root, steps: steps(t, root: w.root)), c = Date(); XCTAssertTrue(r.results.allSatisfy { $0.state == "done" }); w.mover.undo(w.mover.list()[0])
        print("# 1,000 files: plan \(String(format: "%.1f", b.timeIntervalSince(a))) s, move \(String(format: "%.1f", c.timeIntervalSince(b))) s, undo \(String(format: "%.1f", Date().timeIntervalSince(c))) s"); XCTAssertEqual(w.tree(), f)
    }
}
