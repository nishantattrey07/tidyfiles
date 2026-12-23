import Foundation

// Rules in plain words: "bank statements go to Finance by year", "leave .psd files alone".

public enum SplitBy: String, Codable, CaseIterable, Sendable {
    case fy, month, year, sender, kind
    public var text: String { switch self { case .fy: "by financial year"; case .month: "by month"; case .year: "by year"; case .sender: "by sender"; case .kind: "by kind" } }
}
public struct Rule: Codable, Hashable, Identifiable, Sendable {
    public struct When: Codable, Hashable, Sendable {
        public var kinds: [String]? = nil; public var exts: [String]? = nil; public var sender: String? = nil; public var nameHas: String? = nil; public var textHas: String? = nil
        /// Locked with a password.
        public var locked: Bool? = nil
        /// More of the same, joined with "or".
        public var orSenders: [String]? = nil; public var orNames: [String]? = nil; public var orTexts: [String]? = nil
        public var senders: [String] { (sender.map { [$0] } ?? []) + (orSenders ?? []) }
        public var names: [String] { (nameHas.map { [$0] } ?? []) + (orNames ?? []) }
        public var texts: [String] { (textHas.map { [$0] } ?? []) + (orTexts ?? []) }
        private var others: Bool { exts != nil || sender != nil || nameHas != nil || textHas != nil || locked != nil }
        public var isEmpty: Bool { kinds == nil && !others }
        /// Nothing but the type decides.
        public var onlyKinds: Bool { kinds != nil && !others }
        public init() {}
    }
    public struct Then: Codable, Hashable, Sendable { public var folder: String? = nil; public var by: SplitBy? = nil; public var leave = false; public init(folder: String? = nil, by: SplitBy? = nil, leave: Bool = false) { self.folder = folder; self.by = by; self.leave = leave } }
    public var id = UUID().uuidString; public var text: String; public var when: When; public var then: Then; public var on = true
    /// The reader of sentences that made it. Rules from before the second one have none.
    public var reader: Int? = nil
}
public struct RuleError: Error {
    public let say: String
    /// The words that were not understood.
    public var part: String? = nil
    /// "Terms and conditions" can be one name or two: only you know.
    public var unclear = false
}
/// A sentence, understood.
public struct RuleReading: Sendable {
    public var rule: Rule
    /// A word that was taken for a sender, or for a word in the text, because nothing else fits: "Airtel" in "Airtel bills".
    public var guess: String? = nil
    /// The same rule in a sentence without a guess.
    public var clear: String? = nil
}
public let RULE_READER = 2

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
/// Words for a part of a type. The type alone would take too many files, so the file must also say the word: "passports" are ID documents that mention "passport".
private let PART_OF_KIND: [String: String] = ["electricity bills": "electricity", "phone bills": "phone", "credit card statements": "credit card", "form 16": "form 16", "boarding passes": "boarding", "train tickets": "train", "flight tickets": "flight", "passports": "passport", "aadhaar": "aadhaar", "marksheets": "marksheet", "lab reports": "lab", "prescriptions": "prescription", "assignments": "assignment"]
private let PARTS: [(Rx, String)] = PART_OF_KIND.map { (Rx("(?<![\\p{L}\\p{N}])\(Rx.esc($0))(?![\\p{L}\\p{N}])"), $1) }.sorted { $0.1 < $1.1 }
private let KNOWN_EXT = Set(EXT.flatMap { $0.1 })
private let BY: [(Rx, SplitBy)] = [(Rx(any: #"\bby (financial|fiscal|tax) year\b|\bby fy\b"#), .fy), (Rx(any: #"\bby year and month\b|\bby month\b"#), .month), (Rx(any: #"\bby year\b"#), .year), (Rx(any: #"\bby (sender|company|shop|merchant|bank|who sent (it|them))\b"#), .sender), (Rx(any: #"\bby (kind|type)\b"#), .kind)]
private let rxDotExt = Rx(any: #"(?<![\p{L}\p{N}])\*?\.([a-z0-9]{2,8})\b"#), rxWordExt = Rx(any: #"\b(pdfs?|pngs?|jpe?gs?|docx|xlsx|csvs?|psds?|heics?|mp4s?|mp3s?|svgs?|epubs?)\b"#)

// Every word of a sentence is used, or named as not understood. Nothing is dropped, and nothing becomes a sender in silence.

/// Words in quotation marks are one thing, whatever they say. Each stands as one sign while the rest is read.
private struct Quotes {
    var s: String; private var kept: [String] = []
    private static let rx = Rx(#"(?<![\p{L}\p{N}])["“”'‘]([^"“”]+?)["“”'’](?![\p{L}\p{N}])"#), first: UInt32 = 0xE100
    init(_ raw: String) { var k: [String] = []; s = Self.rx.sub(squash(raw)) { h in k.append(squash(h[1])); return String(Unicode.Scalar(Self.first + UInt32(min(k.count, 200)) - 1)!) }; kept = k }
    private init(_ t: String, _ k: [String]) { s = t; kept = k }
    func with(_ t: String) -> Quotes { Quotes(t, kept) }
    func back(_ t: String, _ a: String = "", _ b: String = "") -> String { var o = ""; for u in t.unicodeScalars { if u.value >= Self.first, Int(u.value - Self.first) < kept.count { o += a + kept[Int(u.value - Self.first)] + b } else { o.unicodeScalars.append(u) } }; return squash(o) }
    static func has(_ t: String) -> Bool { t.unicodeScalars.contains { (first..<first + 200).contains($0.value) } }
}
private let NAME = "\u{E001}", STOP = "\u{E002}", TEXT = "\u{E003}", ONE_EXT = "\u{E020}", ONE_KIND = "\u{E021}"
private let MONTH_WORDS = "jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?"
private let rxNot = Rx(any: #"(?<![\p{L}\p{N}])(?:not|never|\p{L}+n['’]t|except(?:ing)?|excluding|without|but|unless|if|when|whenever|until|neither|other than|apart from)(?![\p{L}\p{N}]).*$"#)
private let rxSize = Rx(any: #"\b(?:older|newer|bigger|larger|smaller|longer|shorter|more|less|greater|fewer|later|earlier|higher|lower)\s+than\b.*$|\b(?:over|under|above|below|at least|at most|up to)\s+[₹$€£]?\s?\d.*$|\b(?:before|after|since)\s+(?:\d|last|this|yesterday|today|(?:\#(MONTH_WORDS))\b).*$|\b(?:(?:from|in|of|since)\s+)?(?:the\s+)?(?:last|past|previous|this|next)\s+(?:\w+\s+)?(?:day|week|month|year|night)s?\b|\b(?:yesterday|today)\b|\b\d+(?:\.\d+)?\s*(?:kb|mb|gb)\b.*$|\b(?:from|in)\s+(?:(?:\#(MONTH_WORDS))\b|(?:19|20)\d\d\b).*$"#)
private let rxStarts = Rx(any: #"\b(?:start|starts|starting|begin|begins|beginning|end|ends|ending)\s+(?:with|in)\b.*$"#)
private let rxSecond = Rx(any: #"(?:\band|\bthen|,|;)\s+(?:please\s+)?(?:put|move|send|leave|keep|ignore|file|rename|delete|trash)\b.*$|(?:\b(?:and|then)|,|;)\s+.*\b(?:go|goes|belong|belongs)\s+(?:to|in|into|under|inside)\b.*$|\b(?:go|goes)\s+(?:to|in|into|under|inside)\b.*$"#)
private let rxThat = Rx(any: #"\b(?:that|which|whose|by)\b.*$"#)

private let SKIP = #"((?:(?!\s(?:from|with|that|which|whose|has|have|names?|named|called|mentions?)\s).)+?)"#
private let rxInName = Rx(any: #"\b(?:(?:that|which)\s+)?(?:with|has|have|having|contains?|containing)\s+\#(SKIP)\s+in\s+(?:(?:the|its|their)\s+)?(?:file\s?)?(?:names?|titles?)(?=\s)"#)
private let rxInText = Rx(any: #"\b(?:(?:that|which)\s+)?(?:with|has|have|having|contains?|containing)\s+\#(SKIP)\s+in\s+(?:the|its|their)\s+(?:text|contents?)(?=\s)"#)
private let WORDS = #"(?:(?:the\s+)?(?:words?|letters?)\s+)?"#
private let HEAD_NAME = #"(?:(?:(?:that|which)\s+)?(?:with|whose|has|have|having)\s+)?(?:(?:a|the|its|their|file)\s+)*(?:file)?names?\s+(?:(?:that|which)\s+)?(?:has|have|having|contains?|containing|includes?|including|says?|is|are|with)\s+\#(WORDS)|(?:(?:that|which)\s+)?(?:with|has|have|having)\s+(?:(?:a|the)\s+)?(?:file\s?)?names?\s+(?:like\s+)?|(?:(?:that|which)\s+(?:is|are)\s+)?(?:named|called|titled)\s+"#
private let HEAD_TEXT = #"(?:(?:that|which)\s+)?(?:whose\s+text\s+(?:has|contains?|says?|mentions?)|(?:has|have|having|with|contains?|containing)\s+(?:the\s+)?(?:words?|text)|mentions?|mentioning|contains?|containing|says?|saying|(?:(?:is|are)\s+)?about)\s+\#(WORDS)"#
private let HEAD_FROM = #"(?:(?:that|which)\s+)?(?:(?:is|are|was|were|come|comes|came)\s+)?(?:from|sent\s+by)\s+(?:(?:the\s+)?(?:senders?|websites?|sites?)\s+)?"#
private let HEAD_LOCK = #"(?:(?:that|which)\s+)?(?:(?:is|are)\s+)?(?:password[\s-]*(?:protected|locked)|(?:locked|protected|encrypted)(?:\s+(?:with|by)\s+(?:a\s+)?passwords?)?|with\s+(?:a\s+)?passwords?)(?=\s|,)"#
private let rxHead = Rx(any: #"(\#(NAME)|(?<![\p{L}\p{N}])(?:\#(HEAD_NAME)))|(\#(TEXT)|(?<![\p{L}\p{N}])(?:\#(HEAD_TEXT)))|(?<![\p{L}\p{N}])(\#(HEAD_FROM))|(?<![\p{L}\p{N}])(\#(HEAD_LOCK))"#)
private let rxTail = Rx(any: #"(?:^|[\s,]+)(?:and|that|which|is|are|was|were|whose|with|has|have|the|its|their|,)?[\s,]*$"#), rxOr = Rx(any: #"\s*,\s*(?:or\s+)?|\s+or\s+"#), rxOrEnd = Rx(any: #"(?:^|\s)or\s*$"#), rxOrStart = Rx(any: #"^\s*,?\s*or\s"#), rxAnd = Rx(any: #"(?:^|\s)and(?:\s|$)"#), rxEither = Rx(any: #"^either\s+"#), rxPlace = Rx(any: #"\b(?:in|inside|under)\s+(?:the|my|its|their|a)\b.*$|\b(?:folder|directory)\b.*$"#)
private let rxMixed = Rx(any: #"(?:\#(ONE_EXT)\s*(?:files?\s*)?(?:,|and|or)[^\#(ONE_EXT)\#(ONE_KIND)]*\#(ONE_KIND)|\#(ONE_KIND)\s*(?:files?\s*)?(?:,|and|or)[^\#(ONE_EXT)\#(ONE_KIND)]*\#(ONE_EXT))"#)
private let FILLER = Set("all every any my the a an file files document documents everything anything thing things new and or that which are is please both also only".split(separator: " ").map(String.init))
/// A name does not start or end with one of these: such words tie on something the reader does not know.
private let TIES = Set("in inside into under to on at by for during until than as was were has have had can who where when with of from since before after between over above below it they them their its whose this these those last past next".split(separator: " ").map(String.init))
/// Said of a file, not of a sender.
private let QUALITIES = Set("scanned old older oldest recent latest newest big large small huge tiny long short empty blank unread unpaid paid pending due overdue duplicate duplicated copied downloaded handwritten signed unsigned unlocked open starred shared important personal private blurry monthly yearly annual weekly daily other same similar different more most some few several".split(separator: " ").map(String.init))

private let rxOwn = Rx(any: #"['’]s$"#)
private func unknown(_ t: String, _ tip: String = "") -> RuleError { let p = t.head(60).trimmingCharacters(in: .whitespaces); return RuleError(say: "I don’t understand “\(p)”. Nothing is saved.\(tip.isEmpty ? "" : " " + tip)", part: p) }
private func notYet(_ t: String, _ tip: String = "") -> RuleError { let p = t.head(60).trimmingCharacters(in: .whitespaces); return RuleError(say: "I can’t use “\(p)” in a rule yet. Nothing is saved.\(tip.isEmpty ? "" : " " + tip)", part: p) }
private let QUOTE_TIP = "If it is part of a name, put the whole name in quotation marks."

/// The values after "name has", "from" and "mentions": one, or several with "or".
private func values(_ raw: String, _ q: Quotes, after head: String) throws -> [String] {
    var t = raw; while true { let n = rxTail.sub(t, ""); if n == t { break }; t = n }
    t = rxEither.sub(squash(t), "")
    if t.isEmpty { throw RuleError(say: "Which words come after “\(squash(head))”? Put them in quotation marks. Nothing is saved.", part: squash(head)) }
    if let m = rxPlace.first(t) { throw unknown(q.back(m[0]), QUOTE_TIP) }
    if rxAnd.test(t) { throw RuleError(say: "Is “\(q.back(t))” one name? Then put it in quotation marks. If either one is enough, write “or”. Nothing is saved.", part: q.back(t), unclear: true) }
    var out: [String] = []
    for x in rxOr.sub(t, "\n").components(separatedBy: "\n") { let v = q.back(x).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'‘’ ,;")); if v.isEmpty || (FILLER.contains(v) && !Quotes.has(x)) { throw unknown(q.back(t), QUOTE_TIP) }; if !out.contains(v) { out.append(v) } }
    return out
}

/// Which files a few words mean. Throws when a part is not understood. `guess` is a name that stood there without "from".
private func readFiles(_ q: Quotes) throws -> (when: Rule.When, guess: String?) {
    var w = Rule.When(), s = " \(q.s) "
    if let m = rxSecond.first(s) { throw notYet(q.back(m[0]), "Write one rule for each folder.") }
    for rx in [rxNot, rxSize, rxStarts] { if let m = rx.first(s) { throw notYet(q.back(m[0]), QUOTE_TIP) } }
    s = rxInName.sub(s) { " \(NAME) \($0[1]) \(STOP) " }; s = rxInText.sub(s) { " \(TEXT) \($0[1]) \(STOP) " }
    let heads = rxHead.all(s), end = s.utf16Length; var rest = s.cut(0, heads.first?.at ?? end)
    func mixed() -> RuleError { notYet("or", "It works between names, senders or words of the same kind. For the rest, write two rules.") }
    func sort(_ h: Rx.Hit) -> Int { [1, 2, 3, 4].first(where: h.has) ?? 0 }
    var again = false // "name has KT or name has B Traders": one more of the same
    for (n, h) in heads.enumerated() {
        if rxOrEnd.test(s.cut(0, h.at)), !again { throw mixed() }
        let more = n + 1 < heads.count && sort(h) < 4 && sort(heads[n + 1]) == sort(h) && rxOrEnd.test(s.cut(h.end, heads[n + 1].at)), joined = again; again = more
        var part = s.cut(h.end, n + 1 < heads.count ? heads[n + 1].at : end), after = ""
        if h.has(4) { if rxOrStart.test(part) { throw mixed() }; w.locked = true; rest += " " + part; continue }
        if let k = part.range(of: STOP) { after = String(part[k.upperBound...]); part = String(part[..<k.lowerBound]) }
        if more { if !after.isEmpty { after = rxOrEnd.sub(after, "") } else { part = rxOrEnd.sub(part, "") } }
        if rxOrStart.test(after + " ") { throw mixed() }
        rest += " " + after
        let head = h.has(1) ? "name has" : h.has(2) ? "mentions" : "from", v = try values(part, q, after: head)
        if joined { switch sort(h) { case 1: w.orNames = (w.orNames ?? []) + v; case 2: w.orTexts = (w.orTexts ?? []) + v; default: w.orSenders = (w.orSenders ?? []) + v }; continue }
        let others = v.count > 1 ? Array(v.dropFirst()) : nil
        func once(_ old: String?) throws { if old != nil { throw notYet("\(head) \(q.back(squash(part)))", "Say “\(head)” once, with “or” between the names.") } }
        if h.has(1) { try once(w.nameHas); w.nameHas = v[0]; w.orNames = others } else if h.has(2) { try once(w.textHas); w.textHas = v[0]; w.orTexts = others } else { try once(w.sender); w.sender = v[0]; w.orSenders = others }
    }
    var exts: [String] = []
    func add(_ e: String) { for x in e == "jpg" || e == "jpeg" ? ["jpg", "jpeg"] : [e] where !exts.contains(x) { exts.append(x) } }
    rest = rxDotExt.sub(rest) { h in let e = h[1].lowercased(); if KNOWN_EXT.contains(e) { add(e); return " \(ONE_EXT) " }; return h[0] }
    rest = rxWordExt.sub(rest) { h in let l = h[0].lowercased(), e = l.hasSuffix("s") ? String(l.dropLast()) : l; if KNOWN_EXT.contains(e) { add(e); return " \(ONE_EXT) " }; return h[0] }
    if !exts.isEmpty { w.exts = exts }
    var kinds: [String] = []; rest = fold(rest); let parts = PARTS.filter { $0.0.test(rest) }.map(\.1)
    for (rx, k) in ALL_WORDS where rx.test(rest) { rest = rx.sub(rest, " \(ONE_KIND) "); if !kinds.contains(k) { kinds.append(k) } }
    if !kinds.isEmpty { w.kinds = kinds }
    if !parts.isEmpty {
        if kinds.count > 1 || w.textHas != nil { throw notYet(parts[0], "Write a rule of its own for it.") }
        w.textHas = parts[0]; w.orTexts = parts.count > 1 ? Array(parts.dropFirst()) : nil
    }
    if rxMixed.test(rest) { throw notYet("or", "Types and endings cannot be joined with “and” or “or”. Write two rules.") }
    // What is left: "Airtel bills" means bills from Airtel. More than one name, or a name between two types, is not clear.
    var left: [(String, Int)] = []
    for (n, piece) in rest.split(omittingEmptySubsequences: false, whereSeparator: { "\(ONE_EXT)\(ONE_KIND)".contains($0) }).enumerated() {
        var l = piece.split(whereSeparator: { $0 == " " || $0 == "," || $0 == ";" }).map(String.init)
        while let a = l.first, FILLER.contains(a) { l.removeFirst() }; while let a = l.last, FILLER.contains(a) { l.removeLast() }
        if !l.isEmpty { left.append((l.joined(separator: " "), n)) }
    }
    guard let (name, at) = left.first else { return (w, nil) }
    let l = name.split(separator: " ").map(String.init), marks = rest.filter { "\(ONE_EXT)\(ONE_KIND)".contains($0) }.count
    if left.count > 1 || w.sender != nil || w.nameHas != nil || (w.textHas != nil && parts.isEmpty) || name.hasPrefix(".") || TIES.contains(l[0]) || TIES.contains(l[l.count - 1]) || l.allSatisfy(QUALITIES.contains) || (marks > 1 && at > 0) { throw unknown(q.back(name)) }
    let v = try values(rxOwn.sub(name, ""), q, after: "from"), more = v.count > 1 ? Array(v.dropFirst()) : nil
    if marks > 0 { w.sender = v[0]; w.orSenders = more } else { w.textHas = v[0]; w.orTexts = more }
    return (w, v.joined(separator: " or "))
}
func readSubject(_ raw: String) throws -> Rule.When { try readFiles(Quotes(raw)).when }

private let rxLeave = Rx(any: #"^(?:please\s+)?(?:leave|ignore|skip|never (?:move|touch|rename|sort)|don['’]?t (?:move|touch|rename|sort)|do not (?:move|touch|rename|sort))\s+(.+?)(?:\s+(?:alone|where (?:they|it) (?:are|is)|untouched))?$"#)
private let rxAlone = Rx(any: #"\s(?:alone|where (?:they|it) (?:are|is)|untouched)$"#)
private let rxPut = Rx(any: #"^(?:please\s+)?(?:put|move|send|file|sort|keep|save)\s+(.+?)\s+(?:in|into|to|under|inside)\s+(?!(?:the|its|their)\s+(?:(?:file\s?)?(?:names?|titles?)|text|contents?)\s+\S|(?:file\s?)?(?:names?|titles?)\s+(?:in|into|to|under|inside)\s)(.+)$"#)
private let rxGo = Rx(any: #"^(.+?)\s+(?:should\s+|must\s+|always\s+)*(?:go(?:es)?|belongs?|lives?|moves?|are kept|be moved|be filed|be put|sorted)\s+(?:in|into|to|under|inside)\s+(.+)$"#)
private let rxThe = Rx(any: #"^(?:the|my|a)\s+"#), rxCalled = Rx(any: #"^(?:folder|directory)\s+(?:called|named)\s+"#), rxFolderWord = Rx(any: #"\s+(?:folder|directory|drawer)$"#), rxBadFolder = Rx(#"(^|/)\.\.?($|/)|^~|^\.|:"#), rxSlashes = Rx(#"^/+|/+$"#), rxEndDot = Rx(#"[.!]$"#), rxIf = Rx(any: #"^(?:if|when|whenever|unless)\s.*$"#)

/// Turn a sentence into a rule. Never guesses a folder.
public func parseRule(_ sentence: String) throws -> Rule { try readRule(sentence).rule }
public func readRule(_ sentence: String) throws -> RuleReading {
    let s = rxEndDot.sub(squash(sentence), "")
    if s.count < 5 { throw RuleError(say: "Write the rule as a sentence, for example: bank statements go to Finance by year.") }
    if s.count > 200 { throw RuleError(say: "Keep a rule to one short sentence.") }
    let q = Quotes(s)
    func made(_ files: String, _ then: Rule.Then, _ none: String) throws -> RuleReading {
        let (w, g) = try readFiles(q.with(files)); if w.isEmpty { throw RuleError(say: none) }
        var r = RuleReading(rule: Rule(text: s, when: w, then: then), guess: g); r.rule.reader = RULE_READER
        if g != nil { let t = sentenceFor(r.rule); if let x = try? readRule(t), x.guess == nil, x.rule.when == w, x.rule.then == then { r.clear = t } }
        return r
    }
    let go = rxGo.first(q.s)
    if let m = rxLeave.first(q.s), go == nil || rxAlone.test(q.s) { // "leave applications go to Office" is about applications for leave
        return try made(m[1], .init(leave: true), "Say which files to leave alone, for example: leave .psd files alone.") }
    if rxIf.test(q.s) { throw notYet("if", "Start with the files, for example: bills go to Finance.") }
    guard let m = rxPut.first(q.s) ?? go else { throw RuleError(say: "I could not find a folder in that sentence. Try: receipts from Swiggy go to Food.") }
    var target = squash(m[2]), by: SplitBy?; let tip = "If it is part of the folder’s name, put the name in quotation marks."
    for (rx, k) in BY { if let h = rx.first(target) { by = k; let after = squash(target.cut(h.end, target.utf16Length)); if !after.isEmpty { throw notYet(q.back(after)) }; target = squash(target.cut(0, h.at)); break } }
    if let m = rxSecond.first(target) { throw notYet(q.back(m[0]), "Write one rule for each folder.") }
    for rx in [rxNot, rxSize, rxThat] { if let m = rx.first(target) { throw notYet(q.back(m[0]), tip) } }
    let folder = rxSlashes.sub(q.back(rxFolderWord.sub(rxCalled.sub(rxThe.sub(target, ""), ""), "")), "")
    if folder.isEmpty { throw RuleError(say: "Say which folder, for example: go to Finance.") }
    if rxBadFolder.test(folder) || folder.split(separator: "/").count > 4 { throw RuleError(say: "Use a folder name inside the folder you are sorting, like Finance or Work/Clients.") }
    return try made(m[1], .init(folder: FOLDERS.first { $0.lowercased() == folder.lowercased() } ?? folder, by: by), "I could not tell which files you mean. Try a kind (receipts), an ending (.psd) or a sender (from Airtel).")
}
private func either(_ l: [String]) -> String { l.map { "“\($0)”" }.joined(separator: " or ") }
/// A sentence that says the rule without a guess. Used to ask you.
private func sentenceFor(_ r: Rule) -> String {
    var a: [String] = r.when.locked == true ? ["locked"] : []
    if let k = r.when.kinds { a.append(k.map { KINDS[$0]?.plural ?? $0 }.joined(separator: " or ")) }
    if let e = r.when.exts { a.append(e.map { ".\($0)" }.joined(separator: " or ") + " files") } else if r.when.kinds == nil { a.append("files") }
    if r.when.sender != nil { a.append("from \(either(r.when.senders))") }; if r.when.nameHas != nil { a.append("with \(either(r.when.names)) in the name") }; if r.when.textHas != nil { a.append("that mention \(either(r.when.texts))") }
    let w = a.joined(separator: " "); if r.then.leave { return "leave \(w) alone" }
    let f = r.then.folder ?? "", plain = "\(w) go to \(f)", by = r.then.by.map { " \($0.text)" } ?? ""
    return (try? parseRule("bills go to \(f)"))?.then.folder == f ? plain + by : "\(w) go to “\(f)”\(by)"
}

/// What is different about a rule from an older version, or nil. It keeps the files it was saved with, except that a word in a name must now stand alone.
public func olderReading(_ r: Rule) -> String? {
    guard (r.reader ?? 1) < RULE_READER else { return nil }
    let word = r.when.nameHas == nil ? "" : "\(either(r.when.names)) must now be a word of its own in the name, not a part of a longer word."
    let old = "An older version saved this as: \(explain(r.when)). " + (word.isEmpty ? "It still works that way." : "It still works that way, but \(word)")
    do {
        let n = try parseRule(r.text); if n.then != r.then || n.when != r.when { return "\(old) Today I read the sentence as: \(explain(n))." }
    } catch let e as RuleError { if !e.unclear { return "\(old) \(e.part.map { "I don’t understand “\($0)”, so this may not be what you meant." } ?? e.say)" } } catch {}
    return word.isEmpty ? nil : "It may fit fewer files than before: \(word)"
}

/// Say which files are meant.
public func explain(_ when: Rule.When) -> String {
    var a: [String] = []; let lock = when.locked == true ? "locked " : ""
    if let k = when.kinds { a.append(k.map { KINDS[$0]?.plural ?? $0 }.joined(separator: " or ")) }
    if let e = when.exts { a.append(e.map { ".\($0)" }.joined(separator: " or ") + " files") }
    if a.isEmpty { a.append("any \(lock)file") } else { a[0] = lock + a[0] }
    if when.sender != nil { a.append("from \(either(when.senders))") }
    if when.nameHas != nil { a.append("with \(either(when.names)) in the name") }
    if when.textHas != nil { a.append("that \(when.kinds == nil && when.exts == nil ? "mentions" : "mention") \(either(when.texts))") }
    return a.joined(separator: " ")
}
/// Say back what was understood, so a wrong reading is seen before it is saved.
public func explain(_ r: Rule) -> String { "\(explain(r.when)) → \(r.then.leave ? "left alone" : (r.then.folder ?? "") + (r.then.by.map { ", \($0.text)" } ?? ""))" }

private let rxNameGap = Rx(#"[_\-.]+"#), rxGaps = Rx(#"[\s_\-.]+"#)
/// The word stands alone in the name: "KT" is in "KT-12", "KT_2026" and "KT12", but not in "Marktplan" or "KTM".
public func nameHas(_ name: String, _ word: String) -> Bool {
    func plain(_ t: String) -> [Unicode.Scalar] { Array(rxGaps.sub(fold(t), " ").trimmingCharacters(in: .whitespaces).unicodeScalars) }
    /// 1 letter, 2 digit, 0 anything else. Some languages write no spaces between words, so their letters never tie two words together.
    func sort(_ u: Unicode.Scalar) -> Int {
        if (0x0E00...0x0EFF).contains(u.value) || (0x3040...0x30FF).contains(u.value) || (0x3400...0x9FFF).contains(u.value) || (0xF900...0xFAFF).contains(u.value) { return 0 }
        switch u.properties.generalCategory { case .decimalNumber: return 2; case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .nonspacingMark, .spacingMark, .enclosingMark: return 1; default: return 0 }
    }
    let w = plain(word), n = plain(word.contains(".") ? name : stemOf(name)); guard !w.isEmpty, n.count >= w.count else { return false }
    let a = sort(w[0]), b = sort(w[w.count - 1])
    for i in 0...(n.count - w.count) where n[i] == w[0] && n[i..<i + w.count].elementsEqual(w) {
        let end = i + w.count; if i > 0, a != 0, sort(n[i - 1]) == a { continue }; if end < n.count, b != 0, sort(n[end]) == b { continue }
        return true
    }
    return false
}
public func matches(_ w: Rule.When, kind: String, ext: String, name: String, text: String = "", sender: String = "", site: String? = nil, locked: Bool = false) -> Bool {
    if let l = w.locked, l != locked { return false }
    if let k = w.kinds, !k.contains(kind) { return false }
    if let e = w.exts, !e.contains(ext) { return false }
    if w.nameHas != nil, !w.names.contains(where: { nameHas(name, $0) }) { return false }
    if w.sender != nil, !w.senders.contains(where: { isFrom(site, $0) }) {
        let hay = [sender, String(text.prefix(4000)), rxNameGap.sub(name, " ")].map { Array(fold($0).utf8) }
        if !w.senders.contains(where: { s in let x = Array(fold(s).utf8); return hay.contains { wordFind($0, x) >= 0 } }) { return false }
    }
    if w.textHas != nil { let t = fold(text), n = fold(name); if !w.texts.contains(where: { let x = fold($0); return t.contains(x) || n.contains(x) }) { return false } }
    return true
}
