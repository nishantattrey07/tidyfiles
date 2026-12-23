import XCTest
@testable import TidyEngine

/// One question for several waiting files, and what may become a rule. All names are made up.
final class GroupQuestionTests: XCTestCase {
    /// The numbers on the Sort page: a file that waits is ready only after you chose a folder. The score of a text is the same every time.
    func testOnlyYouMakeAWaitingFileReady() {
        let l = (1...4).map { i -> Card in var c = Card(FileInfo(path: "/r/talk \(i).pdf"), root: "/r"), r = Reading(); r.text = "Green suits the hedge number \(i). Grey hides the dust. Tomas likes neither of them, and Ira has not looked yet."; c.keep(r); return c }
        var c = Context(); c.bayes = Bayes(); let t = makeTray(l, ctx: c); XCTAssertEqual(t.filter(\.waits).count, 4); XCTAssertTrue(t.allSatisfy { !$0.on })
        var h = t[0]; h.folder = "Garden"; h.byHand = true; h.on = true; let u = makeTray(l, ctx: c, before: [h]); XCTAssertEqual(u.filter(\.waits).count, 3); XCTAssertEqual(u.filter(\.on).map(\.folder), ["Garden"]); XCTAssertEqual(makeTray(l, ctx: c).filter(\.waits).count, 4, "a log does not know your answers")
        var n = t[1]; n.rename("Paint for the hedge"); XCTAssertTrue(n.waits); XCTAssertFalse(n.on); let v = makeTray(l, ctx: c, before: [n]); XCTAssertEqual(v.filter(\.waits).count, 4, "a new name is not a folder"); XCTAssertTrue(v.allSatisfy { !$0.on }); XCTAssertEqual(v[1].stem, "Paint for the hedge", "and your name is kept")
        n = v[1]; n.folder = "Garden"; n.byHand = true; n.on = true; let x = makeTray(l, ctx: c, before: [n])[1]; XCTAssertFalse(x.waits); XCTAssertEqual([x.folder, x.stem], ["Garden", "Paint for the hedge"]); n.rename("Hedge"); XCTAssertTrue(n.on)
        let text = "Minutes of the meeting. Agenda, budget, invoice, total, lesson, exam, flight and hotel."; XCTAssertEqual(Bayes().guess(text).map(\.p), Bayes().guess(text).map(\.p))
    }
    private func item(_ n: String, _ kind: String, _ conf: Double, _ folder: String, site: String? = nil, hand: Bool = false) -> TrayItem {
        var c = Card(FileInfo(path: "/r/\(n)"), root: "/r"); c.site = site
        let s = Suggestion(kind: kind, label: kind, conf: conf, sure: conf >= SURE, folder: folder, stem: stemOf(n), renamed: false, why: [])
        c.label(s); var i = TrayItem(card: c, plan: s, folder: folder, stem: s.stem); i.byHand = hand; i.on = s.sure || hand; return i
    }
    private func moved(_ l: [TrayItem], _ q: GroupQuestion, _ f: String) -> [TrayItem] { l.map { var i = $0; if q.files.contains(i.id) { i.folder = f; i.byHand = true; i.on = true }; return i } }
    private let site = "chat.example.com"

    func testTheWebsiteComesFirstThenTheType() {
        let l = [item("a.md", "report", 0.6, "Work", site: site), item("b.md", "study", 0.6, "Study", site: site), item("c.docx", "meeting", 0.6, "Work"), item("d.docx", "meeting", 0.6, "Work"),
                 item("e.docx", "resume", 0.41, "Documents"), item("f.docx", "resume", 0.41, "Documents"), item("g.txt", "note", 0.6, "Documents"), item("h.txt", "note", 0.6, "Documents"),
                 item("i.jpg", "statement", 0.6, "Finance", site: "WhatsApp"), item("j.jpg", "letter", 0.6, "Documents", site: "WhatsApp"), item("k.docx", "meeting", 0.9, "Work")]
        let q = groupQuestions(l); XCTAssertEqual(q.map(\.id), ["w:\(site)", "k:meeting"]); XCTAssertEqual(q[1].files, ["/r/c.docx", "/r/d.docx"], "a sure file is not asked about"); XCTAssertEqual(q[1].folders.first, "Work")
        XCTAssertEqual(q[0].folders.count, 3); XCTAssertEqual(Set(q.flatMap(\.files)).count, q.flatMap(\.files).count)
    }
    func testATypeIsAskedAboutOnlyWhenItGoesSomewhereNew() {
        let l = [item("c.docx", "meeting", 0.6, "Work"), item("d.docx", "meeting", 0.6, "Work")], q = groupQuestions(l)[0]
        func ask(_ f: String, _ t: [String], _ m: Memory = Memory()) -> RuleOffer? { alwaysOffer(q, ticked: Set(t), folder: f, all: moved(l, q, f), memory: m) }
        XCTAssertEqual(ask("meeting notes", q.files)?.ask, "Always put meeting notes in meeting notes?"); XCTAssertEqual(ask("Minutes", q.files)?.text, "meeting notes go to Minutes")
        XCTAssertNil(ask("Work", q.files), "it goes there anyway"); XCTAssertNil(ask("Minutes", [q.files[0]]), "one of them did not belong")
        var m = Memory(); m.answered(ask("Minutes", q.files)!, yes: false, now: 1000); XCTAssertTrue(m.rests("k:meeting", 1000 + 29 * 86400)); XCTAssertFalse(m.rests("k:meeting", 1000 + 31 * 86400))
        m.answered(ask("Minutes", q.files)!, yes: false); XCTAssertNil(ask("Minutes", q.files, m)); XCTAssertNil(ask("Elsewhere", q.files, m), "the same thing, whatever the folder")
    }
    func testAWebsiteIsNoRuleWhenItsFilesGoToSeveralFolders() {
        let two = [item("a.md", "report", 0.6, "Work", site: site), item("b.md", "study", 0.6, "Study", site: site)], q = groupQuestions(two)[0]
        func ask(_ more: [TrayItem], _ filed: [Card] = []) -> RuleOffer? { alwaysOffer(q, ticked: Set(q.files), folder: "Garden", all: moved(two, q, "Garden") + more, filed: filed, memory: Memory()) }
        XCTAssertEqual(ask([])?.text, "files from \(site) go to Garden")
        XCTAssertNil(ask([item("c.md", "study", 0.9, "Study", site: site)]), "a ready file would be moved"); XCTAssertNotNil(ask([item("c.md", "study", 0.9, "Study", site: "other.example")]))
        var old = item("old.md", "study", 0.9, "Study", site: site).card; old.folder = "Study"; XCTAssertNil(ask([], [old])); old.folder = "Garden"; XCTAssertNotNil(ask([], [old]))
    }
    func testTypeAndWebsiteTogetherMakeTheNarrowRule() {
        let l = [item("a.md", "report", 0.6, "Work", site: site), item("b.md", "report", 0.6, "Work", site: site), item("c.md", "study", 0.9, "Study", site: site)], q = groupQuestions(l)[0]
        let o = alwaysOffer(q, ticked: Set(q.files), folder: "Garden", all: moved(l, q, "Garden"), memory: Memory()); XCTAssertEqual(o?.text, "reports from \(site) go to Garden"); XCTAssertEqual(o?.rule.when.kinds, ["report"])
    }
    func testEveryQuestionReadsBackAsWhatWasMeant() throws {
        var not: [String] = []
        for k in KINDS.values where k.id != "note" { for f in ["meeting notes", "Garden", "Work/Clients"] {
            guard let o = RuleOffer(id: "k:\(k.id)", subject: k.plural, folder: f, say: "") else { not.append(k.id); continue }
            let r = try parseRule(o.text); XCTAssertEqual(r.when.kinds, [k.id]); XCTAssertEqual(r.then.folder, f)
        } }
        XCTAssertEqual(Set(not), ["font", "duplicate"], "these are never asked about"); let hard = try XCTUnwrap(RuleOffer(id: "k:bill", subject: "bills", folder: "Home by year", say: "")); XCTAssertEqual(hard.text, "bills go to “Home by year”"); XCTAssertEqual(try parseRule(hard.text).then, .init(folder: "Home by year"), "not a folder Home with years in it")
    }
    func testAHabitAsksButDecidesNothing() {
        var m = Memory(); let t = Taught(sender: nil, kind: "meeting", folder: "Minutes", was: "Work"); m.learn([t]); XCTAssertTrue(m.offers().isEmpty); m.learn([t]); let o = m.offers(); XCTAssertEqual(o.map(\.ask), ["Always put meeting notes in Minutes?"])
        func folder(_ c: Context) -> String { var r = Reading(); r.text = "Minutes of the meeting\nAttendees: Ira, Tomas\nAgenda: the fence\nAction items: Ira asks for prices"; return decide(FileInfo(path: "/r/fence.docx"), r, c).folder }
        var c = Context(); c.learned = m; XCTAssertEqual(folder(c), "Work", "not before a yes")
        var no = m; no.answered(o[0], yes: false); XCTAssertTrue(no.offers().isEmpty); no.learn([t, t]); XCTAssertTrue(no.offers().isEmpty, "not again soon"); XCTAssertEqual(no.offers(now: Date().timeIntervalSince1970 + 40 * 86400).count, 1)
        m.answered(o[0], yes: true); c.learned = m; c.rules = adding(o[0].rule, to: []); XCTAssertEqual(folder(c), "Minutes"); c.rules = []; XCTAssertEqual(folder(c), "Work", "a deleted rule leaves nothing behind")
    }
    func testTwoBillsOfDifferentCompaniesAskAboutTheType() {
        var m = Memory(); m.learn([Taught(sender: "Bluefern", kind: "bill", folder: "Home", was: "Finance"), Taught(sender: "Tidewell", kind: "bill", folder: "Home", was: "Finance")]); XCTAssertEqual(m.offers().map(\.text), ["bills go to Home"])
        var s = Memory(); s.learn([Taught(sender: "Bluefern", kind: "bill", folder: "Home", was: "Finance"), Taught(sender: "Bluefern", kind: "bill", folder: "Home", was: "Finance")]); XCTAssertEqual(s.offers().map(\.text), ["files from bluefern go to Home"], "one question for one change")
        s.answered(s.offers()[0], yes: true); XCTAssertTrue(s.offers().isEmpty)
    }
    func testARuleAboutOneTypeLeavesTheOthersAlone() throws {
        let t = "Project update and plan for the garden fence. The findings are below, and the plan for the next phase follows."
        func say(_ rules: [String], _ m: String) throws -> Suggestion { var r = Reading(); r.text = t; var c = Context(); c.bayes = Bayes(); c.rules = try rules.map(parseRule); return decide(FileInfo(path: "/r/scan1.pdf"), r, c, model: ModelSays(kind: m)) }
        for m in ["plan", "report"] { XCTAssertEqual(try say(["meeting notes go to Minutes"], m), try say([], m)) }
    }
    func testARuleAboutATypeDoesNotMakeAGuessSure() throws {
        var r = Reading(); r.text = "Remember the blue one for Saturday, and ask about the second key at the desk."; var c = Context(); c.bayes = Bayes(); c.rules = [try parseRule("letters go to Post")]
        let s = decide(FileInfo(path: "/r/scan1.pdf"), r, c, model: ModelSays(kind: "letter")); XCTAssertEqual(s.kind, "letter"); XCTAssertEqual(s.folder, "Post"); XCTAssertFalse(s.sure)
        c.rules = [try parseRule("anything that mentions “blue one” goes to Post")]; XCTAssertTrue(decide(FileInfo(path: "/r/scan1.pdf"), r, c, model: ModelSays(kind: "letter")).sure)
    }
    func testOldSettingsStillLoadAndRulesKeepTheirOrder() throws {
        let m = try JSONDecoder().decode(Memory.self, from: Data(#"{"sender":{"bluefern":{"folder":"Home","n":2}},"kind":{},"papers":[],"offered":[]}"#.utf8)); XCTAssertEqual(m.offers().count, 1)
        let a = try parseRule("bills go to Home"), b = try parseRule("files from bluefern go to Power"), c = try parseRule("bills go to House"); XCTAssertEqual(adding(b, to: [a]).map(\.text), [b.text, a.text]); XCTAssertEqual(adding(c, to: [b, a]).map(\.text), [b.text, c.text])
    }
}
