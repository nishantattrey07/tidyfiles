import Foundation

// Finding files by words and by meaning. Two ranked lists, joined by rank (reciprocal rank fusion).

/// What the app remembers about a file it has read.
public struct Card: Codable, Hashable, Identifiable, Sendable {
    public var path: String; public var name: String; public var folder: String; public var root: String; public var ext: String; public var group: String; public var size: Int64; public var mtime: Double; public var birth: Double; public var inode: UInt64
    public var kind = "note"; public var label = "Document"; public var date: String? = nil; public var amount: Money? = nil; public var sender: String? = nil; public var title: String? = nil; public var text = ""; public var about: String? = nil; public var segments: [Segment] = []; public var duration: Double? = nil; public var look: Look? = nil; public var photoGroup: String? = nil; public var vecs: [[Int8]] = []; public var readAt = 0.0; public var event: String? = nil; public var takenDate: String? = nil; public var takenTime: String? = nil; public var pages = 0; public var how: String? = nil; public var locked = false; public var problem: String? = nil; public var labels: [String] = []; public var says: ModelSays? = nil; public var ownTitle: String? = nil; public var sawAbout: String? = nil; public var camera: String? = nil; public var place: String? = nil; public var site: String? = nil
    public var id: String { path }
    public init(_ f: FileInfo, root: String) { path = f.path; name = f.name; folder = f.folder; self.root = root; ext = f.ext; group = f.group; size = f.size; mtime = f.mtime; birth = f.birth; inode = f.inode; site = f.site }
    /// Keep what was read. Long texts are cut: the start of a paper says what it is.
    public mutating func keep(_ r: Reading) {
        text = String(r.text.prefix(20000)); ownTitle = r.title; pages = r.pages; how = r.how; takenDate = r.takenDate; takenTime = r.takenTime; locked = r.locked; problem = r.problem; sawAbout = r.about; labels = r.labels; photoGroup = r.photoGroup; segments = r.segments; duration = r.duration; look = r.look; camera = r.camera; place = r.place
        about = r.about ?? (r.labels.isEmpty ? nil : r.labels.joined(separator: ", "))
    }
    /// The reader did not start, so the file is still to be read.
    public var unread: Bool { problem == Reading.noReader }
    public var reading: Reading {
        var r = Reading(); r.text = text; r.title = ownTitle; r.pages = pages; r.how = how; r.takenDate = takenDate; r.takenTime = takenTime; r.locked = locked; r.problem = problem; r.about = event ?? sawAbout; r.labels = labels; r.photoGroup = photoGroup; r.segments = segments; r.duration = duration; r.look = look; r.camera = camera; r.place = place; return r
    }
    /// What the app would do with this file now, with the rules and habits of now.
    public func suggest(_ ctx: Context) -> Suggestion { decide(info, reading, ctx, model: says) }
    public mutating func label(_ s: Suggestion) { kind = s.kind; label = s.label; date = s.date; amount = s.amount; sender = s.sender; title = s.title ?? ownTitle }
    /// The day this file is about: the date on the paper, the day of the photo, or the day it was saved.
    public var day: String { date ?? takenDate ?? dateInName(name) ?? isoLocal(ms: mtime) }
    public var info: FileInfo { var f = FileInfo(path: path, folder: folder); f.size = size; f.mtime = mtime; f.birth = birth; f.inode = inode; f.site = site; return f }
}

// Words that mean nearly the same on everyday papers. English, Hindi and common short forms.
private let SAME: [[String]] = [
    "flight plane airline boarding airport air udaan उड़ान विमान", "ticket booking reservation pnr टिकट आरक्षण", "train rail railway irctc coach berth ट्रेन रेल", "hotel stay room lodge होटल",
    "bill invoice बिल बीजक चालान", "receipt रसीद", "electricity power light energy बिजली", "internet broadband wifi fibre", "phone mobile postpaid recharge मोबाइल", "water पानी", "gas cylinder lpg गैस",
    "rent lease tenant landlord flat किराया किरायेदार", "agreement contract deed अनुबंध समझौता", "salary payslip pay wage वेतन", "bank account statement passbook बैंक खाता", "tax itr income form16 आयकर कर", "payment paid upi transfer भुगतान",
    "food restaurant cafe dinner lunch meal order खाना भोजन", "grocery groceries store kirana दुकान स्टोर", "medicine pharmacy doctor hospital prescription medical दवा डॉक्टर अस्पताल", "insurance policy premium बीमा", "car vehicle bike registration गाड़ी वाहन", "passport visa पासपोर्ट", "aadhaar aadhar आधार", "certificate marksheet result degree प्रमाण अंक", "school college university class विद्यालय स्कूल",
    "resume cv curriculum", "notes lecture study chapter course अध्याय", "research paper study journal", "book ebook novel किताब पुस्तक", "photo picture image pic फोटो तस्वीर", "screenshot screen", "recording voice memo audio", "video movie clip", "installer dmg setup app", "letter application पत्र आवेदन", "budget expense spending cost", "server hosting cloud storage",
    "beach sea ocean coast shore", "mountain hill peak snow", "dog puppy", "cat kitten", "sunset sunrise dusk", "city street building skyline", "child baby kid", "birthday party cake", "flower garden plant", "computer laptop desk monitor",
].map { $0.split(separator: " ").map(String.init) }
private let NEAR: [String: [String]] = {
    var n: [String: [String]] = [:]
    func add(_ w: String, _ l: [String]) { for x in l where x != w && !(n[w] ?? []).contains(x) { n[w, default: []].append(x) } }
    for g in SAME { for w in g { add(w.precomposedStringWithCanonicalMapping, g.map(\.precomposedStringWithCanonicalMapping)) } }
    for (w, l) in ["utility": "electricity water gas broadband internet phone bill बिजली पानी", "utilities": "electricity water gas broadband internet phone bill", "cost": "bill amount price total", "doctor": "prescription clinic hospital", "holiday": "flight hotel boarding trip", "vacation": "flight hotel boarding trip", "travel": "flight train hotel boarding ticket", "id": "aadhaar passport pan licence", "subscription": "invoice bill plan", "warranty": "invoice receipt guarantee"] { add(w, l.split(separator: " ").map { String($0).precomposedStringWithCanonicalMapping }) } // one way: a wide word finds the narrow ones
    for (code, city) in AIRPORT { let c = city.lowercased().split(separator: " ").map(String.init); for w in c { add(w, [code]) }; add(code, c) }
    return n
}()
private let STOP = Set("have had the a an of to in on for from my me i is was were are what when where which who how much many did do does show find get with and or by at that this it file files document documents please all any about का के की में से को है और था थी थे कब कहाँ कितना कितने मेरा मेरी मेरे".split(separator: " ").map(String.init))
private let MONEY_TALK = Set("spend spent spending total paid cost costs altogether buy bought".split(separator: " ").map(String.init))
private func stemWord(_ w: String) -> String {
    guard w.utf8.count > 4, w.utf8.allSatisfy({ $0 >= 97 && $0 <= 122 }) else { return w }
    if w.hasSuffix("ies") { return w.dropLast(3) + "y" }
    return w.hasSuffix("s") && !w.hasSuffix("ss") ? String(w.dropLast()) : w
}
/// Words for the index. Japanese has no spaces, so it goes in as pairs of letters.
public func tokens(_ s: String) -> [String] {
    var out: [String] = []
    for w in words(s) {
        if w.unicodeScalars.contains(where: isCJK) { let c = Array(w); if c.count < 3 { out.append(w) } else { for i in 0..<(c.count - 1) { out.append(String(c[i...i + 1])) } } }
        else { out.append(stemWord(w)) }
    }
    return out
}

public struct Query: Equatable, Sendable { public var from: String? = nil; public var to: String? = nil; public var min: Double? = nil; public var max: Double? = nil; public var ext: String? = nil; public var kinds: [String]? = nil; public var terms: [String] = []; public var clean = "" }
private let MON3 = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
private let KIND_HINT: [(Rx, [String], Set<String>)] = [
    ("screenshots?", ["screenshot"]), ("photos?|pictures?", ["photo"]), ("receipts?", ["receipt", "upi"]), ("invoices?", ["invoice"]), ("bills?", ["bill", "invoice"]), ("tickets?", ["ticket"]), ("recordings?|voice (?:notes?|memos?)", ["audio"]), ("videos?", ["video", "screenrec"]), ("books?", ["book"]), ("spreadsheets?", ["spreadsheet"]), ("bank statements?", ["statement"]), ("payslips?|salary slips?", ["payslip"]), ("installers?", ["installer"]),
].map { p, k in (Rx("\\b(?:\(p))\\b"), k, Set(tokens(Rx(#"[?()|:]"#).sub(p, " ")))) }
private let rxToday = Rx(#"\btoday\b"#), rxYest = Rx(#"\byesterday\b"#), rxLastN = Rx(#"\b(?:last|past) (?:(\d{1,3}|(?:a )?few|(?:a )?couple(?: of)?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve) )?(day|week|month|quarter|year)s?\b"#), rxPast = Rx(#"\blast (week|month|quarter|year)\b"#), rxThisQuarter = Rx(#"\bthis quarter\b"#), rxLastQuarter = Rx(#"\blast quarter\b"#), rxTaxYear = Rx(#"\b(this|last) (?:financial|fiscal|tax) year\b"#), rxThisWeek = Rx(#"\bthis week\b"#), rxLastWeek = Rx(#"\blast week\b"#), rxThisMonth = Rx(#"\bthis month\b"#), rxLastMonth = Rx(#"\blast month\b"#), rxThisYear = Rx(#"\bthis year\b"#), rxLastYear = Rx(#"\blast year\b"#)
private let COUNTS = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
private let rxMonth = Rx(#"\b(?:in |of |from )?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)(?:uary|ruary|ch|il|e|y|ust|t|tember|ober|ember)?\b\.? ?(20\d{2})?\b"#), rxInMay = Rx(#"\b(in|of|from) may\b"#), rxYear = Rx(#"\b(?:in |of |from |year )?(20\d{2})\b"#)
private let rxUnder = Rx(#"\b(?:under|below|less than) (?:rs\.?|₹|\$|€|£)? ?([\d,]+)"#), rxOver = Rx(#"\b(?:over|above|more than) (?:rs\.?|₹|\$|€|£)? ?([\d,]+)"#), rxQExt = Rx(#"\s\.([a-z0-9]{2,5})\b|\b(pdf|docx|xlsx|png|jpe?g|csv)s?\b"#)

/// Take dates and kinds out of the question: "electricity bills last month".
public func readQuery(_ q: String, now: Date = Date()) -> Query {
    var s = " \(fold(q)) ", f = Query()
    let c = localCal.dateComponents([.year, .month, .day, .weekday], from: now), y = c.year!, m = c.month!
    func add(_ days: Int) -> String { isoLocal(localCal.date(byAdding: .day, value: days, to: now)!) }
    func range(_ a: String, _ b: String) { f.from = a; f.to = b }
    func month(_ yy: Int, _ mm: Int) { range("\(yy)-\(pad(mm))-01", "\(yy)-\(pad(mm))-\(pad(daysIn(yy, mm)))") }
    func quarter(_ yy: Int, _ q: Int) { range("\(yy)-\(pad(q * 3 + 1))-01", "\(yy)-\(pad(q * 3 + 3))-\(pad(daysIn(yy, q * 3 + 3)))") }
    func cut(_ rx: Rx, _ fn: (Rx.Hit) -> Void) -> Bool { guard let x = rx.first(s) else { return false }; fn(x); s = s.replacingOccurrences(of: x[0], with: " "); return true }
    let sinceMonday = (c.weekday! + 5) % 7
    _ = cut(rxToday) { _ in range(isoLocal(now), isoLocal(now)) } || cut(rxYest) { _ in range(add(-1), add(-1)) }
        || cut(rxTaxYear) { x in let a = (m < 4 ? y - 1 : y) - (x[1] == "last" ? 1 : 0); range("\(a)-04-01", "\(a + 1)-03-31") } // April to March
        || !rxPast.test(s) && cut(rxLastN) { x in // "last year" is the year before this one, "the last 2 years" end today
            let w = x[1].split(separator: " ").map(String.init), n = w.isEmpty ? 1 : Int(w[0]) ?? COUNTS.firstIndex(of: w[0]).map { $0 + 1 } ?? (w.contains("couple") ? 2 : 3)
            func back(_ u: Calendar.Component, _ k: Int) -> String { isoLocal(localCal.date(byAdding: u, value: -n * k, to: now)!) }
            range(x[2] == "year" ? back(.year, 1) : x[2] == "quarter" ? back(.month, 3) : x[2] == "month" ? back(.month, 1) : back(.day, x[2] == "week" ? 7 : 1), isoLocal(now))
        }
        || cut(rxThisQuarter) { _ in quarter(y, (m - 1) / 3) } || cut(rxLastQuarter) { _ in let q = (m - 1) / 3; quarter(q == 0 ? y - 1 : y, q == 0 ? 3 : q - 1) }
        || cut(rxThisWeek) { _ in range(add(-sinceMonday), isoLocal(now)) } || cut(rxLastWeek) { _ in range(add(-sinceMonday - 7), add(-sinceMonday - 1)) }
        || cut(rxThisMonth) { _ in month(y, m) } || cut(rxLastMonth) { _ in month(m == 1 ? y - 1 : y, m == 1 ? 12 : m - 1) }
        || cut(rxThisYear) { _ in range("\(y)-01-01", "\(y)-12-31") } || cut(rxLastYear) { _ in range("\(y - 1)-01-01", "\(y - 1)-12-31") }
        || { if let x = rxMonth.first(s), !(x[1] == "may" && !x.has(2) && !rxInMay.test(x[0])) { let mm = MON3.firstIndex(of: x[1])! + 1; month(Int(x[2]) ?? (mm > m ? y - 1 : y), mm); s = s.replacingOccurrences(of: x[0], with: " "); return true }; return false }()
        || cut(rxYear) { x in range("\(x[1])-01-01", "\(x[1])-12-31") }
    _ = cut(rxUnder) { f.max = Double($0[1].replacingOccurrences(of: ",", with: "")) }; _ = cut(rxOver) { f.min = Double($0[1].replacingOccurrences(of: ",", with: "")) }
    _ = cut(rxQExt) { f.ext = $0.has(1) ? $0[1] : $0[2] }
    f.kinds = KIND_HINT.first { $0.0.test(s) }?.1 // a hint: these rank higher, others stay
    var seen = Set<String>()
    f.terms = tokens(s).filter { !STOP.contains($0) && ($0.count > 1 || hasNonASCII($0)) && seen.insert($0).inserted }
    f.clean = squash(s)
    return f
}

public struct WordHit { var i: Int, s: Double, words: [(asked: String, found: String)] }
/// The word with each double letter written once: people and picture readers get these wrong. Numbers stay as they are.
func single(_ w: String) -> String { if w.contains(where: \.isNumber) { return w }; var o = ""; for c in w where c != o.last { o.append(c) }; return o }
/// Word index (BM25). Built in memory; a few thousand files take well under a second.
public struct WordIndex: Sendable {
    public let docs: [Card]
    private var post: [String: [(Int32, Float)]] = [:], len: [Float] = [], avg: Float = 1
    private let keys: [String]; private var doubled: [String: [String]] = [:]
    public init(_ docs: [Card]) {
        self.docs = docs
        for (i, d) in docs.enumerated() {
            let k = KINDS[d.kind]?.label ?? "", t = tokens("\(d.name) \(d.name) \(d.folder) \(k) \(d.label) \(d.sender ?? "") \(d.sender ?? "") \(d.title ?? "") \(d.title ?? "") \(d.about ?? "") \(d.event ?? "") \(d.site ?? "") \(d.text.prefix(12000))")
            len.append(Float(t.count)); var c: [String: Float] = [:]
            for w in t { c[w, default: 0] += 1 }
            for (w, n) in c { post[w, default: []].append((Int32(i), n)) }
        }
        avg = max(1, len.reduce(0, +) / Float(max(1, docs.count)))
        keys = post.keys.sorted()
        for k in keys where k.count >= 5 { let s = single(k); if s != k { doubled[s, default: []].append(k) } }
    }
    private func starting(_ w: String) -> ArraySlice<String> {
        var lo = 0, hi = keys.count; while lo < hi { let m = (lo + hi) / 2; if keys[m] < w { lo = m + 1 } else { hi = m } }
        var e = lo; while e < keys.count, e - lo < 40, keys[e].hasPrefix(w) { e += 1 }
        return keys[lo..<e]
    }
    func search(_ terms: [String]) -> [WordHit] {
        var score: [Int32: Double] = [:], hit: [Int32: [String: String]] = [:]
        func add(_ w: String, _ weight: Double, _ asked: String) {
            var lists: [(String, Double)] = post[w] != nil ? [(w, 1)] : []
            if weight == 1, w.count >= 3 { for k in starting(w) where k != w { lists.append((k, 0.6)) } } // "elect" finds "electricity"
            if weight == 1, w.count >= 5 { let s = single(w); for k in (doubled[s] ?? []) + (post[s] != nil ? [s] : []) where k != w && !lists.contains(where: { $0.0 == k }) { lists.append((k, 0.8)) } } // "Garet" finds "Garett"
            for (k, part) in lists {
                let p = post[k]!, idf = log(1 + (Double(docs.count - p.count) + 0.5) / (Double(p.count) + 0.5))
                for (i, n) in p { let n = Double(n); score[i, default: 0] += weight * part * idf * (n * 2.2) / (n + 1.2 * (0.25 + 0.75 * Double(len[Int(i)] / avg))); if hit[i]?[asked] == nil || k == asked { hit[i, default: [:]][asked] = k } }
            }
        }
        for t in terms { add(t, 1, t); for n in NEAR[t] ?? [] { add(stemWord(n), 0.45, t) } }
        return score.map { i, s in let h = hit[i]!; return WordHit(i: Int(i), s: s * (0.35 + 0.65 * Double(h.count) / Double(terms.count)), words: terms.compactMap { t in h[t].map { (t, $0) } }) }.sorted { $0.s != $1.s ? $0.s > $1.s : $0.i < $1.i }
    }
}

public func toInt8(_ v: [Double]) -> [Int8] { let n = v.reduce(0) { $0 + $1 * $1 }.squareRoot(); return v.map { Int8(max(-127, min(127, ($0 / max(n, 1e-9) * 127 * 4).rounded()))) } }
public func cosine(_ a: [Int8], _ b: [Int8]) -> Double {
    var d: Int32 = 0, x: Int32 = 0, y: Int32 = 0
    for i in 0..<min(a.count, b.count) { let p = Int32(a[i]), q = Int32(b[i]); d += p * q; x += p * p; y += q * q }
    return Double(d) / max(1, (Double(x) * Double(y)).squareRoot())
}
/// The words that stand for a file when its meaning is measured.
public func meaningPieces(_ c: Card) -> [String] {
    let head = squash("\(c.label). \(stemOf(c.name)). \(c.sender ?? "") \(c.title ?? "") \(c.about ?? "")"), t = squash(String(c.text.prefix(1400)))
    return t.isEmpty ? [head] : [head, String(t.prefix(300)), t.count > 300 ? String(t.dropFirst(300).prefix(400)) : ""].filter { !$0.isEmpty }
}

public struct Piece: Hashable, Sendable { public var text: String; public var on: Bool }
public struct Found: Identifiable, Hashable, Sendable {
    public var card: Card; public var score: Double; public var byWords: Bool; public var byMeaning: Bool; public var reasons: [String]; public var snippet: [Piece]; public var moment: Segment? = nil
    var asked: [String]
    public var id: String { card.path }
}

/// - Parameter meaning: how close each file is to the question, 0 to 1, or nil when there is no meaning model for it.
public func search(_ index: WordIndex, _ q: String, meaning: ((Card) -> Double)? = nil, now: Date = Date(), limit: Int = 60) -> [Found] {
    let Q = readQuery(q, now: now), docs = index.docs
    func fits(_ d: Card) -> Bool {
        if let a = Q.from, let b = Q.to { let x = d.day; if x < a || x > b { return false } }
        if let e = Q.ext, d.ext != e, !(e == "jpg" && d.ext == "jpeg") { return false }
        if let m = Q.max { guard let v = d.amount?.value, v <= m else { return false } }
        if let m = Q.min { guard let v = d.amount?.value, v >= m else { return false } }
        return true
    }
    let kindTerms = Q.kinds.flatMap { k in KIND_HINT.first { $0.1 == k }?.2 } ?? []
    var terms = Q.terms.filter { !kindTerms.contains($0) || Q.terms.count == 1 }
    let real = terms.filter { !MONEY_TALK.contains($0) }
    if !real.isEmpty || Q.from != nil || Q.kinds != nil { terms = real } // "spend" in a question says what to answer, not what to look for
    var byWord: [WordHit]
    if terms.isEmpty { byWord = docs.indices.filter { fits(docs[$0]) && (Q.kinds == nil || Q.kinds!.contains(docs[$0].kind)) }.sorted { docs[$0].day > docs[$1].day }.map { WordHit(i: $0, s: 0, words: []) } }
    else {
        byWord = index.search(terms).filter { fits(docs[$0.i]) }
        if let most = byWord.first?.s { byWord = Array(byWord.prefix { $0.s >= most * 0.2 }) } // far behind the best: only a loose synonym
    }
    var byMean: [(Int, Double)] = []
    if let meaning, !terms.isEmpty {
        byMean = docs.indices.map { ($0, meaning(docs[$0])) }.filter { $0.1 > 0 && fits(docs[$0.0]) }.sorted { $0.1 > $1.1 }
        // Keep only what stands clear of the crowd.
        if byMean.count > 6 { let v = byMean.map(\.1), mean = v.reduce(0, +) / Double(v.count), sd = (v.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(v.count)).squareRoot(); byMean = byMean.filter { $0.1 >= max(0.42, mean + 1.6 * sd) } } else { byMean = byMean.filter { $0.1 >= 0.5 } }
        byMean = Array(byMean.prefix(20))
    }
    var got: [Int: (s: Double, w: [(asked: String, found: String)], bw: Bool, bm: Bool)] = [:]
    for (k, r) in byWord.enumerated() { got[r.i] = (1 / Double(20 + k), r.words, true, false) }
    for (k, r) in byMean.enumerated() { var g = got[r.0] ?? (0, [], false, false); g.s += (g.bw ? 0.8 : 0.5) / Double(20 + k); g.bm = true; got[r.0] = g }
    if let k = Q.kinds { for i in got.keys where k.contains(docs[i].kind) { got[i]!.s *= 1.6 } }
    return got.sorted { $0.value.s != $1.value.s ? $0.value.s > $1.value.s : $0.key < $1.key }.prefix(limit).map { i, g in
        let d = docs[i], found = g.w.map(\.found)
        var why: [String] = []
        let name = fold(d.name), text = fold(String(d.text.prefix(12000))), rest = fold("\(d.sender ?? "") \(d.title ?? "") \(d.about ?? "") \(d.event ?? "")"), site = fold(d.site ?? "")
        for (a, w) in g.w.prefix(3) { let same = a == w ? "" : " for “\(a)”"; why.append(name.contains(w) ? "“\(w)” in the name\(same)" : text.contains(w) ? "“\(w)” \(d.duration != nil ? "is said in it" : "in the text")\(same)" : rest.contains(w) ? "“\(w)” in what it shows\(same)" : site.contains(w) ? cameFrom(d.site ?? "") : "It is a \(d.label.lowercased())") }
        if g.bm, !g.bw || why.isEmpty { why.append("Close in meaning") }
        if Q.from != nil { why.append("Date \(niceDate(d.day))") }
        return Found(card: d, score: g.s, byWords: g.bw, byMeaning: g.bm, reasons: Array(NSOrderedSet(array: why).array as! [String]), snippet: snippet(d.text, found), moment: d.segments.first { seg in let t = fold(seg.text); return found.contains { t.contains($0) } }, asked: g.w.map(\.asked))
    }
}

/// The line that explains the hit, in pieces, with the found words marked.
public func snippet(_ text: String, _ found: [String]) -> [Piece] {
    let t = squash(rupeeSign(String(text.prefix(12000)))); guard !t.isEmpty else { return [] }
    let low = fold(t) as NSString
    let hit = found.lazy.map { low.range(of: $0).location }.first { $0 != NSNotFound } ?? 0
    let a = max(0, hit - 50), n = (t as NSString).length
    let cut = (a > 0 ? "…" : "") + t.cut(a, a + 150) + (a + 150 < n ? "…" : "")
    let real = found.filter { !$0.isEmpty }; if real.isEmpty { return [Piece(text: cut, on: false)] }
    var out: [Piece] = [], at = 0
    for h in Rx("(\(real.map(Rx.esc).joined(separator: "|")))", i: true).all(cut) { if h.at > at { out.append(Piece(text: cut.cut(at, h.at), on: false)) }; out.append(Piece(text: h[0], on: true)); at = h.end }
    if at < cut.utf16Length { out.append(Piece(text: cut.cut(at, cut.utf16Length), on: false)) }
    return out
}
private let niceFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "d MMM yyyy"; f.locale = Locale(identifier: "en_IN"); return f }()
public func niceDate(_ iso: String) -> String { dateOf(iso: iso).map { niceFmt.string(from: $0) } ?? iso }
