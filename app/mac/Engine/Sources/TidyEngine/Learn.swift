import Foundation

// Learning from what you do: folders you change on the Sort page, and files you move yourself in Finder.

public struct Memory: Codable, Hashable, Sendable {
    public struct Habit: Codable, Hashable, Sendable { public var folder: String; public var n: Int }
    public var sender: [String: Habit] = [:]; public var kind: [String: Habit] = [:]; public var papers: [LearnedPaper] = []; public var offered: [String] = []
    public init() {}
}
public struct Taught { public var sender: String? = nil; public var kind: String? = nil; public var folder: String; public var was: String; public var text: String; public var approved: Bool; public var run: String? = nil; public var step: Int? = nil
    public init(sender: String?, kind: String?, folder: String, was: String, text: String = "", approved: Bool = false, run: String? = nil, step: Int? = nil) { self.sender = sender; self.kind = kind; self.folder = folder; self.was = was; self.text = text; self.approved = approved; self.run = run; self.step = step } }
public struct RuleOffer: Identifiable, Hashable, Sendable { public var id: String; public var text: String; public var say: String }

public extension Memory {
    private static func bump(_ m: inout [String: Habit], _ k: String, _ f: String) { m[k] = m[k]?.folder == f ? Habit(folder: f, n: m[k]!.n + 1) : Habit(folder: f, n: 1) }
    mutating func learn(_ items: [Taught]) {
        for it in items {
            if it.folder != it.was {
                if let s = it.sender { Self.bump(&sender, s.lowercased(), it.folder) } else if let k = it.kind, k != "note" { Self.bump(&kind, k, it.folder) }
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
    /// Once the same change was made twice, offer it as a rule.
    func offers() -> [RuleOffer] {
        var out: [RuleOffer] = []
        for (s, v) in sender.sorted(by: { $0.key < $1.key }) where v.n >= 2 { out.append(RuleOffer(id: "s:\(s):\(v.folder)", text: "files from \(s) go to \(v.folder)", say: "You moved the last \(v.n) files from \(s) to \(v.folder).")) }
        for (k, v) in kind.sorted(by: { $0.key < $1.key }) where v.n >= 2 { let p = KINDS[k]?.plural ?? k; out.append(RuleOffer(id: "k:\(k):\(v.folder)", text: "\(p) go to \(v.folder)", say: "You moved the last \(v.n) \(p) to \(v.folder).")) }
        return out.filter { !offered.contains($0.id) }
    }
}
