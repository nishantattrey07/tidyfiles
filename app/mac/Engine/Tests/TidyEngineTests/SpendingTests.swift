import XCTest
@testable import TidyEngine

/// All papers here are made up. `says` stands for the answer of Apple's model, so the tests also run where it is missing.
final class SpendingTests: XCTestCase {
    private let me = ["Asha Verma"]
    private func paper(_ n: String, _ t: String) -> Card { var c = Card(FileInfo(path: "/r/\(n)"), root: "/r"), r = Reading(); r.text = t; c.keep(r); c.readAt = 2; c.label(c.suggest(Context())); return c }
    private func one(_ t: String, _ says: MoneyMeaning?, fix: MoneyFix? = nil) -> MoneyLine { moneyLine(paper("a.pdf", t), says: says, owner: me, fix: fix) }
    private func book(_ l: [(Card, MoneyMeaning)]) -> [MoneyLine] { let s = Dictionary(uniqueKeysWithValues: l.map { ($0.0.path, $0.1) }); return moneyLines(l.map(\.0), says: { s[$0.path] }, owner: me) }

    func testAReceiptCountsAndABillWaits() {
        let r = one("Kaveri Cafe\nReceipt no 41\n4 November 2026\nTotal ₹250.00\nPaid by card", .paid); XCTAssertEqual(r.place, .spent); XCTAssertEqual(r.amount?.text, "₹250"); XCTAssertEqual(r.month, "2026-11")
        let b = one("Harbour Electric Company\nElectricity bill\nBill date: 4 November 2026\nNet amount payable ₹1,764.00\nDue date: 19 November 2026", .owed); XCTAssertEqual(b.place, .toPay); XCTAssertEqual(b.amount?.value, 1764, "the 19 of the due date is not the amount")
        XCTAssertEqual(one("Cedar Furniture\nInvoice CF-31\n15 November 2026\nBookshelf 20,000.00\nAdvance paid 8,000.00\nBalance due ₹12,000.00", .owed).amount?.value, 12000, "only what is still open")
    }
    func testTheModelAloneNeverCountsMoney() {
        XCTAssertEqual(one("Gift card\nMaple Stores\nWorth ₹1,000.00\nUse before 1 May 2027", .paid).place, .check)
        XCTAssertEqual(one("Lotus Interiors\nQuotation 77\n5 November 2026\nTotal ₹80,000.00\nValid for 30 days", .paid).place, .check)
        XCTAssertEqual(one("Payment failed\n₹900.00\nTo: Maple Stores\n7 November 2026", .paid).place, .check)
        XCTAssertEqual(one("Kaveri Cafe\nReceipt no 41\n4 November 2026\nTotal ₹250.00\nPaid by card", .received).place, .check, "money must not vanish as money that came in")
    }
    func testWhatIsNotSpending() {
        for t in ["Quotation 77\nLotus Interiors\nTotal ₹80,000.00\nValid for 30 days", "City Garage\nEstimate\nTotal ₹4,000.00\nFinal bill may differ", "Proforma Invoice PF-12\nTotal ₹6,400.00\nGoods are sent after the order is confirmed"] { for s in [MoneyMeaning.offer, nil] { XCTAssertEqual(one(t, s).place, .notCounted, t) } }
        XCTAssertEqual(one("₹5,000.00\nReceived from Ravi Kumar\n6 November 2026\nCredited to your account", .received).place, .notCounted)
        XCTAssertEqual(one("Payment failed\n₹900.00\nTo: Maple Stores\n7 November 2026", .failed).place, .notCounted)
        XCTAssertEqual(one("River Bank\nAccount statement\nOpening balance 20,000.00\nClosing balance ₹56,360.00", .paid).place, .notCounted)
    }
    func testWhoPaidWhom() {
        let sent = "Asha Verma Design Studio\nINVOICE AV-14\n5 November 2026\nBill to: Cedar Furniture\nTotal ₹27,000.00"; XCTAssertEqual(one(sent, .owed).place, .notCounted, "you sent it"); XCTAssertEqual(one(sent, nil).place, .notCounted)
        XCTAssertEqual(one("Invoice CF-9\nCedar Furniture\n5 November 2026\nBill to: Asha Verma\nTotal ₹900.00", .owed).place, .toPay)
        XCTAssertEqual(one("RENT RECEIPT\nReceived with thanks from Ms. Asha Verma a sum of ₹22,000.00\n1 November 2026", .received).place, .spent, "they got it from you")
    }
    func testABillAndItsReceiptAreOnePayment() {
        func bill(_ m: String, _ n: Int) -> Card { paper("bill \(n).pdf", "Swift Broadband\nBroadband bill\nBill no SB-\(n)\nBill date 5 \(m) 2026\nAmount due ₹700.00") }
        func paid(_ m: String, _ n: Int) -> Card { paper("receipt \(n).pdf", "Swift Broadband\nPayment receipt\n17 \(m) 2026\nTotal ₹700.00\nPaid by card") }
        let l = book([(bill("October", 10), .owed), (bill("November", 11), .owed), (bill("December", 12), .owed), (paid("October", 1), .paid), (paid("November", 2), .paid)])
        XCTAssertEqual(spentSums(l).map(\.text), ["₹1,400"]); XCTAssertEqual(l.filter { $0.place == .toPay }.map(\.card.name), ["bill 12.pdf"], "equal bills of other months stay apart"); XCTAssertEqual(l.filter { $0.place == .spent }.map(\.with.count), [1, 1])
    }
    func testOnePaymentOnTwoPapersCountsOnce() {
        let a = paper("a.pdf", "Birch Books\nInvoice BB-300\n10 October 2026\nTotal ₹650.00\nPaid by UPI"), b = paper("b.png", "Paid to Birch Books\n₹650.00\nCompleted\n10 October 2026, 5:20 pm\nUPI transaction ID 520044556677"); XCTAssertEqual(spentSums(book([(a, .paid), (b, .paid)])).map(\.text), ["₹650"])
        let x = paper("x.png", "Paid to Imran Fruits\n₹300.00\nCompleted\n6 November 2026, 9:01 am\nUPI transaction ID 540011110001"), y = paper("y.png", "Paid to Imran Fruits\n₹300.00\nCompleted\n6 November 2026, 6:44 pm\nUPI transaction ID 540011110002"); XCTAssertEqual(spentSums(book([(x, .paid), (y, .paid)])).map(\.text), ["₹600"], "two payments on one day")
    }
    func testMoneyBackIsTakenOffOnlyWhenThePaymentIsKnown() {
        let buy = paper("buy.pdf", "Tax Invoice\nPebble Electronics\nInvoice no PE-6002\n1 November 2026\nTotal ₹18,999.00\nPaid by card"), back = paper("back.pdf", "Pebble Electronics\nRefund for invoice no PE-6002\n₹999.00 returned to card ending 0042\n8 November 2026"), tax = paper("tax.pdf", "Income tax office\nYour refund of ₹3,450.00 has been sent to your bank account\n9 November 2026")
        let l = book([(buy, .paid), (back, .refund), (tax, .refund)]); XCTAssertEqual(spentSums(l).map(\.text), ["₹18,000"]); XCTAssertEqual(l.filter { $0.place == .cameBack }.count, 2)
    }
    func testCurrenciesStayApartAndShopsAreOne() {
        let l = book([(paper("a.pdf", "Nimbus Cloud\nReceipt\n2 November 2026\nTotal $20.00\nPaid by card"), .paid), (paper("b.pdf", "Kaveri Cafe\nReceipt no 42\n2 November 2026\nTotal ₹300.00\nPaid by card"), .paid)]); XCTAssertEqual(Set(spentSums(l).map(\.text)), ["$20", "₹300"])
        XCTAssertEqual(shopKey("KAVERI CAFE"), shopKey("Kaveri Café Pvt. Ltd.")); XCTAssertNotEqual(shopKey("Kaveri Cafe"), shopKey("Kaveri Books"))
    }
    func testNothingAboutMoneyIsSkippedInSilence() {
        for t in ["PARKING\nCentral Plaza\nIn 10:02 Out 12:40\n25/11/2026\nFee paid 95.00", "Corner Chemist\nRetail invoice\n06-10-2026\nNet payable 389.00\nPaid: Cash 389.00"] { let l = moneyLines([paper("a.pdf", t)], says: { _ in nil }, owner: me); XCTAssertEqual(l.count, 1, t); XCTAssertFalse(l[0].why.isEmpty) }
        XCTAssertNil(one("Kaveri Cafe\nReceipt no 43\nTotal ₹410.00\nPaid by card", .paid).month, "no date: still counted, and shown as such"); XCTAssertTrue(moneyLines([paper("n.txt", "Call the plumber about the kitchen tap.")], says: { _ in nil }, owner: me).isEmpty)
    }
    func testYourWordWins() {
        let bill = "Orchid Telecom\nBroadband bill\n20 November 2026\nTotal payable ₹999.00"; XCTAssertEqual(one(bill, .owed, fix: .paid).place, .spent); XCTAssertEqual(one(bill, .owed, fix: .paid).amount?.value, 999); XCTAssertEqual(one(bill, .owed, fix: .sent).place, .notCounted)
        XCTAssertEqual(one("Kaveri Cafe\nReceipt no 41\n4 November 2026\nTotal ₹250.00\nPaid by card", .paid, fix: .skip).place, .notCounted)
    }
    func testAnAmountYouTypedAndAStatement() {
        let toll = paper("t.pdf", "NORTH GATE TOLL\nLane 3\n20 November 2026\nToll 145.00\nTag balance after 355.00"); let l = moneyLine(toll, says: nil, owner: me, fix: .paid, typed: Money(sign: "₹", value: 145)); XCTAssertEqual(l.place, .spent); XCTAssertEqual(l.amount?.value, 145)
        XCTAssertEqual(one("River Bank\nAccount statement\nOpening balance 20,000.00\nClosing balance ₹56,360.00", .paid, fix: .paid).place, .notCounted, "its payments have papers of their own")
    }
    func testAllTotalsAgree() {
        let rent = paper("rent.pdf", "RENT RECEIPT\nReceived with thanks from Ms. Asha Verma a sum of ₹18,000.00 towards rent\n1 December 2026"), bill = paper("bill.pdf", "Harbour Electric Company\nElectricity bill\nBill number 5512\nBill date: 24 November 2026\nNet amount payable ₹1,764.00\nDue date: 9 December 2026"), paid = paper("paid.pdf", "Harbour Electric Company\nPayment receipt\nReceipt no 9911\n4 December 2026\nAmount paid ₹1,764.00\nMode: net banking"), open = paper("open.pdf", "Orchid Telecom\nBroadband bill\nBill number 88120\nBill date 2 December 2026\nTotal payable ₹999.00")
        let all = [rent, bill, paid, open], b = MoneyBook(book([(rent, .received), (bill, .owed), (paid, .paid), (open, .owed)])), months = receiptMonths(all, book: b)
        XCTAssertEqual(spentSums(b.lines).map(\.text), ["₹19,764"]); XCTAssertEqual(months.map(\.title), ["December 2026", "November 2026"]); XCTAssertEqual(months[0].totals.map(\.text), ["₹19,764"], "the rent too, whatever kind it was given"); XCTAssertEqual(months[1].totals, [], "a bill paid in December is not spent in November as well"); XCTAssertEqual(months.map(\.cards.count), [3, 1], "every paper stays")
        XCTAssertEqual(taxYears(all, book: b).first?.totals.map(\.text), ["₹19,764"]); XCTAssertTrue(csv(all, book: b).contains("19764")); XCTAssertFalse(csv(all, book: b).contains("20763"))
        let t = spendingCSV(b.lines); XCTAssertEqual(t.components(separatedBy: "\r\n").filter { $0.contains(".pdf") }.count, 2); XCTAssertTrue(t.contains("Total,,19764.00,,₹")); XCTAssertEqual(b.line(bill.path)?.id, paid.path)
    }
    func testAPictureOfMoneyThatCameToYou() {
        for t in ["From Asha Example\n₹80\nCompleted\nTo: Me\nUPI transaction ID 540011110003", "You requested money from Ravi Example\n₹30\nCompleted\nUPI transaction ID 540011110004"] { var c = paper("p.png", t); c.kind = "upi"
            XCTAssertEqual(moneyLine(c, says: nil, owner: me).place, .notCounted, t); XCTAssertEqual(moneyLine(c, says: .received, owner: me).place, .notCounted, t); XCTAssertEqual(moneyLine(c, says: .paid, owner: me).place, .check, "the model may be wrong: you decide") }
        for t in ["UPI\nPayment to City Laundry\n₹1,200\nSuccessful\nFrom: Asha Verma, River Bank 0042", "City Laundry\n₹1,200\nCompleted\nFrom: Asha Verma, River Bank 0042"] { var c = paper("o.png", t); c.kind = "upi"; XCTAssertEqual(moneyLine(c, says: nil, owner: me).place, .spent, "from you: \(t)") }
        var c = paper("q.png", "Willow Dance School requested money from you\n₹610\nCompleted\nUPI transaction ID 540011110005"); c.kind = "upi"; XCTAssertEqual(moneyLine(c, says: .paid, owner: me).place, .spent)
    }
    func testSearchSaysTheSameAsTheSpendingPage() {
        let rent = (0..<80).map { paper("rent \($0).pdf", "RENT RECEIPT\nReceipt no 9\($0)\nReceived with thanks from Ms. Asha Verma a sum of ₹1,000.00 towards rent\n\(1 + $0 % 28) \(["October", "November", "December"][$0 % 3]) 2026") }, bill = paper("bill.pdf", "Harbour Electric Company\nElectricity bill\nBill number 5512\nBill date: 24 November 2026\nNet amount payable ₹1,764.00\nDue date: 9 December 2026"), paid = paper("paid.pdf", "Harbour Electric Company\nElectricity payment receipt\nReceipt no 9911\n4 December 2026\nAmount paid ₹1,764.00\nMode: net banking"), open = paper("open.pdf", "Orchid Telecom\nBroadband bill\nBill number 88120\nBill date 2 December 2026\nTotal payable ₹999.00")
        let all = rent + [bill, paid, open], b = MoneyBook(moneyLines(all, says: { _ in nil }, owner: me)), ix = WordIndex(all), now = dateOf(iso: "2026-12-20")!
        func ask(_ q: String) -> Answer { answer(q, search(ix, q, now: now, limit: .max), book: b, now: now) }
        func month(_ m: String) -> String { spentSums(b.lines.filter { $0.month == m }).map(\.text).joined() }
        for (q, m) in [("how much did I spend in october", "2026-10"), ("how much did I spend in november", "2026-11"), ("how much have I spent this month", "2026-12")] { XCTAssertTrue(ask(q).text.hasPrefix(month(m)), "\(q): \(ask(q).text), the page says \(month(m))") }
        XCTAssertTrue(ask("how much did I spend in 2026").text.hasPrefix(spentSums(b.lines)[0].text + " across 81 payments"), "more papers than search shows: " + ask("how much did I spend in 2026").text)
        XCTAssertTrue(ask("how much did I pay to Harbour Electric in december").text.hasPrefix("₹1,764,")); XCTAssertFalse(ask("how much did I pay to Harbour Electric in november").text.contains("₹"), "paid in December, not in November")
        let o = ask("how much did I pay to Orchid Telecom"); XCTAssertFalse(o.text.contains("₹")); XCTAssertEqual(o.note, "1 bill without a payment is not counted."); XCTAssertFalse(asksWhatIPaid("how much was I paid by Acme")); XCTAssertFalse(asksWhatIPaid("how many receipts"))
    }
    func testALongPaperIsAskedWithItsEnd() {
        let p = moneyPrompt(paper("a.pdf", "Maple Stores\n" + String(repeating: "A line of the list\n", count: 400) + "Grand total ₹6,130.00\nPaid by card"), owner: me); XCTAssertTrue(p.text.contains("Grand total ₹6,130.00")); XCTAssertTrue(p.text.contains("Asha Verma")); XCTAssertLessThan(p.text.count, 2700)
    }
    func testThreeThousandPapersAreQuick() {
        let l = (0..<3000).map { i in paper("m\(i).pdf", "Shop \(i % 40) Stores\nReceipt no \(i)\n\(1 + i % 28) \(["October", "November", "December"][i % 3]) 2026\nTotal ₹\(100 + i % 500).00\nPaid by card") }
        let t = Date(), b = moneyLines(l, says: { _ in .paid }, owner: me), s = Date().timeIntervalSince(t); print("3,000 papers about money: \(String(format: "%.2f", s)) s"); XCTAssertEqual(b.filter { $0.place == .spent }.count, 3000); XCTAssertLessThan(s, 15)
    }
}
