import Foundation

private struct LookWord { let text: String; let bytes: [UInt8]; let weight: Double }
private let LOOK: [(kind: String, words: [LookWord])] = PAPER_KINDS.map { id in (id, KINDS[id]!.look.map { LookWord(text: $0.0, bytes: Array($0.0.utf8), weight: $0.1) }) }

public struct KindScore { public var kind: String; public var score: Double; public var hits: [String]; public var strong = false }

/// Reader 1: keyword evidence. Kinds sorted by score, with the words that matched.
public func byKeywords(_ text: String) -> [KindScore] {
    let hay = Array(squashLines(fold(String(text.prefix(12000)))).utf8), title = squashLines(fold(String(text.prefix(250)))).utf8.count, top = squashLines(fold(String(text.prefix(1000)))).utf8.count
    var out: [KindScore] = []
    for (kind, list) in LOOK {
        let found = list.compactMap { w -> (LookWord, Double)? in let at = wordFind(hay, w.bytes); return at < 0 ? nil : (w, w.weight * (at < title ? 1.5 : at < top ? 1 : 0.5)) }, hits = found.map(\.0) // a paper says what it is at its start. Further down, a word may only be mentioned
        guard !hits.isEmpty else { continue }
        // "invoice no" also contains "invoice": count the longer phrase and give the shorter one half.
        let score = found.reduce(0.0) { s, f in s + (hits.contains { $0.text != f.0.text && $0.text.contains(f.0.text) } ? f.1 / 2 : f.1) }
        out.append(KindScore(kind: kind, score: score, hits: hits.sorted { $0.weight > $1.weight }.map(\.text), strong: hits.contains { $0.weight >= 3 }))
    }
    return out.sorted { $0.score > $1.score }
}
/// Papers that prove something about one person or one trip. Common words are not enough: guests, gates and patients are in many texts.
private let PROVEN: Set<String> = ["ticket", "hotel", "payslip", "medical", "insurance", "identity"]
/// The types that the name of a file speaks for. "FullSpec_v2" reads as "full spec v2".
public func byName(_ name: String) -> [String] {
    let s = " " + words(rxCamel.sub(stemOf(name), "$1 $2")).joined(separator: " ") + " "
    return NAME_CUES.compactMap { c in c.words.filter { s.contains(" \($0) ") }.map(\.count).max().map { (c.kind, $0) } }.sorted { $0.1 > $1.1 }.map(\.0)
}
private let rxCamel = Rx(#"(\p{Ll})(\p{Lu})"#)
func squashLines(_ s: String) -> String { rxBlanks.sub(s, " ") }
private let rxBlanks = Rx(#"[ \t]+"#)

/// Reader 2: a naive Bayes text classifier. Tiny, trains in milliseconds, learns from approvals.
public struct Bayes: Sendable {
    var docs: [String: Double] = [:], count: [String: [String: Double]] = [:], vocab: Set<String> = []
    public init(extra: [LearnedPaper] = []) {
        for (kind, list) in SEEDS { for t in list { learn(kind, words(t)) } }
        for kind in SEEDS.keys { learn(kind, KINDS[kind]!.look.flatMap { $0.1 > 1 ? words($0.0) : [] }) }
        for e in extra where KINDS[e.kind] != nil { learn(e.kind, e.words) }
    }
    public mutating func learn(_ kind: String, _ tokens: [String]) {
        docs[kind, default: 0] += 1
        for t in Set(tokens) { count[kind, default: [:]][t, default: 0] += 1; vocab.insert(t) }
    }
    /// Known words only: a text full of unknown words must not look certain.
    public func guess(_ text: String) -> [(kind: String, p: Double)] {
        let seen = Set(words(String(text.prefix(12000))).prefix(1500)).filter { vocab.contains($0) }.sorted() // in a fixed order, so the sum is the same to the last digit every time
        guard seen.count >= 3 else { return [] }
        let root = Double(seen.count).squareRoot()
        var scores: [(String, Double)] = docs.map { kind, n in
            var s = log(1 / Double(docs.count)); let c = count[kind] ?? [:]
            for t in seen { s += log(((c[t] ?? 0) + 0.3) / (n + 1.5)) }
            return (kind, s / root)
        }
        scores.sort { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
        let top = scores[0].1, sum = scores.reduce(0) { $0 + exp($1.1 - top) }
        return scores.map { ($0.0, exp($0.1 - top) / sum) }
    }
}
public struct LearnedPaper: Codable, Hashable, Sendable { public var kind: String; public var words: [String]; public var run: String? = nil; public var step: Int? = nil; public init(kind: String, words: [String], run: String? = nil, step: Int? = nil) { self.kind = kind; self.words = words; self.run = run; self.step = step } }

public struct Verdict { public var kind: String? = nil; public var conf: Double; public var hits: [String]; public var alt: String? = nil; public var agree: Bool }

/// Put the readers together: one answer and one number for "how likely is this right".
/// The number is a hand-set formula, not a trained one. AccuracyTests measures it.
public func judge(_ text: String, bayes: Bayes?, pages: Int = 0, ext: String = "", name: String = "", log: DecisionLog? = nil) -> Verdict {
    let nb = bayes?.guess(text) ?? []
    var list = byKeywords(text)
    log?.change { t in t.counter = nb.prefix(4).map { .init(kind: $0.kind, p: $0.p) }; t.nameSays = byName(name); t.points = list.map { .init(kind: $0.kind, words: $0.score, hits: $0.hits) } }
    if pages > 60 {
        for i in list.indices { if list[i].kind == "book" { list[i].score += 3 } else if !["study", "paper"].contains(list[i].kind) { list[i].score *= 0.5 } }
        if !list.contains(where: { $0.kind == "book" }) { list.append(KindScore(kind: "book", score: 3, hits: ["\(pages) pages"])) }
    }
    if pages > 0 && pages < 25 { list.removeAll { $0.kind == "book" } }
    for (n, k) in byName(name).enumerated() { // the longest match says most: "lab report" before "report"
        // Anything can be called a report: when the text speaks for a personal paper, that name says little.
        let more = n > 0 || k == "report" && list.contains { $0.score >= 3 && KINDS[$0.kind]!.folder != "Work" } ? 1.0 : 3.0
        log?.change { t in if let i = t.points.firstIndex(where: { $0.kind == k }) { t.points[i].name = more } else { t.points.append(.init(kind: k, name: more)) } }
        if let i = list.firstIndex(where: { $0.kind == k }) { list[i].score += more } else { list.append(KindScore(kind: k, score: more, hits: [])) }
    }
    if ext == "epub" { list = [KindScore(kind: "book", score: 9, hits: ["EPUB file"])] }
    // A UPI screen and an order receipt say many of the same words; the specific one should win.
    func s(_ k: String) -> Double { list.first { $0.kind == k }?.score ?? 0 }
    func scale(_ k: String, _ f: Double) { if let i = list.firstIndex(where: { $0.kind == k }) { list[i].score *= f; log?.sum("less:\(k):\(Int(f * 100))") } }
    if s("upi") >= 5 { scale("receipt", 0.5) }
    if s("bill") >= 6 { scale("invoice", 0.6) }
    if s("payslip") >= 5 { scale("tax", 0.5) }
    // "Report" is a general word: the report of a laboratory or a school is that paper first.
    if ["medical", "certificate", "insurance", "tax", "statement"].contains(where: { s($0) >= 3 }) { scale("report", 0.5) }
    for i in list.indices { list[i].score += 1.2 * (nb.first { $0.kind == list[i].kind }?.p ?? 0) }
    list.sort { $0.score != $1.score ? $0.score > $1.score : $0.kind < $1.kind }
    log?.change { t in t.points = list.map { l in var p = t.points.first { $0.kind == l.kind } ?? .init(kind: l.kind, hits: l.hits); p.counter = 1.2 * (nb.first { $0.kind == l.kind }?.p ?? 0); p.total = l.score; return p } }
    guard let a = list.first else { return Verdict(kind: nil, conf: 0, hits: [], alt: nil, agree: false) }
    let b = list.count > 1 ? list[1] : nil
    let strength = 1 - exp(-a.score / 4)
    let margin = b.map { (a.score - $0.score) / a.score } ?? 1
    let agree = nb.first?.kind == a.kind
    let sameDrawer = b.map { KINDS[a.kind]!.folder == KINDS[$0.kind]!.folder } ?? false
    var conf = strength * (0.62 + 0.38 * min(1, margin * (sameDrawer ? 3 : 1.8)))
    log?.sum("start:\(Int((conf * 100).rounded())):\(Int((margin * 100).rounded()))")
    if agree { conf += 0.06; log?.sum("counter:+6") } else if let n = nb.first, n.p > 0.6 { conf -= 0.08; log?.sum("counter:-8:\(n.kind)") }
    if PROVEN.contains(a.kind), !a.strong { conf = min(conf, 0.6); log?.sum("cap:60") }
    return Verdict(kind: a.kind, conf: max(0.05, min(0.98, conf)), hits: a.hits, alt: b?.kind, agree: agree)
}
