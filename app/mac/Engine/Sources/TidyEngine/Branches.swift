import Foundation

// Old branches: the ones whose work is in the main branch already. A branch can't go to the Trash, so putting one away keeps its last commit under another name
// in the same repository (refs/tidyfiles/branches/…). While that name exists, Git never clears the commits, and Put Back gives the same branch again.
// Nothing here ever talks to a remote.

public struct DevBranch: Identifiable, Hashable, Sendable {
    public var repo: String, name: String, head: String
    public var last: Date? = nil
    /// It came into main as one squashed commit, so its single commits are only here.
    public var squashed = false
    /// Its last commit is also on a remote.
    public var onRemote = false
    public var state = DevState.ready, reasons: [DevReason] = []
    /// Set for a branch that was put away.
    public var ref: String? = nil
    public var id: String { ref.map { repo + " " + $0 } ?? repo + " " + name }
}
extension GitReader {
    static let kept = "refs/tidyfiles/branches/"
    /// Names that teams keep for good, whatever is in them.
    static let lasting = ["main", "master", "trunk", "develop", "development", "dev", "staging", "stage", "production", "prod", "release", "release/*", "releases/*", "hotfix/*", "gh-pages"]

    /// Branches that are in main, without the current one, main itself, lasting names and those that a worktree uses. `others` are branches that are not in main yet.
    public func oldBranches(_ repo: String) -> (old: [DevBranch], others: Int, unknown: Int)? {
        guard let main = mainBranch(repo), let t = run(repo, ["for-each-ref", "--format=%(refname)%00%(objectname)%00%(committerdate:unix)%00%(worktreepath)%00%(symref)%00", "refs/heads"]) else { return nil }
        guard let m = run(repo, ["for-each-ref", "--format=%(refname)", "--merged", main, "refs/heads"]), let busy = halfway(repo) else { return nil }
        let inMain = Set(String(decoding: m.out, as: UTF8.self).split(separator: "\n").map(String.init)), f = String(decoding: t.out, as: UTF8.self).split(separator: "\0", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .newlines) }
        var out: [DevBranch] = [], others = 0, unknown = 0; let own = "refs/heads/" + (main.hasPrefix("refs/remotes/origin/") ? String(main.dropFirst(20)) : String(main.dropFirst(11)))
        for i in stride(from: 0, to: f.count - 5, by: 5) {
            let ref = f[i], name = String(ref.dropFirst(11)); guard ref.hasPrefix("refs/heads/"), ref != own, f[i + 4].isEmpty, !any(GitReader.lasting, name), f[i + 3].isEmpty, !busy.contains(ref) else { continue }
            var b = DevBranch(repo: repo, name: name, head: f[i + 1], last: Double(f[i + 2]).map { Date(timeIntervalSince1970: $0) })
            if !inMain.contains(ref) {
                guard out.count + others < 300, let m = merged(repo, b.head, into: main) else { unknown += 1; continue }; guard m else { others += 1; continue }
                guard let changes = changesAnything(repo, b.head, main) else { unknown += 1; continue }; guard changes else { others += 1; continue } // a commit and its opposite: main never had it
                b.squashed = true }
            if let r = run(repo, ["for-each-ref", "--contains", b.head, "--count=1", "refs/remotes"]) { b.onRemote = !r.out.isEmpty }
            if b.squashed { b.state = .check; b.reasons = [DevReason("squashed")] }; out.append(b)
        }
        return (out.sorted { ($0.last ?? .distantPast) < ($1.last ?? .distantPast) }, others, unknown)
    }
    private func changesAnything(_ repo: String, _ commit: String, _ main: String) -> Bool? {
        guard let b = run(repo, ["merge-base", commit, main], ok: [0, 1]) else { return nil }; if b.code == 1 { return true }
        let base = String(decoding: b.out, as: UTF8.self).trimmingCharacters(in: .newlines); return run(repo, ["diff-tree", "--quiet", base, commit], ok: [0, 1]).map { $0.code == 1 }
    }
    /// Branches that a rebase or bisect in any worktree still needs. They look unused while it runs.
    private func halfway(_ repo: String) -> Set<String>? {
        guard let l = worktrees(repo) else { return nil }; var o = Set<String>()
        for t in l where !t.missing && !t.bare { guard let g = gitDir(t.path) else { return nil }
            if let d = FileManager.default.contents(atPath: join(g, "rebase-merge/update-refs")) { for l in String(decoding: d, as: UTF8.self).split(separator: "\n") where l.hasPrefix("refs/") { o.insert(String(l)) } }
            for f in ["rebase-merge/head-name", "rebase-apply/head-name", "BISECT_START"] { if let d = FileManager.default.contents(atPath: join(g, f)) { let n = String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines); o.insert(n.hasPrefix("refs/") ? n : "refs/heads/" + n) } } }
        return o
    }
    /// Both changes happen together or not at all, and only if the branch is still at the commit that the person saw.
    private func swap(_ repo: String, make: String, drop: String, at commit: String) -> Bool { run(repo, ["update-ref", "--stdin"], input: Data("start\ncreate \(make) \(commit)\ndelete \(drop) \(commit)\nprepare\ncommit\n".utf8)) != nil }

    /// Says what went wrong, or nil.
    public func putAway(_ b: DevBranch) -> String? {
        guard let now = oldBranches(b.repo)?.old.first(where: { $0.name == b.name }), now.head == b.head, now.reasons == b.reasons else { return "It changed after I looked, so I left it" }
        guard let away = putAwayBranches(b.repo) else { return "Git could not answer, so I left it" }
        var n = 1; while away.contains(where: { $0.ref == "\(GitReader.kept)\(n)/\(b.name)" }) { n += 1 }
        return swap(b.repo, make: "\(GitReader.kept)\(n)/\(b.name)", drop: "refs/heads/\(b.name)", at: b.head) ? nil : "Git refused, so the branch is still there"
    }
    public func putAwayBranches(_ repo: String) -> [DevBranch]? {
        guard let t = run(repo, ["for-each-ref", "--format=%(refname) %(objectname) %(committerdate:unix)", GitReader.kept]) else { return nil }
        return String(decoding: t.out, as: UTF8.self).split(separator: "\n").compactMap { l in let f = l.split(separator: " ").map(String.init); guard f.count == 3, let i = f[0].dropFirst(GitReader.kept.count).firstIndex(of: "/") else { return nil }
            return DevBranch(repo: repo, name: String(f[0][f[0].index(after: i)...]), head: f[1], last: Double(f[2]).map { Date(timeIntervalSince1970: $0) }, ref: f[0]) }
    }
    public func putBack(_ b: DevBranch) -> String? {
        guard let ref = b.ref else { return "It was not put away" }
        if run(b.repo, ["show-ref", "--verify", "--quiet", "refs/heads/\(b.name)"]) != nil { return "There is a new branch with this name. Rename that one first." }
        return swap(b.repo, make: "refs/heads/\(b.name)", drop: ref, at: b.head) ? nil : "Git refused, so nothing changed"
    }
}

/// Work in a project that is only on this Mac.
public struct DevWork: Identifiable, Hashable, Sendable {
    public var path: String, name: String, worktreeOf: String?
    public var changed = 0, commits = 0, branches: [String] = [], stashes = 0, remote = true, unknown = false, last: Date?
    public var id: String { path }; public var any: Bool { changed > 0 || commits > 0 || !branches.isEmpty || stashes > 0 || !remote || unknown }
}
extension GitReader {
    /// Changes in this copy, and for a main copy also commits on no remote and stashes of the whole repository.
    public func work(_ p: DevProject) -> DevWork {
        var w = DevWork(path: p.path, name: p.name, worktreeOf: p.worktreeOf, last: p.lastWork)
        if let n = changed(p.path) { w.changed = n } else { w.unknown = true }
        guard p.worktreeOf == nil else { // its branches are counted in the main copy, but a commit on no branch is only here
            guard let on = run(p.path, ["symbolic-ref", "--quiet", "HEAD"], ok: [0, 1]) else { w.unknown = true; return w }
            if on.code == 1 { if let c = run(p.path, ["rev-list", "--count", "HEAD", "--not", "--remotes", "--branches", "--tags"]) { w.commits = Int(String(decoding: c.out, as: UTF8.self).trimmingCharacters(in: .newlines)) ?? 0 } else { w.unknown = true } }
            return w
        }
        guard let r = hasRemote(p.path) else { w.unknown = true; return w }; w.remote = r
        if let s = run(p.path, ["stash", "list", "--format=%H"], ok: [0, 128]) { w.stashes = s.code == 0 ? s.out.split(separator: 10).count : 0 } else { w.unknown = true }
        guard r else { return w } // with no remote, everything is only here
        if let l = run(p.path, ["for-each-ref", "--format=%(refname)", "refs/heads"]) {
            for ref in String(decoding: l.out, as: UTF8.self).split(separator: "\n").map(String.init) { if let c = run(p.path, ["rev-list", "--count", "--max-count=1", ref, "--not", "--remotes"]), String(decoding: c.out, as: UTF8.self).hasPrefix("1") { w.branches.append(String(ref.dropFirst(11))) } else if run(p.path, ["rev-list", "--count", "--max-count=1", ref, "--not", "--remotes"]) == nil { w.unknown = true } }
        } else { w.unknown = true }
        let born = run(p.path, ["rev-parse", "--verify", "--quiet", "HEAD"], ok: [0, 1])?.code == 0
        if let c = run(p.path, ["rev-list", "--count", "--branches"] + (born ? ["HEAD"] : []) + ["--not", "--remotes"]) { w.commits = Int(String(decoding: c.out, as: UTF8.self).trimmingCharacters(in: .newlines)) ?? 0 } else { w.unknown = true }
        return w
    }
}

/// The monthly reminder. It only counts and tells.
public enum DevReminder {
    public static let quietDays = 90, everyDays = 30, least: Int64 = 1 << 30
    public static func due(last: Double, now: Date = Date()) -> Bool { now.timeIntervalSince1970 - last >= Double(everyDays) * 86400 }
    /// Projects nobody touched for 90 days, and what in them is ready to go. Nil when it is too little to mention.
    public static func quiet(_ l: [DevProject], now: Date = Date()) -> (projects: Int, bytes: Int64)? {
        let old = l.filter { !$0.loose && ($0.lastWork ?? now) < now.addingTimeInterval(-Double(quietDays) * 86400) }.map { $0.folders.filter { $0.state != .keep }.reduce(0) { $0 + $1.own } }.filter { $0 > 0 }, sum = old.reduce(0, +)
        return sum >= least ? (old.count, sum) : nil
    }
}
