import Foundation

// Learning from what you do: folders you change on the Sort page, and files you move yourself in Finder.

public struct Memory: Codable, Hashable, Sendable {
    public struct Habit: Codable, Hashable, Sendable { public var folder: String; public var n: Int }
    public var sender: [String: Habit] = [:]; public var kind: [String: Habit] = [:]; public var papers: [LearnedPaper] = []; public var offered: [String] = []
    /// What you answered with "just this time", and until when it is not asked again.
    public var later: [String: Double]? = nil
    public init() {}
}
public struct Taught { public var sender: String? = nil; public var kind: String? = nil; public var folder: String; public var was: String; public var text: String; public var approved: Bool; public var run: String? = nil; public var step: Int? = nil
    public init(sender: String?, kind: String?, folder: String, was: String, text: String = "", approved: Bool = false, run: String? = nil, step: Int? = nil) { self.sender = sender; self.kind = kind; self.folder = folder; self.was = was; self.text = text; self.approved = approved; self.run = run; self.step = step } }
/// A rule the app asks about. It is only made when its sentence reads back as exactly what was meant, so that it can be changed later like any other.
public struct RuleOffer: Identifiable, Hashable, Sendable {
    public var id: String; public var text: String; public var say: String; public var ask: String; public var rule: Rule
    public static func == (a: RuleOffer, b: RuleOffer) -> Bool { a.id == b.id && a.text == b.text && a.say == b.say }
    public func hash(into h: inout Hasher) { h.combine(id); h.combine(text) }
    public init?(id: String, subject: String, folder: String, say: String) {
        // Quotation marks only where the words would be read as something else: "marks and spencer".
        var t = "", made: Rule?; for f in [folder, "“\(folder)”"] { t = "\(subject) go to \(f)"; if let r = try? parseRule(t), r.then == .init(folder: folder) { made = r; break } }
        guard let r = made, let w = try? readSubject(subject), r.when == w, !w.isEmpty else { return nil }
        let p = id.split(separator: ":", maxSplits: 2).map(String.init), k = p[0] == "k" ? p.last : p[0] == "w" && p.count > 2 ? p[2] : nil, from = p[0] == "k" ? nil : p[1]
        guard r.when.kinds == k.map({ [$0] }), r.when.sender == from, r.when.orSenders == nil, r.when.locked == nil, r.when.exts == nil, r.when.nameHas == nil, r.when.textHas == nil else { return nil }
        self.id = id; text = t; self.say = say; ask = "Always put \(subject) in \(folder)?"; rule = r
    }
}

public extension Memory {
    private static func bump(_ m: inout [String: Habit], _ k: String, _ f: String) { m[k] = m[k]?.folder == f ? Habit(folder: f, n: m[k]!.n + 1) : Habit(folder: f, n: 1) }
    mutating func learn(_ items: [Taught]) {
        for it in items {
            if it.folder != it.was {
                if let s = it.sender { Self.bump(&sender, s.lowercased(), it.folder) }; if let k = it.kind, k != "note" { Self.bump(&kind, k, it.folder) }
            } else if it.approved, !it.text.isEmpty, let k = it.kind, KINDS[k]?.isPaper == true { // a paper you approved unchanged is a good example of its kind
                papers.append(LearnedPaper(kind: k, words: firstWords(it.text), run: it.run, step: it.step))
                if papers.count > 300 { papers.removeFirst(papers.count - 300) }
            }
        }
    }
    /// The first 60 different words, as they stand in the paper: its start says what it is.
    private func firstWords(_ text: String) -> [String] { var seen = Set<String>(), out: [String] = []; for w in words(String(text.prefix(4000))) where seen.insert(w).inserted { out.append(w); if out.count == 60 { break } }; return out }
    /// Takes back what a sort taught, for the steps that were undone.
    mutating func unlearn(_ run: String, _ steps: Set<Int>) { papers.removeAll { $0.run == run && steps.contains($0.step ?? -1) } }
    /// Examples from before they were marked with their sort: Undo cannot find them, and they hold the first words of the alphabet.
    mutating func dropUnmarked() { papers.removeAll { $0.run == nil } }
    /// Good examples that were collected somewhere else.
    mutating func add(_ l: [LearnedPaper]) { papers.append(contentsOf: l); if papers.count > 300 { papers.removeFirst(papers.count - 300) } }
    /// Once the same change was made twice, ask whether it should be a rule. A habit itself decides nothing: "just this time" must stay true.
    func offers(now: Double = Date().timeIntervalSince1970) -> [RuleOffer] {
        func list(_ m: [String: Habit], _ mark: String, _ subject: (String) -> String) -> [RuleOffer] {
            m.sorted { $0.key < $1.key }.filter { $0.value.n >= 2 && !rests("\(mark):\($0.key)", now) && !offered.contains("\(mark):\($0.key):\($0.value.folder)") }
                .compactMap { k, v in RuleOffer(id: "\(mark):\(k)", subject: subject(k), folder: v.folder, say: "You moved the last \(v.n) \(subject(k)) to \(v.folder).") }
        }
        let from = list(sender, "s") { s in let t = "files from \(s)"; return (try? readSubject(t))?.senders == [s] ? t : "files from “\(s)”" }, asked = Set(from.compactMap(\.rule.then.folder))
        return from + list(kind, "k") { KINDS[$0]?.plural ?? $0 }.filter { !asked.contains($0.rule.then.folder ?? "") } // one question for one change
    }
    /// True for a month after "just this time".
    func rests(_ id: String, _ now: Double) -> Bool { (later?[id] ?? 0) > now }
    /// Answered, either way: counting starts again. After a yes the rule does it, and stops when you delete the rule.
    mutating func answered(_ o: RuleOffer, yes: Bool, now: Double = Date().timeIntervalSince1970) {
        let key = String(o.id.dropFirst(2)), f = o.rule.then.folder
        if o.id.hasPrefix("s:") { sender[key] = nil; kind = kind.filter { $0.value.folder != f } } else if o.id.hasPrefix("k:") { kind[key] = nil }
        var l = (later ?? [:]).filter { $0.value > now }; l[o.id] = yes ? nil : now + 30 * 86400; later = l.isEmpty ? nil : l
    }
}
