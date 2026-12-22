import Foundation

// Git worktrees: what is in each one that is nowhere else, and what happens to Git's record when one goes to the Trash.
// The labels say what is known. They never say "safe".

public struct DevTree: Identifiable, Hashable, Sendable {
    /// `repo` is the main copy.
    public var repo: String, path: String, branch: String?, head: String
    public var own: Int64 = 0, shared: Int64 = 0, files = 0, inode: UInt64 = 0, lastWork: Date? = nil, state = DevState.keep, reasons: [DevReason] = []
    /// Everything in it is in the main branch. Nil when nobody can tell.
    public var merged: Bool? = nil
    public var inRoots = true, evidence = 0
    public var id: String { path }; public var name: String { baseOf(path) }
}
/// A worktree that Git still knows and whose folder is gone.
public struct DevRecord: Identifiable, Hashable, Sendable {
    public var repo: String, path: String, branch: String?, head: String
    /// TidyFiles moved it, so TidyFiles may tidy the record.
    public var ours: Bool
    public var id: String { path }
}
public struct TreeFacts: Sendable {
    public var changed: Int? = 0, hidden: Int? = 0, unfinished: String? = nil, lock: String? = nil, alone: Bool? = false, submodules = false
    public var secrets: [String] = [], keepInside: [String] = [], repoInside: [String] = [], programs: [String] = [], shell = false, unread = false
    public var onlyHere: Int? = 0, unknown: [String] = [], checkInside: [String] = []
    /// Changes when any ignored file that is yours appears, goes or changes.
    public var evidence = 0
    public init() {}
}

public final class Worktrees: @unchecked Sendable {
    public let git: GitReader, scan: DevScan; private var disk: Disk { scan.disk }
    public init(git: GitReader, scan: DevScan) { self.git = git; self.scan = scan }

    /// Files that tools leave everywhere. Nobody misses them.
    private static let trivial = [".DS_Store", "*.pyc", "*.log", "*.tsbuildinfo", "next-env.d.ts", ".eslintcache", ".stylelintcache", ".coverage"]

    /// All worktrees of one repository. `known` are projects that were read already. A worktree outside your folders is only named, not read.
    public func trees(of repo: String, roots: [String], known: [String: DevProject] = [:]) -> (trees: [DevTree], records: [DevRecord]) {
        guard let all = git.worktrees(repo), let main = all.first, let common = git.common(repo) else { return ([], []) }
        var trees: [DevTree] = [], records: [DevRecord] = []; let mainBranch = git.mainBranch(repo), running = scan.programs()
        for t in all.dropFirst() where !t.bare {
            let there: Stat?; do { there = try disk.stat(t.path) } catch { continue } // an error is not "gone"
            guard let s = there else {
                records.append(DevRecord(repo: main.path, path: t.path, branch: t.branch, head: t.head, ours: t.lock == GitReader.reason)); continue
            }
            var d = DevTree(repo: main.path, path: t.path, branch: t.branch, head: t.head); d.inode = s.inode
            guard roots.contains(where: { t.path.hasPrefix($0 + "/") }) else { d.inRoots = false; d.reasons = [DevReason("outside", dirOf(t.path))]; trees.append(d); continue }
            guard (try? disk.stat(join(t.path, ".git")))??.isFile == true, git.common(t.path) == common else { continue } // something else is there now
            let p = known[t.path] ?? scan.project(at: t.path); d.lastWork = p?.lastWork
            let (f, w) = facts(t, main.path, all, p, running); d.own = w.own; d.shared = w.shared; d.files = w.files; d.evidence = f.evidence
            (d.state, d.reasons) = Self.label(f)
            if let b = mainBranch, t.branch.map({ "refs/heads/" + $0 }) != b { d.merged = git.merged(main.path, t.head, into: b) }
            trees.append(d)
        }
        return (trees, records)
    }

    private func facts(_ t: GitReader.Tree, _ main: String, _ all: [GitReader.Tree], _ p: DevProject?, _ running: [(name: String, folder: String)]) -> (TreeFacts, Weight) {
        var f = TreeFacts(); f.changed = git.changed(t.path); f.hidden = git.hidden(t.path); f.lock = t.lock; f.onlyHere = git.onlyHere(t.path)
        if t.branch == nil { f.alone = git.kept(main, t.head).map { !$0 } }
        if let g = git.gitDir(t.path) {
            for (n, say) in [("MERGE_HEAD", "merge"), ("rebase-merge", "rebase"), ("rebase-apply", "rebase"), ("CHERRY_PICK_HEAD", "cherry-pick"), ("REVERT_HEAD", "revert"), ("BISECT_LOG", "bisect")] where (try? disk.stat(join(g, n))) ?? nil != nil { f.unfinished = say }
            f.submodules = (try? disk.stat(join(g, "modules"))) ?? nil != nil
        } else { f.changed = nil }
        for r in running where r.folder == t.path || r.folder.hasPrefix(t.path + "/") { if DevScan.shells.contains(r.name) { f.shell = true } else { f.programs.append(r.name) } }

        // Folders in it that a rule knows: their own label counts here too, but only for what would be lost.
        let folders = p?.folders ?? []; f.unread = p == nil || p!.unreadable > 0
        for d in folders { let codes = Set(d.reasons.map(\.code)); if !codes.isDisjoint(with: ["key", "yours", "repo", "cloud", "unread", "git"]) { f.keepInside.append(d.name) } else if !codes.isDisjoint(with: ["data", "rule"]) { f.checkInside.append(d.name) } }

        var seen = Set<UInt64>(); let w = scan.weigh(t.path, look: false, seen: &seen), inFolders = folders.map(\.path)
        f.repoInside = w.repos.filter { r in r != t.path && !inFolders.contains { r == $0 || r.hasPrefix($0 + "/") } }.map { String($0.dropFirst(t.path.count + 1)) }
        f.repoInside += all.filter { !$0.missing && $0.path.hasPrefix(t.path + "/") }.map { String($0.path.dropFirst(t.path.count + 1)) }
        if w.cloudOnly || w.unreadable > 0 { f.unread = true }

        // Ignored files, at any depth: Git names only the top folder.
        guard let l = git.ignoredFiles(t.path) else { f.changed = nil; return (f, w) }
        func same(_ rel: String) -> Bool { let a = join(t.path, rel), b = join(main, rel); return ((try? disk.stat(b)) ?? nil)?.isFile == true && (try? disk.sameBytes(a, b)) == true }
        for e in l {
            let rel = e.hasSuffix("/") ? String(e.dropLast()) : e, path = join(t.path, rel)
            if inFolders.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) { continue }
            let holds = Set(inFolders.filter { $0.hasPrefix(path + "/") }); var mine = false
            scan.walk(path) { q, s, isDir in
                if holds.contains(q) { return false }; guard let s else { f.unread = true; return false }; if isDir || !s.isFile && !s.isLink { return true }
                let n = baseOf(q), r = String(q.dropFirst(t.path.count + 1)), dear = Precious.key(n) || Precious.data(n) || Precious.settings(n); if !dear, any(Self.trivial, n) { return true }
                if s.isFile, same(r) { return true }
                f.evidence ^= "\(r)|\(s.size)|\(s.mtime)".hashValue; if dear { f.secrets.append(r) } else { mine = true }; return true
            }
            if mine { f.unknown.append(rel) }
        }
        f.secrets.sort(); return (f, w)
    }

    public static func label(_ f: TreeFacts) -> (DevState, [DevReason]) {
        var keep: [DevReason] = [], check: [DevReason] = []
        if let n = f.changed, n > 0 { keep.append(DevReason("changed", String(n))) }
        if let n = f.hidden, n > 0 { keep.append(DevReason("hidden", String(n))) }
        if let u = f.unfinished { keep.append(DevReason("unfinished", u)) }
        if let l = f.lock { keep.append(DevReason("locked", l)) }
        if f.alone == true { keep.append(DevReason("alone")) }
        if let s = f.secrets.first { keep.append(DevReason("secret", s)) }
        if let k = f.keepInside.first { keep.append(DevReason("inside", k)) }
        if f.submodules { keep.append(DevReason("submodules")) }
        if let r = f.repoInside.first { keep.append(DevReason("repo", r)) }
        if let p = f.programs.first { keep.append(DevReason("program", p)) }
        if f.unread { keep.append(DevReason("unread")) }
        if f.changed == nil || f.hidden == nil || f.alone == nil || f.onlyHere == nil { keep.append(DevReason("git")) }
        if let n = f.onlyHere, n > 0 { check.append(DevReason("unpushed", String(n))) }
        if !f.unknown.isEmpty { check.append(DevReason("unknown", f.unknown.sorted().prefix(3).joined(separator: ", ") + (f.unknown.count > 3 ? " +\(f.unknown.count - 3)" : ""))) }
        if let c = f.checkInside.first { check.append(DevReason("checkInside", c)) }
        if f.shell { check.append(DevReason("shell")) }
        return (keep.isEmpty ? check.isEmpty ? .ready : .check : .keep, keep + check)
    }

    /// Looks at one worktree again, just before it moves. Nil when it is still what the person saw.
    public func check(_ d: DevTree) -> String? {
        let gone = "It changed after the preview, so I left it"
        guard let s = try? disk.stat(d.path) else { return "The folder is no longer there" }
        guard s.inode == d.inode, let all = git.worktrees(d.repo), let t = all.first(where: { $0.path == d.path }), t.head == d.head, t.branch == d.branch, git.common(d.path) == git.common(d.repo) else { return gone }
        let (f, _) = facts(t, d.repo, all, scan.project(at: d.path), scan.programs()), (state, reasons) = Self.label(f)
        return state == .keep || f.evidence != d.evidence || !Set(reasons).isSubset(of: Set(d.reasons)) ? gone : nil
    }
}
