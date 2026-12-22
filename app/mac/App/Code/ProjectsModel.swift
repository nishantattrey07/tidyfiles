import AppKit
import Observation
import SwiftUI
import TidyEngine
import UserNotifications

/// The state of the Code Projects page. It reads only the folders in `settings.devRoots`, and moves only what you ticked and confirmed.
@MainActor @Observable final class ProjectsModel {
    enum Tab: String, CaseIterable, Identifiable { case projects, trees, work, branches, caches; var id: String { rawValue } }
    enum Order: String, CaseIterable, Identifiable { case size, age, name; var id: String { rawValue } }

    @ObservationIgnored private unowned let m: AppModel; @ObservationIgnored private var job: Task<Void, Never>?; @ObservationIgnored private var readAt: Date?
    var list: [DevProject] = []; var trees: [DevTree] = []; var records: [DevRecord] = []; var works: [DevWork] = []; var branches: [DevBranch] = []; var away: [DevBranch] = []; var openBranches = 0; var unclearBranches = 0; var pickedBranches = Set<String>(); var quietOpen = false
    var caches: [DevCache]?; var looking = false
    var reading = false; var moving = false; var tab = Tab.projects; var order = Order.size; var age = 0; var language: String?; var open = Set<String>(); var picked = Set<String>(); var preview = false; var tidy: DevRecord?
    let git = GitReader()
    init(_ m: AppModel) { self.m = m }

    // MARK: The folders you chose

    var roots: [String] { m.settings.devRoots }
    static let usual = ["Developer", "code", "Code", "Projects", "projects", "dev", "src", "workspace", "repos", "Documents/GitHub", "Sites"]
    var offers: [String] { var seen = Set<UInt64>(); return Self.usual.map { join(AppModel.home, $0) }.filter { p in guard let s = (try? m.disk.stat(p)) ?? nil, s.isDir else { return false }; return seen.insert(s.inode).inserted && !roots.contains(p) } }
    func pick() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true; p.prompt = String(localized: "Add Folder"); p.message = String(localized: "Choose the folder that holds your code projects. TidyFiles only looks until you press Move to Trash.")
        p.directoryURL = URL(fileURLWithPath: AppModel.home); if p.runModal() == .OK { for u in p.urls { add(u.path) } }
    }
    func add(_ raw: String) {
        let path = realPath(raw) ?? raw; if m.refusePrivate([path]) { return }
        if let why = DevScan.refuse(path, roots: roots, home: NSHomeDirectory()) { m.toast = Toast(text: String(localized: "I left this folder alone"), detail: Bundle.main.localizedString(forKey: why, value: why, table: nil), bad: true); return }
        m.settings.devRoots = (roots.filter { !$0.hasPrefix(path + "/") } + [path]).sorted(); read()
    }
    func drop(_ root: String) { m.settings.devRoots.removeAll { $0 == root }; read() }

    // MARK: Reading

    func readIfOld() { if !reading, readAt.map({ Date().timeIntervalSince($0) > 600 }) ?? true { read() } }
    func read() {
        job?.cancel(); picked = []; pickedBranches = []; if caches != nil, tab != .caches { caches = nil }; guard !roots.isEmpty else { list = []; trees = []; records = []; works = []; branches = []; away = []; reading = false; readAt = nil; return }
        reading = true; list = []; trees = []; records = []; works = []; branches = []; away = []; openBranches = 0; unclearBranches = 0; let roots = roots, git = git, disk = m.disk
        job = Task {
            let (stream, feed) = AsyncStream.makeStream(of: DevProject.self)
            let work = Task.detached(priority: .utility) { let s = DevScan(git: git, disk: disk, programs: Self.programs); for r in roots { s.projects(in: r, stopped: { Task.isCancelled }) { feed.yield($0) } }; feed.finish() }
            await withTaskCancellationHandler { for await p in stream { if Task.isCancelled { return }; list.append(p) } } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            await readTrees(); guard !Task.isCancelled else { return }; await readMore(); guard !Task.isCancelled else { return }; reading = false; readAt = Date()
        }
    }
    /// What was read before may be in a folder that is private now, or was left out.
    func privacyChanged() { let had = reading || readAt != nil, l = roots.filter { !PrivateFolders.shared.covers($0) }; if l != roots { m.settings.devRoots = l }; caches = nil; if had { read() } }
    func stop() { job?.cancel(); reading = false }
    private func readTrees() async {
        guard let git else { return }; let all = Dictionary(list.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a }), roots = roots, disk = m.disk
        let mains = Array(Set(list.filter { $0.hasGit }.map { $0.worktreeOf ?? $0.path })).sorted()
        let work = Task.detached(priority: .utility) { () -> ([DevTree], [DevRecord]) in
            let w = Worktrees(git: git, scan: DevScan(git: git, disk: disk, programs: Self.programs)); var t: [DevTree] = [], r: [DevRecord] = []
            for p in mains { if Task.isCancelled { break }; var x = w.trees(of: p, roots: roots, known: all)
                // Put back in Finder: the lock from the move is not needed any more.
                let back = x.trees.filter { $0.reasons.contains(DevReason("locked", GitReader.reason)) }; if !back.isEmpty { for b in back { _ = git.unlock(b.repo, b.path) }; x = w.trees(of: p, roots: roots, known: all) }
                t += x.trees; r += x.records }
            return (t, r)
        }
        let (t, r) = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if !Task.isCancelled { trees = t.sorted { ($0.repo, $1.own) < ($1.repo, $0.own) }; records = r }
    }
    /// Unfinished work and old branches: more questions for Git, after the page has its folders.
    private func readMore() async {
        guard let git else { return }; let l = list.filter(\.hasGit)
        let work = Task.detached(priority: .utility) { () -> ([DevWork], [DevBranch], [DevBranch], Int, Int) in
            var w: [DevWork] = [], b: [DevBranch] = [], a: [DevBranch] = [], others = 0, unknown = 0
            for p in l { if Task.isCancelled { break }; let x = git.work(p); if x.any { w.append(x) }; guard p.worktreeOf == nil else { continue }; if let o = git.oldBranches(p.path) { b += o.old; others += o.others; unknown += o.unknown }; a += git.putAwayBranches(p.path) ?? [] }
            return (w.sorted { ($0.last ?? .distantPast) > ($1.last ?? .distantPast) }, b, a, others, unknown)
        }
        let r = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }; if !Task.isCancelled { (works, branches, away, openBranches, unclearBranches) = r }
    }
    /// Looks at the known places for shared caches. Only a press starts it.
    func look() async {
        guard !looking else { return }; looking = true; defer { looking = false }; let git = git, disk = m.disk, home = AppModel.home
        caches = await Task.detached(priority: .userInitiated) { DevCaches.look(home: home, scan: DevScan(git: git, disk: disk, programs: Self.programs)) }.value
    }
    /// The programs that run now and the folder each one works in.
    nonisolated static func programs() -> [(name: String, folder: String)] {
        var pids = [pid_t](repeating: 0, count: 4096); let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))); guard n > 0 else { return [] }; let me = getpid()
        return pids.prefix(min(n, pids.count)).compactMap { p -> (name: String, folder: String, pid: pid_t)? in
            var i = proc_vnodepathinfo(); guard p > 0, p != me, proc_pidinfo(p, PROC_PIDVNODEPATHINFO, 0, &i, Int32(MemoryLayout<proc_vnodepathinfo>.size)) > 0 else { return nil }
            let c = withUnsafePointer(to: &i.pvi_cdir.vip_path) { $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) } }
            var b = [CChar](repeating: 0, count: 256); proc_name(p, &b, 256); return (String(cString: b), c, p)
        }.flatMap { x in [x] + (script(x.name, x.pid).map { [($0, x.folder, x.pid)] } ?? []) }.map { ($0.0, $0.1) }
    }

    /// npm runs as "node" and pip as "python": the script's own name is in the arguments.
    nonisolated private static func script(_ name: String, _ pid: pid_t) -> String? {
        let n = name.lowercased(); guard ["node", "python", "ruby", "php", "bash", "sh"].contains(where: n.hasPrefix) else { return nil }
        var mib = [CTL_KERN, KERN_PROCARGS2, pid], size = 0; guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }; var b = [UInt8](repeating: 0, count: size); guard sysctl(&mib, 3, &b, &size, nil, 0) == 0 else { return nil }
        let words = b.prefix(size).dropFirst(4).split(separator: 0).prefix(6).dropFirst(2).map { String(decoding: $0, as: UTF8.self) } // the program's path, its own name, then the arguments
        if let i = words.firstIndex(of: "-m"), i + 1 < words.count { return words[i + 1] }
        return words.first { !$0.hasPrefix("-") }.map { baseOf($0).replacingOccurrences(of: "-cli.js", with: "").replacingOccurrences(of: ".js", with: "").replacingOccurrences(of: ".cjs", with: "") }
    }

    // MARK: What the page shows

    var total: Int64 { list.reduce(0) { $0 + $1.total } }
    var rebuildable: Int64 { list.reduce(0) { $0 + $1.rebuildable } }
    var history: Int64 { list.reduce(0) { $0 + $1.history } }
    var other: Int64 { list.reduce(0) { $0 + $1.other } }
    struct Lang: Identifiable { var name: String; var own: Int64; var made: Int64; var id: String { name }; var all: Int64 { own + made } }
    var languages: [Lang] {
        var d: [String: Lang] = [:]
        for p in list { for (l, n) in p.own { d[l, default: Lang(name: l, own: 0, made: 0)].own += n }; for f in p.folders { d[f.rule.language, default: Lang(name: f.rule.language, own: 0, made: 0)].made += f.counted } }
        return d.values.sorted { ($0.all, $1.name) > ($1.all, $0.name) }
    }
    var shown: [DevProject] {
        let old = age == 0 ? nil : Date(timeIntervalSinceNow: -Double(age) * 86400)
        let l = list.filter { p in !p.loose && (language == nil || p.own[language!] != nil || p.folders.contains { $0.rule.language == language }) && (old == nil || (p.lastWork ?? .distantPast) < old!) }
        switch order { case .size: return l.sorted { ($0.rebuildable, $1.name) > ($1.rebuildable, $0.name) }; case .age: return l.sorted { ($0.lastWork ?? .distantPast) < ($1.lastWork ?? .distantPast) }; case .name: return l.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    }
    /// Projects with nothing to make again wait behind one line, so the list stays short.
    var quiet: [DevProject] { let l = shown.filter(\.folders.isEmpty); return l.count == shown.count ? [] : l }
    var listed: [DevProject] { let q = quiet; return quietOpen || q.isEmpty ? shown.filter { !$0.folders.isEmpty } + (q.isEmpty ? shown.filter(\.folders.isEmpty) : q) : shown.filter { !$0.folders.isEmpty } }
    var ready: [DevFolder] { shown.flatMap(\.folders).filter { $0.state == .ready } }

    // MARK: Ticks

    func tick(_ id: String, _ on: Bool) { if on { picked.insert(id) } else { picked.remove(id) } }
    func tick(_ p: DevProject, _ on: Bool) { for f in p.folders where f.state == .ready { tick(f.id, on) }; if !on { for f in p.folders { picked.remove(f.id) } } }
    func tickReady() { for f in ready { picked.insert(f.id) } }
    /// A folder inside a ticked worktree goes with it, so it is not counted twice.
    var pickedTrees: [DevTree] { trees.filter { picked.contains($0.id) } }
    var pickedFolders: [(DevFolder, DevProject)] { let t = pickedTrees.map(\.path); return list.flatMap { p in p.folders.filter { f in picked.contains(f.id) && !t.contains { f.path.hasPrefix($0 + "/") } }.map { ($0, p) } } }
    var pickedCaches: [DevCache] { (caches ?? []).filter { picked.contains($0.id) } }
    var pickedCount: Int { pickedTrees.count + pickedFolders.count + pickedCaches.reduce(0) { $0 + $1.parts.count } }
    var pickedSize: Int64 { pickedTrees.reduce(0) { $0 + $1.own } + pickedFolders.reduce(0) { $0 + $1.0.own } + pickedCaches.reduce(0) { $0 + $1.own } }

    // MARK: Moving

    func move() async {
        let f = Dictionary(pickedFolders.map { ($0.0.path, $0) }, uniquingKeysWith: { a, _ in a }), t = Dictionary(pickedTrees.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a }), c = Dictionary(pickedCaches.flatMap { c in c.parts.map { ($0.path, (c, $0)) } }, uniquingKeysWith: { a, _ in a })
        let allowed = roots + c.keys.map(dirOf).sorted(); guard let first = allowed.first, !f.isEmpty || !t.isEmpty || !c.isEmpty else { return }
        moving = true; defer { moving = false }; preview = false; let disk = m.disk, git = git
        let steps = f.values.sorted { $0.0.path < $1.0.path }.map { Step(.trash, from: $0.0.path, to: "", size: $0.0.own, mtime: 0, inode: $0.0.inode, note: Note(kind: "code:" + $0.0.rule.id, folder: $0.1.name, why: [$0.0.rebuild]), folder: true) }
            + t.values.sorted { $0.path < $1.path }.map { Step(.trash, from: $0.path, to: "", size: $0.own, mtime: 0, inode: $0.inode, note: Note(kind: "worktree", folder: baseOf($0.repo), label: $0.repo), folder: true) }
            + c.sorted { $0.key < $1.key }.map { Step(.trash, from: $0.key, to: "", size: $0.value.1.own, mtime: 0, inode: $0.value.1.inode, note: Note(kind: "cache:" + $0.value.0.id, folder: $0.value.0.rule.tool, why: [$0.value.0.rule.back]), folder: true) }
        let scan = DevScan(git: git, disk: disk, programs: Self.programs)
        await m.perform(steps, root: first, also: Array(allowed.dropFirst()), kind: "code", pause: disk.trashReadable ? 0 : 2, check: { s in
            if let (d, p) = f[s.from] { if let w = scan.check(d, in: p) { throw DiskError(EBUSY, w) } }
            else if let d = t[s.from], let git { if let w = Worktrees(git: git, scan: scan).check(d) { throw DiskError(EBUSY, w) }; if !git.lock(d.repo, d.path) { throw DiskError(EIO, "Git could not lock its record, so I left the worktree") } }
            else if let (d, part) = c[s.from] { if let w = DevCaches.check(d, part, scan: scan) { throw DiskError(EBUSY, w) } }
            else { throw DiskError(EPERM) }
        }, after: { s, ok in if !ok, let d = t[s.from] { _ = git?.unlock(d.repo, d.path) } }) { i in String(localized: "Moved \(folders(i.count)) to the Trash. Up to \(sizeText(i.reduce(0) { $0 + steps[$1].size })) comes back when you empty it.") }
        if !c.isEmpty { picked = []; await look() } else { read() }
    }
    /// Whether TidyFiles can still put this worktree back. Nil when macOS does not let it look.
    func inTrash(_ r: DevRecord) -> Bool? { run(of: r).flatMap { m.mover.stillInTrash($0.1) } }
    func run(of r: DevRecord) -> (Run, Op)? { for x in m.runs { if let o = x.done.first(where: { $0.folder && $0.from == r.path }) { return (x, o) } }; return nil }
    func dropRecord(_ r: DevRecord) async {
        guard let git else { return }; let why = await Task.detached { git.dropRecord(r.repo, r.path) }.value
        m.toast = Toast(text: why == nil ? String(localized: "Tidied Git’s record of \(baseOf(r.path))") : String(localized: "The record stays"), detail: told(why), bad: why != nil); read()
    }

    // MARK: Branches

    func putAway() async {
        guard let git else { return }; let l = branches.filter { pickedBranches.contains($0.id) }; guard !l.isEmpty else { return }
        let bad = await Task.detached(priority: .userInitiated) { l.compactMap { b in git.putAway(b).map { (b.name, $0) } } }.value
        m.toast = Toast(text: l.count == bad.count ? String(localized: "Nothing was moved") : l.count - bad.count == 1 ? String(localized: "Put 1 branch away. Its commits stay in the repository.") : String(localized: "Put \(l.count - bad.count) branches away. Their commits stay in the repository."), detail: bad.first.map { "\($0.0): \(told($0.1) ?? "")" }, bad: bad.count == l.count); pickedBranches = []; await readMore()
    }
    func putBack(_ b: DevBranch) async {
        guard let git else { return }; let why = await Task.detached { git.putBack(b) }.value
        m.toast = Toast(text: why == nil ? String(localized: "“\(b.name)” is a branch again") : String(localized: "The branch stays put away"), detail: told(why), bad: why != nil); await readMore()
    }

    // MARK: The monthly reminder

    /// macOS asks for permission when you turn it on.
    func setReminder(_ on: Bool) {
        guard on else { m.settings.devRemind = false; return }
        Task { let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false; m.settings.devRemind = ok; if ok { m.settings.devReminded = Date().timeIntervalSince1970 } else { m.toast = Toast(text: String(localized: "macOS does not allow notifications from TidyFiles"), detail: String(localized: "You can allow them in System Settings, under Notifications."), bad: true) } }
    }
    /// Once an hour while the app runs. It reads at most once a month, and only tells.
    func remindIfDue() async {
        guard m.settings.devRemind, !roots.isEmpty, !reading, DevReminder.due(last: m.settings.devReminded) else { return }; m.settings.devReminded = Date().timeIntervalSince1970
        let roots = roots, git = git, disk = m.disk
        guard let q = await Task.detached(priority: .background, operation: { () -> (projects: Int, bytes: Int64)? in let s = DevScan(git: git, disk: disk, programs: Self.programs); var l: [DevProject] = []; for r in roots { s.projects(in: r) { l.append($0) } }; return DevReminder.quiet(l) }).value else { return }
        let c = UNMutableNotificationContent(); c.title = Self.sentence(q.projects, q.bytes); c.body = String(localized: "Open TidyFiles to look at them. Nothing is cleared by itself."); c.userInfo = ["page": "projects"]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "code-quiet", content: c, trigger: nil))
    }
    static func sentence(_ n: Int, _ bytes: Int64) -> String { n == 1 ? String(localized: "1 project you have not touched for 90 days holds \(sizeText(bytes))") : String(localized: "\(n) projects you have not touched for 90 days hold \(sizeText(bytes))") }
    func openQuiet() { tab = .projects; age = 90; m.page = .projects; Windows.open("main") }
}
