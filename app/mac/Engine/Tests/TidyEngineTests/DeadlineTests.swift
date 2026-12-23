import XCTest
@testable import TidyEngine

/// All papers here are made up.
final class DeadlineTests: XCTestCase {
    private func paper(_ n: String, _ t: String, _ kind: String? = nil) -> Card { var f = FileInfo(path: "/r/\(n)"); f.inode = UInt64(n.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }); var c = Card(f, root: "/r"), r = Reading(); r.text = t; c.keep(r); c.readAt = 2; c.label(c.suggest(Context())); if let kind { c.kind = kind }; return c }
    private func all(_ l: [Card]) -> [Deadline] { deadlines(MoneyBook(papers: l), l, Dictionary(uniqueKeysWithValues: l.map { ($0.path, paperDates($0)) })) }
    private let bill = "Harbour Electric Company\nElectricity bill\nBill number 5512\nBill date: 4 December 2026\nNet amount payable ₹1,764.00\n"

    func testTheDueDateInEveryLayout() {
        for t in ["Due date: 19 December 2026", "Due Date\n19/12/2026", "Please pay by 19 December 2026", "Payment due by: 19-12-2026\nAfter due date a fee of ₹50.00 is added", "देय तिथि: 19/12/2026"] { XCTAssertEqual(paperDates(paper("a.pdf", bill + t)).due, "2026-12-19", t) }
        let head = "Harbour Electric Company\nElectricity bill\nBill number 5512\nNet amount payable ₹1,764.00\n"
        for t in ["Bill date   Due date\n04/12/2026   19/12/2026", "Bill date\nDue date\n04/12/2026\n19/12/2026", "Bill date Due date 04/12/2026 19/12/2026", "Due date   Bill date\n19/12/2026   04/12/2026"] { XCTAssertEqual(paperDates(paper("a.pdf", head + t)).due, "2026-12-19", t) }
        for t in ["Pay on time to avoid a fee", "Bill date   Due date\n04/12/2026", "Due date: 1 January 2025", "Due on receipt"] { XCTAssertNil(paperDates(paper("a.pdf", bill + t)).due, "no guess: \(t)") }
    }
    func testWhatRunsOut() {
        func out(_ t: String, _ k: String) -> PaperDates { paperDates(paper("a.pdf", t, k)) }
        let p = out("REPUBLIC OF EXAMPLE\nPassport\nSurname VERMA\nDate of issue   Date of expiry\n03/02/2017   02/02/2027", "identity"); XCTAssertEqual(p.expires, "2027-02-02"); XCTAssertEqual(p.thing, "Passport")
        XCTAssertEqual(out("Driving Licence\nName Asha Verma\nDate of birth 04/05/1990\nValid till: 11/01/2027", "identity").expires, "2027-01-11")
        let i = out("Banyan General Insurance\nMotor Insurance Policy\nPeriod of insurance from 15 January 2026 to 14 January 2027\nPremium ₹6,200.00", "insurance"); XCTAssertEqual(i.expires, "2027-01-14"); XCTAssertEqual(i.thing, "Motor insurance")
        let w = out("Tax Invoice\nPebble Electronics\nInvoice no PE-7\nInvoice date: 6 January 2026\nDesk fan\nTotal ₹2,499.00\nPaid by card\nWarranty valid until 5 January 2027", "invoice"); XCTAssertEqual(w.expires, "2027-01-05"); XCTAssertEqual(w.thing, "Warranty")
        XCTAssertNil(out("Lotus Interiors\nQuotation 77\n5 December 2026\nTotal ₹80,000.00\nValid until 5 January 2027", "invoice").expires); XCTAssertNil(out("Gift card\nMaple Stores\nWorth ₹1,000.00\nValid until 1 May 2027", "certificate").expires)
        XCTAssertNil(out("Tax Invoice\nPebble Electronics\nTotal ₹99.00\nPaid by card ending 0042 valid till 1 May 2028", "receipt").expires, "the bank card, not the purchase"); XCTAssertNil(out("Boarding pass\nValid until 1 May 2027", "ticket").expires)
    }
    func testOnlyBillsWithoutAPayment() {
        let b = paper("bill.pdf", bill + "Due date: 19 December 2026"), copy = paper("bill copy.pdf", bill + "Due date: 19 December 2026"), paid = paper("paid.pdf", "Harbour Electric Company\nPayment receipt\nReceipt no 9911\n8 December 2026\nAmount paid ₹1,764.00\nMode: net banking")
        XCTAssertEqual(all([b, copy]).map(\.day), ["2026-12-19"], "a copy is not a second bill"); XCTAssertEqual(all([b, copy, paid]), [], "paid, and the copy too"); XCTAssertEqual(all([b]).first?.amount?.value, 1764)
        let next = paper("next.pdf", bill.replacingOccurrences(of: "5512", with: "5513").replacingOccurrences(of: "4 December", with: "6 December") + "Due date: 21 December 2026"); XCTAssertEqual(all([b, copy, paid, next]).map(\.day), ["2026-12-21"], "an equal bill of another day still waits")
    }
    func testABillAndReceiptOfAShopWithoutAKnownName() {
        var b = paper("water.pdf", "Lakeside Water Board\nWater bill\nBill number 310\nBill date: 14 December 2026\nAmount payable ₹420.00\nDue date: 27 December 2026"), r = paper("water paid.pdf", "Lakeside Water Board\nPayment receipt\nReceipt no 7001\n20 December 2026\nAmount paid ₹420.00\nMode: net banking"); b.sender = nil; r.sender = nil; XCTAssertEqual(all([b, r]), [], "paid")
        var o = paper("other.pdf", "Payment receipt\nReceipt no 7002\n20 December 2026\nAmount paid ₹420.00\nMode: net banking"), p = paper("other bill.pdf", "Payment receipt\nWater bill\nBill date: 14 December 2026\nAmount payable ₹420.00\nDue date: 27 December 2026"); o.sender = nil; p.sender = nil; XCTAssertEqual(MoneyBook(papers: [b, o]).lines.count, 2, "another shop's receipt does not pay it"); XCTAssertEqual(MoneyBook(papers: [p, o]).lines.count, 2, "a first line that is no name says nothing")
    }
    func testACardBillIsRemindedAndNotCounted() {
        let c = paper("card.pdf", "River Bank\nCredit card statement\nStatement date: 2 December 2026\nTotal amount due ₹14,300.00\nMinimum amount due ₹715.00\nPayment due date: 20 December 2026", "statement"), l = all([c]); XCTAssertEqual(l.map(\.sort), [.card]); XCTAssertEqual(l.first?.day, "2026-12-20"); XCTAssertEqual(l.first?.amount?.value, 14300); XCTAssertEqual(spentSums(MoneyBook(papers: [c]).lines), [])
    }
    func testWhenItIsSaid() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!; func at(_ d: Int, _ h: Int, _ mo: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: mo, day: d, hour: h))! }
        func due(_ n: String, _ day: String, _ s: DeadlineSort = .pay) -> Deadline { Deadline(card: paper(n, "a made-up paper"), sort: s, day: day, title: n, amount: nil) }
        var late: [String: Date] = [:]; let l = [due("a", "2026-12-19"), due("b", "2026-12-19"), due("c", "2027-01-14", .expires), due("old", "2026-11-02")]
        let n = notices(l, now: at(10, 9), late: &late, cal: cal); XCTAssertEqual(n.map(\.id), ["date-2026-12-15", "date-2026-12-16", "date-2026-12-19", "date-2027-01-07"]); XCTAssertEqual(n[1].title, "2 dates are coming up"); XCTAssertTrue(n[2].body.contains("due today")); XCTAssertEqual(cal.component(.hour, from: n[0].at), 10); XCTAssertFalse(n.flatMap(\.keys).contains(l[3].id), "never about a day that has passed"); XCTAssertTrue(late.isEmpty)
        let soon = [due("soon", "2026-12-14", .expires)]; XCTAssertEqual(notices(soon, now: at(10, 12), late: &late, cal: cal).map(\.id), ["date-2026-12-11"], "found late: once, the next morning"); XCTAssertEqual(notices(soon, now: at(10, 20), late: &late, cal: cal).count, 1, "asked again before it is said"); XCTAssertEqual(notices(soon, now: at(11, 12), late: &late, cal: cal), [], "and not a second time")
        XCTAssertEqual(comingUp(l, today: "2026-12-10").map(\.title), ["a", "b", "c"]); XCTAssertEqual(comingUp(l, today: "2026-11-20").map(\.title), ["a", "b", "c", "old"])
    }
}
