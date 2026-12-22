import AppKit
import Observation
import ServiceManagement
import SwiftUI
import TidyEngine

enum Page: Hashable { case folder(String), search, all, together, map, projects, today, history, clean, rules }

/// One folder on the sort page.
@MainActor @Observable final class Desk: Identifiable {
    enum Phase: Equatable { case idle, reading(Int, Int), ready, sorting, sorted }
    let root: String
    var phase = Phase.idle; var items: [TrayItem] = []; var left: [LeftAlone] = []; var existing: [String] = []; var refused: String?; var denied = false; var runID: String?; var failures: [(String, String)] = []; var looking = false
    var landing: [TrayItem] = [] { didSet { order = Dictionary(landing.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a }) } } // what the last sort moved, kept so the pieces can fly and stay
    var started: Date?; var epoch = 0; var _sets: [CopySet] = []; var order: [String: Int] = [:]
    nonisolated var id: String { root }
    var name: String { baseOf(root) }
    init(_ root: String) { self.root = root }
    var ready: [TrayItem] { items.filter { $0.on && !$0.still } }
    var waiting: [TrayItem] { items.filter { $0.waits } }
    var copies: [TrayItem] { items.filter { $0.copyOf != nil } }
}

struct Toast: Identifiable, Equatable { let id = UUID(); var text: String; var detail: String?; var run: String?; var root: String?; var bad = false }
struct Arrived: Identifiable, Equatable { let id = UUID(); var path: String; var name: String; var was: String; var folder: String; var run: String?; var root: String; var waits = false }

@MainActor @Observable final class AppModel {
    static let shared = AppModel()
    static var home: String { ProcessInfo.processInfo.environment["TIDYFILES_HOME"] ?? NSHomeDirectory() }

    let store: Store, mover: Mover, disk = Disk(), pool = ReaderPool(), meaning = Meaning()
    var settings: Prefs { didSet { if settings != oldValue { save(); if settings.rules != oldValue.rules || settings.memory != oldValue.memory || settings.folderNames != oldValue.folderNames || settings.rename != oldValue.rename || settings.dateAt != oldValue.dateAt || settings.photoGroups != oldValue.photoGroups || settings.fyStart != oldValue.fyStart { replan() } } } }
    @ObservationIgnored var shelf = Shelf()
    var runs: [Run] = []; var desks: [String: Desk] = [:]; var sidebar = true
    var page: Page? { didSet { if page != oldValue { onPage() } } }
    var toast: Toast?; var palette = false; var welcome = false; var viewer: ViewerState?; var why: WhyState?; var rename: [TrayItem] = []; var renameBusy = false
    var query = "" { didSet { if query != oldValue { searchSoon() } } }; var found: [Found] = []; var answer: Answer?; var answering = false; var order: Order?
    var clean: [CleanGroup] = []; var cleaning = false; var cleanedAt: Date?; var arrived: [Arrived] = []; var indexing: (Int, Int)?; var camera: CameraPlan?; var cameraBusy: (Int, Int)?
    var modelState = AppleModel.state; var voiceReady = false; var practice = false; var offers: [RuleOffer] = []
    @ObservationIgnored private var bayes = Bayes(); @ObservationIgnored private var baseline: [String: Set<UInt64>] = [:]; @ObservationIgnored private var index: WordIndex?; @ObservationIgnored private var indexStamp = -1; @ObservationIgnored private var searchTask: Task<Void, Never>?; @ObservationIgnored private var watcher: Watcher?; @ObservationIgnored private var arriving: Set<String> = [];
    private var stamp = 0 // counts up when any file's card changed
    @ObservationIgnored private var listed: (Int, [Card]) = (-1, [])
    @ObservationIgnored var arrivals = ArrivalPanel()
    @ObservationIgnored private(set) lazy var projects = ProjectsModel(self)
    /// Runs that filed files. Folders cleared from code projects are in History only.
    var filings: [Run] { runs.filter { $0.kind != "code" } }

    private init() {
        let env = ProcessInfo.processInfo.environment
        let support = env["TIDYFILES_SUPPORT"] ?? join(NSHomeDirectory(), "Library/Application Support/TidyFiles")
        store = Store(support: support); mover = Mover(support: support); settings = store.load(Prefs.self, "settings.json") ?? Prefs()
    }
    var support: String { store.support }
    var ctx: Context { settings.context(bayes) }
    var sources: [Source] { settings.sources }
    func desk(_ root: String) -> Desk { if let d = desks[root] { return d }; let d = Desk(root); desks[root] = d; return d }
    /// What a folder is called on the page. The practice folder has a name of its own.
    func title(_ root: String, full: Bool = false) -> String { if root == practiceRoot { return full ? String(localized: "Your practice folder") : String(localized: "Practice folder") }; return sources.first { $0.path == root }?.name ?? baseOf(root) }
    func destination(_ root: String) -> String { root }

    // MARK: Start

    func begin() {
        voiceReady = Voice.ready(settings.speech)
        bayes = Bayes(extra: settings.memory.papers); offers = settings.memory.offers()
        let fixed = mover.recoverAll(); runs = mover.list()
        if let c = store.load([Card].self, "cards.json") { shelf = Shelf(c) }
        if let b = store.load([String: [UInt64]].self, "baseline.json") { baseline = b.mapValues(Set.init) }
        if fixed > 0 { toast = Toast(text: String(localized: "TidyFiles had stopped in the middle of a sort"), detail: String(localized: "I checked every file. Nothing is lost, and History shows where each one is.")) }
        if settings.sources.isEmpty { welcome = true } else { page = .folder(settings.sources[0].path); watch(); Task { await indexAll(); await learnFromFinder() } }
        applyLook()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { n in let p = (n.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL)?.path; MainActor.assumeIsolated { if let p { self.mounted(p) } } }
        Task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(90)); await projects.remindIfDue(); try? await Task.sleep(for: .seconds(3600)) } }
        for v in (try? disk.list("/Volumes")) ?? [] { mounted("/Volumes/\(v)") }
    }
    private func save() { store.save(settings, "settings.json") }
    private func saveCards() { let l = shelf.all, s = store; Task.detached(priority: .utility) { s.save(l, "cards.json") } }
    func applyLook() {
        NSApp.appearance = settings.look == "light" ? NSAppearance(named: .aqua) : settings.look == "dark" ? NSAppearance(named: .darkAqua) : nil
        if settings.icon != "marble", let p = Bundle.main.path(forResource: "icon-\(settings.icon)", ofType: "png"), let i = NSImage(contentsOfFile: p) { NSApp.applicationIconImage = i } else { NSApp.applicationIconImage = nil }
        for w in NSApp.windows where w.styleMask.contains(.titled) { w.sharingType = settings.hideFromCapture ? .none : .readOnly }
    }
    func setLogin(_ on: Bool) { do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; settings.atLogin = on } catch { toast = Toast(text: String(localized: "macOS did not change the login setting"), detail: error.localizedDescription, bad: true) } }

    // MARK: Folders

    func addFolder() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true; p.prompt = String(localized: "Add Folder"); p.message = String(localized: "Choose a folder to keep tidy. Nothing moves until you press Sort.")
        p.directoryURL = URL(fileURLWithPath: join(Self.home, "Downloads")); if p.runModal() == .OK { for u in p.urls { add(u.path) } }
    }
    @discardableResult func add(_ raw: String, note: String? = nil, open: Bool = true) -> Bool {
        let path = (raw as NSString).resolvingSymlinksInPath
        if let why = badRoot(path, home: NSHomeDirectory()) { toast = Toast(text: String(localized: "I left this folder alone"), detail: why, bad: true); return false }
        if let o = settings.sources.first(where: { path == $0.path || path.hasPrefix($0.path + "/") }), o.path != path { toast = Toast(text: String(localized: "“\(baseOf(path))” is inside “\(o.name)”"), detail: String(localized: "It is covered already."), bad: true); return false }
        if !settings.sources.contains(where: { $0.path == path }) { settings.sources.append(Source(path, note: note)); rebase(path) }
        if open { page = .folder(path) }; watch(); return true
    }
    func remove(_ s: Source) { settings.sources.removeAll { $0.path == s.path }; touch(); desks[s.path] = nil; shelf.keep([], under: s.path); touch(); saveCards(); if page == .folder(s.path) { page = settings.sources.first.map { .folder($0.path) } }; if settings.sources.isEmpty { welcome = true }; watch() }

    // MARK: Read a folder

    private func onPage() {
        switch page {
        case .folder(let r): let d = desk(r); if d.phase == .idle || (d.phase == .sorted && d.epoch < stamp) { Task { await read(r) } }
        case .clean: if cleanedAt == nil || Date().timeIntervalSince(cleanedAt!) > 120 { Task { await findClean() } }
        case .projects: projects.readIfOld()
        case .search: if query.isEmpty { found = [] }
        default: break
        }
    }
    func refresh() { switch page { case .folder(let r): Task { await read(r) }; case .clean: Task { await findClean() }; case .projects: projects.read(); default: runs = mover.list(); Task { await indexAll() } } }

    func read(_ root: String) async {
        let d = desk(root); if case .reading = d.phase { return }; if d.phase == .sorting { return }
        d.phase = .reading(0, 0); d.refused = nil; d.denied = false; d.landing = []; d.failures = []; d.runID = nil
        let disk = disk
        let s: ScanResult
        do { s = try await Task.detached { try scan(root, disk: disk) }.value } catch { d.denied = true; d.items = []; d.phase = .ready; return }
        d.left = s.left; d.existing = s.folders; d.refused = s.refused; if s.refused != nil { d.items = []; d.phase = .ready; return }
        var cards: [Card] = []; var todo: [FileInfo] = []
        for f in s.files { if let c = shelf.known(f, root: root), c.readAt > 0 { cards.append(c) } else { todo.append(f) } }
        d.phase = .reading(cards.count, s.files.count); plan(d, cards)
        // Files whose type says it all need no reading: they come first, so the page fills at once.
        let quick = todo.filter { Self.needsNoReading($0) }; for f in quick { var c = Card(f, root: root); c.readAt = Date().timeIntervalSince1970; c.label(c.suggest(ctx)); shelf.put(c); cards.append(c) }
        plan(d, cards); d.phase = .reading(cards.count, s.files.count)
        let slow = todo.filter { !Self.needsNoReading($0) }, bag = Bag(cards)
        await pool.read(slow) { f, r in await self.took(f, r, root: root, bag: bag, desk: d, total: s.files.count) }
        cards = await bag.all; await pool.rest()
        let infos = cards.map(\.info), sets = await Task.detached { copies(infos, disk: disk) }.value
        plan(d, cards, sets); d.phase = .ready; d.epoch = stamp; touch(); saveCards()
        await lookCloser(d)
        // Files saved a moment ago were left out. Look once more when they have settled, unless you are at work on the list.
        if s.left.contains(where: { $0.why.hasPrefix("It changed a moment ago") }) { Task { try? await Task.sleep(for: .seconds(6)); if case .folder(root) = self.page, d.phase == .ready, !d.items.contains(where: { $0.byHand }), self.why == nil, self.viewer == nil { await self.read(root) } } }
    }
    static func needsNoReading(_ f: FileInfo) -> Bool { ["installer", "archive", "code", "font", "design", "other"].contains(f.group) || f.ext == "mobi" || f.ext == "azw3" }
    private actor Bag { var all: [Card]; init(_ c: [Card]) { all = c }; func add(_ c: Card) -> Int { all.append(c); return all.count } }
    private func took(_ f: FileInfo, _ r: Reading, root: String, bag: Bag, desk d: Desk?, total: Int) async {
        let c = card(f, r, root: root); let n = await bag.add(c); shelf.put(c)
        guard let d else { return }; d.phase = .reading(n, total)
        if n < 60 || n % 12 == 0 { plan(d, await bag.all) }
    }
    private func card(_ f: FileInfo, _ r: Reading, root: String) -> Card {
        var c = Card(f, root: root); c.keep(r); c.readAt = Date().timeIntervalSince1970
        if settings.eventsForPhotos, c.group == "image", let day = c.takenDate { c.event = Events.at(day, c.takenTime) }
        c.label(c.suggest(ctx)); return c
    }
    private func plan(_ d: Desk, _ cards: [Card], _ sets: [CopySet]? = nil) {
        let made = makeTray(cards.sorted { $0.mtime > $1.mtime }, ctx: ctx, copies: sets ?? d.copySets, leaveOut: Set(settings.leaveOut), before: d.items); if let sets { d.copySets = sets }
        d.items = settle(made, root: d.root, existing: d.existing, disk: disk)
    }
    /// Rules or habits changed: work the list out again. Nothing is read twice.
    func replan() { for d in desks.values where d.phase == .ready { plan(d, d.items.map(\.card)) }; for c in shelf.all { var c = c; c.label(c.suggest(ctx)); shelf.put(c) }; touch() }
    private func replace(_ d: Desk, _ c: Card) { shelf.put(c); plan(d, d.items.map { $0.id == c.path ? c : $0.card }) }

    /// Second look at what the first readers were not sure about: voice notes, then Apple's model. One file at a time.
    private func lookCloser(_ d: Desk) async {
        d.looking = true; defer { d.looking = false }
        for it in d.items where d.phase == .ready {
            var c = it.card
            if ["audio", "video"].contains(c.group), c.segments.isEmpty, c.how != "speech", voiceReady, (c.duration ?? 0) < 3600, it.card.kind != "screenrec" { c = await hear(c); if d.phase == .ready { replace(d, c) } }
            else if settings.appleModel, modelState == .ready, c.says == nil, it.waits || (c.kind == "letter" && isUnclear(c.name)), c.text.count > 20 { c.says = await AppleModel.facts(c.text, name: c.name) ?? ModelSays(); if d.phase == .ready { replace(d, c) } }
        }
        saveCards()
    }
    private func hear(_ c: Card) async -> Card {
        var c = c; let s = await Voice.listen(c.path, lang: settings.speech); c.segments = s; c.text = s.map(\.text).joined(separator: "\n"); c.how = "speech"
        if let first = s.first?.text { c.ownTitle = headline(c.text) ?? squash(first).head(60) }; c.label(c.suggest(ctx)); shelf.put(c); return c
    }

    // MARK: Changes on the list

    func change(_ d: Desk, _ id: String, _ fn: (inout TrayItem) -> Void) { guard let i = d.items.firstIndex(where: { $0.id == id }) else { return }; fn(&d.items[i]); d.items = settle(d.items, root: d.root, existing: d.existing, disk: disk) }
    func setName(_ d: Desk, _ id: String, _ raw: String) { let ext = d.items.first { $0.id == id }?.card.ext ?? "", s = cleanStem(raw.hasSuffix(".\(ext)") ? String(raw.dropLast(ext.count + 1)) : raw, ext: ext); if !s.isEmpty { change(d, id) { $0.stem = s; $0.byHand = true; $0.on = true } } }
    /// "It's something else": file it there, and remember for next time.
    func setFolder(_ d: Desk, _ id: String, _ folder: String, remember: Bool = true) {
        guard let it = d.items.first(where: { $0.id == id }) else { return }; let f = cleanFolder(folder); guard !f.isEmpty else { return }
        change(d, id) { $0.folder = f; $0.byHand = true; $0.on = true; $0.copyOf = nil }
        if remember { settings.memory.learn([Taught(sender: it.plan.sender, kind: it.card.kind, folder: f, was: it.plan.folder)]); offers = settings.memory.offers() }
    }
    func leaveOut(_ d: Desk, _ id: String) { settings.leaveOut.append(id); d.items.removeAll { $0.id == id } }
    func accept(_ o: RuleOffer) { if let r = try? parseRule(o.text) { settings.rules.append(r) }; decline(o) }
    func decline(_ o: RuleOffer) { settings.memory.offered.append(o.id); offers = settings.memory.offers() }

    // MARK: Sort and undo

    func sort(_ root: String) async {
        let d = desk(root); guard d.phase == .ready, !d.ready.isEmpty else { return }
        let go = d.ready, list = steps(go, root: root), mover = mover
        d.landing = go; d.started = Date(); d.phase = .sorting; Sound.play("set", settings)
        let rest = settings.motion && (!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Shots.on) ? 2.6 : 0.2
        async let pause: Void? = try? await Task.sleep(for: .seconds(rest))
        let out: (id: String, results: [StepResult])
        do { out = try await Task.detached(priority: .userInitiated) { try mover.run(root: root, steps: list, kind: "sort") }.value } catch { d.phase = .ready; d.landing = []; toast = Toast(text: String(localized: "Nothing was moved"), detail: plainError(error), bad: true); return }
        _ = await pause
        finish(d, go, list, out); Sound.play("done", settings)
        let n = out.results.filter { $0.state == "done" }.count, places = Set(go.map(\.folder)).count
        toast = Toast(text: String(localized: "Sorted \(files(n)) into \(folders(places))"), detail: d.failures.isEmpty ? nil : String(localized: "\(d.failures.count) stayed where they were"), run: out.id, root: root)
    }
    private func finish(_ d: Desk, _ go: [TrayItem], _ list: [Step], _ out: (id: String, results: [StepResult])) {
        let ok = Set(out.results.filter { $0.state == "done" }.map(\.i)); var taught: [Taught] = []
        for (i, it) in go.enumerated() {
            if ok.contains(i) { follow(it.card, to: list[i].to, root: d.root); if !it.byHand, it.copyOf == nil, it.plan.sure { taught.append(Taught(sender: nil, kind: it.card.kind, folder: it.folder, was: it.folder, text: it.card.text, approved: true)) } }
            else if let r = out.results.first(where: { $0.i == i }) { d.failures.append((it.card.name, r.why ?? "")) }
        }
        settings.memory.learn(taught); bayes = Bayes(extra: settings.memory.papers)
        let gone = Set(go.enumerated().filter { ok.contains($0.offset) }.map(\.element.id)); d.items.removeAll { gone.contains($0.id) }; d.landing.removeAll { !gone.contains($0.id) }
        d.runID = out.id; d.phase = .sorted; runs = mover.list(); touch(); d.epoch = stamp; saveCards()
    }
    /// The card goes with its file.
    private func follow(_ c: Card, to path: String, root: String) { var c = c; shelf.drop(c.path); c.path = path; c.name = baseOf(path); c.root = root; c.folder = dirOf(String(path.dropFirst(root.count + 1))); if let s = try? disk.stat(path) { c.mtime = s.mtime; c.inode = s.inode; c.size = s.size }; shelf.put(c) }

    func undo(_ id: String, only: Set<Int>? = nil) async {
        guard let r = mover.load(id) else { return }; let mover = mover
        let git = r.kind == "code" ? projects.git : nil
        let out = await Task.detached(priority: .userInitiated) { mover.undo(r, only: only, after: { o in if o.note?.kind == "worktree", let repo = o.note?.label { _ = git?.unlock(repo, o.from) } }) }.value
        for x in out where x.state == "undone" { if let o = r.ops.first(where: { $0.i == x.i }), let c = shelf.cards[o.to] { follow(c, to: x.renamed.map { join(dirOf(o.from), $0) } ?? o.from, root: r.root) }; if let o = r.ops.first(where: { $0.i == x.i }) { baseline[r.root, default: []].insert(o.inode) } }
        saveBaseline(); runs = mover.list(); touch(); saveCards(); arrived.removeAll { $0.run == id }
        let bad = out.filter { $0.state == "failed" }, n = out.count - bad.count; Sound.play("undo", settings)
        toast = Toast(text: String(localized: "Put \(r.kind == "code" ? folders(n) : files(n)) back"), detail: bad.first.map { b in "\(told(b.why) ?? "")\(bad.count > 1 ? " (+\(bad.count - 1))" : "")" }, bad: !bad.isEmpty)
        for d in desks.values where d.root == r.root || r.root.hasPrefix(d.root) { d.phase = .idle }
        if page == .folder(r.root) { await read(r.root) } else if page == .clean { await findClean() } else if r.kind == "code", !projects.roots.isEmpty { projects.read(); if projects.caches != nil { await projects.look() } }
    }
    func forgetHistory(before: Date) { for r in runs where r.date < before { mover.forget(r.id) }; runs = mover.list() }

    /// Runs steps made anywhere else (clean up, commands, renames) and remembers them in History.
    @discardableResult func perform(_ list: [Step], root: String, also: [String] = [], kind: String, pause: Double = 0, check: @escaping (Step) throws -> Void = { _ in }, after: @escaping (Step, Bool) -> Void = { _, _ in }, say: (Set<Int>) -> String) async -> Bool {
        guard !list.isEmpty else { return false }; let mover = mover
        do {
            let out = try await Task.detached(priority: .userInitiated) { try mover.run(root: root, also: also, steps: list, kind: kind, pause: pause, check: check, after: after) }.value
            let done = Set(out.results.filter { $0.state == "done" }.map(\.i)), roots = settings.sources.map(\.path)
            for (i, s) in list.enumerated() where done.contains(i) { if s.folder { for p in shelf.cards.keys where p.hasPrefix(s.from + "/") { shelf.drop(p) } } else if s.act == .trash { shelf.drop(s.from) } else if let c = shelf.cards[s.from], let r = roots.first(where: { s.to.hasPrefix($0 + "/") }) { follow(c, to: s.to, root: r) } }
            runs = mover.list(); touch(); saveCards(); let bad = out.results.first { $0.state != "done" }
            toast = Toast(text: say(done), detail: told(bad?.why), run: done.isEmpty ? nil : out.id, root: root, bad: done.isEmpty)
            for d in desks.values where d.phase == .sorted || d.phase == .ready { d.phase = .idle }; return !done.isEmpty
        } catch { toast = Toast(text: String(localized: "Nothing was moved"), detail: plainError(error), bad: true); return false }
    }
    func rootOf(_ p: String) -> String? { settings.sources.map(\.path).first { p.hasPrefix($0 + "/") } }

    // MARK: Everything you have: index, search, answers

    private func touch() { stamp += 1 }
    var cards: [Card] {
        let on = Set(settings.sources.filter(\.on).map(\.path)); if listed.0 == stamp { return listed.1 }
        let l = shelf.all.filter { on.contains($0.root) }; listed = (stamp, l); return l
    }
    /// Reads what is already in your folders, so search and clean up know it too. Quiet, and only when the Mac has room for it.
    func indexAll() async {
        guard indexing == nil else { return }; let disk = disk
        for s in settings.sources where s.on {
            let root = s.path, files = await Task.detached(priority: .utility) { walk(root, disk: disk) }.value; shelf.keep(Set(files.map(\.path)), under: root)
            var todo: [FileInfo] = []; for f in files { if let c = shelf.known(f, root: root), c.readAt > 0 { continue }; if Self.needsNoReading(f) { var c = Card(f, root: root); c.readAt = 1; c.label(c.suggest(ctx)); shelf.put(c) } else { todo.append(f) } }
            touch(); var n = 0; let total = todo.count; if total > 0 { indexing = (0, total) }
            for part in stride(from: 0, to: total, by: 24) {
                while ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState == .serious { try? await Task.sleep(for: .seconds(20)) }
                await pool.read(Array(todo[part..<min(total, part + 24)])) { f, r in await MainActor.run { self.shelf.put(self.card(f, r, root: root)) } }; n = min(total, part + 24); indexing = (n, total); touch()
            }
            indexing = nil
        }
        await pool.rest(); saveCards(); if settings.meaning { await measure() }; publishWidget()
    }
    private func measure() async {
        let todo = shelf.all.filter { $0.vecs.isEmpty && !Self.needsNoReading($0.info) }, m = meaning; guard !todo.isEmpty else { return }
        for part in stride(from: 0, to: todo.count, by: 40) { let l = Array(todo[part..<min(todo.count, part + 40)]); let v = await Task.detached(priority: .background) { l.map { ($0.path, m.vectors($0)) } }.value; for (p, x) in v { if var c = shelf.cards[p] { c.vecs = x; shelf.put(c) } } }
        touch(); saveCards()
    }
    func ready() async -> WordIndex { if let i = index, indexStamp == stamp { return i }; let c = cards, s = stamp; let i = await Task.detached(priority: .userInitiated) { WordIndex(c) }.value; index = i; indexStamp = s; return i }
    private func searchSoon() {
        searchTask?.cancel(); let q = query.trimmingCharacters(in: .whitespaces); answer = nil; order = nil
        if q.isEmpty { found = []; return }
        searchTask = Task { try? await Task.sleep(for: .milliseconds(140)); if Task.isCancelled { return }; await look(q) }
    }
    func look(_ q: String) async {
        let i = await ready(), m = meaning, on = settings.meaning; order = parseOrder(q, i.docs)
        let r = await Task.detached(priority: .userInitiated) { search(i, q, meaning: on ? m.closeness(q) : nil) }.value; if Task.isCancelled { return }
        found = r; guard isQuestion(q) else { return }
        answer = TidyEngine.answer(q, r)
        // The model may say it better, but only with numbers that are really in the files.
        if settings.appleModel, modelState == .ready, !r.isEmpty, answer?.quote == true || answer?.text.hasPrefix("The closest") == true {
            answering = true; defer { answering = false }; let p = askPrompt(q, r)
            if let t = await AppleModel.write(p.text, instructions: p.instructions), !Task.isCancelled, checked(t, r), !t.contains("do not say") { answer = Answer(text: squash(Rx(#"\s*\[\d\]"#).sub(t, "")), from: Array(r.prefix(3).map(\.card)), moment: answer?.moment) }
        }
    }

    // MARK: Clean up

    func findClean() async {
        cleaning = true; defer { cleaning = false; cleanedAt = Date() }
        let l = cards, d = disk, home = Self.home; var o = CleanOptions(); o.screenshotDays = settings.clean["screenshots"] ?? 60; o.oldDays = settings.clean["old"] ?? 180; o.bigMB = settings.clean["large"] ?? 200; o.ignore = Set(settings.cleanIgnore); let opt = o
        clean = await Task.detached(priority: .userInitiated) {
            let live = l.filter { ((try? d.stat($0.path)) ?? nil) != nil && !$0.folder.hasPrefix(HOLDING) }
            let apps = ["/Applications", join(home, "Applications"), "/Applications/Utilities"].flatMap { (try? d.list($0)) ?? [] }.filter { $0.hasSuffix(".app") }
            return cleanUp(live, apps: apps, copies: copies(live.map(\.info), disk: d), opened: { f in MDItemCreateWithURL(nil, URL(fileURLWithPath: f.path) as CFURL).flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date }.map { $0.timeIntervalSince1970 * 1000 } }, options: opt)
        }.value
    }
    func setAside(_ l: [CleanItem], trash: Bool = false) async {
        for (root, items) in Dictionary(grouping: l, by: { rootOf($0.file.path) ?? "" }) where !root.isEmpty {
            var used = Set(((try? disk.list(join(root, HOLDING))) ?? []).map(nameKey))
            let s = items.map { i -> Step in
                let f = i.file; if trash { return Step(.trash, from: f.path, to: "", size: f.size, mtime: f.mtime, inode: f.inode, note: Note(kind: "clean", folder: String(localized: "Trash"), why: [i.reason])) }
                var n = f.name; var k = 2; while !used.insert(nameKey(n)).inserted { let st = stemOf(f.name); n = "\(st) \(k)\(f.name.dropFirst(st.count))"; k += 1 }
                return Step(from: f.path, to: join(join(root, HOLDING), n), size: f.size, mtime: f.mtime, inode: f.inode, note: Note(kind: "clean", folder: HOLDING, why: [i.reason]))
            }
            let size = sizeText(items.reduce(0) { $0 + $1.file.size })
            await perform(s, root: root, kind: "clean") { trash ? String(localized: "Moved \(files($0.count)) to the Trash (\(size))") : String(localized: "Set \(files($0.count)) aside (\(size))") }
        }
        await findClean()
    }
    func carryOut(_ o: Order, _ picked: Set<String>) async {
        let l = o.cards.filter { picked.contains($0.path) }
        if o.command == .rename { rename = settle(renameTray(l, ctx: ctx), root: "", existing: []); await renameNow(); return }
        for (root, c) in Dictionary(grouping: l, by: \.root) {
            var t: [TrayItem] = c.map { TrayItem(card: $0, plan: $0.suggest(ctx), folder: "", stem: stemOf($0.name)) }
            if case .move(let f) = o.command { for i in t.indices { t[i].folder = f }; t = settle(t, root: root, existing: (try? disk.list(root)) ?? [], disk: disk) }
            let s = t.map { i in let c = i.card; return o.command == .trash ? Step(.trash, from: c.path, to: "", size: c.size, mtime: c.mtime, inode: c.inode, note: Note(kind: c.kind, folder: String(localized: "Trash"), why: [o.what])) : Step(from: c.path, to: join(join(root, i.folder), i.final), size: c.size, mtime: c.mtime, inode: c.inode, note: Note(kind: c.kind, sender: c.sender, folder: i.folder, why: [String(localized: "You asked: \(o.what)")])) }
            await perform(s, root: root, kind: "command") { String(localized: "Moved \(files($0.count))") }
        }
        query = ""; palette = false
    }

    // MARK: Rename in place, from Finder or from the window

    func startRename(_ paths: [String]) async {
        renameBusy = true; rename = []; defer { renameBusy = false }
        let files = paths.compactMap { p -> FileInfo? in guard let s = try? disk.stat(p), s.isFile, !s.cloudOnly else { return nil }; return withStat(FileInfo(path: p), s) }.prefix(300)
        for f in files { if let c = shelf.known(f, root: dirOf(f.path)), c.readAt > 1 { addRename(c) } else if Self.needsNoReading(f) { addRename(card(f, Reading(), root: dirOf(f.path))) } }
        let have = Set(rename.map(\.id)); await pool.read(files.filter { !have.contains($0.path) }) { f, r in
            var c = await self.card(f, r, root: dirOf(f.path)); if c.group == "audio", await self.voiceReady { c = await self.hear(c) }
            if await self.settings.appleModel, await self.modelState == .ready, c.sayable { c.says = await AppleModel.facts(c.text, name: c.name) }; await self.addRename(c)
        }
        await pool.rest()
    }
    private func addRename(_ c: Card) { rename = resettle(rename + renameTray([c], ctx: ctx)) }
    func resettle(_ l: [TrayItem]) -> [TrayItem] { Dictionary(grouping: l, by: { dirOf($0.id) }).flatMap { settle($1, root: $0, existing: [], disk: disk) }.sorted { $0.card.name.localizedStandardCompare($1.card.name) == .orderedAscending } }
    func renameNow() async {
        for (dir, l) in Dictionary(grouping: rename.filter { $0.on && !$0.still }, by: { dirOf($0.id) }) {
            let s = l.map { Step(from: $0.id, to: join(dir, $0.final), size: $0.card.size, mtime: $0.card.mtime, inode: $0.card.inode, note: Note(kind: $0.card.kind, sender: $0.plan.sender, folder: baseOf(dir), label: $0.plan.label, why: $0.plan.why)) }
            await perform(s, root: dir, kind: "rename") { String(localized: "New names for \(files($0.count))") }
        }
        rename = []
    }

    // MARK: New files, filed as they arrive

    func rebase(_ root: String) { baseline[root] = Set(((try? disk.list(root)) ?? []).compactMap { (try? disk.stat(join(root, $0)))?.inode }); saveBaseline() }
    private func saveBaseline() { store.save(baseline.mapValues(Array.init), "baseline.json") }
    func setAuto(_ on: Bool) { if on { for s in settings.sources { rebase(s.path) } }; settings.auto = on; watch() }
    func watch() {
        let l = settings.sources.filter { $0.on }.map(\.path); watcher?.stop(); watcher = l.isEmpty ? nil : Watcher(l + (settings.mail ? [Self.mailFolder] : [])) { changed in Task { @MainActor in await self.changed(changed) } }
        if settings.auto { Task { for s in self.settings.sources { await self.arrive(s.path) } } }
    }
    static var mailFolder: String { join(NSHomeDirectory(), "Library/Containers/com.apple.mail/Data/Library/Mail Downloads") }
    private func changed(_ roots: Set<String>) async {
        if settings.mail, roots.contains(where: { $0.hasPrefix(Self.mailFolder) }) { bringMail() }
        for r in roots { if settings.auto, settings.sources.contains(where: { $0.path == r && $0.auto }) { await arrive(r) } else if case .folder(r) = page, NSApp.isActive == false, desk(r).phase == .ready { desk(r).phase = .idle; await read(r) } }
    }
    /// Attachments that you open in Mail land in Mail's own folder. A copy comes to the first folder; Mail keeps its own.
    private func bringMail() {
        guard let to = settings.sources.first?.path else { return }; var seen = baseline["mail"] ?? []
        let l = walk(Self.mailFolder, disk: disk, maxDepth: 2).filter { !seen.contains($0.inode) }; for f in l { seen.insert(f.inode); if Date().timeIntervalSince1970 * 1000 - f.birth < 86_400_000, ((try? disk.stat(join(to, f.name))) ?? nil) == nil { try? mover.copyChecked(f.path, join(to, f.name)) } }
        baseline["mail"] = seen; saveBaseline()
    }
    func arrive(_ root: String) async {
        guard settings.auto, arriving.insert(root).inserted else { return }; defer { arriving.remove(root) }
        let disk = disk, base = baseline[root] ?? []
        guard let s = try? await Task.detached(operation: { try scan(root, disk: disk) }).value, s.refused == nil else { return }
        let fresh = s.files.filter { !base.contains($0.inode) }
        if s.left.contains(where: { l in l.kind == "partial" && Date().timeIntervalSince1970 * 1000 - (((try? disk.stat(join(root, l.name))) ?? nil)?.mtime ?? 0) < 1_200_000 }) { Task { try? await Task.sleep(for: .seconds(6)); await self.arrive(root) } } // look again when it has finished
        guard !fresh.isEmpty, desk(root).phase != .sorting else { return }
        for f in fresh {
            var r = Reading(); if !Self.needsNoReading(f) { let b = Bag([]); await pool.read([f]) { _, x in _ = await b.add({ var c = Card(f, root: root); c.keep(x); return c }()) }; r = await b.all.first?.reading ?? r }
            var c = card(f, r, root: root); if c.group == "audio", voiceReady { c = await hear(c) }
            if settings.appleModel, modelState == .ready, !c.suggest(ctx).sure, c.sayable { c.says = await AppleModel.facts(c.text, name: c.name) }
            baseline[root, default: []].insert(f.inode); shelf.put(c)
            let twins = shelf.all.filter { $0.root == root && $0.path != f.path && $0.size == f.size }.map(\.info) + [f], sets = await Task.detached { copies(twins, disk: disk) }.value.filter { $0.extra.contains { $0.path == f.path } }
            var t = settle(makeTray([c], ctx: ctx, copies: sets), root: root, existing: s.folders, disk: disk); guard !t.isEmpty else { continue }
            if t[0].waits || !t[0].on { show(Arrived(path: f.path, name: f.name, was: f.name, folder: "", run: nil, root: root, waits: true)); if desk(root).phase == .ready { desk(root).phase = .idle }; continue }
            t[0].on = true; let step = steps(t, root: root); guard let one = step.first, let out = try? mover.run(root: root, steps: step, kind: "auto"), out.results.first?.state == "done" else { continue }
            follow(c, to: one.to, root: root); show(Arrived(path: one.to, name: baseOf(one.to), was: f.name, folder: t[0].folder, run: out.id, root: root))
            if case .folder(root) = page, desk(root).phase == .ready { desk(root).items.removeAll { $0.id == f.path } }
        }
        await pool.rest(); saveBaseline(); runs = mover.list(); touch(); saveCards(); publishWidget()
    }
    private func show(_ a: Arrived) { arrived.insert(a, at: 0); if arrived.count > 30 { arrived.removeLast() }; arrivals.show(a, self); Sound.play("set", settings) }
    func learnFromFinder() async { let m = mover, r = Array(runs.prefix(20)); let l = await Task.detached(priority: .background) { m.manualMoves(r) }.value; guard !l.isEmpty else { return }; settings.memory.learn(l.map(\.taught)); for x in l { mover.markSeen(x.run, x.i) }; offers = settings.memory.offers() }

    // MARK: Camera card, practice folder, widget

    func mounted(_ v: String) { guard settings.camera, v != "/", let to = settings.sources.first?.path else { return }
        var fs = statfs(); guard statfs(v, &fs) == 0 else { return }; let kind = withUnsafeBytes(of: fs.f_fstypename) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }; guard ["msdos", "exfat"].contains(kind) else { return } // camera cards use these two. A disk image or a backup disk is not looked at, so macOS asks you nothing about it
        let d = disk; Task { let p = await Task.detached { cameraPlan(volume: v, to: to, disk: d) }.value; if let p, !p.steps.isEmpty { camera = p } } }
    func bringPhotos() async { guard let p = camera, let to = settings.sources.first?.path else { return }; cameraBusy = (0, p.steps.count); await perform(p.steps, root: to, kind: "camera") { String(localized: "Copied \(photos($0.count)) from the card. The card is unchanged.") }; cameraBusy = nil; camera = nil }

    var practiceRoot: String { join(support, "Practice/Messy folder") }
    /// Copies the made-up practice files into the app's own folder and opens them. Your own files are not touched.
    func startPractice() async {
        guard let from = Bundle.main.resourceURL?.appendingPathComponent("Practice").path else { return }
        if (try? disk.stat(practiceRoot)) ?? nil != nil { _ = try? disk.trash(join(support, "Practice")) }
        try? disk.mkdirAll(practiceRoot); let old = Date(timeIntervalSinceNow: -86400)
        for n in (try? disk.list(from)) ?? [] { let to = join(practiceRoot, n); try? FileManager.default.copyItem(atPath: join(from, n), toPath: to); try? FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: to) }
        practice = true; settings.tried = true; welcome = false; desks[practiceRoot] = nil
        if !settings.sources.contains(where: { $0.path == practiceRoot }) { settings.sources.insert(Source(practiceRoot, auto: false, note: "practice"), at: 0) }
        rebase(practiceRoot); page = .folder(practiceRoot); if desk(practiceRoot).phase == .idle { await read(practiceRoot) }
    }
    func endPractice() { if let s = settings.sources.first(where: { $0.path == practiceRoot }) { remove(s) }; practice = false; _ = try? disk.trash(join(support, "Practice")); runs = mover.list() }

    struct WidgetFacts: Codable { var waiting: Int; var sortedToday: Int; var last: [String]; var folders: [String]; var at: Double }
    func publishWidget() {
        let t = isoLocal(Date()), today = filings.filter { isoLocal($0.date) == t }
        let last = filings.lazy.flatMap(\.done).prefix(4); let w = WidgetFacts(waiting: desks.values.reduce(0) { $0 + $1.items.count }, sortedToday: today.reduce(0) { $0 + $1.done.count }, last: last.map { baseOf($0.to) }, folders: last.map { $0.note?.folder ?? "" }, at: Date().timeIntervalSince1970)
        store.save(w, "widget.json"); store.save(runs.prefix(60).flatMap(\.done).filter { $0.act == .move }.map(\.to), "marks.json"); WidgetPing.reload()
    }
}
extension Card { var sayable: Bool { text.count > 20 && says == nil } }
extension Desk { var copySets: [CopySet] { get { _sets } set { _sets = newValue } } }

/// Small stone sounds. Off unless you switch them on.
@MainActor enum Sound {
    private static var made: [String: NSSound] = [:]
    static func play(_ n: String, _ s: Prefs) { guard s.sounds else { return }; if made[n] == nil, let u = Bundle.main.url(forResource: n, withExtension: "wav") { made[n] = NSSound(contentsOf: u, byReference: true) }; made[n]?.stop(); made[n]?.play() }
}
extension AppModel { func forgetReadings() { shelf = Shelf(); store.save([Card](), "cards.json"); found = []; answer = nil; for d in desks.values where d.phase != .sorting { d.phase = .idle; d.items = [] }; if case .folder(let r) = page { Task { await read(r) } } } }
