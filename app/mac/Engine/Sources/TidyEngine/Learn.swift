import Foundation

// Learning from what you do: folders you change on the Sort page, and files you move yourself in Finder.

public struct Memory: Codable, Hashable, Sendable {
    public struct Habit: Codable, Hashable, Sendable { public var folder: String; public var n: Int }
    public var sender: [String: Habit] = [:]; public var kind: [String: Habit] = [:]; public var papers: [LearnedPaper] = []; public var offered: [String] = []
    public init() {}
}
public struct Taught { public var sender: String? = nil; public var kind: String? = nil; public var folder: String; public var was: String; public var text: String; public var approved: Bool
    public init(sender: String?, kind: String?, folder: String, was: String, text: String = "", approved: Bool = false) { self.sender = sender; self.kind = kind; self.folder = folder; self.was = was; self.text = text; self.approved = approved } }
public struct RuleOffer: Identifiable, Hashable, Sendable { public var id: String; public var text: String; public var say: String }

public extension Memory {
    private static func bump(_ m: inout [String: Habit], _ k: String, _ f: String) { m[k] = m[k]?.folder == f ? Habit(folder: f, n: m[k]!.n + 1) : Habit(folder: f, n: 1) }
    mutating func learn(_ items: [Taught]) {
        for it in items {
            if it.folder != it.was {
                if let s = it.sender { Self.bump(&sender, s.lowercased(), it.folder) } else if let k = it.kind, k != "note" { Self.bump(&kind, k, it.folder) }
            } else if it.approved, !it.text.isEmpty, let k = it.kind, KINDS[k]?.isPaper == true { // a paper you approved unchanged is a good example of its kind
                papers.append(LearnedPaper(kind: k, words: Array(Set(words(String(it.text.prefix(4000))))).sorted().prefix(60).map { $0 }))
                if papers.count > 300 { papers.removeFirst(papers.count - 300) }
            }
        }
    }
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
