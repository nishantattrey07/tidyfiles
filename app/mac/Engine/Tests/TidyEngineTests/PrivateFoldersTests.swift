import XCTest
import Foundation
@testable import TidyEngine

final class PrivateFoldersTests: XCTestCase {
    private var top = "", root = "", support = "", walls = PrivateFolders(), disk = Disk()
    private let fm = FileManager.default
    override func setUp() {
        top = realPath(NSTemporaryDirectory())! + "/tidy private \(UUID().uuidString.prefix(8))"; root = join(top, "Downloads"); support = join(top, "Support")
        for d in [root, join(root, "Bills/Old"), join(root, "Bills2"), support] { try! fm.createDirectory(atPath: d, withIntermediateDirectories: true) }
        put("Bills/plan.txt", "zebrawort"); put("Bills/Old/deep.txt", "zebrawort"); put("Bills2/open.txt", "open"); put("loose.txt", "loose")
        walls = PrivateFolders(); walls.load(support: support); disk = Disk(walls: walls)
    }
    override func tearDown() { try? fm.removeItem(atPath: top) }
    private func at(_ n: String) -> String { join(root, n) }
    private func put(_ n: String, _ t: String) { try! t.write(toFile: at(n), atomically: true, encoding: .utf8); try! fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -600)], ofItemAtPath: at(n)) }
    private func refused(_ what: String, _ fn: () throws -> Void, line: UInt = #line) { XCTAssertThrowsError(try fn(), what, line: line) { XCTAssertEqual($0 as? DiskError, PrivateFolders.error, what, line: line) } }
    private func step(_ a: String, _ b: String) -> Step { let s = try! Disk(walls: PrivateFolders()).stat(at(a))!; return Step(from: at(a), to: at(b), size: s.size, mtime: s.mtime, inode: s.inode) }

    func testOnlyTheFolderAndWhatIsInIt() throws {
        try walls.add(at("Bills"))
        for p in ["Bills", "Bills/plan.txt", "Bills/Old/deep.txt", "bILLS/x", "Bills/"] { XCTAssertTrue(walls.covers(at(p)), p) }
        for p in ["Bills2", "Bills2/open.txt", "Bill", "loose.txt", ""] { XCTAssertFalse(walls.covers(at(p)), p) }
        XCTAssertTrue(walls.holds(root)); XCTAssertFalse(walls.holds(at("Bills"))); XCTAssertFalse(walls.holds(at("Bills2")))
        try walls.add(at("Caf\u{e9}")); XCTAssertTrue(walls.covers(at("Cafe\u{301}/menu.txt")), "é written in two ways")
        XCTAssertTrue(walls.covers(String(at("Bills/x").dropFirst(root.hasPrefix("/private/") ? 8 : 0))), "the short name of the same place")
    }
    func testNoDoorIsOpen() throws {
        try walls.add(at("Bills")); let f = at("Bills/plan.txt"), o = at("loose.txt")
        refused("stat") { _ = try disk.stat(f) }; refused("list") { _ = try disk.list(at("Bills")) }; refused("list below") { _ = try disk.list(at("Bills/Old")) }
        refused("move out") { try disk.renameExclusive(f, at("a.txt")) }; refused("move in") { try disk.renameExclusive(o, at("Bills/a.txt")) }; refused("case") { try disk.renameSame(f, at("Bills/PLAN.txt")) }
        refused("link") { try disk.link(f, at("a.txt")) }; refused("drop") { try disk.dropName(f) }; refused("mkdir") { try disk.mkdir(at("Bills/New")) }; refused("write") { try disk.writeNew(at("Bills/n"), Data()) }
        refused("copy out") { try disk.copyNew(f, at("a.txt")) }; refused("copy in") { try disk.copyNew(o, at("Bills/a.txt")) }; refused("compare") { _ = try disk.sameBytes(o, f) }; refused("trash") { _ = try disk.trash(f) }
        XCTAssertThrowsError(try disk.trash(root)) { XCTAssertEqual($0 as? DiskError, PrivateFolders.insideError) }
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: at("Bills")).sorted(), ["Old", "plan.txt"])
    }
    func testANewNameOrALinkIsNoWayIn() throws {
        try walls.add(at("Bills")); try fm.createSymbolicLink(atPath: at("way"), withDestinationPath: at("Bills")); try fm.createSymbolicLink(atPath: at("deep"), withDestinationPath: at("Bills/Old"))
        refused("link") { _ = try disk.list(at("way")) }; refused("deep link") { _ = try disk.list(at("deep")) }; refused("into a link") { try disk.renameExclusive(at("loose.txt"), at("way/loose.txt")) }
        try fm.moveItem(atPath: at("Bills"), toPath: at("Secret"))
        refused("renamed") { _ = try disk.list(at("Secret")) }; refused("below") { _ = try disk.sameBytes(at("Secret/Old/deep.txt"), at("loose.txt")) }
        XCTAssertEqual(try scan(root, disk: disk).left.filter { $0.kind == "private" }.map(\.name), ["Secret"]); XCTAssertFalse(walk(root, disk: disk).contains { $0.path.contains("Secret") })
        XCTAssertTrue(walls.refresh()); XCTAssertEqual(walls.all.map(\.path), [at("Secret")]); XCTAssertTrue(walls.covers(at("Secret/plan.txt")))
        // Another folder with the old name: both stay private.
        try fm.createDirectory(atPath: at("Secret2"), withIntermediateDirectories: true); try fm.moveItem(atPath: at("Secret"), toPath: at("Third")); try fm.moveItem(atPath: at("Secret2"), toPath: at("Secret"))
        walls.refresh(); XCTAssertEqual(Set(walls.all.map(\.path)), [at("Secret"), at("Third")])
    }
    func testAFolderThatIsAwayStaysPrivate() throws {
        try walls.add(at("Bills")); try fm.createDirectory(atPath: join(top, ".Trash"), withIntermediateDirectories: true); try fm.moveItem(atPath: at("Bills"), toPath: join(top, ".Trash/Bills"))
        let again = PrivateFolders(); again.load(support: support); XCTAssertEqual(again.all.map(\.path), [at("Bills")]); XCTAssertTrue(again.covers(at("Bills/x"))); refused("in the Trash") { _ = try Disk(walls: again).list(join(top, ".Trash/Bills")) }
        try fm.createDirectory(atPath: at("Bills"), withIntermediateDirectories: true); again.refresh(); XCTAssertTrue(again.covers(at("Bills/x")), "a copy that came back is private too"); refused("both") { _ = try Disk(walls: again).list(at("Bills")) }
        try walls.add(at("Never")); walls.refresh(); XCTAssertTrue(walls.covers(at("Never/x")), "a folder that is not there yet")
    }
    func testListsAndWalksPassIt() throws {
        XCTAssertTrue(walk(root, disk: disk).contains { $0.name == "plan.txt" }); try walls.add(at("Bills"))
        XCTAssertEqual(Set(walk(root, disk: disk).map(\.name)), ["open.txt", "loose.txt"])
        let s = try scan(root, disk: disk); XCTAssertEqual(s.folders, ["Bills2"]); XCTAssertEqual(s.left.first { $0.name == "Bills" }?.kind, "private")
        XCTAssertNil(disk.find(inode: Disk(walls: PrivateFolders()).stat2(at("Bills/plan.txt")), under: root))
        var c = Card(FileInfo(path: at("Bills/plan.txt")), root: root); c.text = "zebrawort"; XCTAssertTrue(Shelf([c], walls: walls).all.isEmpty)
    }
    func testAFileThatWouldGoThereWaits() throws {
        try walls.add(at("Bills")); let c = Card(FileInfo(path: at("loose.txt")), root: root); var it = TrayItem(card: c, plan: c.suggest(Context()), folder: "bills", stem: "loose")
        for f in ["bills", "Bills/2026"] { it.folder = f; let s = settle([it], root: root, existing: [], disk: disk)[0]; XCTAssertTrue(s.barred && s.waits && !s.on, f); XCTAssertTrue(steps([s], root: root).isEmpty) }
        it.folder = "Bills2"; let s = settle([it], root: root, existing: [], disk: disk)[0]; XCTAssertFalse(s.barred); XCTAssertTrue(s.on)
    }
    func testUndoWaitsUntilTheFolderIsOpenAgain() throws {
        let m = Mover(disk: disk, support: support), out = try m.run(root: root, steps: [step("loose.txt", "Bills/loose.txt"), step("Bills2/open.txt", "Else/open.txt")]); XCTAssertEqual(out.results.map(\.state), ["done", "done"])
        try walls.add(at("Bills")); let a = m.undo(m.load(out.id)!); XCTAssertEqual(a.first { $0.i == 0 }?.why, PrivateFolders.reason); XCTAssertEqual(a.first { $0.i == 1 }?.state, "undone"); XCTAssertTrue(fm.fileExists(atPath: at("Bills/loose.txt")))
        try walls.remove(at("Bills")); XCTAssertEqual(m.undo(m.load(out.id)!).map(\.state), ["undone"]); XCTAssertTrue(fm.fileExists(atPath: at("loose.txt")))
    }
    func testAStopInTheMiddleIsSettledLater() throws {
        let m = Mover(disk: disk, support: support), id = "2026-01-02-3-ABCD", l = [step("loose.txt", "Bills/loose.txt"), step("Bills2/open.txt", "Else/open.txt")]
        let done = try m.run(root: root, steps: l, id: id); XCTAssertEqual(done.results.count, 2)
        // The journal as it is when the power goes: both steps started, nothing after.
        let j = String(decoding: fm.contents(atPath: m.file(id))!, as: UTF8.self).split(separator: "\n").filter { !$0.contains("\"t\":\"done\"") && !$0.contains("\"t\":\"end\"") }.joined(separator: "\n") + "\n"; try j.write(toFile: m.file(id), atomically: true, encoding: .utf8)
        try walls.add(at("Bills")); _ = m.recoverAll(); var r = m.load(id)!; XCTAssertEqual(r.ops.map(\.state), [.started, .done]); XCTAssertFalse(r.ended)
        try walls.remove(at("Bills")); _ = m.recoverAll(); r = m.load(id)!; XCTAssertEqual(r.ops.map(\.state), [.done, .done]); XCTAssertTrue(r.ended)
    }
    func testAWholeFolderAroundItStays() throws {
        try fm.createDirectory(atPath: at("app/node_modules/x"), withIntermediateDirectories: true); try walls.add(at("app/node_modules/x")); let s = try disk.stat(at("app/node_modules"))!
        let out = try Mover(disk: disk, support: support).run(root: root, steps: [Step(.trash, from: at("app/node_modules"), to: "", size: 0, mtime: 0, inode: s.inode, folder: true)])
        XCTAssertEqual(out.results.first?.why, PrivateFolders.inside); XCTAssertTrue(fm.fileExists(atPath: at("app/node_modules/x")))
    }
    func testCodeProjectsAndGitPassIt() throws {
        guard let find = GitReader.find() else { throw XCTSkip("no Git here") }
        for n in ["code/open", "code/secret", "code/outer/inside"] { try fm.createDirectory(atPath: at(n), withIntermediateDirectories: true) }
        for n in ["code/open", "code/secret", "code/outer"] { put("\(n)/package.json", "{}"); let p = Process(); p.executableURL = URL(fileURLWithPath: find); p.arguments = ["-C", at(n), "init", "-q"]; try p.run(); p.waitUntilExit() }
        try walls.add(at("code/secret")); try walls.add(at("code/outer/inside")); let git = GitReader(walls: walls)!
        XCTAssertNotNil(git.unsaved(at("code/open"))); XCTAssertNil(git.unsaved(at("code/secret"))); XCTAssertNil(git.unsaved(at("code/outer")), "Git reads all of it, with the private part")
        var l: [DevProject] = []; DevScan(git: git, disk: disk).projects(in: at("code")) { l.append($0) }; XCTAssertTrue(l.contains { $0.name == "open" }); XCTAssertFalse(l.contains { $0.path.contains("secret") || $0.path.contains("inside") })
        var seen = Set<UInt64>(); let w = DevScan(git: git, disk: disk).weigh(at("code/outer"), seen: &seen); XCTAssertGreaterThan(w.unreadable, 0, "never ready to move")
    }
    func testPathsAsPeoplePasteThem() throws {
        try fm.createDirectory(atPath: at("My (own) papers"), withIntermediateDirectories: true); let want = at("My (own) papers"), url = URL(fileURLWithPath: want).absoluteString
        for t in [want, " \(want)/ \n", "'\(want)'", "“\(want)”", "~/My (own) papers", want.replacingOccurrences(of: " ", with: "\\ ").replacingOccurrences(of: "(", with: "\\(").replacingOccurrences(of: ")", with: "\\)"), url, want.uppercased().replacingOccurrences(of: top.uppercased(), with: top)] { XCTAssertEqual(try walls.folder(from: t, home: root, support: support), want, t) }
        func why(_ t: String) -> PrivateFolders.Problem? { do { _ = try walls.folder(from: t, home: root, support: support); return nil } catch { return error as? PrivateFolders.Problem } }
        XCTAssertEqual(why("  "), .empty); XCTAssertEqual(why(at("Bils")), .missing); XCTAssertEqual(why("Bills"), .missing); XCTAssertEqual(why(at("loose.txt")), .file); XCTAssertEqual(why("/"), .tooBig); XCTAssertEqual(why("~"), .tooBig); XCTAssertEqual(why(top), .tooBig); XCTAssertEqual(why(support), .own)
        try walls.add(at("Bills")); XCTAssertEqual(why(at("Bills/Old")), .already(at("Bills")))
    }
    func testTheListIsKeptAndADamagedOneOpensNothing() throws {
        try walls.add(at("Bills")); let a = PrivateFolders(); a.load(support: support); XCTAssertEqual(a.all, walls.all); XCTAssertTrue(a.covers(at("Bills/x")))
        try "not a list".write(toFile: join(support, "private.json"), atomically: true, encoding: .utf8); a.load(support: support)
        XCTAssertTrue(a.unreadable); XCTAssertTrue(a.covers(at("loose.txt"))); XCTAssertFalse(a.covers(join(support, "runs/x"))); XCTAssertThrowsError(try a.add(at("Bills2")))
        try a.startAgain(); XCTAssertFalse(a.unreadable); XCTAssertFalse(a.covers(at("loose.txt"))); XCTAssertTrue(try fm.contentsOfDirectory(atPath: support).contains { $0.hasPrefix("private.json.unreadable") })
    }
    func testTheReadersNeverGetIt() async throws {
        try walls.add(at("Bills")); try fm.moveItem(atPath: at("Bills"), toPath: at("Else")); let asked = join(top, "asked")
        let pool = ReaderPool(URL(fileURLWithPath: "/bin/sh"), ["-c", "while read -r l; do echo \"$l\" >> '\(asked)'; echo '{}'; done"], walls: walls)
        await pool.read([FileInfo(path: at("Else/plan.txt")), FileInfo(path: at("Bills/plan.txt")), FileInfo(path: at("loose.txt"))]) { _, _ in }; await pool.rest()
        XCTAssertEqual(Set(try String(contentsOfFile: asked, encoding: .utf8).split(separator: "\n").map(String.init)), [at("loose.txt")]) // the stand-in gives no real answer, so it may be asked twice
    }
    func testItCostsLittle() throws {
        for i in 0..<5 { try walls.add(at("Private \(i)")) }; let l = (0..<40_000).map { at("Papers \($0 % 90)/Paper number \($0).pdf") }, t = ContinuousClock.now
        var n = 0; for p in l where walls.covers(p) { n += 1 }; let took = ContinuousClock.now - t; print("40,000 paths against 5 private folders: \(took)"); XCTAssertEqual(n, 0); XCTAssertLessThan(took, .seconds(2))
    }
}
private extension Disk { func stat2(_ p: String) -> UInt64 { ((try? stat(p)) ?? nil)?.inode ?? 1 } }
