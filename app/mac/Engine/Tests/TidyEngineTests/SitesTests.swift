import XCTest
@testable import TidyEngine

/// Where files came from, and names for work papers. All sites, names and texts are made up.
final class SitesTests: XCTestCase {
    private let ctx: Context = { var c = Context(); c.bayes = Bayes(); return c }()
    private func mark(_ p: String, _ l: [String]) { let d = try! PropertyListSerialization.data(fromPropertyList: l, format: .binary, options: 0); XCTAssertEqual(d.withUnsafeBytes { setxattr(p, "com.apple.metadata:kMDItemWhereFroms", $0.baseAddress, d.count, 0, 0) }, 0) }

    func testOnlyTheNameOfTheSiteIsKept() {
        XCTAssertEqual(siteOf(["https://files-77.example.net/x.pdf?token=secret", "https://www.bluebark.example/orders?id=9"]), "bluebark.example")
        XCTAssertEqual(siteOf(["https://user:pass@docs.bluebark.example:8443/x.pdf"]), "docs.bluebark.example")
        XCTAssertEqual(siteOf(["https://bluebark.example/x.pdf", "https://www.google.com/"]), "bluebark.example", "a search page is not where the file is from")
        XCTAssertEqual(siteOf(["blob:https://app.bluebark.example/1-2", ""]), "app.bluebark.example")
        for l in [["Mira Holt", "Photos of the trip", "message:%3Cabc%3E"], ["file:///Users/mira/x.pdf"], ["data:text/plain,hello"], [], [""]] { XCTAssertNil(siteOf(l), "\(l)") }
    }
    func testAskingForASite() {
        XCTAssertTrue(isFrom("docs.bluebark.example", "bluebark.example")); XCTAssertTrue(isFrom("docs.bluebark.example", "Bluebark")); XCTAssertTrue(isFrom("bluebark.example", "www.bluebark.example"))
        XCTAssertFalse(isFrom("notbluebark.example", "bluebark.example")); XCTAssertFalse(isFrom("bluebark.example", "blue")); XCTAssertFalse(isFrom("bluebark.example", "example")); XCTAssertFalse(isFrom(nil, "bluebark"))
    }
    func testFromTheDiskToTheRuleAndTheSearch() throws {
        let w = World(["photo pack.zip": "a", "plain.zip": "b", "Work/old.zip": "c"]); defer { try? FileManager.default.removeItem(atPath: w.home) }
        mark(join(w.root, "photo pack.zip"), ["https://cdn.example.net/1", "https://bluebark.example/packs"]); mark(join(w.root, "Work/old.zip"), ["https://bluebark.example/old.zip"])
        let f = try scan(w.root, disk: w.disk).files, one = f.first { $0.name == "photo pack.zip" }!
        XCTAssertEqual(one.site, "bluebark.example"); XCTAssertNil(f.first { $0.name == "plain.zip" }!.site); XCTAssertEqual(walk(w.root, disk: w.disk).first { $0.name == "old.zip" }?.site, "bluebark.example")
        var c = ctx; c.rules = [try parseRule("files from bluebark.example go to Studio")]
        XCTAssertEqual(decide(one, Reading(), c).folder, "Studio"); XCTAssertNotEqual(decide(f.first { $0.name == "plain.zip" }!, Reading(), c).folder, "Studio")
        XCTAssertTrue(decide(one, Reading(), ctx).why.contains("Downloaded from bluebark.example"))
        let hit = search(WordIndex(f.map { Card($0, root: w.root) }), "bluebark"); XCTAssertEqual(hit.map(\.card.name), ["photo pack.zip"]); XCTAssertEqual(hit.first?.reasons.first, "Downloaded from bluebark.example")
        // It stays with the file when the file moves.
        try w.disk.renameExclusive(one.path, join(w.root, "Work/photo pack.zip")); XCTAssertEqual(w.disk.site(join(w.root, "Work/photo pack.zip")), "bluebark.example")
    }
    func testAKnownFileGetsItsSiteWithoutReading() {
        var f = FileInfo(path: "/r/a.pdf"); f.size = 5; var c = Card(f, root: "/r"); c.text = "kept"; c.readAt = 1; var s = Shelf([c]); f.site = "bluebark.example"
        let k = s.known(f, root: "/r"); XCTAssertEqual(k?.site, "bluebark.example"); XCTAssertEqual(k?.text, "kept"); XCTAssertEqual(s.cards["/r/a.pdf"]?.site, "bluebark.example"); f.site = nil; XCTAssertEqual(s.known(f, root: "/r")?.site, "bluebark.example")
        XCTAssertNotEqual(DecisionInput(c), DecisionInput(k!), "a new site is a reason to decide again")
    }
    func testTheNameSaysWhatsAppOrScreenshot() throws {
        for (n, s) in [("WhatsApp Image 2026-12-12 at 18.22.10.jpeg", "WhatsApp"), ("WhatsApp Video 2026-12-12 at 9.02.11.mp4", "WhatsApp"), ("IMG-20261212-WA0003.jpg", "WhatsApp"), ("Screenshot 2026-12-15 at 9.41.07 AM.png", "Screenshot"), ("whatsapp notes for Asha.pdf", nil), ("screenshot list.txt", nil), ("IMG_2087.jpg", nil)] as [(String, String?)] { XCTAssertEqual(madeBy(FileInfo(path: "/r/\(n)")), s, n) }
        let chat = "WhatsApp Image 2026-12-12 at 18.22.10.jpeg", shot = "Screenshot 2026-12-15 at 9.41.07 AM.png", web = "WhatsApp Image 2026-12-13 at 10.00.00.jpeg"
        let w = World([chat: "a", shot: "b", web: "c"]); defer { try? FileManager.default.removeItem(atPath: w.home) }; mark(join(w.root, web), ["https://bluebark.example/1"])
        let f = try scan(w.root, disk: w.disk).files; func one(_ n: String) -> FileInfo { f.first { $0.name == n }! }
        XCTAssertEqual(one(chat).site, "WhatsApp"); XCTAssertEqual(one(shot).site, "Screenshot"); XCTAssertEqual(one(web).site, "bluebark.example", "a real website says more than the name")
        var c = ctx; c.rules = [try parseRule("pictures from WhatsApp go to Family")]
        XCTAssertEqual(decide(one(chat), Reading(), c).folder, "Family"); XCTAssertNotEqual(decide(one(shot), Reading(), c).folder, "Family")
        XCTAssertTrue(decide(one(chat), Reading(), ctx).why.contains("Its name says it came from WhatsApp"))
        // After a new name the file is still known to be from WhatsApp, for the list, the rule and the search.
        var s = Shelf([Card(one(chat), root: w.root)]), moved = FileInfo(path: join(w.root, "Beach.jpeg")); let old = one(chat); moved.size = old.size; moved.mtime = old.mtime; moved.inode = old.inode
        let k = try XCTUnwrap(s.known(moved, root: w.root)); XCTAssertEqual(k.site, "WhatsApp"); XCTAssertEqual(decide(k.info, Reading(), c).folder, "Family")
        XCTAssertEqual(search(WordIndex([k]), "whatsapp").first?.reasons.first, "Its name says it came from WhatsApp")
    }
    func testAPrivateFolderTellsNoSite() throws {
        let w = World(["Shut/a.zip": "a"]); defer { try? FileManager.default.removeItem(atPath: w.home) }; let p = join(w.root, "Shut/a.zip"); mark(p, ["https://bluebark.example/a"])
        let walls = PrivateFolders(); try walls.add(join(w.root, "Shut")); XCTAssertNil(Disk(walls: walls).site(p)); XCTAssertEqual(w.disk.site(p), "bluebark.example")
    }
    func testWorkPapersGetATellingName() {
        func name(_ file: String, _ title: String?, _ text: String) -> String { var r = Reading(); r.text = text; r.title = title; return decide(FileInfo(path: "/r/\(file)"), r, ctx).stem }
        let m = "Minutes of the meeting\nProject Lantern weekly review\nDate: 12 November 2026\nAttendees: Mira, Joel\nAction items\nNext steps"
        for t in ["Minutes of the meeting", nil] { XCTAssertEqual(name("Untitled 4.docx", t, m), "2026-11-12 Project Lantern weekly review - minutes of the meeting") }
        XCTAssertEqual(name("scan0011.pdf", "MEETING NOTES", "MEETING NOTES\n12/11/2026\nPresent: Mira, Joel, Tom\nAgenda\n1. New shelves\nAction items: Joel to ask for prices"), "2026-11-12 Meeting notes")
        XCTAssertEqual(name("download (2).pdf", "Action items", "Minutes\nDate: 3 October 2026\nAttendees: A, B\nApologies: C\nAction items\nNext meeting 10 October"), "2026-10-03 Meeting notes")
        XCTAssertEqual(name("Untitled.docx", nil, "Project proposal\nA reading corner for the town library\nScope\nDeliverables\nTimeline\nMilestones"), "A reading corner for the town library - project proposal")
        XCTAssertEqual(name("Lantern review minutes.docx", "Minutes of the meeting", m), "Lantern review minutes", "a clear name stays")
    }
}
