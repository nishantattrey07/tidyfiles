import XCTest
@testable import TidyEngine

final class DetailTests: XCTestCase {
    private func paper(_ n: String, _ t: String, _ kind: String) -> Card { var f = FileInfo(path: "/r/\(n)"); f.inode = UInt64(n.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }); var c = Card(f, root: "/r"), r = Reading(); r.text = t; c.keep(r); c.readAt = 2; c.label(c.suggest(Context())); c.kind = kind; return c }
    private func number(_ t: String, _ kind: String = "invoice") -> String? { paperNumber(paper("a.pdf", t, kind)) }
    private func rows(_ l: [Card]) -> [DetailRow] { detailRows(l, book: MoneyBook(papers: l), dates: Dictionary(uniqueKeysWithValues: l.map { ($0.path, paperDates($0)) }), numbers: Dictionary(uniqueKeysWithValues: l.compactMap { c in paperNumber(c).map { (c.path, $0) } })) }

    func testTheNumberInEveryLayout() {
        for t in ["Invoice no: CF-31/26", "INVOICE NUMBER CF-31/26", "Invoice No.\nCF-31/26", "Invoice # CF-31/26", "Tax Invoice No. : CF-31/26   Date: 4 May 2026", "Invoice no | Date | Total\nCF-31/26 | 04/05/2026 | 900.00", "Date    Invoice no\n04/05/2026    CF-31/26", "Invoice CF-31/26", "Invoice no CF-31/26 04/05/2026", "No. CF-31/26        Date 4 May 2026", "No.    CF-31/26\nDated  4 May 2026", "Re-Nr. CF-31/26   vom 04.05.2026", "चालान संख्या: CF-31/26"] { XCTAssertEqual(number("Cedar Furniture\n\(t)\nBookshelf\nTotal ₹900.00"), "CF-31/26", t) }
        XCTAssertEqual(number("Harbour Electric\nBill number 5512\nAccount no 99887766\nDue 4 May 2026", "bill"), "5512"); XCTAssertEqual(number("Banyan Insurance\nPolicy No: 3001/77120/00/000\nPremium ₹900.00", "insurance"), "3001/77120/00/000")
        XCTAssertEqual(number("Cafe\nReceipt no 43\nInvoice no 77\nTotal ₹410.00", "receipt"), "43", "its own kind of number first"); XCTAssertEqual(number("Rainbow Painters\nQuotation no RP-18\nTotal ₹900.00"), "RP-18")
    }
    func testWhatIsNotClearStaysEmpty() {
        for t in ["Invoice no: 04/05/2026", "Invoice no\nDate\n04/05/2026", "Invoice no: \nTotal ₹900.00", "Refund for invoice no PE-6002", "As per quotation no 77", "Invoice no 11\nInvoice no 12", "Invoice no Date\n204 04/05/2026", "Invoice no 1234 5678 9012", "Invoice date 4 May 2026", "GSTIN 29ABCDE1234F1Z5", "Door no 5-14   Date 4 May 2026", "No. 5\nBlue chairs", "No.  Description  Date\n1  Chairs  4 May 2026"] { XCTAssertNil(number("Cedar Furniture\n\(t)\nThank you"), t) }
        XCTAssertNil(number("Banyan Insurance\nPrevious policy no 88\nPremium ₹900.00", "insurance"))
    }
    func testPrivateNumbersAreNeverShown() {
        for k in ["identity", "statement", "tax", "upi", "medical", "letter"] { XCTAssertNil(number("Passport no Z1234567\nBill no 12\nInvoice no 13\nAccount number 00112233", k), k) }
        let l = [paper("Aadhaar 2345 6789 0123.pdf", "Aadhaar\nAsha Verma\n2345 6789 0123", "identity"), paper("Passport Z1234567.pdf", "Passport no Z1234567", "identity"), paper("PAN ABCDE1234F.pdf", "Permanent account number ABCDE1234F", "identity"), paper("River Bank 001122334455.pdf", "Account statement\nAccount number 001122334455\nBalance", "statement")], out = detailsCSV(rows(l))
        for x in ["2345 6789", "Z1234567", "ABCDE1234F", "001122334455"] { XCTAssertFalse(out.contains(x), x) }; XCTAssertEqual(rows(l).count, 4)
        XCTAssertEqual(nameWithoutNumbers(paper("River Bank 2026-05-04.pdf", "Account statement of River Bank", "statement")), "River Bank 2026-05-04.pdf", "a date stays"); XCTAssertEqual(nameWithoutNumbers(paper("Bill 123456789.pdf", "Bill of the month", "bill")), "Bill 123456789.pdf")
    }
    func testTheTableAgreesWithSpendingAndDeadlines() {
        let bill = paper("power.pdf", "Harbour Electric Company\nElectricity bill\nBill number 5512\nBill date: 4 December 2026\nNet amount payable ₹1,764.00\nDue date: 19 December 2026", "bill"), policy = paper("car.pdf", "Banyan General Insurance\nMotor Insurance Policy\nPolicy no BG-77\nSum insured ₹5,00,000.00\nPeriod of insurance from 1 May 2026 to 30 April 2027", "insurance"), l = [bill, policy, paper("song.pdf", "A song about a river and a boat", "note")], r = rows(l)
        XCTAssertEqual(r.map(\.name), ["power.pdf", "car.pdf"]); XCTAssertEqual(r[0].amount?.value, 1764); XCTAssertEqual(r[0].amount, MoneyBook(papers: l).line(bill.path)?.amount); XCTAssertEqual([r[0].number, r[0].day, r[0].due], ["5512", "2026-12-04", "2026-12-19"])
        let pass = rows([paper("p.pdf", "Passport\nAsha Verma\nDate of expiry 13 February 2027", "identity")]); XCTAssertEqual([pass[0].day, pass[0].expires], ["", "2027-02-13"], "its end is not its own date")
        XCTAssertNil(r[1].amount, "a sum insured is no price"); XCTAssertEqual([r[1].number, r[1].expires], ["BG-77", "2027-04-30"])
    }
    func testOrderAndSearch() {
        func row(_ n: String, _ a: Money?, _ due: String = "", _ who: String = "") -> DetailRow { DetailRow(card: paper(n, "x", "bill"), name: n, type: "Bill", kind: "bill", who: who, amount: a, due: due) }
        let l = [row("a", Money(sign: "₹", value: 900), "2026-05-04", "Orchid"), row("b", nil), row("c", Money(sign: "$", value: 5000)), row("d", Money(sign: "₹", value: 12000), "2026-03-01", "cedar")]
        func pick(_ c: DetailColumn, _ up: Bool, _ w: String = "", _ k: String? = nil) -> String { pickDetails(l, kind: k, words: w, by: c, up: up).map(\.name).joined() }
        XCTAssertEqual(pick(.amount, false), "dacb"); XCTAssertEqual(pick(.amount, true), "adcb", "empty boxes stay last"); XCTAssertEqual(pick(.due, true), "dabc"); XCTAssertEqual(pick(.who, true), "dabc")
        XCTAssertEqual(pick(.name, true, "12000"), "d"); XCTAssertEqual(pick(.name, true, "orchid may"), "a"); XCTAssertEqual(pick(.name, true, "", "receipt"), "")
        XCTAssertEqual(detailsCSV([row("=a,b", Money(sign: "₹", value: 900), "2026-05-04")]).split(separator: "\r\n")[1], "\"'=a,b\",Bill,,,900.00,₹,,2026-05-04,")
    }
}
