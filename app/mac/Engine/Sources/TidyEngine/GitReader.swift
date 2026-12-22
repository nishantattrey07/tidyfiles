import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// Asks the Git that is on this Mac. Every question only reads. Nil always means "Git could not answer", and that is never taken as good news.
// The three functions at the end write, and only in Git's own record of one worktree.

public final class GitReader: @unchecked Sendable {
    public let path: String; public var limit = 20.0, most = 32 << 20
    private let temp: String, walls: PrivateFolders
    public init?(path: String? = GitReader.find(), walls: PrivateFolders = .shared) { guard let path else { return nil }; self.path = path; self.walls = walls; temp = join(NSTemporaryDirectory(), "tidyfiles-git-\(UUID().uuidString.prefix(8))") }
    deinit { try? FileManager.default.removeItem(atPath: temp) }

    /// Never /usr/bin/git on a Mac: without developer tools, that one opens an install window.
    public static func find() -> String? {
        #if canImport(Darwin)
        var l: [String] = []; if let d = try? FileManager.default.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link") { l.append(join(d, "usr/bin/git")) }
        l += ["/Library/Developer/CommandLineTools/usr/bin/git", "/opt/homebrew/bin/git", "/usr/local/bin/git", "/Applications/Xcode.app/Contents/Developer/usr/bin/git"]
        #else
        let l = ["/usr/bin/git", "/usr/local/bin/git"]
        #endif
        return l.first { access($0, X_OK) == 0 }
    }

    /// Exit codes in `ok` are answers. Everything else, too much text and too much time are not.
    func run(_ dir: String, _ args: [String], input: Data? = nil, env: [String: String] = [:], ok: Set<Int32> = [0]) -> (code: Int32, out: Data)? {
        if walls.bars(git: dir) { return nil }
        let p = Process(), out = Pipe(), into = Pipe(); p.executableURL = URL(fileURLWithPath: path)
        p.arguments = ["-C", dir, "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "protocol.allow=never", "-c", "maintenance.auto=false", "-c", "gc.auto=0"] + args
        var e = ["GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0", "GIT_NO_LAZY_FETCH": "1", "LC_ALL": "C", "HOME": ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory(), "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"]
        e.merge(env) { $1 }; p.environment = e; p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = input == nil ? FileHandle.nullDevice : into
        let ended = DispatchSemaphore(value: 0), read = DispatchSemaphore(value: 0); p.terminationHandler = { _ in ended.signal() }
        do { try p.run() } catch { return nil }
        final class Box: @unchecked Sendable { var data = Data(), over = false }
        let box = Box(), most = most, h = out.fileHandleForReading
        DispatchQueue.global(qos: .utility).async { while let d = try? h.read(upToCount: 1 << 16), !d.isEmpty { if box.data.count + d.count > most { box.over = true; p.terminate(); break }; box.data.append(d) }; read.signal() }
        if let input { let w = into.fileHandleForWriting; DispatchQueue.global(qos: .utility).async { signal(SIGPIPE, SIG_IGN); try? w.write(contentsOf: input); try? w.close() } }
        let end = DispatchTime.now() + limit
        guard read.wait(timeout: end) == .success, ended.wait(timeout: end) == .success else { p.terminate(); if ended.wait(timeout: .now() + 1) != .success { kill(p.processIdentifier, SIGKILL) }; return nil }
        return box.over || !ok.contains(p.terminationStatus) || p.terminationReason != .exit ? nil : (p.terminationStatus, box.data)
    }
    private func text(_ dir: String, _ args: [String], ok: Set<Int32> = [0]) -> String? { run(dir, args, ok: ok).map { String(decoding: $0.out, as: UTF8.self).trimmingCharacters(in: .newlines) } }
    private func split(_ d: Data) -> [String] { d.split(separator: 0).map { String(decoding: $0, as: UTF8.self) } }

    // MARK: Folders. Paths are given from the top of the repository.

    /// Which of these folders hold committed files.
    public func tracked(_ repo: String, _ paths: [String]) -> Set<String>? {
        guard !paths.isEmpty else { return [] }; var out = Set<String>()
        for some in paths.chunks(200) {
            guard let r = run(repo, ["ls-files", "-z", "--"] + some.map { ":(top,literal,icase)\($0)" }) else { return nil }
            let keys = some.map { ($0, nameKey($0)) }; for f in split(r.out).map(nameKey) { for (p, k) in keys where !out.contains(p) && (f == k || f.hasPrefix(k + "/")) { out.insert(p) } } // the disk does not tell capitals apart, and can spell é in two ways
        }
        return out
    }
    /// Which of these folders Git ignores. A folder that ignores itself counts too. A path that Git can't judge is in neither set.
    public func ignored(_ repo: String, _ paths: [String]) -> (yes: Set<String>, no: Set<String>) {
        var yes = Set<String>(), no = Set<String>()
        func ask(_ l: [String]) -> Bool { guard let r = run(repo, ["check-ignore", "-z", "--stdin"], input: Data(l.map { $0 + "\0" }.joined().utf8), ok: [0, 1]) else { return false }; let y = Set(split(r.out).map(nameKey)); for p in l { if y.contains(nameKey(p)) { yes.insert(p) } else { no.insert(p) } }; return true }
        for some in paths.chunks(500) where !ask(some) { for p in some { _ = ask([p]) } }
        for p in no where !walls.coversReally(join(repo, p)) && GitReader.hidesItself(join(repo, p)) { no.remove(p); yes.insert(p) }
        return (yes, no)
    }
    static func hidesItself(_ dir: String) -> Bool {
        guard let d = FileManager.default.contents(atPath: join(dir, ".gitignore")), d.count < 4096 else { return false }
        return String(decoding: d, as: UTF8.self).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("#") } == ["*"]
    }
    public func lastCommit(_ repo: String) -> Date? { text(repo, ["log", "-1", "--format=%ct"]).flatMap(Double.init).map { Date(timeIntervalSince1970: $0) } }
    /// Work in a clone that is nowhere else: changes, a stash, or commits on no remote and no tag.
    public func unsaved(_ clone: String) -> Bool? {
        guard let s = run(clone, ["status", "--porcelain", "-z", "--untracked-files=normal"]) else { return nil }; if !s.out.isEmpty { return true }
        guard let c = text(clone, ["rev-list", "--count", "--max-count=1", "HEAD", "--branches", "--not", "--remotes", "--tags"]) else { return nil }; if c != "0" { return true }
        guard let t = run(clone, ["show-ref", "--verify", "--quiet", "refs/stash"], ok: [0, 1]) else { return nil }; return t.code == 0
    }

    // MARK: Worktrees

    public struct Tree: Hashable, Sendable { public var path = "", head = "", branch: String?, lock: String?, missing = false, bare = false }
    /// The first one is the main copy.
    public func worktrees(_ repo: String) -> [Tree]? {
        guard let r = run(repo, ["worktree", "list", "--porcelain", "-z"]) else { return nil }
        var out: [Tree] = [], t = Tree()
        for l in r.out.split(separator: 0, omittingEmptySubsequences: false).map({ String(decoding: $0, as: UTF8.self) }) {
            if l.isEmpty { if !t.path.isEmpty { out.append(t) }; t = Tree(); continue }
            let k = l.prefix { $0 != " " }, v = String(l.dropFirst(k.count + 1))
            switch k { case "worktree": t.path = realPath(v) ?? v; case "HEAD": t.head = v; case "branch": t.branch = v.replacingOccurrences(of: "refs/heads/", with: ""); case "locked": t.lock = v; case "prunable": t.missing = true; case "bare": t.bare = true; default: break }
        }
        if !t.path.isEmpty { out.append(t) }
        return out
    }
    /// The folder at a listed path can be something else by now.
    public func common(_ dir: String) -> String? { text(dir, ["rev-parse", "--path-format=absolute", "--git-common-dir"]).flatMap(realPath) }
    public func gitDir(_ dir: String) -> String? { text(dir, ["rev-parse", "--absolute-git-dir"]).flatMap(realPath) }
    /// How many files are changed or new.
    public func changed(_ dir: String) -> Int? {
        guard let r = run(dir, ["status", "--porcelain=v2", "-z", "--untracked-files=normal"]) else { return nil }
        var n = 0, skip = false; for l in split(r.out) { if skip { skip = false; continue }; if l.hasPrefix("#") { continue }; n += 1; skip = l.hasPrefix("2 ") }; return n
    }
    /// Files that Git was told not to look at, so `changed` says nothing about them.
    public func hidden(_ dir: String) -> Int? {
        guard let r = run(dir, ["ls-files", "-v", "-z"]) else { return nil }
        return split(r.out).filter { l in guard let c = l.first, c == "S" || c.isLowercase else { return false }; return access(join(dir, String(l.dropFirst(2))), F_OK) == 0 }.count
    }
    /// Files and folders that Git ignores. A folder ends in "/".
    public func ignoredFiles(_ dir: String) -> [String]? { run(dir, ["ls-files", "--others", "--ignored", "--exclude-standard", "--directory", "-z"]).map { split($0.out) } }
    public func onlyHere(_ dir: String) -> Int? { text(dir, ["rev-list", "--count", "HEAD", "--not", "--remotes"]).flatMap(Int.init) }
    public func hasRemote(_ dir: String) -> Bool? { text(dir, ["remote"]).map { !$0.isEmpty } }
    public func kept(_ repo: String, _ commit: String) -> Bool? { text(repo, ["for-each-ref", "--contains", commit, "--count=1", "refs/heads", "refs/tags", "refs/remotes"]).map { !$0.isEmpty } }
    public func mainBranch(_ repo: String) -> String? {
        if let r = run(repo, ["symbolic-ref", "--quiet", "refs/remotes/origin/HEAD"], ok: [0, 1]), r.code == 0 { return String(decoding: r.out, as: UTF8.self).trimmingCharacters(in: .newlines) }
        return ["refs/heads/main", "refs/heads/master"].first { run(repo, ["show-ref", "--verify", "--quiet", $0]) != nil }
    }
    /// Whether everything in `commit` is in `main`, also when it came in as one squashed commit. The try-out merge is written to a folder of its own.
    public func merged(_ repo: String, _ commit: String, into main: String) -> Bool? {
        guard let a = run(repo, ["merge-base", "--is-ancestor", commit, main], ok: [0, 1]) else { return nil }; if a.code == 0 { return true }
        guard let c = common(repo), let tree = text(repo, ["rev-parse", "\(main)^{tree}"]) else { return nil }
        try? FileManager.default.createDirectory(atPath: temp, withIntermediateDirectories: true)
        guard let m = run(repo, ["merge-tree", "--write-tree", "--no-messages", main, commit], env: ["GIT_OBJECT_DIRECTORY": temp, "GIT_ALTERNATE_OBJECT_DIRECTORIES": join(c, "objects")], ok: [0, 1]) else { return nil }
        return m.code == 0 && String(decoding: m.out, as: UTF8.self).trimmingCharacters(in: .newlines) == tree
    }

    // MARK: Writing in Git's record of one worktree

    public static let reason = "In the Trash, moved by TidyFiles"
    public func lock(_ repo: String, _ path: String) -> Bool { run(repo, ["worktree", "lock", "--reason", GitReader.reason, path]) != nil }
    public func unlock(_ repo: String, _ path: String) -> Bool { run(repo, ["worktree", "unlock", path]) != nil }
    /// Takes away the record of a worktree that TidyFiles moved and that is gone. Says what went wrong, or nil.
    public func dropRecord(_ repo: String, _ path: String) -> String? {
        do { if try Disk().stat(path) != nil { return "Something is at \(path) again, so I left the record" } } catch { return plainError(error) }
        guard let t = worktrees(repo)?.first(where: { $0.path == path }) else { return "Git has no such record any more" }
        guard t.lock == GitReader.reason else { return "TidyFiles did not move this worktree, so I left the record" }
        guard kept(repo, t.head) == true else { return "Its last commit is on no branch, so I left the record" }
        guard unlock(repo, path) else { return "Git could not take the lock off" }
        if run(repo, ["worktree", "remove", path]) != nil { return nil }
        _ = lock(repo, path); return "Git refused to remove the record"
    }
}
extension Array { func chunks(_ n: Int) -> [[Element]] { stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) } } }
