import XCTest
import Foundation
@testable import TidyEngine

/// A disk that can be stopped at any moment, or made to fail.
final class TestDisk: Disk {
    struct Killed: Error {}
    var before: ((String, String, String) throws -> Void)?
    var calls: [String] = [], bin = ""
    override var trashFolder: String { bin }
    private func hook(_ what: String, _ a: String = "", _ b: String = "") throws { calls.append("\(what) \(a)"); try before?(what, a, b) }
    override func renameExclusive(_ f: String, _ t: String) throws { try hook("rename", f, t); try super.renameExclusive(f, t) }
    override func link(_ f: String, _ t: String) throws { try hook("link", f, t); try super.link(f, t) }
    override func dropName(_ p: String) throws { try hook("drop", p); try super.dropName(p) }
    override func mkdir(_ p: String) throws { try hook("mkdir", p); try super.mkdir(p) }
    override func append(_ p: String, _ d: Data) throws { try hook("append", p); try super.append(p, d) }
    override func writeNew(_ p: String, _ d: Data) throws { try hook("write", p); try super.writeNew(p, d) }
    override func copyNew(_ f: String, _ t: String) throws { try hook("copy", f, t); try super.copyNew(f, t) }
    override func trash(_ p: String) throws -> String {
        try hook("trash", p); let t = join(String(p.components(separatedBy: "/Down loads/")[0]), "Bin"); try mkdirAll(t); bin = t; let to = join(t, baseOf(p)); try super.renameExclusive(p, to); return to
    }
}

final class World {
    let home: String, root: String, support: String, disk = TestDisk()
    var mover: Mover { Mover(disk: disk, support: support) }
    init(_ files: [String: String], in base: String = NSTemporaryDirectory()) {
        home = join(base, "tidy test's “home” \(UUID().uuidString.prefix(8))"); root = join(home, "Down loads"); support = join(home, "Support")
        try! FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        for (n, c) in files { put(n, c) }
    }
    func put(_ n: String, _ c: String, age: Double = 40 * 86400) {
        let p = join(root, n); try! FileManager.default.createDirectory(atPath: dirOf(p), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: p, contents: Data(c.utf8)); try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - age).rounded(.down))], ofItemAtPath: p)
    }
    func text(_ n: String) -> String? { FileManager.default.contents(atPath: join(root, n)).map { String(decoding: $0, as: UTF8.self) } }
    func tree(_ from: String? = nil) -> [String: String] {
        var o: [String: String] = [:]; let top = from ?? root
        func go(_ d: String, _ rel: String) { for n in (try? disk.list(d)) ?? [] { let p = join(d, n); guard let s = try? disk.stat(p) else { continue }; if s.isDir { go(p, join(rel, n)) } else if !s.isLink { o[join(rel, n)] = String(decoding: FileManager.default.contents(atPath: p) ?? Data(), as: UTF8.self) } } }
        go(top, ""); return o
    }
    func step(_ from: String, _ to: String, _ act: Act = .move) -> Step { let s = try! disk.stat(join(root, from))!; return Step(act, from: join(root, from), to: act == .trash ? "" : join(root, to), size: s.size, mtime: s.mtime, inode: s.inode) }
    func again() -> Mover { Mover(disk: TestDisk(), support: support) } // a new start of the app
    deinit { try? FileManager.default.removeItem(atPath: home) }
}
private func contents(_ t: [String: String]) -> [String] { t.values.sorted() }

final class MoverTests: XCTestCase {
    func testWhenARunHappened() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Kolkata")!; let gb = Locale(identifier: "en_GB")
        func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date { c.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
        func said(_ d: Date, now: Date) -> String { Run(id: "a", root: "/r", kind: "sort", at: d.timeIntervalSince1970 * 1000, count: 1).when(now: now, calendar: c, locale: gb) }
        let now = at(2027, 1, 2, 0, 10)
        XCTAssertEqual(said(at(2027, 1, 2, 0, 5), now: now), "today 00:05"); XCTAssertEqual(said(at(2027, 1, 1, 23, 55), now: now), "yesterday 23:55", "ten minutes ago, but another day")
        XCTAssertEqual(said(at(2026, 12, 31, 14, 20), now: now), "31 Dec 2026 14:20"); XCTAssertEqual(said(at(2027, 1, 1, 9, 5), now: at(2027, 3, 1, 9, 0)), "1 Jan 09:05"); XCTAssertEqual(said(at(2027, 1, 3, 9, 5), now: now), "3 Jan 09:05", "a clock that was set back")
    }
    func testOneFolderOrMore() {
        func run(_ kind: String, _ from: [String]) -> Run { var r = Run(id: "a", root: "/work/one", kind: kind, at: 0, count: from.count); r.ops = from.enumerated().map { var o = Op(i: $0.offset, act: .trash, from: $0.element, to: "", size: 1, inode: 1); o.state = .done; return o }; return r }
        XCTAssertTrue(run("code", ["/work/one/app/build"]).inOneFolder); XCTAssertFalse(run("code", ["/work/one/app/build", "/work/one more/site/build"]).inOneFolder); XCTAssertTrue(run("camera", ["/card/IMG_1.jpg"]).inOneFolder)
    }
    let NASTY = ["it's $(touch pwned) `id`; rm -rf ~.pdf": "a", "रसीद दिसंबर.pdf": "b", "🧾 bill 🙂.png": "c", "-rf": "d", "no extension": "e", "two  spaces .txt": "f", "\"quoted\" & <b>.txt": "g", "a\\b.txt": "h", "*?[x].txt": "i"]

    func testDifficultNamesAndFullUndo() throws {
        let w = World(NASTY), before = w.tree()
        let steps = NASTY.keys.sorted().enumerated().map { w.step($1, "Docs/\($0) \($1)") }
        let r = try w.mover.run(root: w.root, steps: steps)
        XCTAssertTrue(r.results.allSatisfy { $0.state == "done" }, "\(r.results)")
        XCTAssertEqual(contents(w.tree()), contents(before)); XCTAssertEqual(w.tree().keys.filter { $0.hasPrefix("Docs/") }.count, 9)
        let u = w.mover.undo(w.mover.list()[0])
        XCTAssertTrue(u.allSatisfy { $0.state == "undone" }); XCTAssertEqual(w.tree(), before)
        XCTAssertNil(try w.disk.stat(join(w.root, "Docs")), "the folder it made is gone again")
    }
    func testNeverOverwrites() throws {
        let w = World(["a.txt": "mine", "b.txt": "mine too", "Docs/taken.txt": "precious"])
        let r = try w.mover.run(root: w.root, steps: [w.step("a.txt", "Docs/taken.txt")])
        XCTAssertEqual(r.results[0].state, "failed"); XCTAssertTrue(r.results[0].why!.contains("already there")); XCTAssertEqual(w.text("Docs/taken.txt"), "precious"); XCTAssertEqual(w.text("a.txt"), "mine")
        // The race: another program makes the file right between our check and our move.
        w.disk.before = { what, _, to in if what == "rename" { FileManager.default.createFile(atPath: to, contents: Data("raced".utf8)) } }
        let r2 = try w.mover.run(root: w.root, steps: [w.step("b.txt", "Docs/b.txt")])
        XCTAssertEqual(r2.results[0].state, "failed"); XCTAssertEqual(w.text("Docs/b.txt"), "raced"); XCTAssertEqual(w.text("b.txt"), "mine too")
        // The race, with a folder of that name.
        w.disk.before = { what, _, to in if what == "rename" { try? FileManager.default.createDirectory(atPath: to, withIntermediateDirectories: false) } }
        _ = try w.mover.run(root: w.root, steps: [w.step("b.txt", "Docs/c.txt")]); XCTAssertEqual(w.text("b.txt"), "mine too")
    }
    func testPlanIsSavedFirst() throws {
        let w = World(["a.txt": "1", "b.txt": "2"]); var log = ""
        w.disk.before = { what, _, _ in if what == "rename", log.isEmpty { log = String(decoding: FileManager.default.contents(atPath: w.mover.file("x1"))!, as: UTF8.self) } }
        _ = try w.mover.run(root: w.root, steps: [w.step("a.txt", "D/a.txt"), w.step("b.txt", "D/b.txt")], id: "x1")
        XCTAssertTrue(log.contains(#""t":"planned""#)); XCTAssertEqual(log.components(separatedBy: #""t":"plan""#).count, 3); XCTAssertTrue(log.contains(#""t":"start""#))
        // No undo record, no move.
        w.disk.before = { what, _, _ in if what == "write" { throw DiskError(ENOSPC) } }; let had = w.tree()
        XCTAssertThrowsError(try w.mover.run(root: w.root, steps: [w.step("D/a.txt", "E/a.txt")])); XCTAssertEqual(w.tree(), had)
    }
    /// Stops the app at every possible moment. With `old`, also on a disk that lacks the one-step rename.
    private func stopEverywhere(old: Bool) throws -> Int {
        let files = ["a.txt": "A", "b.txt": "B", "c.txt": "C", "d.txt": "D"]; var points = 0
        for stopAt in 1..<90 {
            let w = World(files), before = w.tree(); var n = 0, dead = false
            w.disk.before = { what, a, _ in
                if old, what == "rename" { throw DiskError(ENOTSUP) }
                if what == "write" { return }; if dead { throw TestDisk.Killed() }; n += 1; if n == stopAt { dead = true; throw TestDisk.Killed() }
            }
            _ = try? w.mover.run(root: w.root, steps: files.keys.sorted().map { w.step($0, "Box/new \($0)") })
            if !dead { break }; points += 1
            XCTAssertEqual(Set(contents(w.tree())), Set(contents(before)), "stop \(stopAt): every content still exists")
            let m = w.again(); if old { (m.disk as! TestDisk).before = { what, _, _ in if what == "rename" { throw DiskError(ENOTSUP) } } }
            _ = m.recoverAll(); XCTAssertEqual(contents(w.tree()), contents(before), "stop \(stopAt): no file has two names")
            guard let j = m.list().first else { XCTAssertEqual(w.tree(), before); continue } // stopped before anything was written
            XCTAssertTrue(j.ops.allSatisfy { [.done, .failed, .planned].contains($0.state) })
            XCTAssertTrue(m.undo(j).allSatisfy { $0.state == "undone" }); XCTAssertEqual(w.tree(), before, "stop \(stopAt): undo restores all names")
        }
        return points
    }
    func testStopAtEveryPoint() throws { XCTAssertGreaterThan(try stopEverywhere(old: false), 12) }
    func testStopAtEveryPointOnAnOlderDisk() throws { XCTAssertGreaterThan(try stopEverywhere(old: true), 15) }
    func testPowerCutThatLosesJournalLines() throws {
        let files = ["a.txt": "A", "b.txt": "B", "c.txt": "C"]
        for lose in 1..<9 {
            let w = World(files.merging(["Box/c.txt": "somebody else"]) { a, _ in a }), before = w.tree()
            let r = try w.mover.run(root: w.root, steps: files.keys.sorted().map { w.step($0, "Box/\($0)") })
            let f = w.mover.file(r.id), l = String(decoding: FileManager.default.contents(atPath: f)!, as: UTF8.self).split(separator: "\n")
            try (l.prefix(max(5, l.count - lose)).joined(separator: "\n") + "\n").write(toFile: f, atomically: true, encoding: .utf8)
            let m = w.again(); _ = m.recoverAll(); m.undo(m.list()[0]); XCTAssertEqual(w.tree(), before, "lost \(lose)")
        }
    }
    func testStopAtEveryPointOfAnUndo() throws {
        let files = ["a.txt": "A", "b.txt": "B", "c.txt": "C"]
        for stopAt in 1..<60 {
            let w = World(files), before = w.tree(); _ = try w.mover.run(root: w.root, steps: files.keys.sorted().map { w.step($0, "Box/\($0)") })
            var n = 0, dead = false; let m = w.again(); (m.disk as! TestDisk).before = { _, _, _ in if dead { throw TestDisk.Killed() }; n += 1; if n == stopAt { dead = true; throw TestDisk.Killed() } }
            m.undo(m.list()[0]); if !dead { break }
            let m2 = w.again(); _ = m2.recoverAll(); XCTAssertEqual(contents(w.tree()), contents(before)); m2.undo(m2.list()[0]); XCTAssertEqual(w.tree(), before)
        }
    }
    func testChangedFilesAndLinksOut() throws {
        let w = World(["a.txt": "1", "b.txt": "2"]), steps = [w.step("a.txt", "D/a.txt"), w.step("b.txt", "Out/b.txt")]
        try "changed".write(toFile: join(w.root, "a.txt"), atomically: false, encoding: .utf8)
        let out = join(w.home, "outside"); try w.disk.mkdirAll(out); try FileManager.default.createSymbolicLink(atPath: join(w.root, "Out"), withDestinationPath: out)
        let r = try w.mover.run(root: w.root, steps: steps)
        XCTAssertTrue(r.results[0].why!.contains("changed after")); XCTAssertTrue(r.results[1].why!.contains("link")); XCTAssertEqual(try w.disk.list(out), [])
        var evil = w.step("b.txt", "x"); evil.to = join(w.home, "evil.txt"); XCTAssertEqual(try w.mover.run(root: w.root, steps: [evil]).results[0].state, "failed")
        evil.to = join(w.root, "../evil.txt"); XCTAssertEqual(try w.mover.run(root: w.root, steps: [evil]).results[0].state, "failed"); XCTAssertNil(try w.disk.stat(join(w.home, "evil.txt")))
    }
    func testUndoCases() throws {
        let w = World(["a.txt": "A", "b.txt": "B", "c.txt": "C"])
        _ = try w.mover.run(root: w.root, steps: ["a", "b", "c"].map { w.step("\($0).txt", "D/\($0).txt") })
        w.put("a.txt", "newer"); try w.disk.mkdirAll(join(w.root, "Mine")); try FileManager.default.moveItem(atPath: join(w.root, "D/b.txt"), toPath: join(w.root, "Mine/b2.txt"))
        XCTAssertEqual(w.mover.undo(w.mover.list()[0], only: [2]).count, 1); XCTAssertEqual(w.text("c.txt"), "C")
        let r = w.mover.undo(w.mover.list()[0])
        XCTAssertEqual(r.first { $0.i == 0 }?.renamed, "a (back 2).txt"); XCTAssertTrue(r.first { $0.i == 1 }!.why!.contains("You moved it since, to Mine/b2.txt"))
        XCTAssertEqual(w.text("a.txt"), "newer"); XCTAssertEqual(w.text("a (back 2).txt"), "A")
    }
    func testTrashIsUndone() throws {
        let w = World(["old.dmg": "x", "keep.txt": "k"]), before = w.tree()
        let r = try w.mover.run(root: w.root, steps: [w.step("old.dmg", "", .trash)], kind: "clean"); XCTAssertEqual(r.results[0].state, "done"); XCTAssertNil(w.text("old.dmg"))
        XCTAssertEqual(w.mover.undo(w.mover.list()[0])[0].state, "undone"); XCTAssertEqual(w.tree(), before)
    }
    func testAnotherDiskKeepsTheOriginal() throws {
        guard FileManager.default.fileExists(atPath: "/dev/shm") else { throw XCTSkip("needs a second disk") }
        let w = World(["big.bin": String(repeating: "x", count: 300_000)]), other = "/dev/shm/tidy-\(UUID().uuidString)"; try w.disk.mkdirAll(other); defer { try? FileManager.default.removeItem(atPath: other) }
        let kept = try w.mover.safeMove(join(w.root, "big.bin"), join(other, "big.bin"))
        XCTAssertEqual(FileManager.default.contents(atPath: join(other, "big.bin"))?.count, 300_000); XCTAssertNotNil(try w.disk.stat(kept!)); XCTAssertEqual(try w.disk.list(other), ["big.bin"])
    }
    func testOneFailureDoesNotStopTheRest() throws {
        let w = World(["a.txt": "A", "b.txt": "B"]); w.disk.before = { what, a, _ in if what == "rename", a.hasSuffix("a.txt") { throw DiskError(EPERM) } }
        let r = try w.mover.run(root: w.root, steps: [w.step("a.txt", "D/a.txt"), w.step("b.txt", "D/b.txt")])
        XCTAssertTrue(r.results[0].why!.contains("locked")); XCTAssertEqual(r.results[1].state, "done")
    }
    func testCapitalsOnly() throws { let w = World(["a.txt": "A"]); _ = try w.mover.run(root: w.root, steps: [w.step("a.txt", "A.txt")]); XCTAssertEqual(w.text("A.txt"), "A"); w.mover.undo(w.mover.list()[0]); XCTAssertEqual(try w.disk.list(w.root), ["a.txt"]) }
    func testRandomRuns() throws {
        var g = SystemRandomNumberGenerator()
        for round in 0..<12 {
            var f: [String: String] = [:]; for i in 0..<12 { f["f\(i) \("xyz".randomElement(using: &g)!).txt"] = "\(round)-\(i)" }
            let w = World(f), before = w.tree()
            for k in 0..<3 { let loose = try w.disk.list(w.root).filter { $0.hasSuffix(".txt") }.prefix(5); _ = try w.mover.run(root: w.root, steps: loose.map { w.step($0, "D\(Int.random(in: 0..<3))/n\(Int.random(in: 0..<6)).txt") }, id: "r\(k)"); usleep(2000) }
            XCTAssertEqual(contents(w.tree()), contents(before)); for j in w.mover.list() { w.mover.undo(j) }; XCTAssertEqual(w.tree(), before)
        }
    }
    func testHalfWrittenLastLine() {
        let lines = [#"{"t":"run","id":"a","root":"/r","at":1,"count":1}"#, #"{"t":"plan","i":0,"from":"/r/a","to":"/r/b"}"#, #"{"t":"start","i":0}"#, #"{"t":"do"#]
        let j = Mover.read(Data(lines.joined(separator: "\n").utf8))
        XCTAssertEqual(j?.ops[0].state, .started)
    }
    func testLearnsFromMovesInFinder() throws {
        let w = World(["a.pdf": "A"]); var s = w.step("a.pdf", "Finance/a.pdf"); s.note = Note(kind: "bill", sender: "Airtel"); _ = try w.mover.run(root: w.root, steps: [s])
        try w.disk.mkdirAll(join(w.root, "Bills")); try FileManager.default.moveItem(atPath: join(w.root, "Finance/a.pdf"), toPath: join(w.root, "Bills/a.pdf"))
        let m = w.mover.manualMoves(w.mover.list()); XCTAssertEqual(m.count, 1); XCTAssertEqual(m[0].taught.folder, "Bills"); w.mover.markSeen(m[0].run, m[0].i); XCTAssertEqual(w.mover.manualMoves(w.mover.list()).count, 0)
    }

    // MARK: Scan and plan

    func testScanLeavesAloneWhatItMust() throws {
        let w = World(["ok.pdf": "1", ".hidden": "1", "half.zip.crdownload": "1", "half.zip": "1", "id_rsa.pem": "k", "server.key": "k", "My App.app/Contents/x": "1", "proj/.git/HEAD": "1", "proj/a.js": "1", "rust/Cargo.toml": "1", "plain/a.txt": "1", "Safari.download/x": "1"])
        try FileManager.default.createSymbolicLink(atPath: join(w.root, "link.pdf"), withDestinationPath: join(w.root, "ok.pdf")); w.put("fresh.pdf", "saving", age: 0)
        let s = try scan(w.root, disk: w.disk); XCTAssertEqual(s.files.map(\.name), ["ok.pdf"])
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: s.left.map { ($0.name, $0.kind) }), [".hidden": "hidden", "half.zip.crdownload": "partial", "half.zip": "partial", "id_rsa.pem": "secret", "server.key": "secret", "My App.app": "app", "proj": "project", "rust": "project", "plain": "folder", "Safari.download": "bundle", "link.pdf": "link", "fresh.pdf": "partial"])
        XCTAssertEqual(Set(walk(w.root, disk: w.disk).map(\.folder)), ["", "plain"])
        let code = World(["package.json": "{}", "a.txt": "1"]); XCTAssertTrue(try scan(code.root, disk: code.disk).refused!.contains("code project"))
    }
    func testBadRoots() {
        let h = "/Users/n"
        for p in ["/", h, "\(h)/Library", "\(h)/Library/Mail", "/System/x", "/Applications", "\(h)/Library/Mobile Documents/com~apple~Pages", "\(h)/Library/CloudStorage/GoogleDrive", "\(h)/x.app", "\(h)/Downloads/Set aside"] { XCTAssertNotNil(badRoot(p, home: h), p) }
        for p in ["\(h)/Downloads", "\(h)/Desktop", "\(h)/tidyfiles-build/test", "/Volumes/USB/stuff", "\(h)/Library/Mobile Documents/com~apple~CloudDocs/Downloads"] { XCTAssertNil(badRoot(p, home: h), p) }
    }
    func testNoTwoFilesGetOneName() {
        let r = settleNames([NameWish(file: "x.PDF", folder: "A", stem: "Café"), NameWish(file: "y.pdf", folder: "a", stem: "cafe\u{301}"), NameWish(file: "z.pdf", folder: "A", stem: "old"), NameWish(file: "keep.txt", folder: "", stem: "keep")], taken: ["a": ["OLD.pdf"], "": ["keep.txt"]])
        XCTAssertEqual(r.map(\.name), ["Café.PDF", "cafe\u{301} 2.pdf", "old 2.pdf", "keep.txt"]); XCTAssertTrue(r[3].still)
        let long = String(repeating: "हि", count: 41); XCTAssertLessThanOrEqual(settleNames([NameWish(file: "a.pdf", folder: "", stem: long), NameWish(file: "b.pdf", folder: "", stem: long)], taken: [:])[1].name.utf8.count, 255)
    }
    func testCameraCard() throws {
        let card = World(["DCIM/100/IMG_1.JPG": "one", "DCIM/100/IMG_2.JPG": "two", "DCIM/101/IMG_1.JPG": "three", "notes.txt": "x"]), w = World([:]), before = card.tree()
        let p = cameraPlan(volume: card.root, to: w.root, disk: w.disk)!; XCTAssertEqual(p.steps.count, 3)
        XCTAssertTrue(try w.mover.run(root: w.root, steps: p.steps, kind: "camera").results.allSatisfy { $0.state == "done" }); XCTAssertEqual(contents(w.tree()), ["one", "three", "two"]); XCTAssertEqual(card.tree(), before, "the card is only read")
        let q = cameraPlan(volume: card.root, to: w.root, disk: w.disk)!; XCTAssertEqual(q.steps.count, 0); XCTAssertEqual(q.already, 3)
        w.mover.undo(w.mover.list()[0]); XCTAssertEqual(w.tree(), [:]); XCTAssertEqual(card.tree(), before); XCTAssertNil(cameraPlan(volume: w.root, to: w.root))
    }
}
