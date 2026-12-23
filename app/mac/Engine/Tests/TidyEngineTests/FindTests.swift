import XCTest
@testable import TidyEngine

private let NOW = dateOf(iso: "2026-12-22")!
private let NOWMS = NOW.timeIntervalSince1970 * 1000, DAY = 86_400_000.0
private func card(_ name: String, _ kind: String, _ text: String, date: String? = nil, amount: Double? = nil, sender: String? = nil, folder: String = "", size: Int64 = 10, age: Double = 21, look: Look? = nil) -> Card {
    var f = FileInfo(path: "/r/\(folder.isEmpty ? "" : folder + "/")\(name)", folder: folder); f.size = size; f.mtime = NOWMS - age * DAY; f.birth = f.mtime
    var c = Card(f, root: "/r"); c.kind = kind; c.label = KINDS[kind]!.label; c.text = text; c.date = date; c.amount = amount.map { Money(sign: "₹", value: $0) }; c.sender = sender; c.look = look; return c
}
private func info(_ n: String, size: Int64 = 10, age: Double = 200) -> FileInfo { var f = FileInfo(path: "/r/\(n)"); f.size = size; f.mtime = NOWMS - age * DAY; f.birth = f.mtime; return f }

final class FindTests: XCTestCase {
    let docs = [
        card("NRT trip.pdf", "ticket", "Boarding pass NRT gate 4 passenger", date: "2026-03-02"),
        card("electric.pdf", "bill", "बिजली बिल उपभोक्ता कुल राशि", date: "2026-11-10", amount: 1840),
        card("cafe.jpg", "receipt", "Kaveri Cafe masala dosa total", date: "2026-11-08", amount: 640, sender: "Kaveri Cafe"),
        card("cafe2.jpg", "receipt", "Kaveri Cafe coffee", date: "2026-11-20", amount: 120, sender: "Kaveri Cafe"),
        card("cafe2 copy.jpg", "receipt", "Kaveri Cafe coffee", date: "2026-11-20", amount: 120, sender: "Kaveri Cafe"),
        card("rent.pdf", "contract", "Rent agreement landlord tenant deposit Rs 36,000.\nDue date: 5th of each month", date: "2026-10-01"),
    ]
    func find(_ q: String) -> [String] { search(WordIndex(docs), q, now: NOW).map(\.card.name) }

    func testOtherWordsAirportCodesHindi() {
        XCTAssertEqual(find("flight to Tokyo").first, "NRT trip.pdf"); XCTAssertEqual(find("electricity bill").first, "electric.pdf"); XCTAssertEqual(find("किराया").first, "rent.pdf"); XCTAssertEqual(find("elect").first, "electric.pdf")
    }
    func testDatesAmountsKinds() {
        let q = readQuery("bills last month", now: NOW); XCTAssertEqual(q.from, "2026-11-01"); XCTAssertEqual(q.to, "2026-11-30")
        XCTAssertEqual(find("receipts over 500"), ["cafe.jpg"]); XCTAssertEqual(find("files from march 2026"), ["NRT trip.pdf"]); XCTAssertEqual(find("zebra"), []); XCTAssertEqual(readQuery("photos from 2025", now: NOW).from, "2025-01-01")
        XCTAssertEqual(readQuery("marble tiles", now: NOW).from, nil); XCTAssertEqual(readQuery("decide", now: NOW).from, nil)
    }
    func testAnswersNameTheirFiles() {
        let ix = WordIndex(docs.map { d in var c = d; if d.kind == "receipt" { c.text += "\nReceipt\nPaid by card" }; return c }); func ask(_ q: String) -> Answer { answer(q, search(ix, q, now: NOW), now: NOW) }
        let a = ask("how much did I spend at Kaveri Cafe in November"); XCTAssertTrue(a.text.hasPrefix("₹760 across 2 payments"), a.text); XCTAssertEqual(a.from.count, 3, "the copy is shown, and counted once")
        XCTAssertTrue(ask("when is the rent due").text.contains("5th of each month")); XCTAssertTrue(answer("zebra", []).text.contains("found nothing"))
        let h = search(ix, "electricity", now: NOW); XCTAssertTrue(checked("You paid ₹1,840 [1]", h)); XCTAssertFalse(checked("You paid ₹1,900", h))
    }
    func testASumUsesOnlyFilesAboutTheThing() {
        let d = [card("a.pdf", "receipt", "Kaveri Cafe dosa receipt total 640 paid by card", date: "2026-11-08", amount: 640, sender: "Kaveri Cafe"), card("b.pdf", "upi", "Paid to Kaveri Cafe 640", date: "2026-11-08", amount: 640, sender: "Kaveri Cafe"), card("c.pdf", "receipt", "Kaveri Cafe coffee receipt total 200 paid by card", date: "2026-12-01", amount: 200, sender: "Kaveri Cafe"), card("d.pdf", "receipt", "Harbour Restaurant dinner order receipt total 900 paid by card", date: "2026-12-02", amount: 900, sender: "Harbour Restaurant"), card("e.pdf", "bill", "broadband bill payable 1178", date: "2026-12-04", amount: 1178, sender: "Airtel"), card("f.pdf", "payslip", "salary net pay 50000", date: "2026-12-01", amount: 50000, sender: "Acme")]
        let ix = WordIndex(d); func ask(_ q: String) -> Answer { answer(q, search(ix, q, now: NOW), now: NOW) }
        let a = ask("how much did I spend at Kaveri Cafe?"); XCTAssertTrue(a.text.hasPrefix("₹840 across 2 payments"), a.text); XCTAssertNotNil(a.note)
        let dec = ask("how much did I spend in december 2026"); XCTAssertTrue(dec.text.hasPrefix("₹1,100 across 2 payments"), dec.text); XCTAssertEqual(dec.note, "1 bill without a payment is not counted.")
        XCTAssertTrue(ask("how much was the Harbour restaurant dinner").text.hasPrefix("₹900, Harbour")); XCTAssertTrue(ask("how many receipts").text.hasPrefix("3 receipts"), ask("how many receipts").text)
    }
    /// Payment pictures: ₹ is often read as ₴, a double letter gets lost, and a bill of a shop can hold the same words in its address.
    func testWhatWasPaidToSomeone() {
        XCTAssertEqual(bestAmount("To Willow Dance School ₴12,300 Completed")?.text, "₹12,300"); XCTAssertNil(bestAmount("Оплачено ₴12,300"), "a paper from Ukraine is not in rupees")
        let d = [card("order.pdf", "invoice", "Harbour Repairs. Ship to: Shed 9, Willow Dance School. Willow Dance School Lane. Total 2,360", date: "2026-10-04", amount: 2360, sender: "Harbour Repairs"), pay("a.png", "Willow Dance School requested money from you ₴6,100 Completed", "2026-10-11"), pay("b.png", "Wilow Dance School requested money from you ₴3,200 Completed", "2026-10-12"), pay("c.png", "To Wilow Dance School ₴12,300 Completed", "2026-10-09"), card("d.pdf", "study", "lecture on graphs")]
        func ask(_ q: String, _ more: [Card] = []) -> String { answer(q, search(WordIndex(d + more), q, now: NOW), now: NOW).text }
        for q in ["what was the amount i paid to willow dance school?", "how much did I pay to Wilow Dance School"] { XCTAssertTrue(ask(q).hasPrefix("₹21,600 across 3 payments"), ask(q)) }
        XCTAssertTrue(ask("what was the last amount I paid to willow dance school").hasPrefix("₹3,200"))
        let last = ask("last amount I paid to willow dance school", [pay("e.png", "To Willow Dance School ₴1,900 Completed", "2026-10-12")]); XCTAssertTrue(last.hasPrefix("₹5,100 across 2 payments"), last)
        XCTAssertTrue(ask("how much was the Harbour Repairs invoice").hasPrefix("₹2,360"))
    }
    private func pay(_ n: String, _ text: String, _ day: String) -> Card { var c = card(n, "upi", text, date: day, sender: "Paytm"); c.amount = bestAmount(text); return c }
    /// "The last 2 years" is a time. "The last payment" is one payment.
    func testLastIsATimeOrOnePayment() {
        let d = [pay("a.png", "Paid to Juniper Bakery\n₹210\nCompleted", "2026-12-03"), pay("b.png", "Paid to Juniper Bakery\n₹320\nCompleted", "2026-08-15"), pay("c.png", "Paid to Juniper Bakery\n₹430\nCompleted", "2025-11-20"), pay("d.png", "Paid to Juniper Bakery\n₹540\nCompleted", "2023-02-10")], ix = WordIndex(d)
        func ask(_ q: String) -> String { answer(q, search(ix, q, now: NOW), now: NOW).text }
        for (time, sum) in [("in the last 2 years", "₹960 across 3"), ("in the last two years", "₹960 across 3"), ("in the last six months", "₹530 across 2"), ("last quarter", "₹320, "), ("this quarter", "₹210, "), ("in the past year", "₹530 across 2"), ("in the last 12 months", "₹530 across 2"), ("last year", "₹430, "), ("last financial year", "₹430, ")] { let a = ask("how much did I pay to Juniper Bakery \(time)?"); XCTAssertTrue(a.hasPrefix(sum), "\(time): \(a)") }
        XCTAssertTrue(ask("what was my last payment to Juniper Bakery, how much?").hasPrefix("₹210")); XCTAssertTrue(ask("how much did I pay to Juniper Bakery").hasPrefix("₹1,500 across 4"))
    }
    /// Money that came in, and payments that did not go through, were not paid.
    func testOnlyWhatWentOutWasPaid() {
        let out = [pay("a.png", "Paid to Asha Example\n₹700\nTransaction Successful\nDebited from\nXX11", "2026-11-02"), pay("b.png", "To Asha Example\n₹150\nCompleted\nFrom: Me\nIf a payment failed, contact your bank", "2026-11-03")]
        let not = [pay("c.png", "Received from Asha Example\n₹900\nTransaction Successful\nCredited to\nXX11", "2026-11-04"), pay("d.png", "To Asha Example\n₹260\nFailed", "2026-11-05"), pay("e.png", "From Asha Example\n₹80\nCompleted\nTo: Me", "2026-11-06"), pay("f.png", "Payment to Asha Example was not completed\n₹45", "2026-11-07"), pay("g.png", "You requested money from Asha Example\n₹30\nCompleted", "2026-11-08")]
        func ask(_ q: String, _ l: [Card]) -> Answer { answer(q, search(WordIndex(l), q, now: NOW), now: NOW) }
        for q in ["how much did I pay to Asha Example?", "how much have I sent to Asha Example"] { let a = ask(q, out + not); XCTAssertTrue(a.text.hasPrefix("₹850 across 2 payments"), a.text) }
        XCTAssertTrue(ask("what was the last amount I paid to Asha Example", out + not).text.hasPrefix("₹150"))
        let none = ask("how much did I pay to Asha Example?", not); XCTAssertFalse(none.text.contains("₹"), none.text); XCTAssertEqual(none.from.count, 5)
        XCTAssertTrue(ask("how much money came from Asha Example", [not[0]]).text.hasPrefix("₹900"), "a question about money that came in still finds it")
    }
    /// The bank in the payment details did not send the paper.
    func testTheBankInThePaymentDetailsIsNotTheSender() {
        let offer = "GST NO.: 00ABCDE0000F0Z0 MOB. NO.: 0000000000\nTT WORKSHOP\nUnit 7, Mill Lane, Pune\nDate: 14/10/2026\nTo,\nLantern Drinks Limited\nSubject: Quotation for copper kettles\nKettle 3 400 1,200\nBANK DETAILS\nBank Name: Bank of Baroda\nIFSC: XXXX0000000\nTotal 1,200"
        XCTAssertEqual(findSender(offer)?.name, "TT Workshop"); XCTAssertNil(findSender("GSTIN 00ABCDE0000F0Z0\nTo,\nCOPPER KETTLES\nTotal 5"), "the customer"); XCTAssertNil(findSender("quotation for kettles\nbank details: hdfc bank, pune")?.name)
        XCTAssertEqual(findSender("HDFC Bank\nStatement of account\nBank Name: HDFC Bank")?.name, "HDFC Bank"); XCTAssertEqual(findSender("Account statement\nBank Name: HDFC Bank\nOpening balance 10")?.name, "HDFC Bank")
        XCTAssertEqual(subtype("invoice", offer), "Quotation"); XCTAssertNil(subtype("invoice", "Tax invoice no 5, as in our quotation no 2"))
    }
    /// Two equal payments on one day are two when their numbers or times differ, and one when it is the same payment saved twice.
    func testEqualPaymentsOnOneDay() {
        func sum(_ a: String, _ b: String) -> String { let l = [pay("a.png", "Paid to Juniper Bakery\n₹120\nCompleted\n\(a)", "2026-12-03"), pay("b.png", "Paid to Juniper Bakery\n₹120\nCompleted\n\(b)", "2026-12-03")], q = "how much did I pay to Juniper Bakery"; return answer(q, search(WordIndex(l), q, now: NOW), now: NOW).text }
        XCTAssertTrue(sum("UPI transaction ID\n700000000011", "UPI transaction ID\n700000000029").hasPrefix("₹240"), "two numbers"); XCTAssertTrue(sum("3 Dec 2026, 9:05 am", "3 Dec 2026, 6:40 pm").hasPrefix("₹240"), "two times")
        XCTAssertTrue(sum("UPI transaction ID\n700000000011", "UPI transaction ID: 700000000011\nApp transaction ID\nQXTR81").hasPrefix("₹120, "), "one payment in two apps"); XCTAssertTrue(sum("", "").hasPrefix("₹120, "), "nothing tells them apart")
    }
    /// A wide word finds the narrow ones: "utility" finds a broadband bill, and not the other way round.
    func testWideWords() {
        let d = [card("a.pdf", "bill", "broadband bill payable 1178", sender: "Nimbus Broadband"), card("b.pdf", "study", "lecture on graphs")], ix = WordIndex(d)
        XCTAssertEqual(search(ix, "utility bill", now: NOW).first?.card.name, "a.pdf"); XCTAssertEqual(search(ix, "utilities", now: NOW).map(\.card.name), ["a.pdf"])
    }
    func testMeaningBeside() {
        let r = search(WordIndex(docs), "getaway", meaning: { $0.name == "NRT trip.pdf" ? 0.8 : 0.1 }, now: NOW); XCTAssertEqual(r.first?.card.name, "NRT trip.pdf"); XCTAssertEqual(r.first?.reasons, ["Close in meaning"])
        let v = toInt8([0.3, -0.2, 0.9]); XCTAssertEqual(cosine(v, v), 1, accuracy: 0.001)
    }
    func testCleanUpLists() {
        XCTAssertEqual(usedInstallers([info("Zed-aarch64.dmg"), info("Unknown Thing.dmg"), info("VisualStudioCode_1.99.dmg"), info("notes.pdf")], apps: ["Zed.app", "Visual Studio Code.app", "Notes.app"]).map(\.app), ["Zed", "Visual Studio Code"])
        let m: UInt64 = 0xAAAA_AAAA_AAAA_AAAA; func L(_ m: UInt64, _ s: Double) -> Look { Look(mark: m, sharp: s, pixels: 100, w: 4, h: 3) }
        let near = [card("a.jpg", "photo", "", look: L(m, 5)), card("b.jpg", "photo", "", look: L(m ^ 3, 9)), card("c.jpg", "photo", "", look: L(~m, 9))], same = PicturePrint(seen: [1, 0], fine: [1, 0]), g = lookAlikes(near, alikeSets(near) { _ in same }); XCTAssertEqual(g.count, 1); XCTAssertEqual(g[0].keep.name, "b.jpg")
        let all = [card("a.png", "screenshot", "", age: 100), card("b.png", "screenshot", "", age: 1), card("m.mov", "video", "", size: 300_000_000, age: 5), card("passport.pdf", "identity", "", age: 900), card("old.txt", "note", "", age: 900)]
        let c = cleanUp(all, apps: [], copies: [], now: NOWMS); XCTAssertEqual(c.map(\.id), ["screenshots", "large", "old"]); XCTAssertEqual(c[2].items.map(\.file.name), ["old.txt"], "an ID is never called clutter")
        XCTAssertEqual(cleanUp(all, apps: [], copies: [], opened: { _ in NOWMS }, now: NOWMS).map(\.id), ["large"], "opened today")
    }
    func testExactCopies() {
        let w = World(["a.pdf": "same", "a (1).pdf": "same", "b.pdf": "diff", "Docs/a.pdf": "same"]), c = copies(walk(w.root), disk: w.disk); XCTAssertEqual(c.count, 1); XCTAssertEqual(c[0].keep.folder, "Docs"); XCTAssertEqual(c[0].extra.count, 2)
    }
    func testRules() throws {
        func P(_ s: String) -> String { do { return explain(try parseRule(s)) } catch { return "! \((error as! RuleError).say)" } }
        XCTAssertEqual(P("bank statements go to Finance by year"), "bank statements → Finance, by year"); XCTAssertEqual(P("Airtel bills go to Bills/Phone"), "bills from “airtel” → Bills/Phone"); XCTAssertEqual(P("leave .psd files alone"), ".psd files → left alone")
        XCTAssertEqual(P("receipts from Swiggy go to Food by month."), "receipts from “swiggy” → Food, by month"); XCTAssertEqual(P("put anything that mentions \"Bright line\" in Work"), "any file that mentions “bright line” → Work"); XCTAssertEqual(P("screenshots and photos should go to Pictures"), "screenshots or photos → Pictures")
        XCTAssertEqual(P("tax papers go to Tax by financial year"), "tax papers → Tax, by financial year"); XCTAssertEqual(P("put PDFs in Papers"), ".pdf files → Papers")
        for bad in ["hello world this", "receipts go to ../../etc", "put things in Finance", "go to Finance", "x"] { XCTAssertTrue(P(bad).hasPrefix("!"), bad + " " + P(bad)) }
        let r = try parseRule("Airtel bills go to Bills").when; XCTAssertTrue(matches(r, kind: "bill", ext: "pdf", name: "x.pdf", text: "airtel", sender: "Airtel")); XCTAssertFalse(matches(r, kind: "bill", ext: "pdf", name: "x.pdf", text: "jio"))
    }
    func testCommands() {
        let c = docs + [card("shot.png", "screenshot", "", folder: "Screenshots", age: 90), card("new shot.png", "screenshot", "", folder: "Screenshots", age: 2)]
        let a = parseOrder("move screenshots older than 2 months to Set aside", c, now: NOW); XCTAssertEqual(a?.command, .move(to: HOLDING)); XCTAssertEqual(a?.cards.map(\.name), ["shot.png"])
        XCTAssertEqual(parseOrder("put receipts from Kaveri Cafe in Food", c, now: NOW)?.cards.count, 3); XCTAssertEqual(parseOrder("trash everything in Screenshots", c, now: NOW)?.cards.count, 2); XCTAssertEqual(parseOrder("rename receipts from November", c, now: NOW)?.command, .rename)
        XCTAssertNil(parseOrder("flight to Tokyo", c)); XCTAssertNil(parseOrder("delete everything", c)); XCTAssertNil(parseOrder("move bills to ../x", c))
    }
    func testUnclearNames() {
        for n in ["IMG_4114.JPG", "document (3).pdf", "scan0007.pdf", "Untitled.docx", "8f3a11c09b.pdf", "WhatsApp Image 2026-12-12 at 18.22.10.jpeg", "invoice (1).pdf", "final_v2.pdf", "1706.04512v2.pdf", "Screenshot 2026-12-15 at 9.41.07 AM.png", "20261204_101500.jpg", "download.pdf", "a.pdf"] { XCTAssertTrue(isUnclear(n), n) }
        for n in ["Budget_2026.xlsx", "Trip plan Goa.pdf", "Asha Verma resume.pdf", "kitchen-floor-plan.pdf", "किराया अनुबंध घर.pdf", "webhook-engine design.md"] { XCTAssertFalse(isUnclear(n), n) }
    }
    func testSafeNames() {
        XCTAssertEqual(cleanStem("a/b:c"), "a-b-c"); XCTAssertEqual(cleanStem("invoice\u{202e}fdp"), "invoice fdp"); XCTAssertEqual(cleanStem(".hidden"), "hidden"); XCTAssertFalse(cleanStem("../../etc/passwd").contains("/")); XCTAssertFalse(cleanStem("../../etc/passwd").hasPrefix("."))
        XCTAssertLessThanOrEqual((cleanStem(String(repeating: "प्रमाण पत्र ", count: 60), ext: "pdf") + ".pdf").utf8.count, 255); let fam = "👨‍👩‍👧"; XCTAssertTrue(cleanStem(String(repeating: fam, count: 60)).allSatisfy { String($0) == fam })
        XCTAssertEqual(cleanFolder("../a/./b//c"), "a/b/c")
    }
    func testDatesAndMoney() {
        XCTAssertEqual(findDates("04/12/2026").first?.iso, "2026-12-04"); XCTAssertEqual(findDates("12/25/2026").first?.iso, "2026-12-25"); XCTAssertEqual(findDates("१२ दिसंबर २०२६").first?.iso, "2026-12-12"); XCTAssertEqual(findDates("31/02/2026").count, 0); XCTAssertEqual(findDates("3. Dezember 2026").first?.iso, "2026-12-03"); XCTAssertEqual(findDates("3 de diciembre de 2026").first?.iso, "2026-12-03")
        XCTAssertEqual(bestDate("Due date 20/12/2026\nBill date 04/12/2026", today: "2026-12-22")?.iso, "2026-12-04"); XCTAssertNil(bestDate("Date of birth 01/01/1999", today: "2026-12-22"))
        XCTAssertEqual(bestAmount("Subtotal ₹1,00,000.00\nGST ₹18,000\nGrand total ₹1,18,000.00")?.text, "₹1,18,000"); XCTAssertNil(bestAmount("no money")); XCTAssertEqual(bestAmount("Total Rs. 640.50")?.text, "₹640.50"); XCTAssertEqual(bestAmount("Gesamtbetrag 1.119,50 €")?.text, "€1,119.50"); XCTAssertEqual(bestAmount("Total AED 250")?.text, "AED 250"); XCTAssertEqual(bestAmount("合計 ¥1,280")?.text, "¥1,280")
        XCTAssertEqual(financialYear("2026-03-31"), "FY 2025-26"); XCTAssertEqual(financialYear("2026-04-01"), "FY 2026-27"); XCTAssertEqual(financialYear("2026-04-01", startMonth: 1), "FY 2026"); XCTAssertEqual(dateInName("IMG_20261108_173012.jpg"), "2026-11-08"); XCTAssertEqual(timeInName("Screenshot 2026-12-15 at 9.41.07\u{202f}PM.png"), "21.41")
        XCTAssertEqual(findSender("Sold by: Meera Traders Pvt Ltd\nPaid with HDFC Bank")?.name, "Meera Traders"); XCTAssertEqual(findSender("KAVERI CAFE\nMG Road")?.name, "Kaveri Cafe"); XCTAssertNil(findSender("Bengaluru\nBill"))
    }
    func testAnIDNeverPutsItsNumberInTheName() {
        var r = Reading(); r.text = "भारत सरकार\nUnique Identification Authority of India\nAadhaar\nDate of birth 01/01/1999\n1234 5678 9012\nMale"; var c = Context(); c.bayes = Bayes(); c.rename = .all
        let s = decide(FileInfo(path: "/r/IMG_1.jpg"), r, c); XCTAssertEqual(s.folder, "IDs"); XCTAssertEqual(s.stem, "Aadhaar card")
    }
    func testLearnsAfterTwo() throws {
        var m = Memory(); let t = Taught(sender: "Airtel", kind: "bill", folder: "Bills", was: "Finance"); m.learn([t]); XCTAssertEqual(m.offers().count, 0); m.learn([t]); XCTAssertEqual(m.offers().first?.text, "files from airtel go to Bills"); XCTAssertNoThrow(try parseRule(m.offers()[0].text))
        var r = Reading(); r.text = "Airtel broadband bill number 12 bill period amount payable ₹99 due date"; var c = Context(); c.bayes = Bayes(); c.learned = m; XCTAssertEqual(decide(FileInfo(path: "/r/d.pdf"), r, c).folder, "Finance"); c.rules = m.offers().map(\.rule); XCTAssertEqual(decide(FileInfo(path: "/r/d.pdf"), r, c).folder, "Bills")
    }
    func testNothingToReadWaits() {
        var l = Reading(); l.locked = true; for (n, r) in [("x.pdf", l), ("mystery", Reading()), ("a.xyz", Reading())] { XCTAssertFalse(decide(FileInfo(path: "/r/\(n)"), r).sure, n) }
    }
    func testTheModelIsASecondOpinion() {
        var r = Reading(); r.text = "Remember the blue one for Saturday, and ask about the second key at the desk."; let f = FileInfo(path: "/r/scan1.pdf")
        let s = decide(f, r, model: ModelSays(kind: "letter", title: "Second key at the desk")); XCTAssertEqual(s.kind, "letter"); XCTAssertFalse(s.sure, "alone it is a hint"); XCTAssertTrue(s.stem.contains("Second key"))
        var i = Reading(); i.text = "Tax invoice\nInvoice number 3\nGSTIN 07\nTotal ₹500"; var c = Context(); c.bayes = Bayes(); XCTAssertEqual(decide(f, i, c, model: ModelSays(kind: "receipt")).kind, "invoice", "a sure first answer is not changed by the model")
    }
    func testPhotosAndMedia() {
        var r = Reading(); r.takenDate = "2026-11-08"; r.takenTime = "17.30"; r.photoGroup = "Food and drink"; r.about = "Plate of dosa"; XCTAssertEqual(decide(FileInfo(path: "/r/IMG_1.jpg"), r).folder, "Photos/Food and drink"); XCTAssertEqual(decide(FileInfo(path: "/r/IMG_1.jpg"), r).stem, "2026-11-08 Plate of dosa")
        var c = Context(); c.dateAt = .end; XCTAssertEqual(decide(FileInfo(path: "/r/IMG_1.jpg"), r, c).stem, "Plate of dosa 2026-11-08"); c.dateAt = .none; XCTAssertEqual(decide(FileInfo(path: "/r/IMG_1.jpg"), r, c).stem, "Plate of dosa")
        XCTAssertEqual(decide(FileInfo(path: "/r/Screen Recording 2026-11-08 at 10.00.00.mov")).folder, "Screen recordings"); var v = Reading(); v.title = "Call the plumber about the kitchen"; XCTAssertTrue(decide(FileInfo(path: "/r/New Recording 7.m4a"), v).renamed)
    }
    func testBundlesAndPack() throws {
        let c = [card("t1.pdf", "ticket", "Delhi to Mumbai boarding pass", date: "2026-12-22"), card("h.pdf", "hotel", "hotel", date: "2026-12-23"), card("t2.pdf", "ticket", "Mumbai to Delhi", date: "2026-12-27"), card("t3.pdf", "ticket", "x", date: "2026-03-01")] + docs
        XCTAssertEqual(trips(c).map(\.title).first, "Trip to Mumbai"); XCTAssertEqual(trips(c).first?.cards.count, 3); XCTAssertEqual(receiptMonths(c).first?.title, "November 2026"); XCTAssertEqual(receiptMonths(c).first?.cards.count, 4, "every paper stays in the month")
        let real = c.map { x -> Card in var y = x; if x.kind == "receipt" { y.text += "\nReceipt\nTotal ₹\(Int(x.amount!.value)).00\nPaid by card" }; return y }; XCTAssertEqual(receiptMonths(real).first?.totals.map(\.text), ["₹760"], "the unpaid bill is not spent, and a copy counts once"); XCTAssertEqual(taxYears(c).first?.title, "FY 2026-27")
        XCTAssertEqual(studies([card("Graph theory lecture 1.pdf", "study", ""), card("graph notes.pdf", "study", ""), card("Poems.pdf", "book", "")]).map(\.title), ["Graph", "Everything else you study"])
        let w = World(["r1.pdf": "one", "r2.pdf": "two"]); let p = walk(w.root).map { f -> Card in var k = Card(f, root: w.root); k.kind = "receipt"; k.date = "2026-11-08"; k.amount = Money(sign: "₹", value: 10); k.sender = "=cmd"; return k }
        let zip = join(w.home, "pack.zip"), r = try makePack(p, to: zip, by: .month); XCTAssertEqual(r.count, 2); let z = ZipReader(FileManager.default.contents(atPath: zip)!)!
        XCTAssertEqual(z.entries.map(\.name).sorted(), ["2026-11/r1.pdf", "2026-11/r2.pdf", "Summary.csv"]); XCTAssertEqual(z.text("2026-11/r2.pdf"), "two"); XCTAssertTrue(z.text("Summary.csv")!.contains("'=cmd"), "a name can't become a formula in Excel"); XCTAssertThrowsError(try makePack(p, to: zip, by: .month), "never writes over a file")
    }
    func testOfficeFiles() throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Practice")
        func d(_ n: String) throws -> Data { try Data(contentsOf: dir.appendingPathComponent(n)) }
        let x = readOffice(try d("Trip budget Goa.xlsx"), ext: "xlsx"); XCTAssertNil(x.problem); XCTAssertTrue(x.text.count > 10, x.text); let w = readOffice(try d("Untitled 4.docx"), ext: "docx"); XCTAssertNil(w.problem); XCTAssertNotNil(w.title); XCTAssertTrue(w.text.count > 20)
        XCTAssertNotNil(readOffice(Data("not a zip at all, only text here".utf8), ext: "docx").problem); XCTAssertEqual(plain(xml: "<w:p>a &amp; b</w:p><w:p>&#2325;</w:p>"), "a & b\nक")
        XCTAssertEqual(readText(Data([0x63, 0x61, 0x66, 0xE9]), ext: "txt").text, "café"); XCTAssertEqual(csvTitle("Date,Shop,Amount\n1,2,3"), "Date, Shop, Amount table")
    }
    func testSummaryAndHeadline() {
        let t = (0..<12).map { "Line \($0) says something about the rent and the deposit for the flat in the city." }.joined(separator: "\n"); XCTAssertEqual(summarize(t, sentences: 3).count, 3)
        XCTAssertEqual(headline("9:41\nWeekly reading plan\nMonday: two chapters"), "Weekly reading plan")
    }
    func testSettingsOpenFromAnOlderFile() throws {
        let s = try JSONDecoder().decode(Prefs.self, from: Data(#"{"auto":true,"future":1}"#.utf8)); XCTAssertTrue(s.auto); XCTAssertEqual(s.dateAt, .start); var r = Prefs(); r.sources = [Source("/a")]; r.rules = [try parseRule("bills go to Finance")]; XCTAssertEqual(try JSONDecoder().decode(Prefs.self, from: JSONEncoder().encode(r)), r)
        var sh = Shelf([card("a.pdf", "bill", "x")]); var f = card("a.pdf", "bill", "x").info; f.inode = 0; XCTAssertNotNil(sh.known(f, root: "/r")); f.size = 99; XCTAssertNil(sh.known(f, root: "/r"))
    }
}
