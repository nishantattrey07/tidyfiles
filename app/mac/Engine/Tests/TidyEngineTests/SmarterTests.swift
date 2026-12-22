import XCTest
@testable import TidyEngine

/// What the design in docs/designs/smarter-sorting.md promises. All texts are made up.
final class SmarterTests: XCTestCase {
    private let ctx: Context = { var c = Context(); c.bayes = Bayes(); return c }()
    private func say(_ name: String, _ text: String = "", _ m: ModelSays? = nil, _ c: Context? = nil) -> Suggestion { var r = Reading(); r.text = text; return decide(FileInfo(path: "/r/\(name)"), r, c ?? ctx, model: m) }
    private let vague = "Remember the blue one for Saturday, and ask about the second key at the desk."

    func testWorkPapers() {
        let trip = "Minutes of Meeting\nHeld on 4 December 2026\nAttendees: Asha, Ravi, Meera\nAgenda: annual visit to the plant\n" + String(repeating: "Ravi spoke about the plan for the visit and the people who will come along. ", count: 24) + "\nThe flight departs at nine. Each passenger gets a seat near the gate. The hotel has rooms for four nights. Insurance premium to be checked."
        for (n, t, k) in [("scan1.pdf", trip, "meeting"), ("scan2.pdf", "Scope of Work\nNew storage shed\nDeliverables and milestones\nOut of scope: painting\nAcceptance criteria: the roof holds", "plan"), ("scan3.pdf", "Executive summary\nKey findings of the survey of shops\nRecommendations\nThis report compares two quarters", "report"), ("scan4.pdf", "बैठक का कार्यवृत्त\nदिनांक 4 दिसंबर 2026\nउपस्थित सदस्य: आशा, रवि\nचर्चा और निर्णय", "meeting")] {
            let s = say(n, t); XCTAssertEqual(s.kind, k, n); XCTAssertEqual(s.folder, "Work", n); XCTAssertTrue(s.sure, "\(n) \(s.conf)")
        }
    }
    func testEndingsThatSayItAll() {
        for (n, f) in [("server.log", "Code"), ("film.en.srt", "Video"), ("flow.mmd", "Design"), ("site.har", "Code")] { let s = say(n, "resume resume work experience hotel guests nights"); XCTAssertEqual(s.folder, f, n); XCTAssertTrue(s.sure, n) }
        XCTAssertFalse(say("env").sure, "it may hold passwords")
    }
    func testTheNameIsEvidenceButNotProof() {
        XCTAssertEqual(byName("Detailed_MinutesOfMeeting-09.pdf").first, "meeting"); XCTAssertEqual(byName("lab report final.pdf").first, "medical"); XCTAssertEqual(byName("momentum.pdf"), [])
        let s = say("Standup 4 Dec.pdf", vague); XCTAssertEqual(s.kind, "meeting"); XCTAssertFalse(s.sure)
        let both = say("Standup 4 Dec.pdf", vague, ModelSays(kind: "meeting")); XCTAssertTrue(both.sure); XCTAssertTrue(both.proved)
        XCTAssertEqual(say("Garden proposal.txt", vague).folder, "Work"); XCTAssertEqual(say("a.txt", vague).folder, "Documents")
        var l = Reading(); l.locked = true; let k = decide(FileInfo(path: "/r/bank statement march.pdf"), l, ctx); XCTAssertEqual(k.kind, "statement"); XCTAssertFalse(k.sure); XCTAssertTrue(k.why.contains { $0.contains("password") })
    }
    func testTheModelAloneIsAHint() {
        for m in ["insurance", "note", "other", "report"] { XCTAssertFalse(say("scan1.pdf", vague, ModelSays(kind: m)).sure, m) }
        let long = String(repeating: "Some words on a picture that nobody sorted. ", count: 5)
        XCTAssertEqual(say("a.png", long, ModelSays(kind: "paper")).kind, "photo"); XCTAssertTrue(say("a.png", long, ModelSays(kind: "paper")).sure); XCTAssertFalse(say("a.png", long, ModelSays(kind: "identity")).sure)
    }
    func testTwoTypesInOneFolderNeedNoQuestion() throws {
        let t = "Roadmap for the shop\nThe rest of this page is about the shelves that we would like to change."; let one = say("scan1.pdf", t); XCTAssertEqual(one.kind, "plan"); XCTAssertFalse(one.sure)
        let s = say("scan1.pdf", t, ModelSays(kind: "report")); XCTAssertTrue(s.sure); XCTAssertEqual(s.folder, "Work"); XCTAssertFalse(s.proved, "the type is still open, so nothing is learned"); XCTAssertFalse(say("scan1.pdf", t, ModelSays(kind: "study")).sure)
        var c = ctx; c.rules = [try parseRule("reports go to Reports")]; XCTAssertFalse(say("scan1.pdf", t, ModelSays(kind: "report"), c).sure, "your rule sends them to two places")
    }
    func testALabReportIsAMedicalPaper() { XCTAssertEqual(say("asha report.pdf", "City Laboratory\nLab report\nPatient name: Asha\nBlood test, sample collected 2 Dec\nReference range 12-15\nReport summary and observations").kind, "medical") }
    func testAMentionIsNotTheThing() {
        let s = say("scan1.pdf", "ASHA VERMA\nI like quiet mornings.\nThe guests came for two nights, and the property has a new room type near the hotel."); XCTAssertFalse(s.kind == "hotel" && s.sure, "common words alone")
        XCTAssertEqual(say("scan2.pdf", "Free eye camp: action plan\nTeam and volunteers\nTimeline and budget estimate\n" + String(repeating: "We will put up chairs and tents in the yard. ", count: 25) + "\nPatient name and dosage are written down by the clinic.").folder, "Work")
    }
    func testAnOldAnswerIsAskedAgain() throws {
        XCTAssertNil(try JSONDecoder().decode(ModelSays.self, from: Data(#"{"kind":"note"}"#.utf8)).list); XCTAssertEqual(ModelSays().list, ModelSays.list)
        XCTAssertTrue(ModelSays.kinds.allSatisfy { $0 == "other" || KINDS[$0] != nil })
    }
    func testUndoTakesBackWhatASortTaught() {
        func t(_ run: String, _ i: Int) -> Taught { Taught(sender: nil, kind: "invoice", folder: "Finance", was: "Finance", text: "zebra invoice total 12 apple", approved: true, run: run, step: i) }
        var m = Memory(); m.learn([t("a", 0), t("a", 1), t("b", 0)]); XCTAssertEqual(m.papers[0].words, ["zebra", "invoice", "total", "12", "apple"], "in the order they stand")
        m.unlearn("a", [1]); XCTAssertEqual(m.papers.count, 2); m.unlearn("a", [0, 1]); XCTAssertEqual(m.papers.map(\.run), ["b"])
        m.papers.append(LearnedPaper(kind: "bill", words: ["a"])); m.dropUnmarked(); XCTAssertEqual(m.papers.count, 1)
    }
    func testOnlyProofTeaches() throws {
        XCTAssertTrue(say("scan.pdf", "Tax invoice\nInvoice number 3\nGSTIN 07\nTotal ₹500").proved)
        var c = ctx; c.rules = [try parseRule("PDFs go to Archive")]; let s = say("scan.pdf", vague, nil, c); XCTAssertTrue(s.sure); XCTAssertFalse(s.proved)
    }
    func testASenderIsAWholeWord() {
        var w = Rule.When(); w.sender = "vi"; XCTAssertFalse(matches(w, kind: "bill", ext: "pdf", name: "service video.pdf", text: "Service at the village")); XCTAssertTrue(matches(w, kind: "bill", ext: "pdf", name: "bill_vi_june.pdf")); XCTAssertTrue(matches(w, kind: "bill", ext: "pdf", name: "x.pdf", text: "Your Vi bill"))
    }
    func testAnAmountNeedsALabelOrNoRival() {
        XCTAssertNil(bestAmount("Shelf ₹900\nLamp ₹4,000")); XCTAssertEqual(bestAmount("Shelf ₹900\nTotal ₹4,900")?.value, 4900); XCTAssertEqual(bestAmount("Sent ₹450 to Asha")?.value, 450)
    }
}
