import Foundation

// Building a clear file name, and knowing when the old one is already clear.

private let GENERIC = Set(("img image images dsc dscn dcim pxl mvimg vid video mov photo photos pic picture screenshot screen shot scan scanned scanner doc docs document documents file files download downloads attachment untitled unnamed new copy final draft temp tmp test page print printout output export exported data report invoice receipt bill statement ticket letter pdf jpg jpeg png whatsapp telegram signal fullsizerender camscanner adobe audio recording voice note memo ptt aud clip sample example the of and at on in for to from my a an am pm " +
    "latest updated version ver v1 v2 v3 rev converted compressed merged signed unlocked original edited edit resized bildschirmfoto captura pantalla rechnung factura kopie copia").split(separator: " ").map(String.init))
private let rxPunct = Rx(#"[_\-.()\[\]+]+"#), rxHexName = Rx(#"^[\da-f]{8,}$"#), rxNumOnly = Rx(#"^\p{N}+$"#), rxVer = Rx(#"^v?\d"#), rxTwoLetters = Rx(#"\p{L}{2,}"#), rxCode = Rx(#"^[a-z]*\d+[a-z\d]*$"#), rxVowel = Rx("[aeiouy]"), rxLongNum = Rx(#"\d{5,}"#)

/// True when the name tells you nothing: IMG_4114, scan003, document (2), 8f3a-11.
public func isUnclear(_ name: String) -> Bool {
    let stem = rxPunct.sub(fold(stemOf(name)), " ")
    if rxHexName.test(stem.replacingOccurrences(of: " ", with: "")) { return true }
    let good = words(stem).filter { !GENERIC.contains($0) && !rxNumOnly.test($0) && !rxVer.test($0) && rxTwoLetters.test($0) && !rxCode.test($0) }
    let long = good.filter { $0.count >= 3 && (hasNonASCII($0) || rxVowel.test($0)) || $0.unicodeScalars.contains(where: isCJK) }
    if long.count >= 2 { return false }
    return !(long.count == 1 && (long[0].count >= 4 || hasNonASCII(long[0])) && !rxLongNum.test(stem))
}

private let rxPacked = Rx(#"(?<!\d)(20\d{2})(\d{2})(\d{2})(?!\d)"#)
/// A date hidden in the old name: 2026-12-04, 04-12-2026, IMG_20261204_101500.
public func dateInName(_ name: String) -> String? {
    let stem = stemOf(name)
    if let m = rxPacked.first(stem), let d = findDates("\(m[1])-\(m[2])-\(m[3])").first { return d.iso }
    return findDates(stem.replacingOccurrences(of: "_", with: " ")).first?.iso
}
private let rxClock = Rx(any: #"(?:at|_|-|\s)\s*(\d{1,2})[.:_-](\d{2})[.:_-](\d{2})\s*(am|pm)?"#), rxClock2 = Rx(#"20\d{6}[_-](\d{2})(\d{2})(\d{2})"#)
public func timeInName(_ name: String) -> String? {
    let s = stemOf(name).replacingOccurrences(of: "\u{202f}", with: " ")
    guard let m = rxClock.first(s) ?? rxClock2.first(s), var h = Int(m[1]), let min = Int(m[2]) else { return nil }
    let ap = m[4].lowercased(); if ap == "pm", h < 12 { h += 12 }; if ap == "am", h == 12 { h = 0 }
    return h < 24 && min < 60 ? "\(pad(h)).\(m[2])" : nil
}

private let rxHidden = Rx(#"[\u0000-\u001f\u007f\u200b\u200e\u200f\u202a-\u202e\u2066-\u2069\ufeff]"#), rxColon = Rx(#"\s*:\s+"#), rxSlash = Rx(#"[/:\\]"#), rxStars = Rx(#"[*?"<>|]"#), rxLead = Rx(#"^[.\s-]+"#), rxTrail = Rx(#"[.\s]+$"#), rxTrail2 = Rx(#"[.\s,;-]+$"#), rxLastWord = Rx(#"\s+\S*$"#)

/// Make any text safe as a Mac file name. Never cuts a Hindi letter or an emoji in half.
public func cleanStem(_ raw: String, ext: String = "", max: Int = 110) -> String {
    var s = rxHidden.sub(raw.precomposedStringWithCanonicalMapping, " ")
    s = rxStars.sub(rxSlash.sub(rxColon.sub(s, " - "), "-"), " ")
    s = rxTrail.sub(rxLead.sub(squash(s), ""), "")
    let room = 250 - (ext.isEmpty ? 0 : ext.utf8.count + 1) // 255 bytes is the limit; leave room for " 2"
    var out = "", bytes = 0, n = 0
    for c in s { let b = c.utf8.count; if n + 1 > max || bytes + b > room { break }; out.append(c); bytes += b; n += 1 }
    if out.count < s.count { let c = rxLastWord.sub(out, ""); if c.count > 30 { out = c } }
    return rxTrail2.sub(out.trimmingCharacters(in: .whitespaces), "")
}

private let SUBTYPE: [String: [(Rx, String)]] = [
    "identity": [(Rx("aadhaar|आधार|unique identification"), "Aadhaar card"), (Rx("permanent account number|स्थायी लेखा"), "PAN card"), (Rx("passport|पासपोर्ट|reisepass|パスポート|旅券"), "Passport"), (Rx("election commission|निर्वाचन|मतदाता"), "Voter ID"), (Rx("driving licen|運転免許"), "Driving licence")],
    "tax": [(Rx(#"form\s*(no\.?)?\s*16a"#), "Form 16A"), (Rx(#"form\s*(no\.?)?\s*16"#), "Form 16"), (Rx("26as"), "Form 26AS"), (Rx("annual information statement"), "Annual information statement"), (Rx("itr|income tax return|आयकर विवरणी"), "Income tax return")],
    "contract": [(Rx("rent(al)? agreement|किराय|mietvertrag|賃貸借"), "Rent agreement"), (Rx("non-disclosure"), "Non-disclosure agreement"), (Rx("offer letter"), "Offer letter"), (Rx("employment agreement|arbeitsvertrag"), "Employment agreement"), (Rx("lease"), "Lease agreement")],
    "certificate": [(Rx("marksheet|statement of marks|grade card|अंक"), "Marksheet"), (Rx("completion"), "Certificate of completion")],
    "medical": [(Rx("prescription|पर्चा|処方箋"), "Prescription"), (Rx("discharge"), "Discharge summary"), (Rx("report|रिपोर्ट"), "Lab report")],
    "ticket": [(Rx("boarding pass|boarding time|bordkarte|搭乗券"), "boarding pass"), (Rx("train|irctc|coach|ट्रेन|乗車券"), "train ticket"), (Rx("flight|airline"), "flight ticket"), (Rx(#"\bbus\b"#), "bus ticket")],
    "bill": [(Rx("electric|बिजली|kwh|वीज|電気"), "electricity bill"), (Rx("broadband"), "broadband bill"), (Rx("postpaid|mobile"), "mobile bill"), (Rx(#"\bgas\b"#), "gas bill"), (Rx("water|पानी"), "water bill")],
    "invoice": [(Rx(#"^((?!invoice)[\s\S]){0,2000}?\bquotation\b"#), "Quotation")],
    "statement": [(Rx("credit card"), "credit card statement")],
]
public func subtype(_ kind: String, _ text: String) -> String? {
    guard let list = SUBTYPE[kind] else { return nil }
    let s = fold(String(text.prefix(8000)))
    return list.first { $0.0.test(s) }?.1
}

private let CITY = "delhi|new delhi|mumbai|bengaluru|bangalore|hyderabad|chennai|kolkata|pune|ahmedabad|jaipur|lucknow|chandigarh|goa|kochi|indore|bhopal|patna|varanasi|amritsar|dehradun|srinagar|leh|agra|kanpur|nagpur|surat|udaipur|jodhpur|guwahati|ranchi|raipur|dubai|singapore|london|tokyo|osaka|kyoto|paris|new york|san francisco|bangkok|bali|doha|abu dhabi|kathmandu|colombo|toronto|berlin|munich|frankfurt|madrid|barcelona|rome|amsterdam|sydney"
public let AIRPORT: [String: String] = ["del": "Delhi", "bom": "Mumbai", "blr": "Bengaluru", "hyd": "Hyderabad", "maa": "Chennai", "ccu": "Kolkata", "pnq": "Pune", "amd": "Ahmedabad", "jai": "Jaipur", "lko": "Lucknow", "ixc": "Chandigarh", "goi": "Goa", "gox": "Goa", "cok": "Kochi", "idr": "Indore", "vns": "Varanasi", "atq": "Amritsar", "ded": "Dehradun", "sxr": "Srinagar", "ixl": "Leh", "dxb": "Dubai", "auh": "Abu Dhabi", "sin": "Singapore", "lhr": "London", "lgw": "London", "nrt": "Tokyo", "hnd": "Tokyo", "kix": "Osaka", "cdg": "Paris", "jfk": "New York", "ewr": "New York", "sfo": "San Francisco", "bkk": "Bangkok", "dps": "Bali", "doh": "Doha", "ktm": "Kathmandu", "cmb": "Colombo", "yyz": "Toronto", "ber": "Berlin", "muc": "Munich", "fra": "Frankfurt", "mad": "Madrid", "bcn": "Barcelona", "fco": "Rome", "ams": "Amsterdam", "syd": "Sydney"]
private func cap(_ s: String) -> String { s.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ") }
private let rxRoute = Rx("\\b(\(CITY))\\b[^a-z]{0,24}(?:to|->|→|–|—|-)[: ]*(?:[^a-z]{0,8})\\b(\(CITY))\\b"), rxCaps3 = Rx(#"\b([A-Z]{3})\b"#)
public func route(_ text: String) -> (from: String, to: String)? {
    if let m = rxRoute.first(squash(fold(String(text.prefix(4000))))), m[1] != m[2] { return (cap(m[1]), cap(m[2])) }
    let codes = rxCaps3.all(String(text.prefix(4000))).compactMap { AIRPORT[$0[1].lowercased()] }
    guard let a = codes.first, let b = codes.first(where: { $0 != a }) else { return nil }
    return (a, b)
}

private let rxHash = Rx(#"^#+\s*"#), rxMS = Rx(any: #"^(microsoft word|microsoft powerpoint)\s*-\s*"#), rxDocEnd = Rx(any: #"\.(docx?|pdf|pptx?|tex|indd|md)$"#), rxDull = Rx(any: #"^(untitled|document\d*|slide \d+|presentation\d*|title|print|book\d*|sheet\d*|image|about:blank)$"#)
public func goodTitle(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let t = rxDocEnd.sub(rxMS.sub(rxHash.sub(squash(raw), ""), ""), "")
    if t.count < (hasNonASCII(t) ? 2 : 4) || t.count > 160 || rxDull.test(t) { return nil }
    return isUnclear("\(t).x") && words(t).count < 2 ? nil : t
}

public enum DateAt: String, Codable, CaseIterable, Sendable { case start, end, none }

public struct NameParts {
    public var kind: String; public var label: String? = nil; public var text = ""; public var title: String? = nil; public var date: String? = nil; public var sender: String? = nil; public var amount: Money? = nil
    public var name: String; public var ext: String; public var birth: Double? = nil; public var takenDate: String? = nil; public var takenTime: String? = nil; public var modelTitle: String? = nil
}
private let rxTwoCase = Rx(#"^[A-Z][a-z]"#), rxKeepCap = Rx(#"^(Aadhaar|Form|Income)"#)
private let rxAY = Rx(#"(?:assessment year|a\.?y\.?|निर्धारण वर्ष)[^\d]{0,12}(20\d{2})\s*-\s*(?:20)?(\d{2})"#)

private let rxWorkWord = Rx(any: #"^(?:(?:weekly|monthly|quarterly|annual|daily|draft|final|team|project|general)\s+)*(?:minutes(?: of (?:the |a )?meeting)?|meeting (?:notes|minutes)|notes|mom|(?:status |progress )?(?:report|update)|proposal|plan|specification|spec|scope(?: of work)?|agenda|action items?|attendees|present|apologies|next steps|decisions?|summary|executive summary|introduction|overview|background|deliverables|timeline|budget|milestones|(?:key )?findings|recommendations|conclusions?|contents|table of contents)\s*[:.-]*$"#)
private let rxField = Rx(any: #"^[\p{L} ]{2,24}:|^(next|last|previous) (meeting|review|call)\b"#), rxSentence = Rx(#"[.!?;,]$"#)
/// A title that says which meeting, plan or report it is. "Minutes of the meeting" alone fits a hundred files, so the line with the subject comes with it.
func workTitle(_ raw: String?, _ text: String, _ label: String) -> String? {
    let own = goodTitle(raw); if let own, !rxWorkWord.test(own) { return own }
    let lines = text.split(separator: "\n").prefix(14).map { squash(String($0)) }
    let subject = lines.prefix(8).first { l in
        !rxWorkWord.test(l) && !rxField.test(l) && !rxSentence.test(l) && !(l.first?.isNumber ?? true) && l.count <= 70 && words(l).count >= 2 && words(l).count <= 10 && findDates(l).isEmpty && goodTitle(l) != nil
    }
    let head = lines.prefix(3).first { rxWorkWord.test($0) && words($0).count >= 2 } ?? label
    let what = head == head.uppercased() ? cap1(head.lowercased()) : head
    return subject.map { "\($0) - \(what.prefix(1).lowercased() + what.dropFirst())" } ?? what
}

/// Put a new name together from what was read. Nil when there is nothing better than the old name.
public func composeName(_ p: NameParts, dateAt: DateAt = .start, log: DecisionLog? = nil) -> String? {
    guard let K = KINDS[p.kind] else { return nil }
    let kind = p.kind
    var main = "", facts = 0, when = p.date
    let sub = subtype(kind, p.text), what = sub ?? p.label ?? K.label
    func low(_ s: String) -> String { rxTwoCase.test(s) && !rxKeepCap.test(s) ? s.prefix(1).lowercased() + s.dropFirst() : s }
    let title = ["meeting", "plan", "report"].contains(kind) ? workTitle(p.title, p.text, K.label) : goodTitle(p.title)
    if ["screenshot", "photo", "audio", "video", "screenrec", "design"].contains(kind) {
        when = p.takenDate ?? dateInName(p.name) ?? p.birth.map { isoLocal(ms: $0) }
        if let t = title {
            let l = t.lowercased()
            main = kind == "screenshot" && !l.contains("screenshot") ? "\(t) screenshot" : kind == "screenrec" && !l.contains("recording") ? "\(t) screen recording" : t; facts = 2
        } else {
            let time = p.takenTime ?? timeInName(p.name)
            if kind == "design" { log?.change { $0.nameWhy = "notitle" }; return nil }
            if kind == "photo", p.takenDate == nil, dateInName(p.name) == nil { log?.change { $0.nameWhy = "nophotodate" }; return nil } // a download date is not a photo date
            if time == nil, kind != "photo" { log?.change { $0.nameWhy = "notime" }; return nil }
            main = "\(K.label) \(time ?? "")"; facts = 1
        }
    } else if K.title || kind == "study" {
        guard let t = title else { log?.change { $0.nameWhy = "notitle" }; return nil }
        main = t; facts = 2
        if !["note", "meeting", "report"].contains(kind) { when = nil } // a paper or a book is known by its title
    } else if kind == "identity" { main = what; facts = sub != nil ? 2 : 0; when = nil } else if kind == "ticket" {
        let r = route(p.text)
        main = squash("\(p.sender ?? "") \(sub ?? "ticket") \(r.map { "\($0.from) to \($0.to)" } ?? "")")
        facts = (p.sender != nil ? 1 : 0) + (r != nil ? 1 : 0) + (sub != nil ? 1 : 0)
    } else if kind == "upi" { main = "UPI payment" + (p.sender.map { " to \($0)" } ?? ""); facts = p.sender != nil ? 2 : 1 } else if kind == "resume" {
        main = title.map { words($0).count <= 4 ? "\($0) resume" : "Resume" } ?? "Resume"; facts = title != nil ? 2 : 0; when = nil
    } else if kind == "tax" {
        let ay = rxAY.first(fold(p.text))
        main = what + (ay.map { " AY \($0[1])-\($0[2])" } ?? ""); facts = (sub != nil ? 1 : 0) + (ay != nil ? 1 : 0); if ay != nil { when = nil }
    } else if kind == "letter", let t = goodTitle(p.modelTitle) { main = t; facts = 2 } else {
        if let s = p.sender {
            let own = fold(s).split(separator: " ").map(String.init)
            let rest = low(what).split(separator: " ").map(String.init).filter { !own.contains($0) }.joined(separator: " ")
            main = "\(s) \(rest.isEmpty ? low(K.label) : rest)"
        } else { main = what }
        facts = (p.sender != nil ? 1 : 0) + (sub != nil ? 1 : 0)
    }
    if K.money, let a = p.amount { main += " \(a.text)"; facts += 1 }
    if when != nil { facts += 1 }
    // A vague old name loses to "what it is" plus one fact. A picture or a titled file needs more.
    let needed = K.isPaper && !K.title ? 1 : 2; log?.change { $0.facts = facts; $0.needed = needed; if facts < needed { $0.nameWhy = "facts" } }
    if facts < needed { return nil }
    log?.part("type", sub, "text")
    let stem = cap1(squash(main))
    guard let when, dateAt != .none else { return cleanStem(stem, ext: p.ext) }
    // The date must survive a cut, so the words get the room that is left.
    let room = 110 - when.count - 1, body = cleanStem(stem, ext: p.ext + " " + when, max: room)
    return cleanStem(dateAt == .end ? "\(body) \(when)" : "\(when) \(body)", ext: p.ext, max: 122)
}
func cap1(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

private let rxNotLine = Rx(any: #"^\d|[|{}<>=]{2,}|https?:|^(file|edit|view|window|help)\b"#)
/// The most telling line in a screenshot or scan: used as its title.
public func headline(_ text: String) -> String? {
    var lines: [String] = []
    for raw in text.split(separator: "\n") {
        let l = squash(String(raw)); guard l.count >= 4, l.count <= 90 else { continue }
        let cjk = l.unicodeScalars.contains(where: isCJK)
        guard cjk || (l.count >= 6 && words(l).filter { $0.count > 2 }.count >= 2), !rxNotLine.test(l) else { continue }
        let letters = l.unicodeScalars.filter { $0.properties.isAlphabetic || ["Mn", "Mc"].contains("\($0.properties.generalCategory)") }.count
        if Double(letters) / Double(l.unicodeScalars.count) > 0.6 { lines.append(l) }
        if lines.count == 12 { break }
    }
    func score(_ l: String) -> Int { min(words(l).count, 5) - (l.count > 60 ? 2 : 0) + ((l.first?.isUppercase ?? false) || hasNonASCII(String(l.prefix(1))) ? 1 : 0) }
    return lines.enumerated().map { ($1, score($1) - $0 * 2) }.max { $0.1 < $1.1 }?.0 // near the top wins
}
