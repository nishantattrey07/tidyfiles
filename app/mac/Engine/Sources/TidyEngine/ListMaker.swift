import Foundation

// Makes the list of one folder away from the window, and keeps each decision until something it depends on changes.

/// Everything about a file that a decision depends on. Labels and search vectors are results, so they are not here.
public struct DecisionInput: Hashable, Sendable {
    var name: String, ext: String, group: String, birth: Double, reading: Reading, says: ModelSays?, site: String?
    public init(_ c: Card) { name = c.name; ext = c.ext; group = c.group; birth = c.birth; reading = c.reading; says = c.says; site = c.site }
}

public actor ListMaker {
    /// What a list is made from. `number` stands for the context: it goes up whenever the context changes.
    public struct Order: Sendable {
        public var root: String, cards: [Card], context: Context, number: Int, copies: [CopySet], alike: [[String]], leaveOut: Set<String>, before: [TrayItem], existing: [String]
        public init(root: String, cards: [Card], context: Context, number: Int, copies: [CopySet] = [], alike: [[String]] = [], leaveOut: Set<String> = [], before: [TrayItem] = [], existing: [String] = []) { self.alike = alike; self.root = root; self.cards = cards; self.context = context; self.number = number; self.copies = copies; self.leaveOut = leaveOut; self.before = before; self.existing = existing }
    }
    public struct Made: Sendable { public var items: [TrayItem]; public var decisions: [String: Suggestion]; public var questions: [GroupQuestion] = [] }
    private struct Kept { var root: String, input: DecisionInput, number: Int, decision: Suggestion }
    private var kept: [String: Kept] = [:]; private var era = 0
    /// How many files were really decided. For tests.
    public private(set) var decided = 0
    public init() {}

    /// A decision for each card. Those whose file and context did not change are used again. After 20 ms of work others get their turn.
    public func decide(_ cards: [Card], _ c: Context, _ number: Int, keep: Bool = true) async throws -> [String: Suggestion] {
        var out: [String: Suggestion] = [:]; let mine = era; var turn = ContinuousClock.now; try Task.checkCancellation()
        for card in cards {
            let input = DecisionInput(card)
            if let k = kept[card.path], k.number == number, k.input == input { out[card.path] = k.decision; continue }
            let s = card.suggest(c); decided += 1; out[card.path] = s
            if keep, era == mine, (kept[card.path]?.number ?? number) <= number { kept[card.path] = Kept(root: card.root, input: input, number: number, decision: s) }
            if ContinuousClock.now - turn > .milliseconds(20) { await Task.yield(); try Task.checkCancellation(); turn = .now }
        }
        return out
    }
    /// The whole list with its final names. A cancelled call throws: it never gives a part of a list.
    public nonisolated func list(_ o: Order, disk: Disk = Disk()) async throws -> Made {
        let d = try await decide(o.cards, o.context, o.number); await tidy(o.root, Set(o.cards.map(\.path)))
        let made = makeTray(o.cards.sorted { ($0.mtime, $1.path) > ($1.mtime, $0.path) }, ctx: o.context, copies: o.copies, alike: o.alike, leaveOut: o.leaveOut, before: o.before) { d[$0.path] ?? $0.suggest(o.context) }
        let items = settle(made, root: o.root, existing: o.existing, disk: disk); try Task.checkCancellation(); return Made(items: items, decisions: d, questions: groupQuestions(items))
    }
    /// Files that left the folder need no decision any more.
    private func tidy(_ root: String, _ paths: Set<String>) { for (p, k) in kept where k.root == root && !paths.contains(p) { kept[p] = nil } }
    /// Forget everything. Work that is still running keeps nothing either.
    public func forget() { era += 1; kept = [:] }
    /// Forget the files that match. Work that is still running keeps nothing.
    public func forget(where gone: @Sendable (String) -> Bool) { era += 1; for p in kept.keys where gone(p) { kept[p] = nil } }
    var count: Int { kept.count }
}
