import XCTest
import Foundation
@testable import TidyEngine

/// Sample projects in a temporary folder, with real Git.
final class Bench {
    let top: String, root: String, support: String, disk = TestDisk(), git = GitReader()!; var running: [(name: String, folder: String)] = []
    init() { top = realPath(NSTemporaryDirectory())! + "/tidy bench’s \(UUID().uuidString.prefix(8))"; root = top + "/Down loads"; support = top + "/Support"; try! Disk().mkdirAll(root) }
    deinit { try? FileManager.default.removeItem(atPath: top) }
    lazy var scan = DevScan(git: git, disk: disk, programs: { [unowned self] in running })
    lazy var trees = Worktrees(git: git, scan: scan)
    var mover: Mover { Mover(disk: disk, support: support) }
    func at(_ p: String) -> String { join(root, p) }
    func put(_ p: String, _ s: String = "x") { try! Disk().mkdirAll(dirOf(at(p))); FileManager.default.createFile(atPath: at(p), contents: Data(s.utf8)) }
    @discardableResult func sh(_ dir: String, _ args: String...) -> String {
        let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: git.path); p.arguments = ["-C", at(dir), "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "init.defaultBranch=main", "-c", "protocol.file.allow=always"] + args; p.standardOutput = o; p.standardError = FileHandle.nullDevice
        try! p.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return String(decoding: d, as: UTF8.self)
    }
    /// A committed project. `ignore` goes in .gitignore.
    func repo(_ name: String, ignore: [String] = [], _ files: [String: String] = [:]) { put("\(name)/readme.md"); if !ignore.isEmpty { put("\(name)/.gitignore", ignore.joined(separator: "\n") + "\n") }; for (n, s) in files { put("\(name)/\(n)", s) }; sh(name, "init", "-q"); sh(name, "add", "-A"); sh(name, "commit", "-qm", "first") }
    /// A remote that has everything, so nothing counts as "only here".
    func push(_ name: String) { sh("", "init", "-q", "--bare", "\(name).remote.git"); try! FileManager.default.moveItem(atPath: at("\(name).remote.git"), toPath: top + "/\(name).git"); sh(name, "remote", "add", "origin", top + "/\(name).git"); sh(name, "push", "-q", "origin", "--all"); sh(name, "fetch", "-q", "origin") }
    func read() -> [String: DevProject] { var o: [String: DevProject] = [:]; scan.projects(in: root) { o[String($0.path.dropFirst(root.count + 1))] = $0 }; return o }
    func folder(_ project: String, _ name: String) -> DevFolder? { read()[project]?.folders.first { $0.name == name } }
    func step(_ f: DevFolder) -> Step { Step(.trash, from: f.path, to: "", size: f.own, mtime: 0, inode: f.inode, folder: true) }
    func tree(_ from: String) -> [String: String] { var o: [String: String] = [:]; scan.walk(from) { p, s, d in o[String(p.dropFirst(from.count))] = d ? "/" : s!.isLink ? "->" : String(decoding: FileManager.default.contents(atPath: p) ?? Data(), as: UTF8.self); return true }; return o }
    func worktrees(_ repo: String) -> [String: DevTree] { Dictionary(uniqueKeysWithValues: trees.trees(of: at(repo), roots: [root]).trees.map { ($0.name, $0) }) }
}
private func codes(_ r: [DevReason]?) -> [String] { (r ?? []).map(\.code) }
private func real(_ glob: String) -> String { glob.replacingOccurrences(of: "*", with: "sample") }

final class ProjectsTests: XCTestCase {
    // MARK: The list of folders

    /// Every row finds a sample, and does not find one without its proof.
    func testEveryRuleNeedsItsProof() {
        let b = Bench(); func name(_ r: DevRule) -> String { r.folder.isEmpty ? "out-of-source" : r.folder }
        for (k, r) in DevRules.all.enumerated() {
            func make(_ what: String, beside: Bool, inside: Bool) {
                var files: [String: String] = [:]; let p = "\(k)-\(what)"
                if beside { if let m = r.beside.first(where: { $0.contains(".") }) ?? r.beside.first { files[real(m)] = "x" }; for m in r.besideAll { files["\(m)/keep.txt"] = "x" } }
                if let l = r.locks.first(where: { !any(r.beside, $0) }) { files[real(l)] = "x" }
                b.repo(p, ignore: ["/\(name(r))/"], files); b.put("\(p)/\(name(r))/thing.txt"); if inside, let i = r.inside.first { b.put("\(p)/\(name(r))/\(real(i))\(i.contains(".") ? "" : "/x")") }
            }
            make("yes", beside: true, inside: true); if !r.beside.isEmpty || !r.besideAll.isEmpty { make("no-marker", beside: false, inside: true) }; if !r.inside.isEmpty { make("no-proof", beside: true, inside: false) }
        }
        let all = b.read()
        for (k, r) in DevRules.all.enumerated() {
            let f = all["\(k)-yes"]?.folders.first { $0.name == name(r) }
            XCTAssertEqual(f?.rule.id, r.id, "row \(k)"); XCTAssertEqual(f?.state, r.caution == nil ? .ready : .check, "\(r.id): \(f?.reasons ?? [])"); XCTAssertFalse(f?.rebuild.isEmpty ?? true); XCTAssertFalse(f?.rebuild.contains("{") ?? true)
            for w in ["no-marker", "no-proof"] { XCTAssertNotEqual(all["\(k)-\(w)"]?.folders.first?.rule.id, r.id, w) }
            XCTAssertTrue(r.source.hasPrefix("https://"), r.id); XCTAssertFalse(r.lose.isEmpty, r.id)
        }
        XCTAssertEqual(DevRules.byID.count, DevRules.all.count)
    }
    /// The document and the table say the same.
    func testTheDocumentListsEveryRule() throws {
        var d = URL(fileURLWithPath: #filePath); for _ in 0..<6 { d.deleteLastPathComponent() }
        let t = try String(contentsOf: d.appendingPathComponent("docs/designs/developer-cleanup-folders.md"), encoding: .utf8)
        for r in DevCaches.all { XCTAssertTrue(t.contains("| \(r.tool) | `~/\(r.paths[0])`"), r.id); XCTAssertTrue(t.contains(r.source), r.id) }
        for r in DevRules.all { XCTAssertTrue(t.contains(r.source), r.id); XCTAssertTrue(r.folder.isEmpty || t.contains("| `\(r.folder)` | \(r.tool) |"), r.id) }
    }
    func testNotOffered() {
        let b = Bench(); b.repo("app", ignore: [".vercel", ".terraform", ".wrangler", ".expo", "coverage", "zig-out", ".idea"], ["package.json": "{}", "package-lock.json": "{}", "main.tf": "", "build.zig": ""])
        for p in [".vercel/project.json", ".vercel/.env.production.local", ".terraform/environment", ".wrangler/state/v3/d1/x.sqlite", ".expo/settings.json", "coverage/x", "zig-out/bin/x", ".idea/x"] { b.put("app/\(p)") }
        XCTAssertEqual(b.read()["app"]?.folders.map(\.name), [])
        b.put("app/.vercel/output/config.json"); XCTAssertEqual(b.read()["app"]?.folders.map(\.name), [".vercel/output"])
    }

    // MARK: Labels

    func testFolderLabels() {
        let r = DevRules.byID["next.build"]!
        func t(_ want: DevState, _ code: String?, _ set: (inout FolderFacts) -> Void, line: UInt = #line) { var f = FolderFacts(rule: r); set(&f); let (s, l) = DevScan.label(f); XCTAssertEqual(s, want, line: line); XCTAssertEqual(l.first?.code, code, line: line) }
        t(.ready, nil) { _ in }
        t(.keep, "link") { $0.isLink = true }; t(.keep, "tracked") { $0.tracked = true }; t(.keep, "key") { $0.keys = ["a.pem"] }; t(.keep, "yours") { $0.yours = ["a.tfstate"] }; t(.keep, "repo") { $0.clones = ["x"] }; t(.keep, "repo") { $0.unsavedClones = ["x"] }
        t(.keep, "cloud") { $0.cloudOnly = true }; t(.keep, "unread") { $0.unreadable = true }; t(.keep, "git") { $0.tracked = nil }; t(.keep, "git") { $0.ignored = nil }
        t(.check, "shown") { $0.ignored = false }; t(.check, "nogit") { $0.hasGit = false; $0.tracked = nil; $0.ignored = nil }; t(.check, "nolock") { $0.lockFound = false }; t(.check, "program") { $0.programs = ["node"] }; t(.check, "data") { $0.data = ["a.db"] }; t(.check, "rule") { $0.cautious = true }
    }
    func testRealFoldersGetTheRightLabel() {
        let b = Bench(); let js = ["package.json": "{}", "package-lock.json": "{}"]
        b.repo("ok", ignore: ["node_modules"], js); b.put("ok/node_modules/a/test/key.pem"); b.put("ok/node_modules/a/x.db")
        b.repo("nolock", ignore: ["node_modules"], ["package.json": "{}"]); b.put("nolock/node_modules/a/i.js")
        b.repo("shown", js); b.put("shown/node_modules/a/i.js")
        b.repo("committed", ignore: [], ["package.json": "{}", "vite.config.js": "", "dist/index.html": "mine"]); b.put("committed/.gitignore", "dist\n")
        b.put("plain/package.json"); b.put("plain/package-lock.json"); b.put("plain/node_modules/a/i.js")
        b.repo("chain", ignore: ["target"], ["Cargo.toml": ""]); b.put("chain/target/CACHEDIR.TAG"); b.put("chain/target/deploy/my-program-keypair.json"); b.put("chain/target/debug/build/openssl/out/test.pem")
        b.repo("rust", ignore: ["target"], ["Cargo.toml": ""]); b.put("rust/target/CACHEDIR.TAG"); b.put("rust/target/debug/build/openssl/out/test.pem")
        b.repo("net", ignore: ["bin"], ["a.csproj": ""]); b.put("net/bin/Debug/app.db")
        b.repo("godot", ignore: [".godot"], ["project.godot": ""]); b.put("godot/.godot/export_credentials.cfg")
        b.repo("tg", ignore: [".terragrunt-cache"], ["terragrunt.hcl": ""]); b.put("tg/.terragrunt-cache/a/.terraform/terraform.tfstate")
        b.repo("tg2", ignore: [".terragrunt-cache"], ["terragrunt.hcl": ""]); b.put("tg2/.terragrunt-cache/a/errored.tfstate")
        b.repo("droid", ignore: ["build"], ["build.gradle": ""]); b.put("droid/build/outputs/mapping/release/mapping.txt")
        b.repo("lib", ignore: ["dist"], ["package.json": "{}", "vite.config.ts": ""]); b.put("lib/dist/App-1.0.dmg"); b.put("lib/dist/index.html")
        b.repo("py", ["requirements.txt": "x"]); b.put("py/.venv/pyvenv.cfg"); b.put("py/.venv/.gitignore", "# Created by venv\n*\n")
        b.repo("inner", ignore: ["node_modules"], js); b.put("inner/node_modules/mine/a.js"); b.sh("inner/node_modules/mine", "init", "-q")
        let all = b.read(); func f(_ p: String) -> DevFolder? { all[p]?.folders.first }
        for (p, s, c) in [("ok", DevState.ready, nil), ("nolock", .check, "nolock"), ("shown", .check, "shown"), ("committed", .keep, "tracked"), ("plain", .check, "nogit"), ("chain", .keep, "key"), ("rust", .ready, nil), ("net", .check, "data"), ("godot", .keep, "yours"), ("tg", .ready, nil), ("tg2", .keep, "yours"), ("droid", .check, "rule"), ("lib", .check, "rule"), ("py", .ready, nil), ("inner", .keep, "repo")] as [(String, DevState, String?)] {
            XCTAssertEqual(f(p)?.state, s, "\(p) \(f(p)?.reasons ?? [])"); XCTAssertEqual(f(p)?.reasons.first?.code, c, p)
        }
        XCTAssertEqual(f("lib")?.rule.id, "node.dist"); XCTAssertEqual(f("py")?.rebuild, "python3 -m venv .venv && .venv/bin/pip install -r requirements.txt"); XCTAssertEqual(f("nolock")?.rebuild, "npm install")
        b.running = [("node", b.at("ok/src")), ("zsh", b.at("rust"))]; XCTAssertEqual(codes(b.folder("ok", "node_modules")?.reasons), ["program"]); XCTAssertEqual(b.folder("rust", "target")?.state, .ready)
    }
    /// A fix that was committed inside a dependency's own clone is nowhere else.
    func testClonesThatAToolMadeAreAskedToo() {
        let b = Bench(); b.repo("dep"); b.push("dep"); b.repo("app", ignore: ["deps"], ["mix.exs": "", "mix.lock": ""]); try! Disk().mkdirAll(b.at("app/deps")); b.sh("app/deps", "clone", "-q", b.top + "/dep.git", "dep")
        XCTAssertEqual(b.folder("app", "deps")?.state, .ready); b.put("app/deps/dep/fix.ex"); XCTAssertEqual(codes(b.folder("app", "deps")?.reasons), ["repo"])
        b.sh("app/deps/dep", "add", "-A"); b.sh("app/deps/dep", "commit", "-qm", "fix"); XCTAssertEqual(codes(b.folder("app", "deps")?.reasons), ["repo"])
        b.sh("app/deps/dep", "reset", "-q", "--hard", "origin/main"); XCTAssertEqual(b.folder("app", "deps")?.state, .ready); b.put("app/deps/dep/readme.md", "edit"); b.sh("app/deps/dep", "stash", "-q"); XCTAssertEqual(codes(b.folder("app", "deps")?.reasons), ["repo"])
    }
    func testAChosenFolderInsideARepository() {
        let b = Bench(); b.repo("mono", ignore: ["node_modules"], ["apps/web/package.json": "{}", "apps/web/package-lock.json": "{}", "apps/web/vite.config.js": "", "apps/web/dist/index.html": "mine"]); b.put("mono/apps/web/node_modules/a/i.js"); var p: [DevProject] = []
        b.scan.projects(in: b.at("mono/apps")) { p.append($0) }; let w = p.first { $0.name == "web" }!; XCTAssertEqual(codes(w.folders.first { $0.name == "dist" }?.reasons), ["tracked"]); XCTAssertEqual(w.folders.first { $0.name == "node_modules" }?.state, .ready); XCTAssertNil(b.scan.check(w.folders.first { $0.name == "node_modules" }!, in: w))
    }
    /// The Mac's disk does not tell Dist from dist, and Git's list does.
    func testCapitalsAndAccentsInGitsList() {
        let b = Bench(); b.repo("app", ["package.json": "{}", "Dist/index.html": "mine", "caf\u{e9}/a": "x"]); XCTAssertEqual(b.git.tracked(b.at("app"), ["dist", "cafe\u{301}", "other"]).map(\.count), 1 + (b.git.tracked(b.at("app"), ["cafe\u{301}"])?.count ?? 0)); XCTAssertTrue(b.git.tracked(b.at("app"), ["dist"])!.contains("dist"))
    }
    func testWithoutGitNothingIsReady() {
        let b = Bench(); b.repo("app", ignore: ["node_modules"], ["package.json": "{}", "package-lock.json": "{}"]); b.put("app/node_modules/a/i.js"); var p: DevProject?
        DevScan(git: nil).projects(in: b.root) { if $0.name == "app" { p = $0 } }; XCTAssertEqual(p?.folders.first?.state, .keep); XCTAssertEqual(codes(p?.folders.first?.reasons), ["git"])
        b.put("slow", "#!/bin/sh\nsleep 30\n"); chmod(b.at("slow"), 0o755); let g = GitReader(path: b.at("slow"))!; g.limit = 0.3; let t = Date(); XCTAssertNil(g.tracked(b.at("app"), ["node_modules"])); XCTAssertNil(g.changed(b.at("app"))); XCTAssertLessThan(Date().timeIntervalSince(t), 5)
    }

    // MARK: Sizes

    func testEveryByteCountsOnce() {
        let b = Bench(), big = String(repeating: "a", count: 50_000)
        b.repo("app", ignore: ["node_modules", ".next", ".vercel", "vendor"], ["package.json": "{}", "package-lock.json": "{}", "Gemfile": "", "src/a.ts": big, "b.py": big, "photo.png": big, "Dockerfile": "x"])
        for p in ["node_modules/a/i.js", ".next/cache/x", ".vercel/output/config.json", ".vercel/project.json", ".hidden/x", "vendor/bundle/ruby/x.rb", "vendor/own.rb"] { b.put("app/\(p)", big) }
        b.repo("app/tools/inner", ["main.go": big]); b.put("notes/a.txt", big); b.put("loose.txt", big); b.put("My.app/Contents/x", big); b.put("app/node_modules/b/i.js", big)
        try! FileManager.default.linkItem(atPath: b.at("app/node_modules/a/i.js"), toPath: b.at("app/node_modules/b/same.js")); try! FileManager.default.linkItem(atPath: b.at("app/node_modules/a/i.js"), toPath: b.top + "/store.js")
        try! FileManager.default.createSymbolicLink(atPath: b.at("app/link"), withDestinationPath: "/usr")
        b.sh("app", "worktree", "add", "-q", ".trees/one", "-b", "one"); b.sh("app", "worktree", "add", "-q", "deep/er/two", "-b", "two")
        let all = b.read(); var sum: Int64 = 0, seen = Set<UInt64>(); b.scan.walk(b.root) { p, s, _ in if p != b.root, s!.links == 1 || s!.isDir || seen.insert(s!.inode).inserted { sum += s!.blocks * 512 }; return true }
        let got = all.values.reduce(0) { $0 + $1.total }, tops = all.keys.filter { !$0.isEmpty }.reduce(Int64(0)) { $0 + (try! b.disk.stat(b.at($1))!.blocks * 512) }
        XCTAssertEqual(Set(all.keys), ["", "app", "app/tools/inner", "app/.trees/one", "app/deep/er/two"]); XCTAssertLessThanOrEqual(abs(sum - got), tops + 8192, "\(sum) \(got)")
        let app = all["app"]!; XCTAssertEqual(Set(app.folders.map(\.name)), ["node_modules", ".next", ".vercel/output", "vendor/bundle"]); XCTAssertEqual(all["app/.trees/one"]?.worktreeOf, b.at("app")); XCTAssertGreaterThan(app.own["Python"] ?? 0, 49_000); XCTAssertGreaterThan(app.history, 0); XCTAssertTrue(all[""]!.loose)
        let n = app.folders.first { $0.name == "node_modules" }!; XCTAssertGreaterThan(n.shared, 49_000, "the store has the file too"); XCTAssertGreaterThan(n.own, 49_000); XCTAssertLessThan(n.own, 90_000)
    }
    func testRefusedRoots() {
        let h = "/Users/me"; for p in ["/", "/Users", h, "/Volumes", "/opt/homebrew", "/Applications", h + "/Library", h + "/Library/Caches", h + "/Library/Mobile Documents/com~apple~CloudDocs/code", h + "/code/app"] { XCTAssertNotNil(DevScan.refuse(p, roots: [h + "/code"], home: h), p) }
        XCTAssertNil(DevScan.refuse(h + "/work", roots: [h + "/code"], home: h)); XCTAssertNil(DevScan.refuse("/Volumes/Disk/code", roots: [], home: h))
    }
    func testStrangeNamesAndLinks() {
        let b = Bench(); b.repo("it's *a* “tést” [x]", ignore: ["node_modules"], ["package.json": "{}", "yarn.lock": ""]); b.put("it's *a* “tést” [x]/node_modules/a/i.js"); b.repo("real", ignore: ["node_modules"], ["package.json": "{}", "yarn.lock": ""])
        try! Disk().mkdirAll(b.top + "/elsewhere"); FileManager.default.createFile(atPath: b.top + "/elsewhere/mine", contents: Data("x".utf8)); try! FileManager.default.createSymbolicLink(atPath: b.at("real/node_modules"), withDestinationPath: b.top + "/elsewhere")
        let all = b.read(); XCTAssertEqual(all["it's *a* “tést” [x]"]?.folders.first?.state, .ready, "\(all.mapValues(\.folders))"); XCTAssertEqual(codes(all["real"]?.folders.first?.reasons), ["link"])
    }
    /// Reading leaves no trace in a repository.
    func testReadingChangesNothing() {
        let b = Bench(); b.repo("app", ignore: ["node_modules", ".env"], ["package.json": "{}", "package-lock.json": "{}"]); b.put("app/node_modules/a/i.js"); b.sh("app", "worktree", "add", "-q", b.at("wt"), "-b", "wt"); b.put("wt/new.txt"); b.sh("wt", "add", "-A"); b.sh("wt", "commit", "-qm", "two"); b.put("app/readme.md", "edited")
        let before = b.tree(b.at("app")); _ = b.read(); _ = b.worktrees("app"); XCTAssertEqual(before, b.tree(b.at("app")))
    }

    // MARK: Worktrees

    func testWorktreeLabels() {
        let b = Bench(); b.repo("app", ignore: ["node_modules", "target", ".env*", "config/", "scratch", "results/", "*.log", ".wt"], ["package.json": "{}", "package-lock.json": "{}", "Cargo.toml": "", "a.txt": "a"]); b.push("app"); b.put("app/.env", "same")
        func wt(_ n: String, _ go: () -> Void = {}) { b.sh("app", "worktree", "add", "-q", b.at(n), "-b", n); b.sh(n, "push", "-q", "origin", n); go() }
        wt("clean") { b.put("clean/node_modules/x/i.js"); b.put("clean/.env", "same"); b.put("clean/debug.log") }
        wt("changed") { b.put("changed/a.txt", "b") }; wt("untracked") { b.put("untracked/new.txt") }
        wt("env") { b.put("env/.env.local", "own") }; wt("logs") { b.put("logs/config/logs/train.sqlite", "rows"); b.put("logs/config/coverage/prod.pem", "k") }; wt("deepenv") { b.put("deepenv/config/.env", "own") }; wt("key") { b.put("key/target/CACHEDIR.TAG"); b.put("key/target/deploy/p-keypair.json") }
        wt("skip") { b.sh("skip", "update-index", "--skip-worktree", "a.txt"); b.put("skip/a.txt", "local") }; wt("assume") { b.sh("assume", "update-index", "--assume-unchanged", "a.txt"); b.put("assume/a.txt", "local") }
        wt("ahead") { b.put("ahead/new.txt"); b.sh("ahead", "add", "-A"); b.sh("ahead", "commit", "-qm", "more") }; wt("results") { b.put("results/results/a.csv") }
        wt("locked") { b.sh("app", "worktree", "lock", "--reason", "on a disk", b.at("locked")) }; wt("busy"); wt("shell")
        wt("outer") { b.sh("app", "worktree", "add", "-q", b.at("outer/.wt/in"), "-b", "in") }
        b.sh("app", "worktree", "add", "-q", "--detach", b.at("alone")); b.put("alone/x.txt"); b.sh("alone", "add", "-A"); b.sh("alone", "commit", "-qm", "lost"); b.put("alone/a.txt", "stash me"); b.sh("alone", "stash", "-q")
        wt("merge") { b.sh("app", "checkout", "-qb", "other"); b.put("app/a.txt", "o"); b.sh("app", "commit", "-qam", "o"); b.put("merge/a.txt", "m"); b.sh("merge", "commit", "-qam", "m"); b.sh("merge", "merge", "-q", "other"); b.sh("app", "checkout", "-q", "main") }
        b.sh("app", "worktree", "add", "-q", b.at("replaced"), "-b", "replaced"); try! FileManager.default.removeItem(atPath: b.at("replaced")); b.sh("", "clone", "-q", b.top + "/app.git", "replaced")
        b.sh("app", "worktree", "add", "-q", b.top + "/outside", "-b", "outside")
        b.running = [("claude", b.at("busy/src")), ("zsh", b.at("shell"))]
        let t = b.worktrees("app")
        for (n, s, c) in [("clean", DevState.ready, nil), ("changed", .keep, "changed"), ("untracked", .keep, "changed"), ("env", .keep, "secret"), ("deepenv", .keep, "secret"), ("logs", .keep, "secret"), ("key", .keep, "inside"), ("skip", .keep, "hidden"), ("assume", .keep, "hidden"), ("ahead", .check, "unpushed"), ("results", .check, "unknown"), ("locked", .keep, "locked"), ("busy", .keep, "program"), ("shell", .check, "shell"), ("outer", .keep, "repo"), ("alone", .keep, "alone"), ("outside", .keep, "outside")] as [(String, DevState, String?)] {
            XCTAssertEqual(t[n]?.state, s, "\(n) \(t[n]?.reasons ?? [])"); XCTAssertEqual(t[n]?.reasons.first?.code, c, n)
        }
        XCTAssertTrue(codes(t["merge"]?.reasons).contains("unfinished")); XCTAssertNil(t["replaced"], "it is a repository of its own now"); XCTAssertEqual(t["clean"]?.merged, true); XCTAssertEqual(t["ahead"]?.merged, false); XCTAssertEqual(t["outside"]?.own, 0)
        XCTAssertNil(t["app"], "the main copy is never on the list")
        for d in t.values where d.state != .keep { XCTAssertNil(b.trees.check(d), d.name) }
        b.put("clean/results/new.csv"); XCTAssertNotNil(b.trees.check(t["clean"]!)); b.put("results/results/final.csv"); XCTAssertNotNil(b.trees.check(t["results"]!), "one more file in a folder that was named")
    }
    func testSquashedWorkCountsAsMerged() {
        let b = Bench(); b.repo("app"); b.sh("app", "worktree", "add", "-q", b.at("feat"), "-b", "feat"); for n in ["one", "two"] { b.put("feat/\(n).txt"); b.sh("feat", "add", "-A"); b.sh("feat", "commit", "-qm", n) }
        XCTAssertEqual(b.worktrees("app")["feat"]?.merged, false); b.sh("app", "merge", "-q", "--squash", "feat"); b.sh("app", "commit", "-qm", "feat (#1)"); b.put("app/later.txt"); b.sh("app", "add", "-A"); b.sh("app", "commit", "-qm", "later"); XCTAssertEqual(b.worktrees("app")["feat"]?.merged, true)
    }

    // MARK: Moving, undo and Git's record

    func testFoldersGoToTheTrashAndComeBack() throws {
        let b = Bench(); b.repo("app", ignore: ["node_modules", ".next"], ["package.json": "{}", "package-lock.json": "{}"]); b.put("app/node_modules/a/i.js", "one"); b.put("app/.next/cache/x", "two"); let before = b.tree(b.root), p = b.read()["app"]!
        let (id, r) = try b.mover.run(root: b.root, steps: p.folders.map(b.step), kind: "code", check: { s in if let w = b.scan.check(p.folders.first { $0.path == s.from }!, in: p) { throw DiskError(EBUSY, w) } })
        XCTAssertEqual(r.map(\.state), ["done", "done"]); XCTAssertNil(try b.disk.stat(b.at("app/node_modules"))); let run = b.mover.load(id)!; XCTAssertTrue(run.ops.allSatisfy(\.folder))
        b.put("app/node_modules/a/i.js", "rebuilt"); let u = b.mover.undo(run); XCTAssertEqual(Set(u.map(\.state)), ["undone", "failed"]); XCTAssertTrue(u.contains { $0.why?.contains("rebuilt") == true }); XCTAssertFalse(try b.disk.list(b.at("app")).contains { $0.contains("back") })
        try FileManager.default.removeItem(atPath: b.at("app/node_modules")); XCTAssertEqual(b.mover.undo(b.mover.load(id)!).map(\.state), ["undone"]); XCTAssertEqual(before, b.tree(b.root))
    }
    func testAFolderThatChangedStays() throws {
        let b = Bench(); b.repo("app", ignore: ["node_modules", "target"], ["package.json": "{}", "package-lock.json": "{}", "Cargo.toml": ""]); b.put("app/node_modules/a/i.js"); b.put("app/target/CACHEDIR.TAG"); let p = b.read()["app"]!, n = p.folders.first { $0.name == "node_modules" }!, t = p.folders.first { $0.name == "target" }!
        b.repo("net", ignore: ["bin"], ["a.csproj": ""]); b.put("net/bin/Debug/a.db"); let net = b.read()["net"]!; XCTAssertNil(b.scan.check(net.folders[0], in: net)); b.put("net/bin/Debug/.env"); XCTAssertNotNil(b.scan.check(net.folders[0], in: net))
        XCTAssertNil(b.scan.check(n, in: p)); b.running = [("node", b.at("app"))]; XCTAssertNotNil(b.scan.check(n, in: p)); b.running = []; b.put("app/target/a-keypair.json"); XCTAssertNotNil(b.scan.check(t, in: p))
        try FileManager.default.moveItem(atPath: n.path, toPath: b.at("app/old")); b.put("app/node_modules/mine.txt"); XCTAssertNotNil(b.scan.check(n, in: p)); XCTAssertEqual(try b.mover.run(root: b.root, steps: [b.step(n)]).results.first?.state, "failed"); XCTAssertNotNil(try b.disk.stat(n.path))
        b.put("app/file.txt"); let s = try b.disk.stat(b.at("app/file.txt"))!, d = try b.disk.stat(n.path)!; let wrong = [Step(.trash, from: b.at("app/file.txt"), to: "", size: 0, mtime: 0, inode: s.inode, folder: true), Step(.trash, from: n.path, to: "", size: d.size, mtime: d.mtime, inode: d.inode), Step(from: n.path, to: b.at("moved"), size: d.size, mtime: d.mtime, inode: d.inode, folder: true)]
        XCTAssertEqual(try b.mover.run(root: b.root, steps: wrong).results.map(\.state), ["failed", "failed", "failed"])
    }
    func testUndoKnowsWhatYouDidInFinder() throws {
        let b = Bench(); b.repo("app", ignore: ["node_modules"], ["package.json": "{}"]); b.put("app/node_modules/a/i.js"); let f = b.folder("app", "node_modules")!, id = try b.mover.run(root: b.root, steps: [b.step(f)]).id, op = b.mover.load(id)!.ops[0]
        try FileManager.default.moveItem(atPath: b.at("app"), toPath: b.at("app2")); XCTAssertEqual(b.mover.undo(b.mover.load(id)!).first?.why, "Its project folder is not there any more. Put that back first."); XCTAssertNil(try b.disk.stat(b.at("app"))); try FileManager.default.moveItem(atPath: b.at("app2"), toPath: b.at("app"))
        try FileManager.default.moveItem(atPath: op.to, toPath: op.from); XCTAssertEqual(b.mover.undo(b.mover.load(id)!).first?.state, "undone"); XCTAssertEqual(b.mover.load(id)!.done.count, 0)
        let two = try b.mover.run(root: b.root, steps: [b.step(f)]).id; try FileManager.default.removeItem(atPath: b.mover.load(two)!.ops[0].to); XCTAssertNotNil(b.mover.undo(b.mover.load(two)!).first?.why)
    }
    /// The app is stopped before each touch of the disk, on the way there and on the way back. The folder is always in one place, whole, and Undo finds it.
    func testAStopAtAnyMomentLosesNoFolder() throws {
        for undoing in [false, true] { var n = 0; while true {
            let b = Bench(); b.repo("app", ignore: ["node_modules"], ["package.json": "{}"]); b.put("app/node_modules/a/i.js", "one"); let f = b.folder("app", "node_modules")!; var id = undoing ? try b.mover.run(root: b.root, steps: [b.step(f)]).id : ""
            var calls = 0; b.disk.before = { _, _, _ in calls += 1; if calls > n { throw TestDisk.Killed() } }
            if undoing { _ = b.mover.undo(b.mover.load(id)!) } else { _ = try? b.mover.run(root: b.root, steps: [b.step(f)]) }; b.disk.before = nil
            let gone = try b.disk.stat(f.path) == nil; if gone { b.put("app/node_modules/rebuilt.js") } // the person runs npm install before opening the app again
            _ = b.mover.recoverAll(); if let r = b.mover.list().first { id = r.id; XCTAssertEqual(r.done.count, gone ? 1 : 0, "stop \(n), undoing \(undoing)") } else { XCTAssertFalse(gone) }
            if gone { try FileManager.default.removeItem(atPath: f.path); XCTAssertEqual(b.mover.undo(b.mover.load(id)!).first?.state, "undone", "stop \(n)") }
            XCTAssertEqual(b.tree(f.path)["/a/i.js"], "one", "stop \(n), undoing \(undoing)"); if calls <= n { break }; n += 1
        }; XCTAssertGreaterThan(n, 2) }
    }
    /// The disk is full right after the first folder moved: it counts as moved, its lock stays, and Undo finds it.
    func testAJournalThatFailsDoesNotHideAMove() throws {
        for fails in 0..<4 {
            let b = Bench(); b.repo("app", ignore: ["node_modules", ".next"], ["package.json": "{}"]); b.put("app/node_modules/a/i.js", "one"); b.put("app/.next/cache/x", "two"); let p = b.read()["app"]!, before = b.tree(b.root); var trashed = false, n = 0, ended: [Bool] = []
            b.disk.before = { what, _, _ in if what == "trash" { trashed = true } else if what == "append", trashed { n += 1; if n == fails + 1 { throw DiskError(ENOSPC) } } }
            let (id, r) = try b.mover.run(root: b.root, steps: p.folders.map(b.step), after: { _, ok in ended.append(ok) }); b.disk.before = nil; let moved = r.filter { $0.state == "done" }.count
            XCTAssertEqual(ended, Array(repeating: true, count: moved)); XCTAssertEqual(b.mover.load(id)!.done.count, moved, "fails \(fails)"); XCTAssertEqual(try p.folders.filter { try b.disk.stat($0.path) == nil }.count, moved); XCTAssertEqual(Set(b.mover.undo(b.mover.load(id)!).map(\.state)), ["undone"]); XCTAssertEqual(before, b.tree(b.root))
        }
    }
    /// Git clears the record of a missing worktree by itself when it is old. The lock keeps it, so Undo gives back a worktree that works.
    func testAnOldWorktreeSurvivesTheTrashAndGitsCleaning() throws {
        let b = Bench(); b.repo("app"); b.sh("app", "worktree", "add", "-q", b.at("old"), "-b", "old"); b.put("old/two.txt"); b.sh("old", "add", "-A"); b.sh("old", "commit", "-qm", "two"); let t = b.worktrees("app")["old"]!; XCTAssertEqual(codes(t.reasons), ["unpushed"])
        b.scan.walk(b.at("app/.git/worktrees/old")) { p, _, _ in try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 100 * 86400).rounded(.down))], ofItemAtPath: p); return true }
        let s = Step(.trash, from: t.path, to: "", size: t.own, mtime: 0, inode: t.inode, folder: true)
        let id = try b.mover.run(root: b.root, steps: [s], check: { _ in if let w = b.trees.check(t) { throw DiskError(EBUSY, w) }; if !b.git.lock(t.repo, t.path) { throw DiskError(EIO, "no lock") } }, after: { s, ok in if !ok { _ = b.git.unlock(t.repo, s.from) } }).id
        b.sh("app", "gc", "-q"); XCTAssertTrue(b.sh("app", "worktree", "list").contains("/old")); let r = b.trees.trees(of: b.at("app"), roots: [b.root]).records; XCTAssertEqual(r.map(\.ours), [true])
        _ = b.mover.undo(b.mover.load(id)!, after: { _ = b.git.unlock(t.repo, $0.from) }); XCTAssertEqual(b.sh("old", "status", "--porcelain", "-b"), "## old\n"); XCTAssertEqual(b.worktrees("app")["old"]?.reasons, t.reasons)
    }
    func testOnlyItsOwnRecordIsTidied() throws {
        let b = Bench(); b.repo("app"); for n in ["mine", "theirs"] { b.sh("app", "worktree", "add", "-q", b.at(n), "-b", n) }; XCTAssertTrue(b.git.lock(b.at("app"), b.at("mine"))); XCTAssertNotNil(b.git.dropRecord(b.at("app"), b.at("mine")), "the folder is still there")
        for n in ["mine", "theirs"] { try FileManager.default.removeItem(atPath: b.at(n)) }
        XCTAssertNotNil(b.git.dropRecord(b.at("app"), b.at("theirs"))); XCTAssertNil(b.git.dropRecord(b.at("app"), b.at("mine"))); let l = b.sh("app", "worktree", "list"); XCTAssertFalse(l.contains("/mine")); XCTAssertTrue(l.contains("/theirs")); XCTAssertTrue(b.sh("app", "branch").contains("mine"))
    }
    /// A clone that fetches files only when needed must not be made to fetch.
    func testNoQuestionUsesTheNetwork() {
        let b = Bench(); b.repo("up", ["a.txt": "1\n2\n3\n"]); b.sh("up", "config", "uploadpack.allowFilter", "true"); b.push("up"); b.sh("", "-C", b.top + "/up.git", "config", "uploadpack.allowFilter", "true"); b.sh("", "clone", "-q", "--filter=blob:none", "--no-checkout", "file://" + b.top + "/up.git", "part")
        let before = b.tree(b.at("part/.git/objects")).keys.sorted(); _ = b.git.merged(b.at("part"), "HEAD", into: "refs/remotes/origin/main"); _ = b.git.changed(b.at("part")); _ = b.git.unsaved(b.at("part")); XCTAssertEqual(before, b.tree(b.at("part/.git/objects")).keys.sorted())
    }
    // MARK: Old branches

    func testOldBranchesArePutAwayAndComeBack() {
        let b = Bench(); b.repo("app"); func branch(_ n: String, commit: Bool = true) { b.sh("app", "checkout", "-qb", n, "main"); if commit { b.put("app/\(n.replacingOccurrences(of: "/", with: "-")).txt", n); b.sh("app", "add", "-A"); b.sh("app", "commit", "-qm", n) }; b.sh("app", "checkout", "-q", "main") }
        for n in ["merged", "squash/ed", "open", "develop", "release/1", "in-use", "current"] { branch(n) }
        for n in ["merged", "develop", "release/1", "in-use", "current"] { b.sh("app", "merge", "-q", "--no-ff", "-m", n, n) }; b.sh("app", "merge", "-q", "--squash", "squash/ed"); b.sh("app", "commit", "-qm", "squash (#2)")
        b.sh("app", "worktree", "add", "-q", b.at("wt"), "in-use"); b.sh("app", "remote", "add", "origin", b.top + "/nowhere.git"); let app = b.at("app"); b.sh("app", "branch", "current-main"); b.sh("app", "checkout", "-q", "current-main")
        var o = b.git.oldBranches(app)!; XCTAssertEqual(Set(o.old.map(\.name)), ["merged", "squash/ed", "current"]); XCTAssertEqual(o.others, 1); XCTAssertEqual(o.old.first { $0.name == "squash/ed" }?.state, .check); XCTAssertEqual(o.old.first { $0.name == "merged" }?.state, .ready)
        let sq = o.old.first { $0.name == "squash/ed" }!; XCTAssertNil(b.git.putAway(sq)); XCTAssertFalse(b.sh("app", "branch").contains("squash/ed")); b.sh("app", "gc", "-q", "--prune=now"); XCTAssertEqual(b.sh("app", "cat-file", "-t", sq.head), "commit\n", "the commits are kept")
        branch("squash/ed", commit: false); let kept = b.git.putAwayBranches(app)!; XCTAssertEqual(kept.map(\.name), ["squash/ed"]); XCTAssertNotNil(b.git.putBack(kept[0]), "a new branch has the name")
        o = b.git.oldBranches(app)!; XCTAssertNil(b.git.putAway(o.old.first { $0.name == "squash/ed" }!)); XCTAssertEqual(b.git.putAwayBranches(app)!.count, 2, "both are kept"); XCTAssertNil(b.git.putBack(b.git.putAwayBranches(app)!.first { $0.head == sq.head }!)); XCTAssertEqual(b.sh("app", "rev-parse", "squash/ed"), sq.head + "\n")
        let m = o.old.first { $0.name == "merged" }!; b.sh("app", "checkout", "-q", "merged"); XCTAssertNotNil(b.git.putAway(m), "it is the current branch now"); b.put("app/more.txt"); b.sh("app", "add", "-A"); b.sh("app", "commit", "-qm", "more"); b.sh("app", "checkout", "-q", "main"); XCTAssertNotNil(b.git.putAway(m), "it has a new commit"); XCTAssertTrue(b.sh("app", "branch").contains("merged"))
    }
    func testBranchesThatOnlyLookOld() {
        let b = Bench(); b.repo("app", ["a.txt": "1"]); let app = b.at("app"); b.sh("app", "symbolic-ref", "refs/heads/alias", "refs/heads/main"); b.sh("app", "checkout", "-qb", "undone"); b.put("app/a.txt", "2"); b.sh("app", "commit", "-qam", "2"); b.sh("app", "revert", "--no-edit", "HEAD"); b.sh("app", "checkout", "-q", "main")
        XCTAssertEqual(b.git.oldBranches(app)!.old, []); XCTAssertEqual(b.git.oldBranches(app)!.others, 1)
        b.repo("lib"); b.sh("lib", "branch", "-m", "main", "next"); b.push("lib"); b.sh("lib", "remote", "set-head", "origin", "next"); b.sh("lib", "checkout", "-qb", "feature"); XCTAssertEqual(b.git.oldBranches(b.at("lib"))!.old, [], "next is the main branch there")
    }
    func testABranchInTheMiddleOfARebaseStays() {
        let b = Bench(); b.repo("app", ["a.txt": "1"]); b.sh("app", "checkout", "-qb", "work"); b.put("app/a.txt", "2"); b.sh("app", "commit", "-qam", "2"); b.sh("app", "checkout", "-q", "main"); b.sh("app", "merge", "-q", "--no-ff", "-m", "m", "work"); b.sh("app", "checkout", "-qb", "side", "HEAD~1"); b.put("app/a.txt", "3"); b.sh("app", "commit", "-qam", "3")
        XCTAssertEqual(b.git.oldBranches(b.at("app"))!.old.map(\.name), ["work"]); b.sh("app", "checkout", "-q", "work"); b.sh("app", "rebase", "-q", "side"); XCTAssertEqual(b.git.oldBranches(b.at("app"))!.old.map(\.name), [])
    }

    // MARK: Unfinished work, caches, reminder

    func testUnfinishedWork() {
        let b = Bench(); b.repo("done"); b.push("done"); b.repo("dirty"); b.push("dirty"); b.put("dirty/new.txt"); b.put("dirty/readme.md", "edit"); b.repo("ahead"); b.push("ahead"); b.sh("ahead", "checkout", "-qb", "idea"); for i in 0..<3 { b.put("ahead/\(i)"); b.sh("ahead", "add", "-A"); b.sh("ahead", "commit", "-qm", "\(i)") }; b.sh("ahead", "checkout", "-q", "main")
        b.repo("alone"); b.repo("stash"); b.push("stash"); b.put("stash/readme.md", "edit"); b.sh("stash", "stash", "-q"); b.sh("done", "worktree", "add", "-q", b.at("wt"), "-b", "wt"); b.put("wt/x"); let w = b.read().filter { $0.value.hasGit }.mapValues { b.git.work($0) }
        XCTAssertFalse(w["done"]!.any); XCTAssertEqual(w["dirty"]!.changed, 2); XCTAssertEqual(w["ahead"]!.commits, 3); XCTAssertEqual(w["ahead"]!.branches, ["idea"]); XCTAssertFalse(w["alone"]!.remote); XCTAssertEqual(w["stash"]!.stashes, 1); XCTAssertEqual(w["wt"]!.changed, 1); XCTAssertEqual(w["wt"]!.worktreeOf, b.at("done"))
        b.sh("ahead", "checkout", "-q", "--orphan", "fresh"); b.sh("done", "worktree", "add", "-q", "--detach", b.at("loose")); b.put("loose/x"); b.sh("loose", "add", "-A"); b.sh("loose", "commit", "-qm", "only here"); let v = b.read().filter { $0.value.hasGit }.mapValues { b.git.work($0) }; XCTAssertEqual(v["ahead"]!.commits, 3); XCTAssertFalse(v["ahead"]!.unknown); XCTAssertEqual(v["loose"]!.commits, 1)
    }
    func testSharedCaches() throws {
        let b = Bench(); for p in [".npm/_cacache/a", ".npm/_logs/x", ".cargo/registry/cache/a.crate", ".cargo/registry/src/a/lib.rs", ".cargo/credentials.toml", "Library/pnpm/store/v3/a", ".cache/uv/a", ".m2/repository/a.jar", ".m2/settings.xml", "Library/Caches/Other/a", "Library/Caches/pypoetry/virtualenvs/mine/x", "Library/Caches/pypoetry/artifacts/a"] { b.put(p, String(repeating: "x", count: 9000)) }
        try FileManager.default.createSymbolicLink(atPath: b.at(".nuget"), withDestinationPath: b.at(".m2")); try Disk().mkdirAll(b.at("go/pkg")); try FileManager.default.createSymbolicLink(atPath: b.at("go/pkg/mod"), withDestinationPath: b.at(".m2"))
        b.running = [("cargo", "/x")]; let l = DevCaches.look(home: b.root, scan: b.scan), by = Dictionary(uniqueKeysWithValues: l.map { ($0.id, $0) }); XCTAssertEqual(Set(by.keys), ["npm", "cargo", "pnpm", "uv", "maven", "poetry", "go.mod"])
        XCTAssertEqual(by["npm"]!.state, .ready); XCTAssertEqual(codes(by["cargo"]!.reasons), ["open"]); XCTAssertEqual(by["cargo"]!.parts.count, 2); XCTAssertEqual(codes(by["pnpm"]!.reasons), ["command"]); XCTAssertEqual(by["uv"]!.state, .keep); XCTAssertEqual(by["maven"]!.state, .check); XCTAssertEqual(by["poetry"]!.parts.map(\.path), [b.at("Library/Caches/pypoetry/artifacts")]); XCTAssertEqual(codes(by["go.mod"]!.reasons), ["link"])
        let before = b.tree(b.root), c = by["npm"]!, s = c.parts.map { Step(.trash, from: $0.path, to: "", size: $0.own, mtime: 0, inode: $0.inode, folder: true) }; let id = try b.mover.run(root: dirOf(c.parts[0].path), steps: s, kind: "code", check: { _ in if let w = DevCaches.check(c, c.parts[0], scan: b.scan) { throw DiskError(EBUSY, w) } }).id
        XCTAssertNil(try b.disk.stat(b.at(".npm/_cacache"))); XCTAssertNotNil(try b.disk.stat(b.at(".npm/_logs/x"))); XCTAssertEqual(b.mover.undo(b.mover.load(id)!).map(\.state), ["undone"]); XCTAssertEqual(before, b.tree(b.root)); b.running = [("npm", "/")]; XCTAssertNotNil(DevCaches.check(c, c.parts[0], scan: b.scan))
        for r in DevCaches.all { XCTAssertTrue(r.source.hasPrefix("https://")); for p in r.paths { XCTAssertFalse(p.hasPrefix("/") || p.contains("..") || p.split(separator: "/").count < 2, p) } }
    }
    func testTheReminderOnlySpeaksWhenItMatters() {
        let now = Date(), r = DevRules.byID["node.modules"]!; func p(_ days: Double, _ gb: Int64, _ s: DevState = .ready) -> DevProject { DevProject(path: "/\(days)\(gb)", name: "x", hasGit: true, folders: [DevFolder(path: "/x", rule: r, name: "node_modules", own: gb << 30, state: s)], lastWork: now.addingTimeInterval(-days * 86400)) }
        XCTAssertNil(DevReminder.quiet([p(10, 50), p(200, 0)], now: now)); XCTAssertNil(DevReminder.quiet([p(200, 9, .keep)], now: now)); let q = DevReminder.quiet([p(100, 2), p(200, 3), p(20, 9)], now: now)!; XCTAssertEqual(q.projects, 2); XCTAssertEqual(q.bytes, 5 << 30)
        XCTAssertTrue(DevReminder.due(last: 0)); XCTAssertFalse(DevReminder.due(last: now.timeIntervalSince1970 - 86400))
    }
    func testAJournalFromBeforeStillReads() { let j = #"{"t":"run","v":2,"id":"a","root":"/r","kind":"sort","at":1,"count":1}"# + "\n" + #"{"t":"plan","i":0,"from":"/r/a","to":"/r/b/a","size":1,"mtime":1,"inode":5}"# + "\n" + #"{"t":"done","i":0}"# + "\n"; XCTAssertEqual(Mover.read(Data(j.utf8))?.ops.first?.folder, false) }
    func testALargeFolderIsReadQuickly() {
        let b = Bench(); b.repo("app", ignore: ["node_modules"], ["package.json": "{}", "package-lock.json": "{}"]); for d in 0..<400 { for f in 0..<50 { b.put("app/node_modules/p\(d)/f\(f).js") } }
        let t = Date(); XCTAssertEqual(b.folder("app", "node_modules")?.files, 20_000); print("# 20,000 files read in \(String(format: "%.2f", Date().timeIntervalSince(t))) s")
    }
}
