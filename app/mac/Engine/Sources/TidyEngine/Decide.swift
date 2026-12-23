import Foundation

public let SURE = 0.7

/// A loose file on disk.
public struct FileInfo: Codable, Hashable, Sendable {
    public var name: String; public var ext: String; public var group: String; public var path: String; public var folder = ""; public var size: Int64 = 0; public var mtime = 0.0; public var birth = 0.0; public var inode: UInt64 = 0; public var site: String? = nil
    public init(path: String, folder: String = "") { self.path = path; name = baseOf(path); ext = extOf(name); group = groupOf(name); self.folder = folder }
}
public struct Segment: Codable, Hashable, Sendable { public var at: Double; public var text: String; public init(at: Double, text: String) { self.at = at; self.text = text } }
/// How a picture looks, in a few numbers: enough to find near-copies and pick the sharpest.
public struct Look: Codable, Hashable, Sendable { public var mark: UInt64; public var sharp: Double; public var pixels: Int; public var w: Int; public var h: Int
    /// The picture shows something with the shape of a bank card. Nil when that was not looked at.
    public var card: Bool? = nil
    public init(mark: UInt64, sharp: Double, pixels: Int, w: Int, h: Int, card: Bool? = nil) { self.mark = mark; self.sharp = sharp; self.pixels = pixels; self.w = w; self.h = h; self.card = card }
}

/// What was read inside a file.
public struct Reading: Codable, Hashable, Sendable {
    public var text = ""; public var title: String? = nil; public var pages = 0; public var how: String? = nil; public var takenDate: String? = nil; public var takenTime: String? = nil; public var place: String? = nil
    public var locked = false; public var problem: String? = nil; public var about: String? = nil; public var labels: [String] = []; public var photoGroup: String? = nil; public var segments: [Segment] = []; public var duration: Double? = nil; public var look: Look? = nil; public var camera: String? = nil
    public init() {}
}
/// What the on-device language model said. Nil when there is no such model on this Mac.
public struct ModelSays: Codable, Hashable, Sendable {
    public var kind: String? = nil; public var title: String? = nil; public var sender: String? = nil
    /// Which list of types it could choose from. Answers to an older list have an older number, or none.
    public var list: Int? = nil
    /// How often this file got no answer although the model answers other questions. A Mac that was too busy is not counted.
    public var tries: Int? = nil
    public init(kind: String? = nil, title: String? = nil, sender: String? = nil, list: Int? = ModelSays.list) { self.kind = kind; self.title = title; self.sender = sender; self.list = list }
    public static let list = 2
    public static let kinds = PAPER_KINDS + ["note", "other"]

    /// How often a file without an answer is asked about, and after how many seconds a busy Mac is asked again. After the last one, the next reading of the folder asks.
    public static let most = 2, pauses: [Double] = [60, 300, 900]
    /// What to keep after asking. macOS refuses the model while memory is short: then nothing is known about the file, and what was kept stays.
    public static func after(_ answer: ModelSays?, was: ModelSays?, busy: Bool) -> ModelSays? {
        if let answer { return answer }; if busy { return was }
        var none = ModelSays(); none.tries = (was?.list == list ? was?.tries ?? 0 : 0) + 1; return none
    }
}
extension Card {
    /// Never asked, asked when the model had fewer types to choose from, or left without an answer and not yet asked often enough.
    public var unasked: Bool { says.map { $0.list != ModelSays.list || ($0.kind == nil && ($0.tries ?? 0) < ModelSays.most) } ?? true }
}

public enum RenameWhich: String, Codable, CaseIterable, Sendable { case unclear, all, never }

public struct Suggestion: Codable, Hashable, Sendable {
    public var kind: String; public var label: String; public var conf: Double; public var sure: Bool; public var folder: String; public var stem: String; public var renamed: Bool; public var why: [String]
    public var date: String? = nil; public var amount: Money? = nil; public var sender: String? = nil; public var title: String? = nil; public var alt: String? = nil; public var rule: String? = nil; public var leave = false
    /// The words or the name showed the type. A rule, a habit or the model alone does not.
    public var proved = false
}
public struct Context: Sendable {
    public var bayes: Bayes? = nil; public var trained: PaperReader? = nil; public var rules: [Rule] = []; public var learned = Memory(); public var folderNames: [String: String] = [:]; public var rename: RenameWhich = .unclear; public var dateAt: DateAt = .start; public var photoGroups = true; public var fyStart = 4; public var today: String? = nil
    public init() {}
}

let rxShot = Rx(any: #"^(screen ?shot|simulator screen|स्क्रीनशॉट|bildschirmfoto|captura de pantalla|capture d['’]écran|スクリーンショット)|\bscreenshot\b"#)
private let rxScreenRec = Rx(any: #"^(screen ?recording|screen-?rec|bildschirmaufnahme|grabación de pantalla|画面収録)"#)
private let rxCamera = Rx(any: #"^(img|dsc|dscn|dscf|pxl|mvimg|p\d{7}|dji|gopr|image from ios|fullsizerender|whatsapp image|photo)[ _-]?"#)
private let PLAIN: [String: String] = ["pptx": "presentation", "odp": "presentation", "key": "presentation", "ppt": "presentation", "xlsx": "spreadsheet", "ods": "spreadsheet", "csv": "spreadsheet", "tsv": "spreadsheet", "xls": "spreadsheet", "numbers": "spreadsheet"]
private let ENDING: [String: String] = ["log": "log", "srt": "subtitle", "vtt": "subtitle"]
/// Types that a picture is not turned into: a photo of a page of notes is still a photo.
private let LOOSE: Set<String> = ["letter", "book", "study", "resume", "paper", "meeting", "plan", "report", "note"]
/// Papers where a mistake costs most.
private let GRAVE: Set<String> = ["identity", "ticket", "hotel", "medical", "insurance", "payslip", "tax", "statement", "bill", "invoice", "receipt", "upi", "quotation", "contract", "certificate"]
public let HOW: [String: String] = ["ocr": "Your Mac read the text in the picture", "speech": "The name comes from what is said in it", "describe": "Your Mac looked at the picture", "event": "Your calendar had something at that time"]

/// One file in, one suggestion out: kind, name, folder, how sure, and why.
public func decide(_ file: FileInfo, _ read: Reading = Reading(), _ ctx: Context = Context(), model: ModelSays? = nil, log: DecisionLog? = nil) -> Suggestion {
    let text = read.text
    var why: [String] = [], kind = "note", conf = 0.2, hits: [String] = [], alt: String?, words: String?
    let g = file.group
    var weak: String?
    func fixed(_ k: String, _ c: Double, _ r: String) { kind = k; conf = c; why.append(r) }
    func paper() -> Verdict { let j = judge(enough ? text : "", bayes: ctx.bayes, pages: read.pages, ext: file.ext, name: file.name, log: log); hits = j.hits; alt = j.alt; return j }
    let none = Verdict(kind: nil, conf: 0, hits: [], alt: nil, agree: false)
    /// Web pages and Markdown only hold a text, as a Word file does. What they are stands in their headings and their text.
    let holder = WEB_ENDINGS.contains(file.ext) || ["md", "mdx", "markdown"].contains(file.ext)
    let jotted = g == "text" && !WEB_ENDINGS.contains(file.ext) && read.problem == nil && text.count < 300
    let speaks = !byName(file.name).isEmpty, enough = text.count > (hasNonASCII(text) ? 12 : 25)

    switch g {
    case "installer": fixed("installer", 0.96, ".\(file.ext) files install apps")
    case "archive": fixed("archive", 0.93, ".\(file.ext) files are packed archives")
    case "code": fixed("code", 0.88, ".\(file.ext) is a code or data file")
    case "font": fixed("font", 0.9, "A font file")
    case "design": fixed("design", 0.88, "A drawing or design file")
    case "audio": fixed("audio", 0.93, "A sound file")
    case "video": rxScreenRec.test(file.name) ? fixed("screenrec", 0.95, "A screen recording") : fixed("video", 0.93, "A video file")
    case "book": fixed("book", 0.95, ".\(file.ext) files are e-books")
    case "image":
        let shot = rxShot.test(file.name)
        let j = enough ? paper() : none; weak = j.kind
        // A photo or a screenshot of a paper is treated as that paper.
        if let k = j.kind, j.conf >= (shot ? 0.78 : 0.6), !LOOSE.contains(k) { kind = k; conf = j.conf; words = k }
        else if shot { hits = []; fixed("screenshot", 0.95, "The Mac or phone named it a screenshot") }
        else if read.takenDate != nil || rxCamera.test(file.name) {
            hits = []
            fixed("photo", text.count > 120 ? 0.6 : 0.9, read.takenDate != nil ? "It has a camera date inside" : "The name comes from a camera or phone")
            if text.count > 120 { why.append("It has a lot of text, so it may be a photo of a paper") }
        } else { hits = []; fixed("photo", text.count > 120 ? 0.5 : 0.72, "A picture") }
        // An ID needs the words and the look of a card. With the words alone it waits, because letters and forms about a person say the same.
        if let card = read.look?.card, !shot, kind == "photo" || kind == "identity" || conf < SURE {
            let id = idSigns(text, card: card)
            if weak == "identity" { weak = nil } // one weak word and the opinion of a model do not make an ID
            if id.words, id.against.isEmpty, kind != "identity" || conf < SURE {
                if kind != "photo" { alt = kind }
                kind = "identity"; hits = []; words = card ? "identity" : nil; conf = card ? 0.88 : 0.6
                why = [card ? "It looks like a card and says " + id.signs.prefix(4).map { "“\($0)”" }.joined(separator: ", ") : "It has the words of an ID but not the shape of a card, so please check"]
            } else if kind == "identity", !card, id.against.contains(where: { ["bank", "exam", "travel"].contains($0) }) {
                conf = min(conf, 0.6); words = nil // so that Apple's model, which reads the same words, cannot make it sure again
                why.append("It also reads like a paper of a bank, an exam or a journey, so please check")
            }
        }
    case "pdf", "office", "oldoffice", "text":
        let j = enough || speaks ? paper() : none; words = j.kind
        if let e = ENDING[file.ext] { hits = []; words = nil; fixed(e, 0.93, ".\(file.ext) files are \(KINDS[e]!.plural)") }
        else if let p = PLAIN[file.ext], j.conf < 0.8 { hits = []; words = nil; fixed(p, 0.88, ".\(file.ext) files are \(KINDS[p]!.plural)") }
        else if let k = j.kind {
            kind = k; conf = j.conf
            if hits.isEmpty { why.append("The name says it is \(KINDS[k]!.label.lowercased())") }
            if read.locked { why.append("Locked with a password, so I could not read inside") } else if let p = read.problem { why.append("I could not read inside: \(p)") }
        }
        else if g == "text", jotted { fixed("note", 0.72, "A plain text file") }
        else { fixed("note", read.locked || read.problem != nil ? 0.2 : 0.35, read.locked ? "Locked with a password, so I could not read inside" : read.problem.map { "I could not read inside: \($0)" } ?? "I could not find enough readable text inside") }
        // A few jotted lines are a note. Longer text can be anything: a plan, a lesson, a chat. That it shows no clear sign proves nothing.
        if jotted, conf < 0.45, !speaks { kind = "note"; conf = 0.72; hits = []; words = nil; why.append("Plain text, with no sign of a special kind") }
    default: fixed("note", 0.2, file.ext.isEmpty ? "The file has no ending, so its type is unclear" : "I don’t know .\(file.ext) files")
    }
    // What a paper must show. Looked at only where a guess could decide.
    let reads = ["pdf", "office", "oldoffice", "text", "image"].contains(g) && enough && ENDING[file.ext] == nil && PLAIN[file.ext] == nil
    let money = reads && conf < 0.98 ? moneySigns(text) : MoneySigns(), exam = reads && isExamTicket(text)
    if exam, kind == "identity" || kind == "ticket" || conf < SURE { // it carries the signs of an ID and of a ticket, and is neither
        alt = nil; kind = "note"; words = nil; hits = []; conf = 0.6; why = ["It is a ticket for an exam, so please check where you want it"]
    } else if g != "image", reads, conf < SURE, let n = money.names, money.all, text.count < 4000 {
        if kind != n { alt = kind }
        kind = n; words = n; conf = 0.8; hits = []; why = ["It is \(KINDS[n]!.label.lowercased()): it has a sum, a number and a name"]
    }
    if !hits.isEmpty { why.append("The text says " + hits.prefix(4).map { "“\($0)”" }.joined(separator: ", ")) }

    log?.stage(words != nil ? "words" : g == "image" ? "picture" : ["pdf", "office", "oldoffice", "text"].contains(g) && ENDING[file.ext] == nil && PLAIN[file.ext] == nil ? "unread" : "ending", kind, conf, why)

    /// What the words and the name said, also when the trained reader puts a guess of its own in its place below.
    let first = g == "image" ? nil : words.map { (kind: $0, hits: hits) }
    var twoTypes = false, split = false
    /// Where a type goes with your rules and habits, or nil when a rule about the type decides.
    func home(_ k: String) -> String? {
        if ctx.rules.contains(where: { $0.on && $0.when.kinds != nil }) { return nil }
        if let h = ctx.learned.kind[k], h.n >= 2 { return h.folder }; return KINDS[k]?.folder
    }
    /// A guess at a paper about money or a journey, against the words, without anything in the text that proves it.
    func baseless(_ k: String) -> Bool {
        guard g != "image", first.map({ KINDS[$0.kind]!.folder != KINDS[k]!.folder }) ?? true else { return false }
        return k == "ticket" ? !hasTrip(text) : KINDS[k]!.folder == "Finance" && !money.real
    }
    // The trained reader. It learned from whole papers, so it knows more than the words above, but it reads the same text:
    // a clear name, clear words or Apple's model can hold it back, and what it says alone is never learned from.
    if ["pdf", "office", "oldoffice", "text", "image"].contains(g), PLAIN[file.ext] == nil, ENDING[file.ext] == nil, enough, !exam, let t = ctx.trained?.guess(text), let tk = KINDS[t.kind], !baseless(t.kind) {
        let says = tk.label.lowercased(), named = byName(file.name).first
        // Research for work and a scientific paper read alike. In a web page or in Markdown, which are mostly the first, "paper" is only a hint.
        let strong = t.p >= PaperReader.limit && !(holder && t.kind == "paper")
        let held = named.map { $0 != t.kind && KINDS[$0]!.folder != tk.folder } ?? false || ((model?.kind).flatMap { KINDS[$0] }.map { $0.folder != tk.folder } ?? false)
        split = strong && g != "image" && (g != "text" || holder) && t.kind != model?.kind
        if let log { let l = ctx.trained!.top(text, 5); log.change { $0.trained = l.map { .init(kind: $0.kind, p: $0.p) }; $0.trainedHeldBy = !held ? nil : named.map { $0 != t.kind && KINDS[$0]!.folder != tk.folder } ?? false ? "name" : "apple" } }
        if g == "image" { if kind == "photo", weak == t.kind, strong, !held, !LOOSE.contains(t.kind) { alt = kind; kind = t.kind; words = t.kind; conf = 0.8; why.append("It reads like other \(tk.plural)") } }
        else if t.kind == words { if conf < 0.82, conf >= 0.25, t.p >= 0.3, !held { conf = 0.82; why.append("It reads like other \(tk.plural)") } }
        else if g == "text", !holder || conf >= SURE && words != nil { } // it learned from papers, so it does not judge plain text, and does not doubt clear words in a web page or in Markdown
        else if conf >= SURE, words != nil { if strong, home(t.kind) != home(kind) { alt = t.kind; conf = 0.6; why.append("But it reads like \(says), so please check") } }
        else if strong, !held { alt = words; kind = t.kind; words = nil; hits = []; conf = 0.8; why = ["It reads like other \(tk.plural)"] }
        else if t.p >= 0.3, conf >= 0.4, words == kind, let h = home(t.kind), h == home(kind) { alt = t.kind; conf = 0.74; twoTypes = true; why.append("It is \(KINDS[kind]!.label.lowercased()) or \(says), and both go to the same folder") }
        else if conf < 0.4 { alt = words; kind = t.kind; words = nil; hits = []; conf = 0.6; why.append("It may be \(says), so please check") }
        log?.stage("trained", kind, conf, why, g == "text" && !holder ? "plain" : held ? "held" : t.kind == kind ? (strong || t.p >= 0.3 ? "same" : "sameweak") : strong ? "other" : "otherweak")
    } else { log?.stage("trained", kind, conf, why, enough ? "notfor" : "notext") }
    // Reader 3: the on-device model, only asked when the first two are not sure.
    if let m = model?.kind, let mk = KINDS[m] {
        let says = mk.label.lowercased(), byItsName = byName(file.name).first == m && (m != "report" || words == nil || KINDS[words!]!.folder == "Work")
        if g == "image", kind == "photo" {
            // It is a picture, whatever is written on it. Two readers must say paper before it leaves the photos.
            if weak == m, !LOOSE.contains(m) { alt = kind; kind = m; words = m; conf = 0.8; why.append("The words and Apple’s on-device model both say \(says)") }
            else if mk.isPaper, !LOOSE.contains(m) { alt = kind; kind = m; conf = 0.6; why.append("Apple’s on-device model thinks it is \(says), so please check") }
            else { conf = max(conf, 0.72) }
        } else if conf < SURE {
            // It reads the same words, so alone it is a hint. With the words or the name it is a second witness.
            if m == words, conf >= 0.25, !split, m != "ticket" || g == "image" || hasTrip(text) { // a ticket to a concert is no journey
                 conf = 0.82; why.append("Apple’s on-device model agrees") }
            else if byItsName { alt = kind; kind = m; words = m; conf = 0.8; hits = []; why.append("Its name and Apple’s on-device model both say \(says)") }
            // The words and Apple's model see the same folder. A guess that the trained reader itself is unsure of does not outweigh the two.
            // Papers about money or a person need more than that, and one word "report" that both of them saw is one sign, not two.
            else if let first, m != first.kind && words == kind && conf >= 0.4 || !split && !GRAVE.contains(first.kind) && !(m == "report" && first.kind == m && first.hits.allSatisfy { $0.contains(m) }), KINDS[first.kind]!.folder != "Finance" || money.real, let h = home(m), h == home(first.kind) {
                if kind != first.kind { why = why.filter { !$0.hasPrefix("It may be ") } }
                alt = m == first.kind ? nil : m; kind = first.kind; words = first.kind; conf = 0.74; twoTypes = true
                why.append(m == first.kind ? "Apple’s on-device model agrees" : "It is \(KINDS[kind]!.label.lowercased()) or \(says), and both go to the same folder")
            }
            else if m == kind { conf = max(conf, 0.5); if split { why.append("My readers do not agree, so please check") } }
            else if conf < 0.4 { alt = kind; kind = m; words = nil; conf = 0.6; why.append("Apple’s on-device model thinks it is \(says), so please check") }
            else { alt = m; conf = min(conf, 0.6); why.append("Apple’s on-device model thinks it is \(says), so please check") }
        }
    } else if model?.kind == "other", conf < SURE {
        if g == "image" { conf = max(conf, 0.72) } else { conf = min(conf, 0.6); why.append("It fits none of the types I know, so please check") }
    }
    log?.stage("apple", kind, conf, why, model == nil ? "notasked" : model?.kind == nil ? "noanswer" : split ? "split" : model?.kind == kind ? "same" : "other")
    let proved = words == kind && conf >= SURE && !twoTypes

    let K = KINDS[kind]!, isPaper = K.isPaper || kind == "note"
    let dateHit = isPaper ? bestDate(text, today: ctx.today ?? isoLocal(Date())) : nil
    let date = dateHit?.iso ?? (isPaper ? dateInName(file.name) : nil)
    let amount = K.money ? bestAmount(text) : nil
    let quiet = ["identity", "resume", "book", "paper", "study", "note", "letter", "meeting", "plan", "report"].contains(kind)
    if let log {
        if let d = dateHit { log.part("date", d.iso, "text", near: d.before + d.raw) } else if isPaper { log.part("date", date, "oldname") } else { log.part("date", read.takenDate, "camera"); if read.takenDate == nil { log.part("date", dateInName(file.name), "oldname") } }
        log.part("amount", amount?.text, "text")
        if isPaper, !quiet { if let s = findSender(text) { log.part("sender", s.name, s.how) } else { log.part("sender", model?.sender, "apple") } }
        log.part("title", read.about ?? model?.title ?? read.title, read.about != nil ? "about" : model?.title != nil ? "apple" : "file")
    }
    let sender = (isPaper && !quiet ? findSender(text)?.name : nil) ?? (isPaper && !quiet ? model?.sender : nil)
    let title = read.about ?? model?.title ?? read.title

    // Folder: your rule first, then what you taught it, then the drawer for the kind.
    func named(_ f: String) -> String { ctx.folderNames[f] ?? f }
    var folder = named(K.folder), by: SplitBy?
    let rule = ctx.rules.first { $0.on && matches($0.when, kind: kind, ext: file.ext, name: file.name, text: text, sender: sender ?? "", site: file.site) }
    if let r = rule, r.then.leave { log?.stage("folder", kind, 1, ["Your rule: \(r.text)"], "leave"); log?.change { $0.folderBy = "leave"; $0.folderWhy = r.text }; return Suggestion(kind: kind, label: K.label, conf: 1, sure: true, folder: "", stem: stemOf(file.name), renamed: false, why: ["Your rule: \(r.text)"], rule: r.id, leave: true) }
    if let r = rule, let f = r.then.folder { folder = named(f); by = r.then.by; conf = max(conf, 0.97); why.insert("Your rule: \(r.text)", at: 0) }
    else {
        let s = sender.flatMap { ctx.learned.sender[$0.lowercased()] }
        if let L = s ?? ctx.learned.kind[kind], L.n >= 2 { folder = L.folder; conf = max(conf, 0.85); why.append("You put the last \(L.n) \(s != nil ? "from \(sender!)" : K.plural) in \(L.folder)") }
        else if kind == "photo", ctx.photoGroups, let p = read.photoGroup { folder += "/\(p)" }
    }
    let day = date ?? read.takenDate ?? dateInName(file.name) ?? (file.birth > 0 ? isoLocal(ms: file.birth) : nil)
    var sub: String?
    switch by {
    case .year: sub = day?.head(4); case .month: sub = day.map { "\($0.head(4))/\($0.head(7))" }; case .fy: sub = day.map { financialYear($0, startMonth: ctx.fyStart) }
    case .sender: sub = sender?.replacingOccurrences(of: "/", with: "-"); case .kind: sub = K.label; case nil: break
    }
    if let sub { folder += "/\(sub)" }
    if let log {
        let s = sender.flatMap { ctx.learned.sender[$0.lowercased()] }.map { $0.n >= 2 } ?? false, k = ctx.learned.sender[sender?.lowercased() ?? ""] == nil && (ctx.learned.kind[kind]?.n ?? 0) >= 2
        let by = rule?.then.folder != nil ? "rule" : s ? "habitsender" : k ? "habitkind" : kind == "photo" && ctx.photoGroups && read.photoGroup != nil ? "photogroup" : "normal"
        log.stage("folder", kind, conf, why, by); log.change { $0.folderBy = by; $0.folderWhy = rule?.text }
    }

    // Name
    let clear = !isUnclear(file.name)
    var stem = stemOf(file.name), renamed = false
    if twoTypes, !K.title { why.append("I kept the name, because the type is not certain") }
    else if ctx.rename != .never, !clear || ctx.rename == .all {
        let made = composeName(NameParts(kind: kind, text: text, title: title, date: date, sender: sender, amount: amount, name: file.name, ext: file.ext, birth: file.birth > 0 ? file.birth : nil, takenDate: read.takenDate, takenTime: read.takenTime, modelTitle: model?.title), dateAt: ctx.dateAt, log: log)
        if let made, !made.isEmpty { if made != stem { stem = made; renamed = true } }
        else if !clear { why.append("I kept the name because I found nothing better inside") }
    } else if clear { why.append("The name is already clear, so I kept it") }
    log?.change { t in t.unclear = !clear; t.nameWhy = twoTypes && !K.title ? "twotypes" : ctx.rename == .never ? "never" : clear && ctx.rename != .all ? "clear" : renamed ? "made" : t.nameWhy.isEmpty ? "same" : t.nameWhy }
    if renamed {
        let used = [dateHit.map { "date \($0.iso)" }, amount.map { "total \($0.text)" }, sender.map { "from \($0)" }].compactMap { $0 }
        if !used.isEmpty { why.append("Name made from: \(used.joined(separator: ", "))") }
    }
    if let s = file.site { why.append(cameFrom(s)) }
    if let h = read.how { why.append(HOW[h] ?? h) }
    return Suggestion(kind: kind, label: cap1(subtype(kind, text) ?? K.label), conf: (conf * 100).rounded() / 100, sure: conf >= SURE, folder: folder, stem: stem, renamed: renamed, why: why, date: date, amount: amount, sender: sender, title: title.map { squash($0).head(160) }, alt: alt, rule: rule?.id, proved: proved)
}
