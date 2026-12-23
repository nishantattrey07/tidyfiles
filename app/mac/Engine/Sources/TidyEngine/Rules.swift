import Foundation

// Rules in plain words: "bank statements go to Finance by year", "leave .psd files alone".

public enum SplitBy: String, Codable, CaseIterable, Sendable {
    case fy, month, year, sender, kind
    public var text: String { switch self { case .fy: "by financial year"; case .month: "by month"; case .year: "by year"; case .sender: "by sender"; case .kind: "by kind" } }
}
public struct Rule: Codable, Hashable, Identifiable, Sendable {
    public struct When: Codable, Hashable, Sendable {
        public var kinds: [String]? = nil; public var exts: [String]? = nil; public var sender: String? = nil; public var nameHas: String? = nil; public var textHas: String? = nil
        public var isEmpty: Bool { kinds == nil && exts == nil && sender == nil && nameHas == nil && textHas == nil }
        /// Nothing but the type decides.
        public var onlyKinds: Bool { kinds != nil && exts == nil && sender == nil && nameHas == nil && textHas == nil }
        public init() {}
    }
    public struct Then: Codable, Hashable, Sendable { public var folder: String? = nil; public var by: SplitBy? = nil; public var leave = false; public init(folder: String? = nil, by: SplitBy? = nil, leave: Bool = false) { self.folder = folder; self.by = by; self.leave = leave } }
    public var id = UUID().uuidString; public var text: String; public var when: When; public var then: Then; public var on = true
}
public struct RuleError: Error { public let say: String }

private let KIND_WORDS: [(String, String)] = [
    ("invoice", "invoices|invoice|बीजक"), ("receipt", "receipts|receipt|रसीद|रसीदें"), ("upi", "upi payments|upi screenshots|upi"), ("statement", "bank statements|bank statement|credit card statements|statements|statement"),
    ("payslip", "payslips|payslip|salary slips|pay slips"), ("tax", "tax papers|tax documents|tax files|tax|form 16"), ("bill", "bills|bill|electricity bills|phone bills|बिल"), ("insurance", "insurance papers|insurance policies|insurance"),
    ("ticket", "boarding passes|train tickets|flight tickets|tickets|ticket|टिकट"), ("hotel", "hotel bookings|hotels"), ("identity", "id documents|ids|identity cards|id cards|passports|aadhaar"), ("contract", "contracts|contract|agreements|agreement"),
    ("certificate", "certificates|marksheets|certificate"), ("resume", "resumes|resume|cvs|cv"), ("medical", "medical papers|medical reports|lab reports|prescriptions"), ("letter", "letters|letter"),
    ("study", "study notes|lecture notes|notes|assignments|study material"), ("paper", "research papers|papers|arxiv papers"), ("book", "books|ebooks|book"), ("presentation", "presentations|slides|decks"), ("spreadsheet", "spreadsheets|sheets|excel files"),
    ("screenshot", "screenshots|screenshot|screen shots"), ("photo", "photos|photo|pictures|images"), ("audio", "recordings|voice notes|voice memos|audio files|audio|music"), ("screenrec", "screen recordings"), ("video", "videos|video|movies"),
    ("installer", "installers|installer|disk images|dmgs|apps"), ("archive", "archives|zip files|zips"), ("code", "code files|code|scripts"), ("design", "design files|designs|diagrams"), ("meeting", "meeting notes|meeting minutes|minutes of meetings|minutes"), ("plan", "work documents|project plans|proposals|specifications|specs"), ("report", "reports"), ("log", "log files|logs"), ("subtitle", "subtitles"), ("note", "documents|text files"),
]
private let ALL_WORDS: [(Rx, String)] = KIND_WORDS.flatMap { k, l in l.split(separator: "|").map { (String($0), k) } }.sorted { $0.0.count > $1.0.count }.map { (Rx("(?<![\\p{L}\\p{N}])\(Rx.esc($0.0))(?![\\p{L}\\p{N}])"), $0.1) }
private let KNOWN_EXT = Set(EXT.flatMap { $0.1 })
private let BY: [(Rx, SplitBy)] = [(Rx(any: #"\bby (financial|fiscal|tax) year\b|\bby fy\b"#), .fy), (Rx(any: #"\bby year and month\b|\bby month\b"#), .month), (Rx(any: #"\bby year\b"#), .year), (Rx(any: #"\bby (sender|company|shop|merchant|bank|who sent (it|them))\b"#), .sender), (Rx(any: #"\bby (kind|type)\b"#), .kind)]
private let Q1 = #"(["'“‘])([^"'”’]+)["'”’]"#, Q2 = #"(["'“‘]?)([^"'”’]+?)["'”’]?"#
private let rxNamed1 = Rx(any: "\\b(?:named|called|with|whose name (?:has|contains|says)|that have|having)\\s+\(Q1)\\s+in (?:the|their|its) names?\\b")
private let rxNamed2 = Rx(any: "\\b(?:whose names? (?:has|have|contains?|says?|starts? with)|named|called)\\s+\(Q2)(?=\\s*$|\\s+(?:and|or)\\b)")
private let rxText = Rx(any: "\\b(?:that |which )?(?:mentions?|contains?|contain|says?|with the words?|has the words?|have the words?|about)\\s+\(Q2)(?=\\s*$)")
private let rxFrom = Rx(any: "\\bfrom\\s+\(Q2)(?=\\s*$)")
private let rxDotExt = Rx(any: #"\*?\.([a-z0-9]{2,8})\b"#), rxWordExt = Rx(any: #"\b(pdfs?|pngs?|jpe?gs?|docx|xlsx|csvs?|psds?|heics?|mp4s?|mp3s?|svgs?|epubs?)\b"#)
private let rxFiller = Rx(#"\b(all|every|any|my|the|files?|documents?|everything|anything|things?|new|and|or|that|which|are|is|please|of|with)\b"#), rxQuotes = Rx(#"^["'“‘]|["'”’]$"#)

func readSubject(_ raw: String) -> Rule.When {
    var s = " \(squash(raw)) ", w = Rule.When()
    func take(_ rx: Rx) -> String? { guard let m = rx.first(s) else { return nil }; s = s.replacingOccurrences(of: m[0], with: " "); return rxQuotes.sub(squash(m[2]), "").lowercased() }
    if let v = take(rxNamed1) ?? take(rxNamed2) { w.nameHas = v }
    if let v = take(rxText) { w.textHas = v }
    if let v = take(rxFrom) { w.sender = v }
    var exts: [String] = []
    func add(_ e: String) { for x in e == "jpg" || e == "jpeg" ? ["jpg", "jpeg"] : [e] where !exts.contains(x) { exts.append(x) } }
    s = rxDotExt.sub(s) { KNOWN_EXT.contains($0[1].lowercased()) ? { add($0); return " " }($0[1].lowercased()) : $0[0] }
    s = rxWordExt.sub(s) { h in let l = h[0].lowercased(), e = l.hasSuffix("s") ? String(l.dropLast()) : l; if KNOWN_EXT.contains(e) { add(e); return " " }; return h[0] }
    if !exts.isEmpty { w.exts = exts }
    var kinds: [String] = [], rest = fold(s)
    for (rx, k) in ALL_WORDS where rx.test(rest) { rest = rx.sub(rest, " "); if !kinds.contains(k) { kinds.append(k) } }
    if !kinds.isEmpty { w.kinds = kinds }
    // A leftover name: "Airtel bills" means bills from Airtel.
    let left = squash(rxFiller.sub(rest, " ").replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: ";", with: " ").replacingOccurrences(of: ".", with: " "))
    if !left.isEmpty, w.sender == nil, w.textHas == nil, w.nameHas == nil { if !kinds.isEmpty || !exts.isEmpty { w.sender = left } else { w.textHas = left } }
    return w
}

private let rxLeave = Rx(any: #"^(?:please\s+)?(?:leave|ignore|skip|never (?:move|touch|rename|sort)|don['’]?t (?:move|touch|rename|sort)|do not (?:move|touch|rename|sort))\s+(.+?)(?:\s+(?:alone|where (?:they|it) (?:are|is)|untouched))?$"#)
private let rxPut = Rx(any: #"^(?:please\s+)?(?:put|move|send|file|sort|keep|save)\s+(.+?)\s+(?:in|into|to|under|inside)\s+(.+)$"#)
private let rxGo = Rx(any: #"^(.+?)\s+(?:should\s+|must\s+|always\s+)*(?:go(?:es)?|belongs?|lives?|moves?|are kept|be moved|be filed|be put|sorted)\s+(?:in|into|to|under|inside)\s+(.+)$"#)
private let rxThe = Rx(any: #"^(?:the|my|a)\s+"#), rxFolderWord = Rx(any: #"\s+(?:folder|directory|drawer)$"#), rxBadFolder = Rx(#"(^|/)\.\.?($|/)|^~|^\.|:"#), rxSlashes = Rx(#"^/+|/+$"#), rxEndDot = Rx(#"[.!]$"#)

/// Turn a sentence into a rule. Never guesses a folder.
public func parseRule(_ sentence: String) throws -> Rule {
    let s = rxEndDot.sub(squash(sentence), "")
    if s.count < 5 { throw RuleError(say: "Write the rule as a sentence, for example: bank statements go to Finance by year.") }
    if s.count > 200 { throw RuleError(say: "Keep a rule to one short sentence.") }
    if let m = rxLeave.first(s) {
        let when = readSubject(m[1])
        if when.isEmpty { throw RuleError(say: "Say which files to leave alone, for example: leave .psd files alone.") }
        return Rule(text: s, when: when, then: .init(leave: true))
    }
    guard let m = rxPut.first(s) ?? rxGo.first(s) else { throw RuleError(say: "I could not find a folder in that sentence. Try: receipts from Swiggy go to Food.") }
    var target = m[2], by: SplitBy?
    for (rx, k) in BY where rx.test(target) { by = k; target = rx.sub(target, ""); break }
    let folder = rxSlashes.sub(rxQuotes.sub(rxFolderWord.sub(rxThe.sub(squash(target), ""), ""), ""), "")
    if folder.isEmpty { throw RuleError(say: "Say which folder, for example: go to Finance.") }
    if rxBadFolder.test(folder) || folder.split(separator: "/").count > 4 { throw RuleError(say: "Use a folder name inside the folder you are sorting, like Finance or Work/Clients.") }
    let when = readSubject(m[1])
    if when.isEmpty { throw RuleError(say: "I could not tell which files you mean. Try a kind (receipts), an ending (.psd) or a sender (from Airtel).") }
    return Rule(text: s, when: when, then: .init(folder: FOLDERS.first { $0.lowercased() == folder.lowercased() } ?? folder, by: by))
}

/// Say which files are meant.
public func explain(_ when: Rule.When) -> String {
    var a: [String] = []
    if let k = when.kinds { a.append(k.map { KINDS[$0]?.plural ?? $0 }.joined(separator: " or ")) }
    if let e = when.exts { a.append(e.map { ".\($0)" }.joined(separator: " or ") + " files") }
    if a.isEmpty { a.append("any file") }
    if let s = when.sender { a.append("from “\(s)”") }
    if let s = when.nameHas { a.append("with “\(s)” in the name") }
    if let s = when.textHas { a.append("that mentions “\(s)”") }
    return a.joined(separator: " ")
}
/// Say back what was understood, so a wrong reading is seen before it is saved.
public func explain(_ r: Rule) -> String { "\(explain(r.when)) → \(r.then.leave ? "left alone" : (r.then.folder ?? "") + (r.then.by.map { ", \($0.text)" } ?? ""))" }

private let rxNameGap = Rx(#"[_\-.]+"#)
public func matches(_ w: Rule.When, kind: String, ext: String, name: String, text: String = "", sender: String = "", site: String? = nil) -> Bool {
    if let k = w.kinds, !k.contains(kind) { return false }
    if let e = w.exts, !e.contains(ext) { return false }
    if let n = w.nameHas, !fold(name).contains(fold(n)) { return false }
    if let s = w.sender, !isFrom(site, s) { let x = fold(s); if ![sender, String(text.prefix(4000)), rxNameGap.sub(name, " ")].contains(where: { wordFind(Array(fold($0).utf8), Array(x.utf8)) >= 0 }) { return false } }
    if let t = w.textHas { let x = fold(t); if !fold(text).contains(x) && !fold(name).contains(x) { return false } }
    return true
}
