import Foundation

// Moving files so that nothing can be lost.
//
// The promises, each with a test in MoverTests.swift:
//  1. A file is never overwritten. The system itself refuses the new name if it is taken.
//  2. A file's contents are never deleted.
//  3. The whole plan is on the disk before the first move, and each step is written down before it happens.
//  4. Undo puts every file back, or says exactly which one it could not.
//  5. After a stop in the middle, the journal and the disk together say what happened to every file.

public enum Act: String, Codable, Sendable { case move, trash, copy }
public struct Note: Codable, Hashable, Sendable {
    public var kind: String? = nil; public var sender: String? = nil; public var folder: String? = nil; public var label: String? = nil; public var why: [String]? = nil; public var seen: Bool? = nil
    public init(kind: String? = nil, sender: String? = nil, folder: String? = nil, label: String? = nil, why: [String]? = nil) { self.kind = kind; self.sender = sender; self.folder = folder; self.label = label; self.why = why }
}
public struct Step: Hashable, Sendable {
    public var act: Act; public var from: String; public var to: String; public var size: Int64; public var mtime: Double; public var inode: UInt64; public var note: Note? = nil
    /// A whole folder. It can only go to the Trash, and it is known by its number on the disk: size and date of a folder change for harmless reasons.
    public var folder = false
    public init(_ act: Act = .move, from: String, to: String, size: Int64, mtime: Double, inode: UInt64, note: Note? = nil, folder: Bool = false) { self.act = act; self.from = from; self.to = to; self.size = size; self.mtime = mtime; self.inode = inode; self.note = note; self.folder = folder }
}
public enum StepState: String, Codable, Sendable { case planned, started, done, failed, undoing, undone }
public struct Op: Hashable, Identifiable, Sendable {
    public var i: Int; public var act: Act; public var from: String; public var to: String; public var size: Int64; public var inode: UInt64; public var note: Note? = nil; public var state = StepState.planned; public var why: String? = nil; public var kept: String? = nil; public var back: String? = nil; public var undoWhy: String? = nil; public var folder = false
    public var id: Int { i }
}
public struct Run: Hashable, Identifiable, Sendable {
    public var id: String; public var root: String; public var kind: String; public var at: Double; public var count: Int; public var ops: [Op] = []; public var dirs: [String] = []; public var ended = false; public var planned = false
    public var done: [Op] { ops.filter { $0.state == .done } }
    public var date: Date { Date(timeIntervalSince1970: at / 1000) }
    /// "today 14:20", "yesterday 09:05", "4 Dec 14:20", with the year when it is another one. The clock is the one this Mac uses.
    public func when(now: Date = Date(), calendar c: Calendar = .current, locale: Locale = .current) -> String {
        let t = DateFormatter(), d = DateFormatter(); for f in [t, d] { f.locale = locale; f.timeZone = c.timeZone }; t.dateStyle = .none; t.timeStyle = .short; d.setLocalizedDateFormatFromTemplate(c.component(.year, from: date) == c.component(.year, from: now) ? "dMMM" : "dMMMy")
        let days = c.dateComponents([.day], from: c.startOfDay(for: date), to: c.startOfDay(for: now)).day ?? -1
        return (days == 0 ? "today" : days == 1 ? "yesterday" : d.string(from: date)) + " " + t.string(from: date)
    }
    /// False when a clean-up of code projects reached into more than one of your folders: then no single folder can be named.
    public var inOneFolder: Bool { kind != "code" || done.allSatisfy { $0.from.hasPrefix(root + "/") } }
}
public struct StepResult: Hashable, Sendable { public var i: Int; public var state: String; public var why: String? = nil; public var renamed: String? = nil }

private struct Line: Codable {
    var t: String, v: Int?, id: String?, root: String?, kind: String?, at: Double?, count: Int?, i: Int?, act: Act?, from: String?, to: String?, size: Int64?, mtime: Double?, inode: UInt64?, note: Note?, path: String?, kept: String?, why: String?, recovered: Bool?, folder: Bool?
    init(_ t: String) { self.t = t }
}

public final class Mover: @unchecked Sendable {
    public let disk: Disk, runs: String
    public init(disk: Disk = Disk(), support: String) { self.disk = disk; runs = join(support, "runs") }
    public func file(_ id: String) -> String { join(runs, "\(id).jsonl") }

    private static let enc: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.withoutEscapingSlashes]; return e }()
    private func data(_ l: Line) -> Data { var d = try! Self.enc.encode(l); d.append(10); return d }
    private func log(_ id: String, _ t: String, _ i: Int? = nil, _ set: (inout Line) -> Void = { _ in }) throws { var l = Line(t); l.i = i; set(&l); try disk.append(file(id), data(l)) }

    // MARK: One file

    /// The one place in the app where a file changes its name.
    @discardableResult
    public func safeMove(_ from: String, _ to: String) throws -> String? {
        guard let src = try disk.stat(from) else { throw DiskError(ENOENT) }
        guard src.isFile else { throw DiskError(EPERM, "Not a normal file") }
        if let there = try disk.stat(to) {
            if there.inode == src.inode, there.dev == src.dev, nameKey(from) == nameKey(to) { try disk.renameSame(from, to); return nil } // only the capitals change
            throw DiskError(EEXIST)
        }
        do { try disk.renameExclusive(from, to) } catch let e as DiskError {
            if e.code == EXDEV { return try moveAcrossDisks(from, to) }
            if ![ENOTSUP, EINVAL, ENOSYS].contains(e.code) { throw e }
            // An older disk format: a second name for the same file is also refused when the name is taken.
            try disk.link(from, to)
            guard try disk.sameFile(from, to) else { throw DiskError(EIO, "The new name does not point at the same file, so I left the old one alone") }
            do { try disk.dropName(from) } catch { if (try? disk.sameFile(from, to)) == true { try? disk.dropName(to) }; throw error }
        }
        return nil
    }
    /// Another disk: copy, compare every byte, then set the original aside. Nothing is erased. Says where the original is kept.
    private func moveAcrossDisks(_ from: String, _ to: String) throws -> String {
        try copyChecked(from, to)
        let aside = join(join(dirOf(from), HOLDING), "Moved to another disk")
        try disk.mkdirAll(aside)
        var n = 1, keep = join(aside, baseOf(from))
        while try disk.stat(keep) != nil { n += 1; keep = join(aside, "\(n) \(baseOf(from))") }
        try disk.renameExclusive(from, keep)
        return keep
    }
    public func copyChecked(_ from: String, _ to: String) throws {
        if try disk.stat(to) != nil { throw DiskError(EEXIST) }
        let part = join(dirOf(to), ".tidyfiles-\(UUID().uuidString.prefix(8)).partial")
        defer { if (try? disk.stat(part)) ?? nil != nil { try? disk.dropName(part) } }
        try disk.copyNew(from, part)
        guard try disk.sameBytes(from, part) else { throw DiskError(EIO, "The copy did not match the original") }
        do { try disk.renameExclusive(part, to) } catch let e as DiskError where [ENOTSUP, EINVAL, ENOSYS].contains(e.code) { try disk.link(part, to) }
    }
    /// Make the folder, one level at a time. Says which ones were new. Refuses to follow a link out of the root.
    private func ensureDir(_ root: String, _ dir: String) throws -> [String] {
        var made: [String] = [], at = root
        for part in dir == root ? [] : dir.dropFirst(root.count + 1).split(separator: "/").map(String.init) {
            at = join(at, part)
            let s = try disk.stat(at)
            if s?.isLink == true { throw DiskError(EPERM, "“\(part)” is a link to another place") }
            if let s, !s.isDir { throw DiskError(EEXIST, "“\(part)” is a file, not a folder") }
            if s == nil { try disk.mkdir(at); made.append(at) }
        }
        return made
    }

    // MARK: A whole run

    /// Do an approved list of steps. `roots` are the folders the person chose: nothing may start or land outside them.
    /// `check` looks once more just before each step and throws to leave it. `after` hears how each step that passed the check ended.
    public func run(root: String, also: [String] = [], steps: [Step], kind: String = "sort", id: String = newID(), stopped: () -> Bool = { false }, pause: Double = 0, check: (Step) throws -> Void = { _ in }, after: (Step, Bool) -> Void = { _, _ in }, onStep: (Int, Int) -> Void = { _, _ in }) throws -> (id: String, results: [StepResult]) {
        try disk.mkdirAll(runs)
        var body = Data(), head = Line("run")
        head.v = 2; head.id = id; head.root = root; head.kind = kind; head.at = Date().timeIntervalSince1970 * 1000; head.count = steps.count
        body.append(data(head))
        for (i, s) in steps.enumerated() { var l = Line("plan"); l.i = i; l.act = s.act == .move ? nil : s.act; l.from = s.from; l.to = s.to; l.size = s.size; l.mtime = s.mtime; l.inode = s.inode; l.note = s.note; l.folder = s.folder ? true : nil; body.append(data(l)) }
        body.append(data(Line("planned")))
        try disk.writeNew(file(id), body)
        guard let back = FileManager.default.contents(atPath: file(id)), back == body else { throw DiskError(EIO, "The undo record could not be saved, so nothing was moved.") }
        let roots = [root] + also
        func rootOf(_ p: String) -> String? { p.split(separator: "/").contains("..") ? nil : roots.first { p.hasPrefix($0 + "/") } }
        var results: [StepResult] = [], dirs = Set<String>(), broken = false
        for (i, s) in steps.enumerated() {
            if stopped() { results.append(StepResult(i: i, state: "stopped")); continue }
            if i > 0, pause > 0, s.folder { Thread.sleep(forTimeInterval: pause) }
            // Once something moved, a journal that can't be written (a full disk) must not hide what was done.
            do { try log(id, "start", i) } catch { if i == 0 { throw error }; broken = true; for j in i..<steps.count { results.append(StepResult(i: j, state: "stopped", why: plainError(error))) }; break }
            var began = false, moved = false
            do {
                guard s.act == .copy || rootOf(s.from) != nil, s.act == .trash || rootOf(s.to) != nil else { throw DiskError(EPERM, "It is outside the folder you chose") }
                guard let st = try disk.stat(s.from) else { throw DiskError(ENOENT) }
                guard st.isDir == s.folder, !s.folder || s.act == .trash else { throw DiskError(EPERM, s.folder ? "It is not a folder any more" : "It is a folder, not a file") }
                if s.folder ? st.inode != s.inode : st.size != s.size || abs(st.mtime - s.mtime) > 1 { throw DiskError(EBUSY, "It changed after the preview, so I left it") }
                if s.folder, disk.walls.holds(s.from) { throw PrivateFolders.insideError }
                try check(s); began = true
                var kept: String?, to: String?
                if s.act == .trash { to = try disk.trash(s.from) } else {
                    for d in try ensureDir(rootOf(s.to)!, dirOf(s.to)) where dirs.insert(d).inserted { try log(id, "dir") { $0.path = d } }
                    if s.act == .copy { try copyChecked(s.from, s.to) } else { kept = try safeMove(s.from, s.to) }
                }
                moved = true; after(s, true)
                try log(id, "done", i) { $0.kept = kept; $0.to = to }
                results.append(StepResult(i: i, state: "done"))
            } catch {
                if moved { broken = true; results.append(StepResult(i: i, state: "done")); for j in (i + 1)..<max(i + 1, steps.count) { results.append(StepResult(i: j, state: "stopped", why: plainError(error))) }; break } // it stays "started", and recover settles it
                if began { after(s, false) }
                let why = plainError(error)
                try? log(id, "fail", i) { $0.why = why }
                results.append(StepResult(i: i, state: "failed", why: why))
                if (error as? DiskError)?.stopsAll == true { for j in (i + 1)..<max(i + 1, steps.count) { results.append(StepResult(i: j, state: "stopped", why: why)) }; break }
            }
            onStep(i + 1, steps.count)
        }
        if !broken { do { try log(id, "end") { $0.at = Date().timeIntervalSince1970 * 1000 } } catch { broken = true } }
        if broken, let r = load(id) { _ = try? recover(r) }
        return (id, results)
    }

    /// Read one journal. A half-written last line (power cut) is ignored.
    public static func read(_ body: Data) -> Run? {
        var run: Run?, ops: [Int: Op] = [:]
        let dec = JSONDecoder()
        for raw in body.split(separator: 10) {
            guard let l = try? dec.decode(Line.self, from: Data(raw)) else { continue }
            switch l.t {
            case "run": run = Run(id: l.id ?? "", root: l.root ?? "", kind: l.kind ?? "sort", at: l.at ?? 0, count: l.count ?? 0)
            case "plan": if let i = l.i { ops[i] = Op(i: i, act: l.act ?? .move, from: l.from ?? "", to: l.to ?? "", size: l.size ?? 0, inode: l.inode ?? 0, note: l.note, folder: l.folder ?? false) }
            case "planned": run?.planned = true
            case "dir": if let p = l.path { run?.dirs.append(p) }
            case "end": run?.ended = true
            default:
                guard let i = l.i, var o = ops[i] else { continue }
                switch l.t {
                case "start": o.state = .started
                case "done": o.state = .done; if let k = l.kept { o.kept = k }; if let t = l.to { o.to = t }
                case "fail": o.state = .failed; o.why = l.why
                case "undoing": o.state = .undoing; o.back = l.to
                case "undone": o.state = .undone; o.back = l.to
                case "undo-fail": o.state = .done; o.undoWhy = l.why
                case "forget": o.note = nil
                default: break
                }
                ops[i] = o
            }
        }
        run?.ops = ops.values.sorted { $0.i < $1.i }
        return run?.id.isEmpty == false ? run : nil
    }
    /// All runs, newest first.
    public func list() -> [Run] {
        ((try? disk.list(runs)) ?? []).filter { $0.hasSuffix(".jsonl") }.compactMap { FileManager.default.contents(atPath: join(runs, $0)).flatMap(Self.read) }.sorted { $0.at > $1.at }
    }
    public func load(_ id: String) -> Run? { FileManager.default.contents(atPath: file(id)).flatMap(Self.read) }

    /// After a stop in the middle: look at the disk and settle every step that was started and never finished.
    /// It only ever drops a second name of the same file; it never moves anything new.
    @discardableResult
    public func recover(_ run: Run) throws -> Int {
        var fixed = 0, ops = run.ops, later = false
        // Nobody may look in a private folder, so what happened there is settled when it is not private any more.
        func hidden(_ o: Op) -> Bool { if [o.from, o.to, o.back ?? ""].contains(where: { !$0.isEmpty && disk.walls.coversReally($0) }) { later = true; return true }; return false }
        // A power cut can lose the last lines of the journal although the files did move. The plan itself was flushed, so check it against the disk.
        if !run.ended { for k in ops.indices where ops[k].state == .planned && ops[k].inode != 0 && !hidden(ops[k]) { if ops[k].act == .move, let s = try disk.stat(ops[k].to), s.inode == ops[k].inode { ops[k].state = .started } else if ops[k].folder, try disk.stat(ops[k].from)?.inode != ops[k].inode, inTrash(ops[k]) != nil { ops[k].state = .started } } }
        for o in ops where (o.state == .started || o.state == .undoing) && !hidden(o) {
            let undoing = o.state == .undoing
            if o.folder { // the old place can hold a rebuilt folder by now, so only the number on the disk counts
                let back = try disk.stat(o.from)?.inode == o.inode, t = inTrash(o)
                if undoing { back ? try log(run.id, "undone", o.i) { $0.to = o.from } : try log(run.id, "undo-fail", o.i) { $0.why = "TidyFiles stopped before moving it" } }
                else if back { try log(run.id, "fail", o.i) { $0.why = "TidyFiles stopped before moving it" } } else { try log(run.id, "done", o.i) { $0.to = t } }
                fixed += 1; continue
            }
            let a = undoing ? o.to : o.from, b = undoing ? (o.back ?? o.from) : o.to
            let ea = try disk.stat(a), eb = b.isEmpty ? nil : try disk.stat(b)
            var ok = false, why: String?
            if ea != nil, eb != nil, try disk.sameFile(a, b), a != b { try disk.dropName(b); why = "TidyFiles stopped here, so the file stayed where it was" }
            else if ea == nil, eb != nil { ok = true } else if o.act == .trash, !undoing, ea == nil { ok = true } else if o.act == .copy, !undoing, eb != nil { ok = true }
            else { why = ea != nil ? "TidyFiles stopped before moving it" : "The file is in neither place" }
            if undoing { ok ? try log(run.id, "undone", o.i) { $0.to = b } : try log(run.id, "undo-fail", o.i) { $0.why = why } }
            else { ok ? try log(run.id, "done", o.i) { $0.kept = o.kept } : try log(run.id, "fail", o.i) { $0.why = why } }
            fixed += 1
        }
        if !run.ended, !later { try log(run.id, "end") { $0.at = Date().timeIntervalSince1970 * 1000; $0.recovered = true } }
        return fixed
    }
    /// Where a trashed folder is, by its number on the disk. Nil when it is gone or macOS does not let the app look.
    private func inTrash(_ o: Op) -> String? {
        if !o.to.isEmpty, let s = try? disk.stat(o.to), s.inode == o.inode { return o.to }
        let dir = o.to.isEmpty ? disk.trashFolder : dirOf(o.to); return ((try? disk.list(dir)) ?? []).map { join(dir, $0) }.first { ((try? disk.stat($0)) ?? nil)?.inode == o.inode }
    }
    /// Nil when macOS does not let the app look in the Trash.
    public func stillInTrash(_ o: Op) -> Bool? { inTrash(o) != nil ? true : (try? disk.list(o.to.isEmpty ? disk.trashFolder : dirOf(o.to))) != nil ? false : nil }
    /// Put one folder back. It never makes a folder on the way, and never takes a second name.
    private func undoFolder(_ run: Run, _ o: Op) throws {
        if let s = try disk.stat(o.from) {
            guard s.inode == o.inode else { throw DiskError(EEXIST, "It was rebuilt since. The old one is still in the Trash.") }
            try log(run.id, "undone", o.i) { $0.to = o.from }; return // put back in Finder already
        }
        guard try disk.stat(dirOf(o.from))?.isDir == true else { throw DiskError(ENOENT, "Its project folder is not there any more. Put that back first.") }
        let byHand = DiskError(EPERM, "macOS did not let TidyFiles take it back. Open the Trash, right-click it and choose Put Back.")
        guard let t = inTrash(o) else { throw stillInTrash(o) == false ? DiskError(ENOENT, "It is not in the Trash any more.") : byHand }
        try log(run.id, "undoing", o.i) { $0.to = o.from }
        do { try disk.renameExclusive(t, o.from) } catch let e as DiskError where [EPERM, EACCES].contains(e.code) { throw byHand }
        try log(run.id, "undone", o.i) { $0.to = o.from }
    }
    public func recoverAll() -> Int { list().filter { r in !r.ended || r.ops.contains { $0.state == .started || $0.state == .undoing } }.reduce(0) { $0 + ((try? recover($1)) ?? 0) } }

    /// Put files back. `only` limits it to some steps. Newest first.
    @discardableResult
    public func undo(_ run: Run, only: Set<Int>? = nil, after: (Op) -> Void = { _ in }, onStep: (Int, Int) -> Void = { _, _ in }) -> [StepResult] {
        let todo = run.ops.filter { $0.state == .done && (only == nil || only!.contains($0.i)) }.reversed()
        var out: [StepResult] = []
        for (n, o) in todo.enumerated() {
            do {
                if [o.from, o.to].contains(where: { !$0.isEmpty && disk.walls.coversReally($0) }) { throw PrivateFolders.error } // the record stays, so it can be undone later
                if o.folder { try undoFolder(run, o); after(o); out.append(StepResult(i: o.i, state: "undone")); onStep(n + 1, todo.count); continue }
                if o.act == .trash, try disk.stat(o.to) == nil { throw DiskError(ENOENT, "Open the Trash, right-click the file and choose Put Back") }
                guard try disk.stat(o.to) != nil else {
                    let f = o.inode != 0 ? disk.find(inode: o.inode, under: run.root) : nil
                    throw DiskError(ENOENT, f.map { "You moved it since, to \($0.dropFirst(run.root.count + 1)), so I left it there" } ?? "It is not where I put it any more, so I left things alone")
                }
                if o.act == .copy { // the original never left the card, so the copy goes to the Trash
                    try log(run.id, "undoing", o.i) { $0.to = "" }
                    let t = try disk.trash(o.to); try log(run.id, "undone", o.i) { $0.to = t }
                    out.append(StepResult(i: o.i, state: "undone")); onStep(n + 1, todo.count); continue
                }
                var to = o.from, k = 2
                func onlyCapitals(_ t: String) throws -> Bool { try nameKey(t) == nameKey(o.to) && disk.sameFile(t, o.to) }
                while try disk.stat(to) != nil, try !onlyCapitals(to) {
                    let b = baseOf(o.from), s = stemOf(b); to = join(dirOf(o.from), "\(s) (back \(k))\(b.dropFirst(s.count))"); k += 1
                }
                try log(run.id, "undoing", o.i) { $0.to = to }
                try disk.mkdirAll(dirOf(to))
                _ = try safeMove(o.to, to)
                try log(run.id, "undone", o.i) { $0.to = to }
                out.append(StepResult(i: o.i, state: "undone", renamed: to == o.from ? nil : baseOf(to)))
            } catch {
                let why = plainError(error)
                try? log(run.id, "undo-fail", o.i) { $0.why = why }
                out.append(StepResult(i: o.i, state: "failed", why: why))
            }
            onStep(n + 1, todo.count)
        }
        // Folders this run made are taken away again, but only when they are empty.
        for d in run.dirs.reversed() { disk.rmdirIfEmpty(d) }
        return out
    }

    /// Files this app filed that you moved to another folder since: each one teaches a habit.
    public func manualMoves(_ runs: [Run], limit: Int = 60) -> [(run: String, i: Int, taught: Taught)] {
        var out: [(String, Int, Taught)] = [], looked = 0
        for r in runs { for o in r.ops where o.state == .done && o.act == .move && o.inode != 0 && o.note != nil && looked < limit {
            if disk.walls.coversReally(o.to) || (try? disk.stat(o.to)) ?? nil != nil { continue }
            looked += 1
            guard let p = disk.find(inode: o.inode, under: r.root), o.to.hasPrefix(r.root + "/") else { continue }
            let folder = dirOf(String(p.dropFirst(r.root.count + 1))), was = dirOf(String(o.to.dropFirst(r.root.count + 1)))
            if !folder.isEmpty, folder != was, !folder.hasPrefix(HOLDING) { out.append((r.id, o.i, Taught(sender: o.note?.sender, kind: o.note?.kind, folder: folder, was: was))) }
        } }
        return out
    }
    /// Marks a step as already learned from.
    public func markSeen(_ run: String, _ i: Int) { try? log(run, "forget", i) }
    /// Moves the record of a run to the Trash. The files themselves stay where they are.
    public func forget(_ id: String) { _ = try? disk.trash(file(id)) }
}
public func newID() -> String { let d = Date(); return "\(isoLocal(d))-\(Int(d.timeIntervalSince1970 * 1000) % 86_400_000)-\(UUID().uuidString.prefix(4))" }
