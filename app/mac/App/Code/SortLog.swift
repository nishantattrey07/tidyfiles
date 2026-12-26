import Foundation
import TidyEngine

// `TidyFiles --read --log <folder> --support <folder with copies of the settings> --out <folder> [--saved <copy of cards.json>]`
// Goes through a folder the way the Sort page does and writes down how each decision was made. No window, and nothing in the folder is changed.

/// What the reader noticed while it read one file.
struct ReadNotes: Codable {
    var path: String; var lines = 0; var unsure = 0; var sureness = 0.0; var hindiWanted = false; var hindiReady = Hindi.ready; var titleFrom: String?; var seconds = 0.0; var letters = 0
    /// Always true: it only remembers that the Hindi reader was wanted.
    mutating func wantsHindi() -> Bool { hindiWanted = true; return true }
}

private struct FileLog: Codable {
    struct Answer: Codable, Equatable { var kind: String; var folder: String; var name: String; var ready: Bool; var conf: Double }
    struct Line: Codable { var text: String; var p: Double }
    struct Near: Codable { var part: String; var line: String }
    struct Change: Codable { var what: String; var app: String; var now: String }
    var id: String; var name: String; var path: String; var ext: String; var group: String; var size: Int64; var born: String; var site: String?
    var skipped: String?; var skipKind: String?; var aside = false; var check: Int?
    var opened = false; var fromSaved = false; var how: String?; var letters = 0; var pages = 0; var locked = false; var problem: String?; var title: String?; var takenDate: String?; var camera: String?; var labels: [String] = []; var text = ""; var notes: ReadNotes?
    var appleAsked = false; var appleWhyNot: String?; var says: ModelSays?; var before: Answer?
    var trace: DecisionTrace?; var weigh: [Line] = []; var near: [Near] = []
    var answer: Answer?; var label = ""; var why: [String] = []; var copyOf: String?; var barred = false; var bumped = false; var decider = ""; var reason = ""
    var differs: [Change] = []
}
private struct FolderLog: Codable {
    var made: String; var folder: String; var title: String; var part: String; var version: String; var model: String; var hindi: Bool; var rules: [String]; var habits: [String]; var rename: String; var folders: [String]; var kinds: [String: [String]]; var saved: Int; var unchanged: Bool; var entries: Int; var seconds: Double; var sameAsList: Bool; var usualWay: String; var questions: [GroupQuestion]
    var files: [FileLog]
}

private func stop(_ s: String) -> Never { FileHandle.standardError.write(Data("STOPPED: \(s)\n".utf8)); exit(2) }
private func tell(_ s: String) { FileHandle.standardError.write(Data("\(s)\n".utf8)) }
/// The same number for the same words on every run, unlike Swift's own hash.
private func number(_ s: String) -> UInt64 { var h: UInt64 = 14695981039346656037; for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }; h ^= h >> 33; h = h &* 0xff51afd7ed558ccd; h ^= h >> 33; return h }

func logFolder(_ a: [String]) -> Never {
    func value(_ k: String) -> String? { a.firstIndex(of: k).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
    func real(_ p: String) -> String { (URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL.path as NSString).resolvingSymlinksInPath } // also for a path that starts here
    guard let r = a.first, !r.hasPrefix("--"), let s = value("--support"), let o = value("--out") else { stop("say which folder, --support and --out") }
    let root = real(r), support = real(s), out = real(o), usual = join(NSHomeDirectory(), "Library/Application Support/TidyFiles")
    for (p, what) in [(support, "the settings"), (out, "the log")] {
        if p == root || p.hasPrefix(root + "/") { stop("\(what) must not be in the folder that is looked at") }
        if p == real(usual) || p.hasPrefix(real(usual) + "/") { stop("\(what) must be a copy, not the app's own folder") }
    }
    guard FileManager.default.fileExists(atPath: join(support, "settings.json")), FileManager.default.fileExists(atPath: join(support, "private.json")) else { stop("settings.json and private.json must be in \(support)") }
    let saved = value("--saved")
    Task.detached { do { try await follow(root, support, out, saved, title: value("--title") ?? baseOf(root)); exit(0) } catch { stop("\(error)") } }
    dispatchMain()
}

/// Name, size, dates and number of everything that lies loose in the folder.
private func listing(_ root: String, _ disk: Disk) throws -> [String: String] {
    var out: [String: String] = [:]; for n in try disk.list(root) { if let s = try? disk.stat(join(root, n)) { out[n] = "\(s.size) \(s.mtime) \(s.birth) \(s.inode)" } else { out[n] = "?" } }; return out
}

private func follow(_ root: String, _ support: String, _ out: String, _ saved: String?, title: String) async throws {
    let began = Date(), disk = Disk(), store = Store(support: support)
    PrivateFolders.shared.load(support: support); if PrivateFolders.shared.unreadable { stop("the list of private folders can't be read") }
    if PrivateFolders.shared.coversReally(root) { stop("this folder is private") }
    guard var prefs = store.load(Prefs.self, "settings.json") else { stop("settings.json can't be read") }
    prefs.memory.dropUnmarked(); let ctx = prefs.context(Bayes(extra: prefs.memory.papers)), maker = ListMaker()
    let first = try listing(root, disk), s = try scan(root, disk: disk); if let r = s.refused { stop(r) }

    // Only the cards of this folder are kept from the saved list. The rest is let go unread.
    var shelf = Shelf(), cards: [String: Card] = [:], notes: [String: ReadNotes] = [:], fresh: [String: Reading] = [:], fromSaved = Set<String>()
    if let saved { guard let d = FileManager.default.contents(atPath: saved), let l = try? JSONDecoder().decode([Card].self, from: d) else { stop("the saved list can't be read") }; shelf = Shelf(l.filter { $0.path.hasPrefix(root + "/") && dirOf($0.path) == root }) }
    var slow: [FileInfo] = []
    for f in s.files {
        if let c = shelf.known(f, root: root), c.readAt > 0 { cards[f.path] = c; fromSaved.insert(f.path); if await !AppModel.needsNoReading(f) { slow.append(f) } }
        else if await AppModel.needsNoReading(f) { cards[f.path] = Card(f, root: root) } else { slow.append(f) }
    }
    let notesFile = join(out, "notes-\(ProcessInfo.processInfo.processIdentifier).jsonl"); try disk.mkdirAll(out); FileManager.default.createFile(atPath: notesFile, contents: nil, attributes: [.posixPermissions: 0o600])
    let bag = Readings(), pool = ReaderPool(Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0]), ["--reader", "--notes", notesFile])
    tell("Reading \(slow.count) files"); let count = slow.count
    await pool.read(slow) { f, r in let n = await bag.add(f.path, r); if n % 25 == 0 || n == count { tell("  read \(n) of \(count)") } }; await pool.rest()
    fresh = await bag.all
    for f in slow where cards[f.path] == nil { guard let r = fresh[f.path] else { continue }; var c = Card(f, root: root); c.keep(r); c.readAt = Date().timeIntervalSince1970; if prefs.eventsForPhotos, c.group == "image", let day = c.takenDate { c.event = Events.at(day, c.takenTime) }; cards[f.path] = c }
    for l in (try? String(contentsOfFile: notesFile, encoding: .utf8))?.split(separator: "\n") ?? [] { if let n = try? JSONDecoder().decode(ReadNotes.self, from: Data(l.utf8)) { notes[n.path] = n } }
    try? FileManager.default.removeItem(atPath: notesFile)

    let alike = alikeSets(Array(cards.values), anyShape: true) { picturePrint($0.path, disk: disk) }
    let sets = copies(cards.values.map(\.info).sorted { $0.path < $1.path }, disk: disk)
    func list() async throws -> ListMaker.Made { try await maker.list(ListMaker.Order(root: root, cards: Array(cards.values), context: ctx, number: 1, copies: sets, alike: alike, leaveOut: Set(prefs.leaveOut), existing: s.folders), disk: disk) }
    let made1 = try await list(), before = Dictionary(uniqueKeysWithValues: made1.items.map { ($0.id, $0) })

    // The second look, with the same conditions as on the Sort page.
    let state = await MainActor.run { AppleModel.state }; var asked = Set<String>(), whyNot: [String: String] = [:]
    let voice = Voice.ready(prefs.speech)
    for it in made1.items {
        guard let c = cards[it.id] else { continue }
        if ["audio", "video"].contains(c.group), c.segments.isEmpty, c.how != "speech", (c.duration ?? 0) < 3600, it.card.kind != "screenrec", voice {
            let l = await Voice.listen(c.path, lang: prefs.speech); var x = c; x.segments = l; x.text = String(l.map(\.text).joined(separator: "\n").prefix(20000)); x.how = "speech"; if let t = l.first?.text { x.ownTitle = headline(x.text) ?? squash(t).head(60) }; cards[it.id] = x; continue
        }
        let wants = it.waits || (it.card.kind == "letter" && isUnclear(c.name))
        if !c.unasked { asked.insert(it.id); continue } // its answer is in the saved list
        whyNot[it.id] = !wants ? "sure" : c.text.count <= 20 ? "notext" : !prefs.appleModel ? "off" : state != .ready ? "notready" : nil
        if whyNot[it.id] == nil { asked.insert(it.id) }
    }
    let todo = made1.items.map(\.id).filter { asked.contains($0) && cards[$0]!.unasked }; if !todo.isEmpty { tell("Asking Apple's model about \(todo.count) files") }
    for (n, id) in todo.enumerated() { let c = cards[id]!, x = await AppleModel.ask(c.text, name: c.name); if x.busy { tell("The Mac was too busy for Apple's model: \(todo.count - n) files were not asked about, so this log is not complete"); break }; cards[id]!.says = ModelSays.after(x.says, was: c.says, busy: false); if (n + 1) % 10 == 0 || n + 1 == todo.count { tell("  asked \(n + 1) of \(todo.count)") } }
    let made = todo.isEmpty && !voice ? made1 : try await list(), items = Dictionary(uniqueKeysWithValues: made.items.map { ($0.id, $0) })

    var logs: [FileLog] = [], same = true
    func blank(_ n: String) -> FileLog { let p = join(root, n), f = FileInfo(path: p), st = try? disk.stat(p); return FileLog(id: String(number(p), radix: 36), name: n, path: p, ext: f.ext, group: f.group, size: st?.size ?? 0, born: isoLocal(ms: st?.birth ?? 0)) }
    for l in s.left { var x = blank(l.name); x.skipped = l.why; x.skipKind = l.kind; x.reason = "skipped"; logs.append(x) }
    let known = Set(s.left.map(\.name) + s.files.map(\.name))
    for n in first.keys where !known.contains(n) { var x = blank(n); x.skipped = n == ".DS_Store" || n == ".localized" ? "A hidden file that macOS makes" : "It came or went while I was looking"; x.skipKind = "hidden"; x.reason = "skipped"; logs.append(x) }
    let copy = Dictionary(sets.flatMap { c in c.extra.map { ($0.path, c.keep.path) } }, uniquingKeysWith: { a, _ in a })
    for f in s.files {
        var x = blank(f.name); x.site = f.site
        guard let c = cards[f.path] else { x.skipped = "A private folder: I never open it"; x.skipKind = "private"; x.reason = "skipped"; logs.append(x); continue }
        let log = DecisionLog(), d = decide(c.info, c.reading, ctx, model: c.says, log: log), t = log.trace; if d != made.decisions[f.path] { same = false }
        x.opened = fresh[f.path] != nil; x.fromSaved = fromSaved.contains(f.path); x.how = c.how; x.letters = c.text.count; x.pages = c.pages; x.locked = c.locked; x.problem = c.problem; x.title = c.ownTitle; x.takenDate = c.takenDate; x.camera = c.camera; x.labels = c.labels; x.text = String(c.text.prefix(6000)); x.notes = notes[f.path]
        x.appleAsked = asked.contains(f.path); x.appleWhyNot = whyNot[f.path]; x.says = c.says; x.trace = t; x.label = d.label; x.why = d.why
        // Hide one line at a time and ask the trained reader again: where its answer drops most, that line spoke for it.
        if let top = t.trained.first, let reader = ctx.trained { let part = String(c.text.prefix(4000)), lines = part.components(separatedBy: "\n"); var l: [FileLog.Line] = []
            for (i, w) in lines.enumerated() where i < 60 && w.trimmingCharacters(in: .whitespaces).count > 2 { var y = lines; y.remove(at: i); let g = reader.top(y.joined(separator: "\n"), 30); if g.isEmpty { continue }; let p = g.first { $0.kind == top.kind }?.p ?? 0; if top.p - p > 0.01 { l.append(.init(text: String(squash(w).prefix(120)), p: top.p - p)) } }
            x.weigh = Array(l.sorted { $0.p > $1.p }.prefix(5)) }
        for p in t.parts where ["sender", "amount", "title"].contains(p.what) { let v = p.what == "amount" ? p.value.filter { $0.isNumber } : fold(p.value); if v.count > 1, let l = c.text.split(separator: "\n").first(where: { let y = p.what == "amount" ? $0.filter { $0.isNumber } : fold(String($0)); return y.contains(v) }) { x.near.append(.init(part: p.what, line: String(squash(String(l)).prefix(140)))) } }
        func answer(_ i: TrayItem) -> FileLog.Answer { .init(kind: i.copyOf != nil ? "duplicate" : i.plan.kind, folder: i.folder, name: i.final, ready: !i.waits, conf: i.plan.conf) }
        if let it = items[f.path] {
            x.answer = answer(it); if it.near != nil { x.why = it.plan.why }; x.copyOf = it.copyOf; x.barred = it.barred; x.bumped = it.stem + (f.ext.isEmpty ? "" : "." + f.ext) != it.final && it.on && stemOf(it.final) != it.stem
            if todo.contains(f.path), let b = before[f.path] { x.before = answer(b) }
        } else { x.skipped = d.leave ? "Your rule says: leave it alone (\(t.folderWhy ?? ""))" : "You told TidyFiles to leave this file out"; x.skipKind = d.leave ? "rule" : "leftout"; x.reason = "skipped"; logs.append(x); continue }
        (x.decider, x.reason) = explain(x, t)
        // What another reading of the file would give, next to the one the app keeps.
        if x.fromSaved, let r = fresh[f.path] { var n = c; n.keep(r); let e = n.suggest(ctx)
            func diff(_ w: String, _ p: String, _ q: String) { if p != q { x.differs.append(.init(what: w, app: p, now: q)) } }
            diff("type", d.label, e.label); diff("folder", d.folder, e.folder); diff("name", d.stem, e.stem); diff("state", d.sure ? "ready" : "waiting", e.sure ? "ready" : "waiting"); if c.text != n.text { diff("letters read", "\(c.text.count)", "\(n.text.count)"); if c.text.count == n.text.count { x.differs.append(.init(what: "text", app: "other letters", now: "other letters")) } }
        }
        if x.fromSaved, let k = shelf.cards[f.path], k.kind != d.kind { x.differs.append(.init(what: "type kept by the app", app: KINDS[k.kind]?.label ?? k.kind, now: d.label)) }
        logs.append(x)
    }

    // One in four answers is kept aside, chosen by a fixed number and not by hand. Copies of one file go to the same side. The files to check are drawn the same way.
    for i in logs.indices where logs[i].answer != nil { logs[i].aside = false }
    for ready in [true, false] {
        let group = logs.indices.filter { logs[$0].answer?.ready == ready && copy[logs[$0].path] == nil }.sorted { number("aside" + logs[$0].path) < number("aside" + logs[$1].path) }
        for i in group.prefix((group.count + 3) / 4) { logs[i].aside = true }
        let draw = logs.indices.filter { logs[$0].answer?.ready == ready }.sorted { number("check" + logs[$0].path) < number("check" + logs[$1].path) }
        for (n, i) in draw.enumerated() { logs[i].check = n }
    }
    let side = Dictionary(logs.map { ($0.path, $0.aside) }, uniquingKeysWith: { a, _ in a }); for i in logs.indices { if let k = copy[logs[i].path] { logs[i].aside = side[k] ?? false } }
    logs.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    let last = try listing(root, disk), i = Bundle.main.infoDictionary ?? [:]
    let habits = prefs.memory.offers().map(\.text) // counted, not yet answered
    let places = Array(Set(FOLDERS.map { prefs.folderNames[$0] ?? $0 } + s.folders + logs.compactMap { $0.answer?.folder })).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    var whole = FolderLog(made: ISO8601DateFormatter().string(from: Date()), folder: root, title: title, part: "", version: "\(i["CFBundleShortVersionString"] ?? "?")", model: state == .ready ? (prefs.appleModel ? "on" : "off") : "notready", hindi: Hindi.ready, rules: prefs.rules.filter(\.on).map(\.text), habits: habits.sorted(), rename: prefs.rename.rawValue, folders: places, kinds: KINDS.mapValues { [$0.label, prefs.folderNames[$0.folder] ?? $0.folder] }, saved: fromSaved.count, unchanged: first == last, entries: first.count, seconds: Date().timeIntervalSince(began), sameAsList: same, usualWay: isoLocal(Date()), questions: made.questions, files: [])
    guard logs.count == first.count else { stop("\(first.count) things in the folder, but \(logs.count) in the log") }
    let e = JSONEncoder(); e.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
    func write(_ part: String, _ l: [FileLog]) throws { whole.part = part; whole.files = l; let p = join(out, "log-\(part).json"); try e.encode(whole).write(to: URL(fileURLWithPath: p), options: .atomic); try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: p) }
    try write("work", logs.filter { !$0.aside }); try write("ASIDE", logs.filter(\.aside))
    let d = logs.filter { $0.answer != nil }, ready = d.filter { $0.answer!.ready }.count
    let asks = made.questions, waits = Set(items.values.filter(\.waits).map(\.id)), held = Set(asks.flatMap(\.files)).intersection(waits).count
    if held > 0 { tell("\(held) of the waiting files are in \(asks.count) question cards. The app does not save the answers to these cards, so this log cannot know them: when all are answered, the page shows \(ready + held) ready and \(d.count - ready - held) to check.") }
    tell("\(first.count) things: \(logs.count - d.count) skipped, \(ready) ready, \(d.count - ready) waiting. \(first == last ? "Nothing in the folder changed." : "NOTE: the folder changed while I looked.") \(same ? "The log and the app's own list agree." : "WARNING: the log and the app's own list differ.") \(Int(Date().timeIntervalSince(began))) s")
}
private actor Readings { var all: [String: Reading] = [:]; func add(_ p: String, _ r: Reading) -> Int { all[p] = r; return all.count } }

/// Who made the file ready, or why it waits. Short names; the page puts them in words.
private func explain(_ x: FileLog, _ t: DecisionTrace) -> (String, String) {
    if x.barred { return ("", "privatefolder") }; if x.copyOf != nil { return ("copy", "copy") }
    let by = t.folderBy, a = t.stages.dropLast(), was = a.last?.conf ?? 0
    if x.answer!.ready {
        if was < SURE { return (by, by) }
        // The last step that brought the score over the line.
        for s in a.reversed() where s.conf >= SURE && (s.was ?? 0) < SURE { let w = s.at == "words" && !(t.points.first { $0.kind == s.kind }.map { $0.words > 0 } ?? false) ? "name" : s.at; return (w, w) }
        return ("ending", "ending")
    }
    if x.locked { return ("", "locked") }; if x.problem == Reading.noReader { return ("", "unread") }; if x.problem != nil { return ("", "damaged") }
    if x.group == "other" { return ("", "unknown") }
    if x.group != "image", x.letters <= 25 { return ("", "notext") }
    if let s = t.stages.first(where: { $0.at == "trained" }), s.note == "held" || s.conf < (s.was ?? 0) { return ("", "disagree") }
    if let s = t.stages.first(where: { $0.at == "apple" }) { if x.says?.kind == "other" { return ("", "none") }; if s.note == "split" || s.note == "other" { return ("", "disagree") } }
    return ("", x.group == "image" ? "picture" : "weak")
}
