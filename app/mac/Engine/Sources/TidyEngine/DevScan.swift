import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// Finds code projects in the folders you chose, and says for each rebuildable folder in them what is known about it. It only looks.

public enum DevState: Int, Codable, Comparable, Sendable { case ready, check, keep; public static func < (a: DevState, b: DevState) -> Bool { a.rawValue < b.rawValue } }
/// A fact, as a code and a name or number. The app has the sentence for each code.
public struct DevReason: Hashable, Codable, Sendable { public var code: String, detail: String; public init(_ code: String, _ detail: String = "") { self.code = code; self.detail = detail } }

public struct DevFolder: Identifiable, Hashable, Sendable {
    public var path: String, rule: DevRule, name: String
    /// Comes back when it goes. `shared` is also used from outside, so it stays on the disk.
    public var own: Int64 = 0, shared: Int64 = 0
    /// What it adds to the page's total, where each file counts once.
    public var counted: Int64 = 0
    public var files = 0, inode: UInt64 = 0, evidence = 0, state = DevState.keep, reasons: [DevReason] = [], rebuild = ""
    public var id: String { path }
}
public struct DevProject: Identifiable, Hashable, Sendable {
    public var path: String, name: String, hasGit: Bool
    /// The main copy, when this is one of its worktrees.
    public var worktreeOf: String? = nil
    /// The top of the repository it is in. Not its own path when you chose a folder inside a repository.
    public var gitTop: String? = nil
    /// Loose files in a chosen folder that belong to no project.
    public var loose = false
    public var folders: [DevFolder] = [], own: [String: Int64] = [:], other: Int64 = 0, history: Int64 = 0, lastWork: Date? = nil, unreadable = 0
    public var id: String { path }
    public var rebuildable: Int64 { folders.reduce(0) { $0 + $1.counted } }
    public var ownTotal: Int64 { own.values.reduce(0, +) + other }
    public var total: Int64 { rebuildable + ownTotal + history }
    /// The languages of the project, the most important one first.
    public var languages: [String] { var s = own; for f in folders { s[f.rule.language, default: 0] += 1 << 14 }; return s.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key) }
}
/// Everything that decides a label. `label` turns it into one, without looking at the disk again.
public struct FolderFacts: Sendable {
    public var rule: DevRule, isLink = false, hasGit = true, tracked: Bool? = false, ignored: Bool? = true
    public var keys: [String] = [], yours: [String] = [], data: [String] = [], clones: [String] = [], unsavedClones: [String] = [], cautious = false
    public var cloudOnly = false, unreadable = false, lockFound = true, programs: [String] = []
    public init(rule: DevRule) { self.rule = rule }
}
public typealias Programs = () -> [(name: String, folder: String)]

/// What one folder weighs and what is in it that is yours.
struct Weight { var own: Int64 = 0, shared: Int64 = 0, counted: Int64 = 0, files = 0, newest = 0.0, unreadable = 0, cloudOnly = false, keys: [String] = [], yours: [String] = [], data: [String] = [], repos: [String] = [] }

public final class DevScan: @unchecked Sendable {
    public let git: GitReader?, disk: Disk, programs: Programs
    static let shells: Set<String> = ["zsh", "-zsh", "bash", "-bash", "sh", "fish", "-fish", "login", "tmux", "nu", "pwsh", "Terminal", "iTerm2", "Finder"]
    public init(git: GitReader?, disk: Disk = Disk(), programs: @escaping Programs = { [] }) { self.git = git; self.disk = disk; self.programs = programs }

    /// Why this folder can't be one of the chosen ones, or nil.
    public static func refuse(_ root: String, roots: [String], home: String) -> String? {
        if ["/", "/Users", "/Volumes", home].contains(root) { return "Choose the folder that holds your projects, not your whole home folder." }
        if let w = badRoot(root, home: home) { return w }
        if root.hasPrefix(home + "/Library/") { return "Choose the folder that holds your projects. Library belongs to macOS and your apps." }
        return roots.first { root == $0 || root.hasPrefix($0 + "/") }.map { "This folder is already inside “\(baseOf($0))”, so it is on the page." }
    }

    // MARK: Walking

    /// Calls `see` for everything under `top`, without following links or leaving the disk. False leaves a folder out.
    func walk(_ top: String, _ see: (_ path: String, _ s: Stat?, _ isDir: Bool) -> Bool) {
        let walls = disk.walls, anyPrivate = !walls.isEmpty; if anyPrivate, walls.coversReally(top) { _ = see(top, nil, true); return }
        #if canImport(Darwin)
        var a: [UnsafeMutablePointer<CChar>?] = [strdup(top), nil]; defer { free(a[0]) }
        guard let f = fts_open(&a, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { _ = see(top, nil, true); return }; defer { fts_close(f) }
        while let e = fts_read(f) {
            let k = Int32(e.pointee.fts_info); if k == FTS_DP { continue }
            let p = String(cString: e.pointee.fts_path)
            if [FTS_DNR, FTS_ERR, FTS_NS, FTS_DC].contains(k) { _ = see(p, nil, k == FTS_DNR); continue }
            let s = Stat(e.pointee.fts_statp.pointee)
            if anyPrivate, walls.covers(p) || walls.isOne(s) { _ = see(p, nil, true); if k == FTS_D { _ = fts_set(f, e, FTS_SKIP) }; continue } // counts as not read, so nothing around it is ever called ready
            if !see(p, s, k == FTS_D), k == FTS_D { _ = fts_set(f, e, FTS_SKIP) }
        }
        #else
        guard let s = try? disk.stat(top) else { _ = see(top, nil, true); return }
        var stack = [(top, s)]
        while let (p, s) = stack.popLast() {
            if !see(p, s, s.isDir) || !s.isDir { continue }
            guard let l = try? disk.list(p) else { _ = see(p, nil, true); continue }
            for n in l { let q = join(p, n); if let t = try? disk.stat(q) { if t.dev == s.dev { stack.append((q, t)) } } else { _ = see(q, nil, false) } }
        }
        #endif
    }
    /// Weighs a folder. `seen` remembers files with more than one name, so the page's total has each file once.
    func weigh(_ top: String, rule: DevRule? = nil, look: Bool = true, leaveOut: Set<String> = [], seen: inout Set<UInt64>, stopped: () -> Bool = { false }) -> Weight {
        var w = Weight(), links: [UInt64: (n: UInt64, of: UInt64, bytes: Int64)] = [:], n = 0
        let skipKeys = rule?.kind == .packages, own = Set((rule?.ownDirs ?? []) + ["node_modules"])
        walk(top) { p, s, isDir in
            n += 1; if n & 1023 == 0, stopped() { return false }
            guard let s else { w.unreadable += 1; return false }
            if p != top, leaveOut.contains(p) { return false }
            let bytes = s.blocks * 512, name = baseOf(p)
            if name == ".git", p != top { w.repos.append(dirOf(p)) }
            if s.isDir { w.own += bytes; w.counted += bytes; return true }
            if s.cloudOnly { w.cloudOnly = true }
            w.files += 1; if s.isFile, name != ".DS_Store" { w.newest = max(w.newest, s.mtime) }
            if s.links > 1 { let l = links[s.inode]; links[s.inode] = ((l?.n ?? 0) + 1, s.links, bytes); if seen.insert(s.inode).inserted { w.counted += bytes } } else { w.own += bytes; w.counted += bytes }
            guard look, s.isFile else { return true }
            if let r = rule, !r.keepIf.isEmpty, any(r.keepIf, name), !p.hasSuffix("/.terraform/terraform.tfstate") { w.yours.append(p) }
            guard !skipKeys, Precious.key(name) || Precious.data(name) || Precious.settings(name) else { return true }
            if rule?.ownData.contains(name) == true || p.dropFirst(top.count + 1).split(separator: "/").dropLast().contains(where: { own.contains(String($0)) }) { return true }
            if Precious.key(name) { w.keys.append(p) } else { w.data.append(p) }
            return true
        }
        func outside(_ p: String) -> Bool { !w.repos.contains { p.hasPrefix($0 + "/") } } // a clone's own files are safe with its remote, or make it Keep
        w.keys = w.keys.filter(outside).sorted(); w.data = w.data.filter(outside).sorted(); w.yours.sort()
        for l in links.values { if l.n == l.of { w.own += l.bytes } else { w.shared += l.bytes } }
        return w
    }

    // MARK: Recognising a folder

    /// The rule for the folder `name` in `dir`, where `beside` are the names in `dir`.
    static func rule(_ name: String, beside: [String], inside: () -> [String]) -> DevRule? {
        var names: [String]?
        for r in DevRules.all where r.folder == name {
            if !r.beside.isEmpty, !beside.contains(where: { any(r.beside, $0) }) { continue }
            if !r.besideAll.allSatisfy({ beside.contains($0) }) { continue }
            if r.inside.isEmpty && r.notInside.isEmpty { return r }
            if names == nil { names = inside() }
            if !r.inside.isEmpty, !names!.contains(where: { any(r.inside, $0) }) { continue }
            if names!.contains(where: { any(r.notInside, $0) }) { continue }
            return r
        }
        return nil
    }
    private static let one = Set(DevRules.all.map(\.folder).filter { !$0.isEmpty && !$0.contains("/") })
    private static let two = Dictionary(grouping: DevRules.all.map(\.folder).filter { $0.contains("/") }.unique()) { String($0.prefix { $0 != "/" }) }
    private static let marks = Set(DevRules.all.flatMap { $0.beside + $0.besideAll }.filter { !$0.contains("*") && !$0.hasPrefix(".") && $0 != "Assets" }).union(["CMakeLists.txt", "Makefile", "requirements.txt", "setup.py", "deno.json"])
    private static let markStars = DevRules.all.flatMap(\.beside).filter { $0.contains("*") }.unique() + ["*.xcodeproj", "*.sln"]
    private static let proof: Set<String> = [".venv", "venv", ".pytest_cache", ".mypy_cache", ".ruff_cache"]
    static func isProject(_ names: [String]) -> Bool { names.contains { marks.contains($0) || proof.contains($0) || any(markStars, $0) } }

    /// Every folder in `dir` that a rule knows: its path and its rule.
    func matches(_ dir: String, _ names: [String]) -> [String: DevRule] {
        var out: [String: DevRule] = [:]
        for n in names {
            if Self.one.contains(n), let r = Self.rule(n, beside: names, inside: { (try? self.disk.list(join(dir, n))) ?? [] }) { out[join(dir, n)] = r }
            for f in Self.two[n] ?? [] { let p = join(dir, f); if (try? disk.stat(p)) ?? nil != nil, let r = Self.rule(f, beside: names, inside: { (try? self.disk.list(p)) ?? [] }) { out[p] = r } }
        }
        return out
    }
    private static let cmake = DevRules.byID["cmake.build"]!

    // MARK: Projects

    private final class Build { var p: DevProject, found: [(path: String, rule: DevRule, up: [[String]])] = [], newest = 0.0, trees = Set<String>(), outer: String?; init(_ p: DevProject) { self.p = p } }
    /// The repository around a chosen folder.
    private func outer(_ dir: String) -> String? { var d = dirOf(dir); while d.count > 1 { if (try? disk.stat(join(d, ".git"))) ?? nil != nil { return d }; d = dirOf(d) }; return nil }

    /// Reads every project in a chosen folder and gives each one as soon as it is done. Files that belong to no project come last, as one entry.
    public func projects(in root: String, stopped: () -> Bool = { false }, found: (DevProject) -> Void) {
        var seen = Set<UInt64>(), done = Set<String>(); let running = programs()
        let loose = Build(DevProject(path: root, name: baseOf(root), hasGit: false, loose: true))
        loose.outer = outer(root)
        guard let names = try? disk.list(root) else { loose.p.unreadable = 1; found(loose.p); return }
        visit(root, names, nil, loose, [], &seen, &done, running, stopped, found)
        if !done.contains(root), loose.p.total > 0 || loose.p.unreadable > 0 { found(loose.p) }
    }
    /// One project alone, for example a worktree that was not reached.
    public func project(at path: String, stopped: () -> Bool = { false }) -> DevProject? {
        var seen = Set<UInt64>(), done = Set<String>(), out: DevProject?; let loose = Build(DevProject(path: path, name: baseOf(path), hasGit: false, loose: true))
        loose.outer = outer(path); guard let names = try? disk.list(path) else { return nil }
        visit(path, names, nil, loose, [], &seen, &done, programs(), stopped) { if $0.path == path { out = $0 } }; return out
    }

    private func visit(_ dir: String, _ names: [String], _ mine: Build?, _ loose: Build, _ up: [[String]], _ seen: inout Set<UInt64>, _ done: inout Set<String>, _ running: [(name: String, folder: String)], _ stopped: () -> Bool, _ give: (DevProject) -> Void) {
        if stopped() { return }
        var b = mine, up = up; let hasGit = names.contains(".git"), new = hasGit || mine == nil && Self.isProject(names) && !(dir == loose.p.path && holdsProjects(dir, names))
        if new {
            guard done.insert(dir).inserted else { return }
            let p = Build(DevProject(path: dir, name: baseOf(dir), hasGit: hasGit, gitTop: hasGit ? dir : loose.outer)); b = p; up = []
            if hasGit, let l = git?.worktrees(dir) { // worktrees often sit in a hidden folder of the project
                if let main = l.first, main.path != dir, l.contains(where: { $0.path == dir }) { p.p.worktreeOf = main.path } else { p.trees = Set(l.dropFirst().filter { !$0.missing && $0.path.hasPrefix(dir + "/") }.map(\.path)) }
            }
        }
        let at = b ?? loose, trees = at.trees, known = b == nil ? [:] : matches(dir, names); up.append(names)
        for n in names {
            if stopped() { return }
            let p = join(dir, n); if disk.walls.covers(p) { continue }; guard let s = try? disk.stat(p) else { at.p.unreadable += 1; continue }; if disk.walls.isOne(s) { continue }
            if !s.isDir {
                if s.isLink, let r = known[p] { at.found.append((p, r, up)) }
                if s.links > 1, !seen.insert(s.inode).inserted { continue }
                let bytes = s.blocks * 512; if let l = DevLanguages.of(n) { at.p.own[l, default: 0] += bytes } else { at.p.other += bytes }
                if s.isFile, n != ".DS_Store", n != ".git" { at.newest = max(at.newest, s.mtime) }; continue
            }
            if n == ".git" { at.p.history += weigh(p, look: false, seen: &seen, stopped: stopped).counted; continue }
            if let r = known[p] { at.found.append((p, r, up)); continue }
            if trees.contains(p) { continue }
            if n.hasPrefix(".") || isBundle(n) { // counted, but not searched for projects
                let out = Set(known.keys.filter { $0.hasPrefix(p + "/") }); for q in out.sorted() { at.found.append((q, known[q]!, up)) }
                let w = weigh(p, look: false, leaveOut: out.union(trees), seen: &seen, stopped: stopped); at.p.other += w.counted; at.p.unreadable += w.unreadable; continue
            }
            guard let inner = try? disk.list(p) else { at.p.unreadable += 1; continue }
            if b != nil, inner.contains("CMakeCache.txt"), !inner.contains("CMakeLists.txt") { at.found.append((p, Self.cmake, up)); continue }
            at.p.other += s.blocks * 512
            if known.keys.contains(where: { $0.hasPrefix(p + "/") }) { // "vendor/bundle": the second name is found one level down
                for q in known.keys where q.hasPrefix(p + "/") { at.found.append((q, known[q]!, up)) }
                visitRest(p, inner, at, loose, up, Set(known.keys), &seen, &done, running, stopped, give); continue
            }
            visit(p, inner, b, loose, up, &seen, &done, running, stopped, give)
        }
        if new, let b, !stopped() { finish(b, &seen, running, stopped); give(b.p) }
        if new { for t in trees.sorted() where !done.contains(t) { if let l = try? disk.list(t) { visit(t, l, nil, loose, [], &seen, &done, running, stopped, give) } } }
    }
    /// A stray package.json in ~/code does not make all of ~/code one project.
    private func holdsProjects(_ dir: String, _ names: [String]) -> Bool { names.contains { n in !n.hasPrefix(".") && ((try? disk.stat(join(dir, n))) ?? nil)?.isDir == true && ((try? disk.list(join(dir, n))) ?? []).contains { $0 == ".git" || ["package.json", "Cargo.toml", "go.mod", "pyproject.toml", "Package.swift", "pom.xml"].contains($0) } } }
    /// The rest of a folder in which one part was found already.
    private func visitRest(_ dir: String, _ names: [String], _ at: Build, _ loose: Build, _ up: [[String]], _ out: Set<String>, _ seen: inout Set<UInt64>, _ done: inout Set<String>, _ running: [(name: String, folder: String)], _ stopped: () -> Bool, _ give: (DevProject) -> Void) {
        for n in names where !out.contains(join(dir, n)) {
            let p = join(dir, n); if disk.walls.covers(p) { continue }; guard let s = try? disk.stat(p) else { at.p.unreadable += 1; continue }; if disk.walls.isOne(s) { continue }
            if s.isDir, !n.hasPrefix("."), let l = try? disk.list(p) { at.p.other += s.blocks * 512; visit(p, l, at, loose, up, &seen, &done, running, stopped, give) } else if s.isDir { at.p.other += weigh(p, look: false, seen: &seen, stopped: stopped).counted }
            else if let l = DevLanguages.of(n) { at.p.own[l, default: 0] += s.blocks * 512 } else { at.p.other += s.blocks * 512 }
        }
    }

    private func finish(_ b: Build, _ seen: inout Set<UInt64>, _ running: [(name: String, folder: String)], _ stopped: () -> Bool) {
        b.p.folders = facts(b.p, b.found, &seen, running, stopped).map(\.0).sorted { ($0.own, $1.path) > ($1.own, $0.path) }
        let commit = b.p.gitTop != nil ? git?.lastCommit(b.p.path) : nil, edit = b.newest > 0 ? Date(timeIntervalSince1970: b.newest / 1000) : nil
        b.p.lastWork = [commit, edit].compactMap { $0 }.max()
    }
    private func facts(_ p: DevProject, _ found: [(path: String, rule: DevRule, up: [[String]])], _ seen: inout Set<UInt64>, _ running: [(name: String, folder: String)], _ stopped: () -> Bool) -> [(DevFolder, FolderFacts)] {
        let project = p.path, hasGit = p.gitTop != nil, top = p.gitTop ?? project, names = found.map { String($0.path.dropFirst(project.count + 1)) }, rel = found.map { String($0.path.dropFirst(top.count + 1)) }, tracked = hasGit ? git?.tracked(top, rel) : nil, ignored = hasGit ? git?.ignored(top, rel) : nil
        let busy = running.filter { ($0.folder == project || $0.folder.hasPrefix(project + "/")) && !Self.shells.contains($0.name) }.map(\.name).unique()
        var out: [(DevFolder, FolderFacts)] = []
        for (i, f) in found.enumerated() {
            if stopped() { return out }
            var x = FolderFacts(rule: f.rule), d = DevFolder(path: f.path, rule: f.rule, name: names[i])
            guard let s = try? disk.stat(f.path) else { continue }
            d.inode = s.inode; x.isLink = s.isLink; x.hasGit = hasGit; x.programs = busy
            if !s.isLink {
                let w = weigh(f.path, rule: f.rule, seen: &seen, stopped: stopped); func short(_ l: [String]) -> [String] { l.map { String($0.dropFirst(f.path.count + 1)) } }; for q in w.keys + w.yours + w.data { let s = (try? disk.stat(q)) ?? nil; d.evidence ^= "\(q)|\(s?.size ?? 0)|\(s?.mtime ?? 0)".hashValue }
                d.own = w.own; d.shared = w.shared; d.counted = w.counted; d.files = w.files; x.keys = short(w.keys); x.yours = short(w.yours); x.data = short(w.data); x.cloudOnly = w.cloudOnly; x.unreadable = w.unreadable > 0
                if f.rule.clonesInside { for r in w.repos { switch git?.unsaved(r) { case .some(false): break; case .some(true): x.unsavedClones.append(baseOf(r)); case .none: x.unreadable = true } } } else { x.clones = w.repos.map(baseOf) }
                if !f.rule.cautionIf.isEmpty { x.cautious = ((try? disk.list(f.path)) ?? []).contains { any(f.rule.cautionIf, $0) } }
            }
            if hasGit { x.tracked = tracked.map { $0.contains(rel[i]) }; x.ignored = ignored.flatMap { $0.yes.contains(rel[i]) ? true : $0.no.contains(rel[i]) ? false : nil } }
            let locks = Set(f.up.flatMap { $0.filter { any(f.rule.locks, $0) } }); x.lockFound = f.rule.locks.isEmpty || !locks.isEmpty
            d.rebuild = DevRules.rebuild(f.rule, locks: locks, name: baseOf(f.path)); (d.state, d.reasons) = Self.label(x); out.append((d, x))
        }
        return out
    }

    // MARK: The label

    public static func label(_ f: FolderFacts) -> (DevState, [DevReason]) {
        var keep: [DevReason] = [], check: [DevReason] = []
        if f.isLink { return (.keep, [DevReason("link")]) }
        if f.tracked == true { keep.append(DevReason("tracked")) }
        if let k = f.keys.first { keep.append(DevReason("key", k)) }
        if let y = f.yours.first { keep.append(DevReason("yours", y)) }
        if let r = (f.clones + f.unsavedClones).first { keep.append(DevReason("repo", r)) }
        if f.cloudOnly { keep.append(DevReason("cloud")) }
        if f.unreadable { keep.append(DevReason("unread")) }
        if f.hasGit, f.tracked == nil || f.ignored == nil { keep.append(DevReason("git")) }
        if f.hasGit, f.ignored == false, f.tracked != true { check.append(DevReason("shown")) }
        if !f.hasGit { check.append(DevReason("nogit")) }
        if !f.lockFound { check.append(DevReason("nolock")) }
        if let p = f.programs.first { check.append(DevReason("program", p)) }
        if let d = f.data.first { check.append(DevReason("data", d)) }
        if let c = f.rule.caution { check.append(DevReason("rule", c)) } else if f.cautious { check.append(DevReason("rule", "It can hold the app files and mapping.txt of a release you published")) }
        return (keep.isEmpty ? check.isEmpty ? .ready : .check : .keep, keep + check)
    }

    // MARK: Just before the move

    /// Looks at one folder again. Nil when it is still what the person saw.
    public func check(_ f: DevFolder, in p: DevProject) -> String? {
        let gone = "It changed after the preview, so I left it"
        guard let s = try? disk.stat(f.path) else { return "The folder is no longer there" }; guard s.inode == f.inode, s.isDir else { return gone }
        var up: [[String]] = [], at = p.path; let parts = f.name.split(separator: "/").map(String.init), depth = f.rule.folder.contains("/") ? 2 : 1
        for part in parts.dropLast(depth) + [""] { guard let l = try? disk.list(at) else { return gone }; up.append(l); if !part.isEmpty { at = join(at, part) } }
        let r = f.rule.folder.isEmpty ? { let l = (try? disk.list(f.path)) ?? []; return l.contains("CMakeCache.txt") && !l.contains("CMakeLists.txt") ? Self.cmake : nil }() : Self.rule(f.rule.folder, beside: up.last!, inside: { (try? self.disk.list(f.path)) ?? [] })
        guard r?.id == f.rule.id, up.first!.contains(".git") == p.hasGit, p.gitTop.map({ ((try? disk.stat(join($0, ".git"))) ?? nil) != nil }) ?? true else { return gone }
        var seen = Set<UInt64>(); guard let (now, _) = facts(p, [(f.path, f.rule, up)], &seen, programs(), { false }).first else { return gone }
        guard now.state != .keep, now.evidence == f.evidence, now.state == .ready || Set(now.reasons.map(\.code)).isSubset(of: Set(f.reasons.map(\.code))) else { return gone }
        return nil
    }
}
extension Array where Element: Hashable { func unique() -> [Element] { var s = Set<Element>(); return filter { s.insert($0).inserted } } }
