import AppKit
import Observation
import ServiceManagement
import SwiftUI
import TidyEngine
import UserNotifications

enum Page: Hashable { case folder(String), search, all, together, map, projects, today, history, clean, rules }

/// One folder on the sort page.
@MainActor @Observable final class Desk: Identifiable {
    enum Phase: Equatable { case idle, reading(Int, Int), ready, sorting, sorted }
    let root: String
    var phase = Phase.idle; var items: [TrayItem] = []; var left: [LeftAlone] = []; var existing: [String] = []; var refused: String?; var denied = false; var runID: String?; var failures: [(String, String)] = []; var looking = false; var looked = (0, 0)
    /// The context number the shown list was made with. Sort waits while it is behind.
    var madeFrom = -1
    /// Every card that was found, also those a rule hides from the list. All lists start from here.
    @ObservationIgnored var found: [String: Card] = [:]
    /// Counts your changes and removals. A list that was started before one of them is made again.
    @ObservationIgnored var revision = 0
    /// Counts readings and sorts. Results of an older one are ignored.
    @ObservationIgnored var turn = 0
    @ObservationIgnored var run: Task<Void, Never>?; @ObservationIgnored var wanted = false; @ObservationIgnored var rush = false; @ObservationIgnored var shownAt = ContinuousClock.now - .seconds(1); @ObservationIgnored var closer: Task<Void, Never>?
    var isReading: Bool { if case .reading = phase { true } else { false } }
    /// A new reading or a sort: whatever still runs for this folder is too late.
    func turnOver() { turn += 1; revision += 1; wanted = false; closer?.cancel(); closer = nil; retry?.cancel(); retry = nil; looking = false }
    var landing: [TrayItem] = [] { didSet { order = Dictionary(landing.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a }) } } // what the last sort moved, kept so the pieces can fly and stay
    var started: Date?; var epoch = 0; var _sets: [CopySet] = []; @ObservationIgnored var alike: [[String]] = [];  var order: [String: Int] = [:]
    nonisolated var id: String { root }
    var name: String { baseOf(root) }
    /// Questions about several waiting files at once, those you want to answer one by one, and what may become a rule.
    var questions: [GroupQuestion] = []; var oneByOne: Set<String> = []; var ask: RuleOffer?
    /// The questions on the page when the sort started.
    @ObservationIgnored var askedBefore: [GroupQuestion] = []
    /// Files you unticked. Kept here, because the card goes away for a moment when a new file arrives.
    var unticked: Set<String> = []
    /// Waits to ask a busy Mac again. Not in `closer`: a file that arrives in the meantime must not wait for it.
    @ObservationIgnored var retry: Task<Void, Never>?
    init(_ root: String) { self.root = root }
    var ready: [TrayItem] { items.filter { $0.on && !$0.still } }
    var waiting: [TrayItem] { items.filter { $0.waits } }
    var copies: [TrayItem] { items.filter { $0.copyOf != nil } }
}

struct Toast: Identifiable, Equatable { let id = UUID(); var text: String; var detail: String?; var run: String?; var root: String?; var bad = false }
struct Arrived: Identifiable, Equatable { let id = UUID(); var path: String; var name: String; var was: String; var folder: String; var run: String?; var root: String; var waits = false; var group = 0 }

@MainActor @Observable final class AppModel {
    static let shared = AppModel()
    static var home: String { ProcessInfo.processInfo.environment["TIDYFILES_HOME"] ?? NSHomeDirectory() }

    let store: Store, mover: Mover, disk = Disk(), pool = ReaderPool.own(), meaning = Meaning()
    var settings: Prefs { didSet { if settings != oldValue { save(); settingsChanged(oldValue) } } }
    /// Goes up when rules, habits, naming settings, learned words or the day change: every decision depends on them.
    private(set) var number = 0; @ObservationIgnored private(set) var ctx = Context()
    @ObservationIgnored let maker = ListMaker(); @ObservationIgnored private var readings = 0; @ObservationIgnored private var memories = 0; @ObservationIgnored private var labelling: Task<Void, Never>?; @ObservationIgnored private var saving: Task<Void, Never>?; @ObservationIgnored private(set) var unsaved = false; @ObservationIgnored private var savedAt = ContinuousClock.now; @ObservationIgnored private var historyTurn = 0
    private(set) var measuring: Task<Void, Never>?
    /// Rules from an older version that this one reads differently, and what is different.
    private(set) var olderRules: [String: String] = [:]
    private func checkRules() { let o = Dictionary(settings.rules.compactMap { r in olderReading(r).map { (r.id, $0) } }, uniquingKeysWith: { a, _ in a }); if o != olderRules { olderRules = o } }
    /// How many files are ready for search by meaning, of how many. Nothing when there is no work.
    private(set) var prepared: (Int, Int)?
    @ObservationIgnored var shelf = Shelf()
    @ObservationIgnored private let prints = PrintShelf()
    var runs: [Run] = []; var desks: [String: Desk] = [:]; var sidebar = true
    var page: Page? { didSet { if page != oldValue { onPage() } } }
    var toast: Toast?; var palette = false; var welcome = false; var viewer: ViewerState? { didSet { if let v = viewer, v != oldValue, !v.cards.isEmpty, refusePrivate([v.card.path]) { viewer = nil } } }; var privates: [PrivateFolder] = []; var privatesLost = false; var privatesOpen = false; var why: WhyState?; var rename: [TrayItem] = []; var renameBusy = false
    var query = "" { didSet { if query != oldValue { searchSoon() } } }; var found: [Found] = []; var answer: Answer?; var answering = false; var order: Order?
    var clean: [CleanGroup] = []; var cleaning = false; var cleanedAt: Date?; var arrived: [Arrived] = []; var indexing: (Int, Int)?; var camera: CameraPlan?; var cameraBusy: (Int, Int)?
    var modelState = AppleModel.state; var voiceReady = false; var practice = false; var offers: [RuleOffer] = []
    @ObservationIgnored private var bayes = Bayes(); @ObservationIgnored private var baseline: [String: Set<UInt64>] = [:]; @ObservationIgnored private var index: WordIndex?; @ObservationIgnored private var indexStamp = -1; @ObservationIgnored private var searchTask: Task<Void, Never>?; @ObservationIgnored private var watcher: Watcher?; @ObservationIgnored private var arriving: Set<String> = []; @ObservationIgnored private var again: Set<String> = []; @ObservationIgnored private var settling: Set<String> = [];
    private var stamp = 0 // counts up when any file's card changed
    @ObservationIgnored private var listed: (Int, [Card]) = (-1, [])
    @ObservationIgnored var arrivals = ArrivalPanel()
    /// New files that wait for the next auto-sort, for each folder, and when that is.
    var held: [String: Int] = [:]; var sortingHeld = false; var nextText = ""; @ObservationIgnored var autoTimer: Task<Void, Never>?; @ObservationIgnored private var recount: Task<Void, Never>?
    @ObservationIgnored private(set) lazy var projects = ProjectsModel(self)
    /// Goes up when any file's card changed.
    var changes: Int { stamp }
    /// Runs that filed files. Folders cleared from code projects are in History only.
    var filings: [Run] { runs.filter { $0.kind != "code" } }

    private init() {
        let env = ProcessInfo.processInfo.environment
        let support = env["TIDYFILES_SUPPORT"] ?? join(NSHomeDirectory(), "Library/Application Support/TidyFiles")
        store = Store(support: support); PrivateFolders.shared.load(support: support); mover = Mover(support: support); settings = store.load(Prefs.self, "settings.json") ?? Prefs()
    }
    var support: String { store.support }
    /// Takes back the reminders of the page that is gone, then its saved data. The reminders first: the saved data tells that there may be some.
    private func dropRetired() async {
        // A test never touches the notifications of the installed app: both have the same name for macOS.
        if !Shots.on, !Speed.on, ProcessInfo.processInfo.environment["TIDYFILES_SUPPORT"] == nil {
            let c = UNUserNotificationCenter.current(); c.removePendingNotificationRequests(withIdentifiers: retiredNotices(await c.pendingNotificationRequests().map(\.identifier)))
            c.removeDeliveredNotifications(withIdentifiers: retiredNotices(await c.deliveredNotifications().map(\.request.identifier)))
        }
        store.dropRetired()
    }
    var sources: [Source] { settings.sources }
    func desk(_ root: String) -> Desk { if let d = desks[root] { return d }; let d = Desk(root); desks[root] = d; return d }
    /// What a folder is called on the page. The practice folder has a name of its own.
    func title(_ root: String, full: Bool = false) -> String { if root == practiceRoot { return full ? String(localized: "Your practice folder") : String(localized: "Practice folder") }; return sources.first { $0.path == root }?.name ?? baseOf(root) }
    func destination(_ root: String) -> String { root }

    // MARK: Start

    func begin() {
        voiceReady = Voice.ready(settings.speech); showPrivates(); if store.hasRetired { Task { await dropRetired() } }
        settings.memory.dropUnmarked(); bayes = Bayes(extra: settings.memory.papers); offers = settings.memory.offers(); ctx = settings.context(bayes)
        checkRules(); let fixed = mover.recoverAll(); runs = mover.list()
        if let c = store.load([Card].self, "cards.json") { shelf = Shelf(c.map { var c = $0; if c.unread { c.readAt = 0 }; return c }) }
        // Before version 2, two jobs could disturb each other's readers: texts are missing, or belong to another file. Everything is read once more.
        if (settings.readers ?? 1) < 2 { shelf = Shelf(shelf.all.map { var c = $0; c.readAt = 0; return c }); saveCards(); settings.readers = 2 }
        // Kinds and senders in the saved list were found by older rules: they are found again from the saved text, without reading a file.
        if (settings.labels ?? 1) < 5 { settings.labels = 5; if !shelf.cards.isEmpty { contextChanged(labels: true) } }
        if let b = store.load([String: [UInt64]].self, "baseline.json") { baseline = b.mapValues(Set.init) }
        if privatesLost { toast = Toast(text: String(localized: "I open no folder at the moment"), detail: String(localized: "The list of private folders can’t be read. See Settings, Folders."), bad: true) }
        if fixed > 0 { toast = Toast(text: String(localized: "TidyFiles had stopped in the middle of a sort"), detail: String(localized: "I checked every file. Nothing is lost, and History shows where each one is.")) }
        if settings.sources.isEmpty { welcome = true } else { page = .folder(settings.sources[0].path); watch(); Task { await indexAll(); await learnFromFinder() } }
        applyLook()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { n in let p = (n.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL)?.path; MainActor.assumeIsolated { if let p { self.mounted(p) } } }
        Task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(90)); await projects.remindIfDue(); try? await Task.sleep(for: .seconds(3600)) } }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { if !self.sortingHeld { self.planAuto() } } }
        for v in (try? disk.list("/Volumes")) ?? [] { mounted("/Volumes/\(v)") }
    }
    private func save() { store.save(settings, "settings.json") }
    /// One after the other, so an older copy never lands on a newer one.
    func saveCards() { let l = shelf, s = store, before = saving; unsaved = false; savedAt = .now; saving = Task.detached(priority: .utility) { await before?.value; s.save(l.all, "cards.json") } }
    /// While much is read, what is new is written down now and then: the whole list is one file, so not after each step.
    private func saveSometimes() { if unsaved, ContinuousClock.now - savedAt > .seconds(30) { saveCards() } }
    /// False once you took the folder away, even when a job for it still runs.
    private func has(_ root: String) -> Bool { settings.sources.contains { $0.path == root } }
    /// Before the app stops: what was read, what the second look found is written down, and a save that runs is finished.
    func finishSaving() async { for d in desks.values { d.closer?.cancel(); d.retry?.cancel() }; if unsaved { saveCards() }; await saving?.value }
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
        if Shots.on, !path.hasPrefix((support as NSString).resolvingSymlinksInPath + "/") { return false } // a test window looks like the app: a click in it must not reach your own folders
        if let why = badRoot(path, home: NSHomeDirectory()) { toast = Toast(text: String(localized: "I left this folder alone"), detail: why, bad: true); return false }
        if refusePrivate([path]) { return false }
        if let o = settings.sources.first(where: { path == $0.path || path.hasPrefix($0.path + "/") }), o.path != path { toast = Toast(text: String(localized: "“\(baseOf(path))” is inside “\(o.name)”"), detail: String(localized: "It is covered already."), bad: true); return false }
        if !settings.sources.contains(where: { $0.path == path }) { settings.sources.append(Source(path, note: note)); rebase(path) }
        if open { page = .folder(path) }; watch(); return true
    }
    func remove(_ s: Source) { settings.sources.removeAll { $0.path == s.path }; touch(); desks[s.path]?.turnOver(); desks[s.path] = nil; shelf.keep([], under: s.path); touch(); saveCards(); if page == .folder(s.path) { page = settings.sources.first.map { .folder($0.path) } }; if settings.sources.isEmpty { welcome = true }; watch() }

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
    func refresh() { switch page { case .folder(let r): Task { await read(r) }; case .clean: Task { await findClean() }; case .projects: projects.read(); default: Task { await history(); await indexAll() } } }

    func read(_ root: String) async {
        let d = desk(root); if d.isReading || d.phase == .sorting { return }
        d.turnOver(); let turn = d.turn; d.phase = .reading(0, 0); d.refused = nil; d.denied = false; d.landing = []; d.failures = []; d.runID = nil
        let disk = disk
        func stop() { d.found = [:]; d.items = []; d.madeFrom = number; d.phase = .ready }
        let s: ScanResult
        do { s = try await Task.detached { try scan(root, disk: disk) }.value } catch { if d.turn == turn { d.denied = true; stop() }; return }
        guard d.turn == turn else { return }
        d.left = s.left; d.existing = s.folders; d.refused = s.refused; if s.refused != nil { stop(); return }
        var found: [String: Card] = [:], slow: [FileInfo] = []
        // Files whose type says it all need no reading: they come first, so the page fills at once.
        for f in s.files { if let c = shelf.known(f, root: root), c.readAt > 0 { found[f.path] = c } else if Self.needsNoReading(f) { var c = Card(f, root: root); c.readAt = Date().timeIntervalSince1970; shelf.put(c); found[f.path] = c } else { slow.append(f) } }
        d.found = found; d.phase = .reading(found.count, s.files.count); plan(d, rush: true)
        await pool.read(slow, each: { f, r in await self.took(f, r, desk: d, turn: turn, total: s.files.count) }); await pool.rest()
        guard d.turn == turn else { return }
        let infos = Array(d.found.values).map(\.info), sets = await Task.detached { copies(infos, disk: disk) }.value, alike = await alikeNow(Array(d.found.values), anyShape: true)
        guard d.turn == turn else { return }
        d.copySets = sets; d.alike = alike; repeat { plan(d, rush: true); await d.run?.value; guard d.turn == turn else { return } } while d.wanted
        d.phase = .ready; if d.madeFrom != number { plan(d, rush: true) }; touch(); d.epoch = stamp; saveCards()
        let closer = Task { await lookCloser(d) }; d.closer = closer; await closer.value
        // Files saved a moment ago were left out. Look once more when they have settled, unless you are at work on the list.
        if d.turn == turn, s.left.contains(where: { $0.why.hasPrefix("It changed a moment ago") }) { Task { try? await Task.sleep(for: .seconds(6)); if case .folder(root) = self.page, d.phase == .ready, !d.items.contains(where: { $0.byHand || $0.named }), self.why == nil, self.viewer == nil { await self.read(root) } } }
    }
    /// Sets of pictures that look almost the same, worked out away from the window.
    private func alikeNow(_ l: [Card], anyShape: Bool = false) async -> [[String]] { let p = prints, d = disk; return await Task.detached(priority: .userInitiated) { alikeSets(l, anyShape: anyShape) { p.print($0, disk: d) } }.value }
    static func needsNoReading(_ f: FileInfo) -> Bool { ["installer", "archive", "code", "font", "design", "other"].contains(f.group) || f.ext == "mobi" || f.ext == "azw3" }
    private actor Bag { var all: [Card]; init(_ c: [Card]) { all = c }; func add(_ c: Card) -> Int { all.append(c); return all.count } }
    private func took(_ f: FileInfo, _ r: Reading, desk d: Desk, turn: Int, total: Int) {
        if r.unread { readLater() }; guard d.turn == turn else { return }; let c = blank(f, r, root: d.root); d.found[c.path] = c; shelf.put(c); unsaved = true; saveSometimes(); plan(d)
    }
    /// The card of a file that was read, before anything is decided about it.
    private func blank(_ f: FileInfo, _ r: Reading, root: String) -> Card {
        var c = Card(f, root: root); c.keep(r); c.readAt = r.unread ? 0 : Date().timeIntervalSince1970
        if settings.eventsForPhotos, c.group == "image", let day = c.takenDate { c.event = Events.at(day, c.takenTime) }
        return c
    }
    @ObservationIgnored private var later: Task<Void, Never>?; @ObservationIgnored private var pause = 60.0
    /// A reader that did not start says nothing about the file. Such files are read again: after a minute, then less and less often.
    private func readLater() {
        guard later == nil else { return }
        later = Task { try? await Task.sleep(for: .seconds(pause)); later = nil; pause = min(pause * 2, 3600)
            for s in settings.sources where s.on { if s.auto { await arrive(s.path) }; if desks[s.path]?.found.values.contains(where: \.unread) == true { await lookAgain(s.path) } }
            await indexAll(); if later == nil { pause = 60 } }
    }
    private func card(_ f: FileInfo, _ r: Reading, root: String) -> Card { var c = blank(f, r, root: root); c.label(c.suggest(ctx)); return c }

    // MARK: Lists, made away from the window

    /// Asks for a new list. Files and answers show at most twice a second; what you do yourself does not wait.
    private func plan(_ d: Desk, rush: Bool = false) { d.wanted = true; if rush { d.rush = true }; if d.run == nil { d.run = Task { await makeLists(d) } } }
    private func makeLists(_ d: Desk) async {
        defer { d.run = nil }
        while d.wanted, desks[d.root] === d, d.phase == .ready || d.isReading {
            while !d.rush, ContinuousClock.now - d.shownAt < .milliseconds(500) { try? await Task.sleep(for: .milliseconds(40)) }
            guard desks[d.root] === d, d.phase == .ready || d.isReading else { return }
            d.wanted = false; d.rush = false; let revision = d.revision, turn = d.turn, n = number
            let o = ListMaker.Order(root: d.root, cards: Array(d.found.values), context: ctx, number: n, copies: d.copySets, alike: d.alike, leaveOut: Set(settings.leaveOut), before: d.items, existing: d.existing), inputs = d.found
            guard let made = try? await maker.list(o, disk: disk) else { return }
            guard desks[d.root] === d, d.phase == .ready || d.isReading else { return }
            guard d.turn == turn, d.revision == revision else { d.wanted = true; d.rush = true; continue }
            if d.items != made.items { d.items = made.items }; if d.questions != made.questions { d.questions = made.questions }; d.madeFrom = n; d.shownAt = .now; if case .reading(_, let of) = d.phase { d.phase = .reading(inputs.count, of) }
            for (p, s) in made.decisions { guard let c = shelf.cards[p], let from = inputs[p] else { continue }; var x = c; x.label(s); if !x.sameLabel(c) { shelf.update(p, ifSame: DecisionInput(from)) { $0.label(s) } } }
            if n != number { d.wanted = true; d.rush = true }
        }
    }
    private func settingsChanged(_ old: Prefs) {
        let s = settings; if s.meaning, !old.meaning { prepareSearch() }
        if s.memory != old.memory, s.memory == Memory() || s.memory.papers.isEmpty && !old.memory.papers.isEmpty { memories += 1 }
        if s.memory.papers != old.memory.papers { let l = s.memory.papers; Task { let b = await Task.detached { Bayes(extra: l) }.value; if settings.memory.papers == l { bayes = b; contextChanged(labels: true) } } }
        if s.rules != old.rules { checkRules() }
        func alone(_ p: Prefs) -> [Rule] { p.rules.filter { $0.on && $0.then.leave } }
        if s.rules != old.rules || s.folderNames != old.folderNames || s.rename != old.rename || s.dateAt != old.dateAt || s.photoGroups != old.photoGroups || s.fyStart != old.fyStart { contextChanged(labels: alone(s) != alone(old)) }
    }
    /// Every open list is made again. Nothing is read twice. Labels, which search uses, depend only on rules and learned words.
    private func contextChanged(labels: Bool) {
        ctx = settings.context(bayes); number += 1; for d in desks.values where d.phase == .ready || d.isReading { plan(d, rush: true) }
        guard labels || labelling != nil else { return }; labelling?.cancel()
        labelling = Task(priority: .background) {
            try? await Task.sleep(for: .seconds(1)); if Task.isCancelled { return }; let l = Array(shelf.cards.values), c = ctx, n = number
            for part in stride(from: 0, to: l.count, by: 50) {
                while Self.saving { try? await Task.sleep(for: .seconds(20)); if Task.isCancelled { return } }
                let some = Array(l[part..<min(l.count, part + 50)]); guard let made = try? await maker.decide(some, c, n, keep: false), !Task.isCancelled else { return }
                for x in some { if let s = made[x.path] { var y = x; y.label(s); if !y.sameLabel(x) { shelf.update(x.path, ifSame: DecisionInput(x)) { $0.label(s) } } } }
            }
            let s = stamp; touch(); for d in desks.values where d.epoch == s { d.epoch = stamp }; labelling = nil; saveCards()
        }
    }
    /// Work that nobody waits for rests while the Mac saves power or is hot.
    private static var saving: Bool { let p = ProcessInfo.processInfo; return p.isLowPowerModeEnabled || p.thermalState == .serious || p.thermalState == .critical }
    /// A new day changes what counts as a date in the future.
    func checkDay() { if ctx.today != isoLocal(Date()) { contextChanged(labels: false) } }
    /// Changes one card everywhere, unless the file or its card changed in the meantime. Never brings a card back.
    @discardableResult private func update(_ d: Desk, _ path: String, ifSame i: DecisionInput, _ change: (inout Card) -> Void) -> Bool {
        guard var c = d.found[path], DecisionInput(c) == i else { return false }; change(&c); d.found[path] = c; shelf.update(path, ifSame: i, change); return true
    }

    /// Second look at what the first readers were not sure about: voice notes, then Apple's model. One file at a time. The next list decides with the answer and renews the label.
    private func lookCloser(_ d: Desk, again: Int = 0) async {
        d.retry?.cancel(); d.retry = nil
        let turn = d.turn; var busy = false; func listens(_ c: Card) -> Bool { ["audio", "video"].contains(c.group) && c.segments.isEmpty && c.how != "speech" && voiceReady && (c.duration ?? 0) < 3600 && c.kind != "screenrec" }
        func asks(_ c: Card, _ it: TrayItem) -> Bool { settings.appleModel && modelState == .ready && c.unasked && (it.waits || (it.card.kind == "letter" && isUnclear(c.name))) && c.text.count > 20 }
        let todo = d.items.filter { listens($0.card) || asks($0.card, $0) }.map(\.id); guard !todo.isEmpty else { return }
        d.looking = true; d.looked = (0, todo.count); defer { if d.turn == turn { d.looking = false }; if unsaved { saveCards() } }
        for (n, id) in todo.enumerated() {
            guard !Task.isCancelled, d.turn == turn, d.phase == .ready else { return }
            guard let c = d.found[id], let it = d.items.first(where: { $0.id == id }), !it.byHand else { d.looked.0 = n + 1; continue }; let was = DecisionInput(c)
            if listens(c) { let h = await heard(c); if Task.isCancelled || d.turn != turn { return }; if update(d, id, ifSame: was, { $0.segments = h.segments; $0.text = h.text; $0.how = h.how; $0.ownTitle = h.ownTitle }) { unsaved = true; plan(d) } }
            else if !busy, asks(c, it) { let a = await AppleModel.ask(c.text, name: c.name); if Task.isCancelled || d.turn != turn { return }; busy = a.busy; if !busy, update(d, id, ifSame: was, { $0.says = ModelSays.after(a.says, was: c.says, busy: false) }) { unsaved = true; plan(d) } } // a file is asked about twice at most, or it would be asked for ever
            d.looked.0 = n + 1; saveSometimes()
        }
        // The Mac was too busy for Apple's model: ask again later, a few times. A new reading, a sort or quitting ends this.
        if busy, again < ModelSays.pauses.count { d.retry = Task { try? await Task.sleep(for: .seconds(Speed.on ? 2 : ModelSays.pauses[again])); if !Task.isCancelled, d.turn == turn, d.phase == .ready { d.retry = nil; d.closer = Task { await lookCloser(d, again: again + 1) } } } }
    }
    private func heard(_ c: Card) async -> Card {
        var c = c; let s = await Voice.listen(c.path, lang: settings.speech); c.segments = s; c.text = String(s.map(\.text).joined(separator: "\n").prefix(20000)); c.how = "speech"
        if let first = s.first?.text { c.ownTitle = headline(c.text) ?? squash(first).head(60) }; c.label(c.suggest(ctx)); return c
    }

    // MARK: Changes on the list

    func change(_ d: Desk, _ id: String, _ fn: (inout TrayItem) -> Void) { change(d, [id], fn) }
    func change(_ d: Desk, _ ids: Set<String>, _ fn: (inout TrayItem) -> Void) { var l = d.items, n = 0; for i in l.indices where ids.contains(l[i].id) { fn(&l[i]); n += 1 }; guard n > 0 else { return }; d.items = settle(l, root: d.root, existing: d.existing, disk: disk); d.revision += 1; if d.run != nil { plan(d, rush: true) } }
    func setName(_ d: Desk, _ id: String, _ raw: String) { let ext = d.items.first { $0.id == id }?.card.ext ?? "", s = cleanStem(raw.hasSuffix(".\(ext)") ? String(raw.dropLast(ext.count + 1)) : raw, ext: ext); if !s.isEmpty { change(d, id) { $0.rename(s) } } }
    /// "It's something else": file it there, and count it. After two of the same kind the app asks whether to do it always. A type that was only a guess is not counted.
    func setFolder(_ d: Desk, _ id: String, _ folder: String, remember: Bool = true) {
        guard let it = d.items.first(where: { $0.id == id }) else { return }; let f = cleanFolder(folder); guard !f.isEmpty, !refusePrivate([join(d.root, matchFolder(f, d.existing))]) else { return }
        change(d, id) { $0.folder = f; $0.byHand = true; $0.on = true; $0.copyOf = nil }; follow(d, [id])
        if remember { settings.memory.learn([Taught(sender: it.plan.sender, kind: it.plan.sure ? it.card.kind : nil, folder: f, was: it.plan.folder)]); offers = settings.memory.offers() }
    }
    /// Pictures that look almost the same go where you put one of them.
    func follow(_ d: Desk, _ ids: Set<String>) { if d.alike.contains(where: { !ids.isDisjoint(with: $0) }) { plan(d, rush: true) } }
    func leaveOut(_ d: Desk, _ id: String) { settings.leaveOut.append(id); drop(d, id); Task { await countHeld([d.root]) } }
    private func drop(_ d: Desk, _ id: String) { d.found[id] = nil; d.items.removeAll { $0.id == id }; d.revision += 1 }
    func accept(_ o: RuleOffer) { settings.rules = adding(o.rule, to: settings.rules); settings.memory.answered(o, yes: true); offers = settings.memory.offers() }
    func decline(_ o: RuleOffer) { settings.memory.answered(o, yes: false); offers = settings.memory.offers() }

    // MARK: Sort and undo

    func sort(_ root: String) async {
        let d = desk(root); checkDay()
        // However the sort was started, it never works from a list that is older than your last rule.
        while d.phase == .ready, d.madeFrom != number { plan(d, rush: true); await d.run?.value }
        guard d.phase == .ready, !d.ready.isEmpty else { return }
        let go = d.ready, list = steps(go, root: root), mover = mover
        d.askedBefore = d.openQuestions; d.turnOver(); d.landing = go; d.started = Date(); d.phase = .sorting; Sound.play("set", settings)
        let rest = settings.motion && (!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Shots.on) ? 2.6 : 0.2
        async let pause: Void? = try? await Task.sleep(for: .seconds(rest))
        let out: (id: String, results: [StepResult])
        do { out = try await Task.detached(priority: .userInitiated) { try mover.run(root: root, steps: list, kind: "sort") }.value } catch { d.phase = .ready; d.landing = []; d.closer = Task { await lookCloser(d) }; if d.madeFrom != number { plan(d, rush: true) }; toast = Toast(text: String(localized: "Nothing was moved"), detail: plainError(error), bad: true); return }
        _ = await pause
        await finish(d, go, list, out); Sound.play("done", settings)
        let n = out.results.filter { $0.state == "done" }.count, places = Set(go.map(\.folder)).count
        toast = Toast(text: String(localized: "Sorted \(files(n)) into \(folders(places))"), detail: d.failures.isEmpty ? nil : String(localized: "\(d.failures.count) stayed where they were"), run: out.id, root: root)
    }
    private func finish(_ d: Desk, _ go: [TrayItem], _ list: [Step], _ out: (id: String, results: [StepResult])) async {
        let ok = Set(out.results.filter { $0.state == "done" }.map(\.i)); var taught: [Taught] = []
        for (i, it) in go.enumerated() {
            if ok.contains(i) { follow(it.card.path, to: list[i].to, root: d.root); if !it.byHand, it.copyOf == nil, it.near == nil, it.plan.proved { taught.append(Taught(sender: nil, kind: it.card.kind, folder: it.folder, was: it.folder, text: it.card.text, approved: true, run: out.id, step: i)) } }
            else if let r = out.results.first(where: { $0.i == i }) { d.failures.append((it.card.name, r.why ?? "")) }
        }
        // The words of the papers you approved are collected away from the window, then added to what is remembered now.
        let l = taught, era = memories; async let now: Void = history(); let papers = await Task.detached { var m = Memory(); m.learn(l); return m.papers }.value; await now
        if !papers.isEmpty, era == memories { settings.memory.add(papers) }
        let gone = Set(go.enumerated().filter { ok.contains($0.offset) }.map(\.element.id)); d.items.removeAll { gone.contains($0.id) }; for p in gone { d.found[p] = nil }; d.landing.removeAll { !gone.contains($0.id) }
        d.runID = out.id; d.phase = .sorted; touch(); d.epoch = stamp; saveCards(); Task { await countHeld([d.root]) }
    }
    /// What was done, read again away from the window. An older answer never replaces a newer one.
    private func history() async { historyTurn += 1; let t = historyTurn, m = mover, l = await Task.detached(priority: .userInitiated) { m.list() }.value; if t == historyTurn { runs = l } }
    /// The card of now goes with its file. If it was forgotten in the meantime, it stays forgotten.
    private func follow(_ from: String, to path: String, root: String) { guard var c = shelf.cards[from] else { return }; shelf.drop(from); c.path = path; c.name = baseOf(path); c.root = root; c.folder = dirOf(String(path.dropFirst(root.count + 1))); if let s = try? disk.stat(path) { c.mtime = s.mtime; c.inode = s.inode; c.size = s.size }; shelf.put(c) }

    func undo(_ id: String, only: Set<Int>? = nil) async {
        guard let r = mover.load(id) else { return }; let mover = mover
        let git = r.kind == "code" ? projects.git : nil
        let out = await Task.detached(priority: .userInitiated) { mover.undo(r, only: only, after: { o in if o.note?.kind == "worktree", let repo = o.note?.label { _ = git?.unlock(repo, o.from) } }) }.value
        for x in out where x.state == "undone" { if let o = r.ops.first(where: { $0.i == x.i }), shelf.cards[o.to] != nil { follow(o.to, to: x.renamed.map { join(dirOf(o.from), $0) } ?? o.from, root: r.root) }; if let o = r.ops.first(where: { $0.i == x.i }) { baseline[r.root, default: []].insert(o.inode) } }
        settings.memory.unlearn(id, Set(out.filter { $0.state == "undone" }.map(\.i)))
        saveBaseline(); await history(); touch(); saveCards(); arrived.removeAll { $0.run == id }; Task { await countHeld() }
        let bad = out.filter { $0.state == "failed" }, n = out.count - bad.count; Sound.play("undo", settings)
        toast = Toast(text: String(localized: "Put \(r.kind == "code" ? folders(n) : files(n)) back"), detail: bad.first.map { b in "\(told(b.why) ?? "")\(bad.count > 1 ? " (+\(bad.count - 1))" : "")" }, bad: !bad.isEmpty)
        for d in desks.values where d.root == r.root || r.root.hasPrefix(d.root) { d.turnOver(); d.phase = .idle }
        if page == .folder(r.root) { await read(r.root) } else if page == .clean { await findClean() } else if r.kind == "code", !projects.roots.isEmpty { projects.read(); if projects.caches != nil { await projects.look() } }
    }
    func forgetHistory(before: Date) { for r in runs where r.date < before { mover.forget(r.id) }; runs = mover.list() }

    /// Runs steps made anywhere else (clean up, commands, renames) and remembers them in History.
    @discardableResult func perform(_ list: [Step], root: String, also: [String] = [], kind: String, pause: Double = 0, check: @escaping (Step) throws -> Void = { _ in }, after: @escaping (Step, Bool) -> Void = { _, _ in }, say: (Set<Int>) -> String) async -> Bool {
        guard !list.isEmpty else { return false }; let mover = mover
        do {
            let out = try await Task.detached(priority: .userInitiated) { try mover.run(root: root, also: also, steps: list, kind: kind, pause: pause, check: check, after: after) }.value
            let done = Set(out.results.filter { $0.state == "done" }.map(\.i)), roots = settings.sources.map(\.path)
            for (i, s) in list.enumerated() where done.contains(i) { if s.folder { for p in shelf.cards.keys where p.hasPrefix(s.from + "/") { shelf.drop(p) } } else if s.act == .trash { shelf.drop(s.from) } else if let r = roots.first(where: { s.to.hasPrefix($0 + "/") }) { follow(s.from, to: s.to, root: r) } }
            await history(); touch(); saveCards(); let bad = out.results.first { $0.state != "done" }
            toast = Toast(text: say(done), detail: told(bad?.why), run: done.isEmpty ? nil : out.id, root: root, bad: done.isEmpty)
            for d in desks.values where d.phase == .sorted || d.phase == .ready { d.turnOver(); d.phase = .idle }; return !done.isEmpty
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
            let root = s.path, files = await Task.detached(priority: .utility) { walk(root, disk: disk) }.value; guard has(root) else { continue }; shelf.keep(Set(files.map(\.path)), under: root)
            let era = readings; var todo: [FileInfo] = [], quick: [Card] = []; for f in files { if let c = shelf.known(f, root: root), c.readAt > 0 { continue }; if Self.needsNoReading(f) { var c = Card(f, root: root); c.readAt = 1; shelf.put(c); unsaved = true; quick.append(c) } else { todo.append(f) } }; await label(quick)
            touch(); var n = 0; let total = todo.count; if total > 0 { indexing = (0, total) }
            for part in stride(from: 0, to: total, by: 24) {
                while Self.saving { try? await Task.sleep(for: .seconds(20)) }
                while desks.values.contains(where: \.isReading) { try? await Task.sleep(for: .milliseconds(300)) } // the page you look at comes first, and may have read these files
                guard has(root) else { break }
                await pool.read(Array(todo[part..<min(total, part + 24)]).filter { (shelf.known($0, root: root)?.readAt ?? 0) == 0 }) { f, r in await self.keepRead(f, r, root: root, era: era) }; await label(todo[part..<min(total, part + 24)].compactMap { shelf.cards[$0.path] }); n = min(total, part + 24); indexing = (n, total); touch(); saveSometimes()
            }
            indexing = nil
        }
        await pool.rest(); saveCards(); publishWidget(); prepareSearch()
    }
    /// Starts to get search by meaning ready, if it is on and not at work already.
    private func prepareSearch() { if settings.meaning, measuring == nil { measuring = Task(priority: .background) { await measure(); measuring = nil; prepared = nil } } }
    private func keepRead(_ f: FileInfo, _ r: Reading, root: String, era: Int) { if r.unread { readLater() }; if era == readings, has(root), (shelf.known(f, root: root)?.readAt ?? 0) == 0 { shelf.put(blank(f, r, root: root)); unsaved = true } } // the open page may have read it first, and the model may have answered
    private func label(_ l: [Card]) async { guard !l.isEmpty, let made = try? await maker.decide(l, ctx, number, keep: false) else { return }; for c in l { if let s = made[c.path] { shelf.update(c.path, ifSame: DecisionInput(c)) { $0.label(s) } } } }
    /// Search by meaning gets ready last, and gently: after reading and the second look, resting twice as long as it works.
    private func measure() async {
        let m = meaning; var tried = Set<String>(), since = 0, todo: ArraySlice<String> = [], total = 0
        while settings.meaning {
            if todo.isEmpty { let all = shelf.cards.values.filter { !Self.needsNoReading($0.info) }; todo = all.filter { $0.vecs.isEmpty && !tried.contains($0.path) }.map(\.path)[...]; total = all.count } // all files are looked through once for each round, not for each step
            if todo.isEmpty { break }; prepared = (total - todo.count, total); let part = todo.prefix(3); todo = todo.dropFirst(3); tried.formUnion(part); let l = part.compactMap { shelf.cards[$0] }.filter(\.vecs.isEmpty)
            while Self.saving || desks.values.contains(where: { $0.isReading || $0.looking || $0.phase == .sorting }) { try? await Task.sleep(for: .seconds(1)) }
            let began = ContinuousClock.now, v = await Task.detached(priority: .background) { l.map { m.vectors($0) } }.value
            for (c, x) in zip(l, v) { if !x.isEmpty, shelf.update(c.path, ifSame: DecisionInput(c), { $0.vecs = x }) { unsaved = true; since += 1 } }
            if since >= 200 { since = 0; saveCards() }
            try? await Task.sleep(for: (ContinuousClock.now - began) * 2)
        }
        touch(); if unsaved { saveCards() }
    }
    /// The words of files that are private now leave the search too.
    func searchAgain() { index = nil; touch(); if !query.isEmpty { searchSoon() } }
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
        let alike = await alikeNow(l)
        clean = await Task.detached(priority: .userInitiated) {
            let live = l.filter { ((try? d.stat($0.path)) ?? nil) != nil && !$0.folder.hasPrefix(HOLDING) }
            let apps = ["/Applications", join(home, "Applications"), "/Applications/Utilities"].flatMap { (try? d.list($0)) ?? [] }.filter { $0.hasSuffix(".app") }
            return cleanUp(live, apps: apps, copies: copies(live.map(\.info), disk: d), alike: alike, opened: { f in MDItemCreateWithURL(nil, URL(fileURLWithPath: f.path) as CFURL).flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date }.map { $0.timeIntervalSince1970 * 1000 } }, options: opt)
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
        _ = refusePrivate(paths); let paths = paths.filter { !Self.isPrivate($0) }; renameBusy = true; rename = []; defer { renameBusy = false }
        let files = paths.compactMap { p -> FileInfo? in guard let s = try? disk.stat(p), s.isFile, !s.cloudOnly else { return nil }; return withStat(FileInfo(path: p), s) }.prefix(300)
        for f in files { if let c = shelf.known(f, root: dirOf(f.path)), c.readAt > 1 { addRename(c) } else if Self.needsNoReading(f) { addRename(card(f, Reading(), root: dirOf(f.path))) } }
        let have = Set(rename.map(\.id)); await pool.read(files.filter { !have.contains($0.path) }) { f, r in
            var c = await self.card(f, r, root: dirOf(f.path)); if c.group == "audio", await self.voiceReady { c = await self.heard(c); await self.keep(c) }
            if await self.settings.appleModel, await self.modelState == .ready, c.sayable { c.says = await AppleModel.facts(c.text, name: c.name) ?? c.says }; await self.addRename(c)
        }
        await pool.rest()
    }
    private func keep(_ c: Card) { shelf.put(c) }
    fileprivate func readingsForgotten() { readings += 1; labelling?.cancel(); shelf = Shelf(); prints.forget(); let m = maker; Task { await m.forget() }; saveCards() }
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
    func setAuto(_ on: Bool) { if on { for s in settings.sources { rebase(s.path) } }; settings.autoLast = Date().timeIntervalSince1970; settings.auto = on; watch() }
    /// Auto-sort for one folder. As with the main switch, only files that come after this are new.
    func setAuto(_ root: String, _ on: Bool) { guard let i = settings.sources.firstIndex(where: { $0.path == root }) else { return }; if on { rebase(root) }; settings.sources[i].auto = on; Task { await countHeld() } }
    func watch() {
        let l = settings.sources.filter { $0.on }.map(\.path); watcher?.stop(); watcher = l.isEmpty ? nil : Watcher(l + (settings.mail ? [Self.mailFolder] : [])) { changed in Task { @MainActor in await self.changed(changed) } }
        if settings.auto, settings.autoWhen == .once { Task { for s in self.settings.sources { await self.arrive(s.path) } } } else { Task { await self.countHeld() } }; if !sortingHeld { planAuto() }
    }
    static var mailFolder: String { join(NSHomeDirectory(), "Library/Containers/com.apple.mail/Data/Library/Mail Downloads") }
    private func changed(_ roots: Set<String>) async {
        if settings.mail, roots.contains(where: { $0.hasPrefix(Self.mailFolder) }) { bringMail() }
        for r in roots { if settings.auto, settings.autoWhen == .once, settings.sources.contains(where: { $0.path == r && $0.auto }) { await arrive(r) } else if case .folder(r) = page, desk(r).phase == .ready { await lookAgain(r) } }
        if settings.auto, settings.autoWhen != .once { await countHeld(roots) }
    }
    /// The folder on the page changed: new files join the list, files that went away leave it, and nothing starts over. Nothing is moved.
    private func lookAgain(_ root: String) async {
        guard arriving.insert(root).inserted else { again.insert(root); return }; defer { arriving.remove(root); if again.remove(root) != nil { Task { await changed([root]) } } }
        let d = desk(root), turn = d.turn, disk = disk; guard let s = try? await Task.detached(operation: { try scan(root, disk: disk) }).value, d.turn == turn, d.phase == .ready else { return }
        if s.refused != nil { d.turnOver(); d.phase = .idle; await read(root); return }
        d.left = s.left; d.existing = s.folders; var slow: [FileInfo] = []
        let here = Set(s.files.map(\.path) + s.left.map { join(root, $0.name) }); for p in d.found.keys where !here.contains(p) { drop(d, p) } // one that is being saved stays for now
        for f in s.files { if let c = d.found[f.path], c.size == f.size, abs(c.mtime - f.mtime) < 1, !c.unread { continue }; if let c = shelf.known(f, root: root), c.readAt > 0 { d.found[f.path] = c } else if Self.needsNoReading(f) { var c = Card(f, root: root); c.readAt = Date().timeIntervalSince1970; shelf.put(c); d.found[f.path] = c } else { slow.append(f) } }
        if !slow.isEmpty { await pool.read(slow, each: { f, r in await self.took(f, r, desk: d, turn: turn, total: slow.count) }); await pool.rest() }
        let infos = Array(d.found.values).map(\.info), sets = await Task.detached { copies(infos, disk: disk) }.value, alike = await alikeNow(Array(d.found.values), anyShape: true); guard d.turn == turn, d.phase == .ready else { return }
        d.copySets = sets; d.alike = alike; plan(d, rush: true); await d.run?.value; guard d.turn == turn, d.phase == .ready else { return }; touch(); d.epoch = stamp; saveCards()
        let before = d.closer; d.closer = Task { await before?.value; if !Task.isCancelled, d.turn == turn { await lookCloser(d) } }
        // A file saved a moment ago is not finished for sure: look once more when it has settled.
        if s.left.contains(where: { $0.why.hasPrefix("It changed a moment ago") }), settling.insert(root).inserted { Task { try? await Task.sleep(for: .seconds(6)); self.settling.remove(root); if case .folder(root) = self.page { await self.changed([root]) } } }
    }
    /// A file that auto-sort was not sure about joins the open list.
    private func joins(_ d: Desk, _ c: Card, _ sets: [CopySet]) { guard d.phase == .ready || d.isReading else { return }; d.found[c.path] = c; d.left.removeAll { $0.name == c.name }; if !sets.isEmpty { let names = Set(sets.map(\.keep.path)); d.copySets = d.copySets.filter { !names.contains($0.keep.path) } + sets }; plan(d, rush: true) }
    /// Attachments that you open in Mail land in Mail's own folder. A copy comes to the first folder; Mail keeps its own.
    private func bringMail() {
        guard let to = settings.sources.first?.path else { return }; var seen = baseline["mail"] ?? []
        let l = walk(Self.mailFolder, disk: disk, maxDepth: 2).filter { !seen.contains($0.inode) }; for f in l { seen.insert(f.inode); if Date().timeIntervalSince1970 * 1000 - f.birth < 86_400_000, ((try? disk.stat(join(to, f.name))) ?? nil) == nil { try? mover.copyChecked(f.path, join(to, f.name)) } }
        baseline["mail"] = seen; saveBaseline()
    }
    /// How many new files wait for the next auto-sort. Nothing is opened.
    func countHeld(_ roots: Set<String>? = nil) async {
        guard settings.auto, settings.autoWhen != .once else { if !held.isEmpty { held = [:] }; return }; let disk = disk; var soon = false
        for r in settings.sources.filter({ $0.auto && (roots == nil || roots!.contains($0.path)) }).map(\.path) {
            guard let s = try? await Task.detached(operation: { try scan(r, disk: disk) }).value else { continue }; let base = baseline[r] ?? [], out = Set(settings.leaveOut), n = s.files.filter { !base.contains($0.inode) && !out.contains($0.path) }.count
            if held[r] ?? 0 != n { held[r] = n }; if s.left.contains(where: { $0.why.hasPrefix("It changed a moment ago") }) { soon = true }
        }
        let on = Set(settings.sources.filter(\.auto).map(\.path)); if held.keys.contains(where: { !on.contains($0) }) { held = held.filter { on.contains($0.key) } }
        if soon { recount?.cancel(); recount = Task { try? await Task.sleep(for: .seconds(6)); if !Task.isCancelled { await countHeld(roots) } } } // it counts when it is finished
    }
    /// Files what is new. With `held`, everything that waited is filed now, and the caller says it once. Nothing comes back when the folder is busy.
    @discardableResult func arrive(_ root: String, held: Bool = false) async -> [Arrived]? {
        guard settings.auto, held || settings.autoWhen == .once, settings.sources.contains(where: { $0.path == root && $0.auto }) else { return [] }; if held, arriving.contains(root) || desk(root).phase == .sorting { return nil }; guard arriving.insert(root).inserted else { again.insert(root); return nil }; var got: [Arrived] = []; func say(_ a: Arrived) { if held { got.append(a); keep(a) } else { show(a) } }
         defer { arriving.remove(root); if again.remove(root) != nil { Task { await changed([root]) } } } // one that came meanwhile is not forgotten
        let disk = disk, base = baseline[root] ?? []
        guard let s = try? await Task.detached(operation: { try scan(root, disk: disk) }).value, s.refused == nil else { return [] }
        let out = held ? Set(settings.leaveOut) : [], fresh = s.files.filter { !base.contains($0.inode) && !out.contains($0.path) }
        if s.left.contains(where: { l in l.kind == "partial" && Date().timeIntervalSince1970 * 1000 - (((try? disk.stat(join(root, l.name))) ?? nil)?.mtime ?? 0) < 1_200_000 }) { Task { try? await Task.sleep(for: .seconds(6)); if held { await self.sortHeld(only: root) } else { await self.arrive(root) } } } // look again when it has finished
        guard !fresh.isEmpty, desk(root).phase != .sorting else { return fresh.isEmpty ? [] : nil }
        for f in fresh {
            if held { while desk(root).phase == .sorting { try? await Task.sleep(for: .milliseconds(300)) }; guard settings.auto else { break }; if ((try? disk.stat(f.path)) ?? nil)?.inode != f.inode { continue } } // you sorted it yourself meanwhile
            var r = Reading(); if !Self.needsNoReading(f) { let b = Bag([]); await pool.read([f]) { _, x in _ = await b.add({ var c = Card(f, root: root); c.keep(x); return c }()) }; r = await b.all.first?.reading ?? r }
            guard has(root) else { break } // taken away while this file was read
            if r.unread { joins(desk(root), card(f, r, root: root), []); readLater(); continue } // stays new
            var c = card(f, r, root: root); if c.group == "audio", voiceReady { c = await heard(c) }
            if settings.appleModel, modelState == .ready, !c.suggest(ctx).sure, c.sayable { c.says = await AppleModel.facts(c.text, name: c.name) ?? c.says; c.label(c.suggest(ctx)) }
            guard has(root) else { break }; baseline[root, default: []].insert(f.inode); shelf.put(c)
            let twins = shelf.all.filter { $0.root == root && $0.path != f.path && $0.size == f.size }.map(\.info) + [f], sets = await Task.detached { copies(twins, disk: disk) }.value.filter { $0.extra.contains { $0.path == f.path } }
            var t = settle(makeTray([c], ctx: ctx, copies: sets), root: root, existing: s.folders, disk: disk); guard !t.isEmpty else { continue }
            if held, let mine = desk(root).items.first(where: { $0.id == f.path && $0.byHand && !$0.waits }) { t = settle([mine], root: root, existing: s.folders, disk: disk); if t.first?.still != false { continue } } // the folder or name you chose while it waited
            if t[0].waits || !t[0].on { say(Arrived(path: f.path, name: f.name, was: f.name, folder: "", run: nil, root: root, waits: true)); joins(desk(root), c, sets); continue }
            t[0].on = true; let step = steps(t, root: root); guard let one = step.first, let out = try? mover.run(root: root, steps: step, kind: "auto"), out.results.first?.state == "done" else { continue }
            follow(f.path, to: one.to, root: root); say(Arrived(path: one.to, name: baseOf(one.to), was: f.name, folder: t[0].folder, run: out.id, root: root))
            if case .folder(root) = page, desk(root).phase == .ready { drop(desk(root), f.path) }
        }
        await pool.rest(); saveBaseline(); await history(); touch(); saveCards(); publishWidget(); return got
    }
    private func keep(_ a: Arrived) { arrived.insert(a, at: 0); if arrived.count > 30 { arrived.removeLast() } }
    private func show(_ a: Arrived) { keep(a); arrivals.show(a, self); Sound.play("set", settings) }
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
        let last = filings.lazy.flatMap(\.done).filter { !PrivateFolders.shared.covers($0.to) }.prefix(4); let w = WidgetFacts(waiting: desks.values.reduce(0) { $0 + $1.items.count }, sortedToday: today.reduce(0) { $0 + $1.done.count }, last: last.map { baseOf($0.to) }, folders: last.map { $0.note?.folder ?? "" }, at: Date().timeIntervalSince1970)
        store.save(w, "widget.json"); store.save(runs.prefix(60).flatMap(\.done).filter { $0.act == .move && !PrivateFolders.shared.covers($0.to) }.map(\.to), "marks.json"); WidgetPing.reload()
    }
}
extension Card { var sayable: Bool { text.count > 20 && unasked }
    func sameLabel(_ c: Card) -> Bool { kind == c.kind && label == c.label && date == c.date && amount == c.amount && sender == c.sender && title == c.title } }
extension Desk { var copySets: [CopySet] { get { _sets } set { _sets = newValue } } }

/// Small stone sounds. Off unless you switch them on.
@MainActor enum Sound {
    private static var made: [String: NSSound] = [:]
    static func play(_ n: String, _ s: Prefs) { guard s.sounds else { return }; if made[n] == nil, let u = Bundle.main.url(forResource: n, withExtension: "wav") { made[n] = NSSound(contentsOf: u, byReference: true) }; made[n]?.stop(); made[n]?.play() }
}
extension AppModel { func forgetReadings() { readingsForgotten(); settings.memory.papers = []; found = []; answer = nil; for d in desks.values where d.phase != .sorting { d.turnOver(); d.phase = .idle; d.items = []; d.found = [:] }; if case .folder(let r) = page { Task { await read(r) } } } }
