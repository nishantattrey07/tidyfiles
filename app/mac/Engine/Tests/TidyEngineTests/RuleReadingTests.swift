import XCTest
@testable import TidyEngine

/// Sentences that were read wrongly: a part was dropped, turned round, or taken for a sender.
final class RuleReadingTests: XCTestCase {
    private func P(_ s: String) -> String { do { return explain(try parseRule(s)) } catch { return "! " + ((error as! RuleError).part ?? (error as! RuleError).say) } }
    private func fits(_ s: String, _ name: String, kind: String = "note", locked: Bool = false, text: String = "") throws -> Bool { matches(try parseRule(s).when, kind: kind, ext: (name as NSString).pathExtension, name: name, text: text, locked: locked) }

    func testLockedAndOneOfTwoNames() throws {
        let s = "any pdf that is locked and name has KT or B Traders goes to finance"
        XCTAssertEqual(P(s), "locked .pdf files with “kt” or “b traders” in the name → Finance")
        for n in ["KT march.pdf", "kt_2026.pdf", "B Traders ledger.pdf", "Bill B-Traders.pdf"] { XCTAssertTrue(try fits(s, n, locked: true), n); XCTAssertFalse(try fits(s, n), "\(n) is not locked") }
        XCTAssertFalse(try fits(s, "blueprint.pdf", locked: true)); XCTAssertFalse(try fits(s, "KT march.docx", locked: true))
        var c = Context(); c.bayes = Bayes(); c.rules = [try parseRule(s)]; var r = Reading(); r.locked = true
        let a = decide(FileInfo(path: "/r/KT march.pdf"), r, c); XCTAssertTrue(a.sure); XCTAssertEqual(a.folder, "Finance")
        XCTAssertFalse(decide(FileInfo(path: "/r/KT march.pdf"), Reading(), c).why.contains { $0.hasPrefix("Your rule") })
    }
    func testAWordInANameStandsAlone() {
        for n in ["KT 12.pdf", "KT-12.pdf", "KT_2025.pdf", "KT12.pdf", "12KT.pdf", "kt.pdf", "(Kt) list.pdf", "My.KT.pdf"] { XCTAssertTrue(nameHas(n, "KT"), n) }
        for n in ["Marktplan.pdf", "KTM.pdf", "akt.pdf", "plan.kt"] { XCTAssertFalse(nameHas(n, "KT"), n) }
        XCTAssertTrue(nameHas("B_Traders.pdf", "b traders")); XCTAssertFalse(nameHas("Web Traders.pdf", "b traders")); XCTAssertTrue(nameHas("bill 2025.pdf", "2025")); XCTAssertFalse(nameHas("bill 12025.pdf", "2025"))
        XCTAssertTrue(nameHas("Cafe\u{301} Lune.pdf", "café")); XCTAssertFalse(nameHas("cafés.pdf", "café")); XCTAssertTrue(nameHas("बिजली बिल.pdf", "बिल")); XCTAssertFalse(nameHas("बिल्ली.pdf", "बिल")); XCTAssertTrue(nameHas("四月請求書.pdf", "請求書"))
    }
    func testManyWaysToSayIt() {
        for (s, x) in [("pdfs whose name has KT or B Traders go to Finance", ".pdf files with “kt” or “b traders” in the name → Finance"), ("locked pdfs go to Finance", "locked .pdf files → Finance"), ("password protected files go to Finance", "any locked file → Finance"),
                       ("files with KT in the name go to Finance", "any file with “kt” in the name → Finance"), ("put files with KT in the name in Finance", "any file with “kt” in the name → Finance"), ("files named “KT” or “B Traders” go to Finance", "any file with “kt” or “b traders” in the name → Finance"),
                       ("bills from Nimbus or Orchid go to Home", "bills from “nimbus” or “orchid” → Home"), ("bills from Nimbus, Orchid or Maple go to Home", "bills from “nimbus” or “orchid” or “maple” → Home"), ("files that mention rent or lease go to Home", "any file that mentions “rent” or “lease” → Home"), ("bills and receipts go to Finance", "receipts or bills → Finance"),
                       ("bills from Nimbus with KT in the name go to Home", "bills from “nimbus” with “kt” in the name → Home"), ("locked bills from Nimbus go to Home by year", "locked bills from “nimbus” → Home, by year"), ("Nimbus bills go to Home", "bills from “nimbus” → Home"), ("Bank of Maple statements go to Finance", "bank statements from “bank of maple” → Finance"),
                       ("leave locked pdfs alone", "locked .pdf files → left alone"), ("files from “Marks and Lines” go to Shops", "any file from “marks and lines” → Shops"), ("files named “Letter to Ira” go to “Not now”", "any file with “letter to ira” in the name → Not now"), ("pdfs that are encrypted and from Nimbus go to Finance", "locked .pdf files from “nimbus” → Finance"),
                       ("any pdf that is locked and name has KT or name has B Traders goes to finance", "locked .pdf files with “kt” or “b traders” in the name → Finance"), ("locked pdfs with KT in the name or with B Traders in the name go to Finance", "locked .pdf files with “kt” or “b traders” in the name → Finance"), ("bills from Nimbus or from Orchid or from Maple that are locked go to Home", "locked bills from “nimbus” or “orchid” or “maple” → Home"),
                       ("electricity bills go to Home", "bills that mention “electricity” → Home"), ("passports go to Safe", "ID documents that mention “passport” → Safe"), ("Ira’s resumes go to People", "resumes from “ira” → People"), ("pdfs with KT in name go to the folder called Old stuff", ".pdf files with “kt” in the name → Old stuff"), ("put pdfs having the name KT in Finance", ".pdf files with “kt” in the name → Finance"),
                       ("any pdf which has name KT and is locked goes to finance", "locked .pdf files with “kt” in the name → Finance"), ("pdfs having name KT go to Finance", ".pdf files with “kt” in the name → Finance"), ("pdfs that have the name KT or B Traders go to Finance", ".pdf files with “kt” or “b traders” in the name → Finance"), ("bills from Nimbus which have the name KT go to Home", "bills from “nimbus” with “kt” in the name → Home"),
                       ("files that have a name that has KT go to Home", "any file with “kt” in the name → Home"), ("files which have KT in the name go to Home", "any file with “kt” in the name → Home"), ("any pdf that has name KT or has name B Traders goes to Finance", ".pdf files with “kt” or “b traders” in the name → Finance"),
                       ("leave applications go to Office", "any file that mentions “leave applications” → Office")] { XCTAssertEqual(P(s), x, s) }
    }
    func testWhatIsNotUnderstoodIsSaid() {
        for (s, part) in [("bills but not from Nimbus go to Home", "but not from Nimbus"), ("pdfs except bills go to Archive", "except bills"), ("files bigger than 10 MB go to Big", "bigger than 10 MB"), ("photos older than 2024 go to Old", "older than 2024"), ("pdfs from last month go to New", "from last month"), ("invoices over 5000 go to Finance", "over 5000"), ("pdfs from 2024 go to Old", "from 2024"),
                          ("bills go to Home and receipts go to Finance", "and receipts go to Finance"), ("bills go to Finance if they are locked", "if they are locked"), ("pdf files in the folder Old go to Archive", "in the folder old"), ("scanned pdfs go to Scans", "scanned"), ("bills don't go to Home", "don't"), ("pdfs whose name starts with KT go to Finance", "starts with KT"),
                          ("if a pdf is locked put it in Finance", "if"), ("payslips and passports go to Papers", "passport"), ("bills go to Finance and rename them", "and rename them"), ("leave bills alone and put receipts in Finance", "and put receipts in Finance"), ("bills go to Finance by month and sender", "and sender"), ("pdfs from Nimbus in the folder Old go to Archive", "in the folder Old"),
                          ("pdfs from Nimbus or whose name has KT go to Finance", "or"), ("locked or old pdfs go to Finance", "or"), ("pdfs and receipts go to Finance", "or"), ("photos and Nimbus bills go to Home", "nimbus"), ("files whose name has KT and 2025 go to Finance", "KT and 2025"), ("Nimbus pdfs with KT in the name go to Home", "nimbus"), ("bills from go to Home", "from"), ("pdfs that have the name KT and 2025 go to Finance", "KT and 2025"), ("pdfs which have name not KT go to Finance", "not KT"), ("pdfs that have the name starting with KT go to Finance", "starting with KT"), ("pdfs that have name go to Finance", "name has"), ("pdfs which have a name in the folder Old go to Archive", "in the folder old")] {
            let got = P(s); XCTAssertTrue(got.hasPrefix("! ") && got.lowercased().hasSuffix(part.lowercased()), "\(s): \(got)")
        }
    }
    func testAGuessIsMarkedAndCanBeSaidClearly() throws {
        for (s, g, c) in [("Nimbus bills go to Home", "nimbus", "bills from “nimbus” go to Home"), ("leave Nimbus pdfs alone", "nimbus", "leave .pdf files from “nimbus” alone"), ("Nimbus files go to Home by year", "nimbus", "files that mention “nimbus” go to Home by year")] {
            let r = try readRule(s); XCTAssertEqual(r.guess, g); XCTAssertEqual(r.clear, c); let x = try readRule(try XCTUnwrap(r.clear)); XCTAssertNil(x.guess); XCTAssertEqual(x.rule.when, r.rule.when); XCTAssertEqual(x.rule.then, r.rule.then)
        }
        XCTAssertNil(try readRule("bills from Nimbus go to Home").guess)
    }
    func testRulesFromAnOlderVersionStillLoad() throws {
        func old(_ text: String, _ when: String, _ then: String = #"{"folder":"Finance","leave":false}"#) throws -> Rule { try JSONDecoder().decode(Rule.self, from: Data(#"{"id":"1","text":"\#(text)","when":\#(when),"then":\#(then),"on":true}"#.utf8)) }
        XCTAssertNil(olderReading(try old("bank statements go to Finance", #"{"kinds":["statement"]}"#))); XCTAssertNil(olderReading(try old("files from marks and lines go to Finance", #"{"sender":"marks and lines"}"#)))
        let wrong = try old("locked pdfs go to Finance", #"{"exts":["pdf"],"sender":"locked"}"#); let w = try XCTUnwrap(olderReading(wrong)); XCTAssertTrue(w.contains("from “locked”") && w.contains("locked .pdf files → Finance"), w)
        XCTAssertFalse(matches(wrong.when, kind: "note", ext: "pdf", name: "a.pdf", locked: true), "it is not changed behind your back")
        let turned = try XCTUnwrap(olderReading(try old("bills but not from Nimbus go to Finance", #"{"kinds":["bill"],"sender":"nimbus"}"#))); XCTAssertTrue(turned.contains("but not from Nimbus"), turned)
        let name = try old("files named KT go to Finance", #"{"nameHas":"kt"}"#); XCTAssertTrue(try XCTUnwrap(olderReading(name)).contains("“kt” must now be a word of its own")); XCTAssertFalse(matches(name.when, kind: "note", ext: "pdf", name: "Marktplan.pdf"))
        let both = try XCTUnwrap(olderReading(try old("pdfs whose name has KT or B Traders go to Finance", #"{"exts":["pdf"],"nameHas":"kt"}"#))); XCTAssertTrue(both.contains("a word of its own") && both.contains("“kt” or “b traders”"), both)
        XCTAssertNil(olderReading(try parseRule("files named KT go to Finance")))
        var p = Prefs(); p.rules = [try parseRule("locked pdfs whose name has KT or B Traders go to Finance")]; XCTAssertEqual(try JSONDecoder().decode(Prefs.self, from: JSONEncoder().encode(p)).rules, p.rules)
    }
    func testCommandsDoNotLeaveAPartOut() {
        func card(_ n: String, _ locked: Bool = false) -> Card { var c = Card(FileInfo(path: "/r/\(n)"), root: "/r"); c.locked = locked; return c }
        let l = [card("KT a.pdf", true), card("KT b.pdf"), card("tips.pdf")]
        XCTAssertNil(parseOrder("trash pdfs but not from Nimbus", l)); XCTAssertEqual(parseOrder("move locked pdfs to Safe", l)?.cards.map(\.name), ["KT a.pdf"]); XCTAssertEqual(parseOrder("move pdfs with KT in the name to Safe", l)?.cards.count, 2)
    }
    func testAnAlwaysQuestionWithHardNames() {
        var m = Memory(); let t = Taught(sender: "Marks and Lines", kind: nil, folder: "Not now", was: "Finance"); m.learn([t]); m.learn([t])
        XCTAssertEqual(m.offers().first?.text, "files from “marks and lines” go to “Not now”"); XCTAssertEqual(m.offers().first?.rule.when.sender, "marks and lines")
    }
}
