import Foundation

// The list you approve: every loose file, where it would go, and what it would be called.

public struct TrayItem: Identifiable, Hashable, Sendable {
    public var card: Card
    public var plan: Suggestion
    public var folder: String        // where it goes, inside the root
    public var stem: String          // its new name, without the ending
    public var final = ""            // the name after clashes are settled
    public var on = true
    public var copyOf: String? = nil // the file it is an exact copy of
    public var near: String? = nil   // it has the folder of this picture, which looks almost the same
    public var byHand = false        // you chose the folder, or changed the name of a file that was ready
    public var named = false         // you gave a waiting file a name: it keeps the name and still waits for a folder
    public var barred = false        // its folder is private, so it waits for another one
    public var still = false         // already right where it is
    public var id: String { card.path }
    public init(card: Card, plan: Suggestion, folder: String, stem: String) { self.card = card; self.plan = plan; self.folder = folder; self.stem = stem }
    public var top: String { String(folder.split(separator: "/").first ?? "") }
    public var renamed: Bool { final != card.name }
    public var waits: Bool { barred || !plan.sure && !byHand && copyOf == nil }
    /// Your name for it. A name says nothing about the folder, so a file that waits still waits.
    public mutating func rename(_ s: String) { stem = s; if waits { named = true } else { byHand = true; on = true } }
}

/// Puts the list together. Files you left out, and files a rule leaves alone, are not on it.
public func makeTray(_ cards: [Card], ctx: Context, copies sets: [CopySet] = [], alike: [[String]] = [], leaveOut: Set<String> = [], before: [TrayItem] = [], decide: ((Card) -> Suggestion)? = nil) -> [TrayItem] {
    let hand = Dictionary(before.filter { $0.byHand || $0.named } // only what you changed yourself: a file that was off because it was unclear may be clear now
        .map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    var extra: [String: String] = [:]; for s in sets { for e in s.extra { extra[e.path] = s.keep.name } }
    var out: [TrayItem] = cards.compactMap { c in
        if leaveOut.contains(c.path) { return nil }
        let s = decide?(c) ?? c.suggest(ctx); if s.leave { return nil }
        var c = c; c.label(s)
        var it = TrayItem(card: c, plan: s, folder: s.folder, stem: s.stem)
        if let k = extra[c.path] { it.copyOf = k; it.folder = ctx.folderNames["Duplicates"] ?? "Duplicates"; it.stem = stemOf(c.name) } else if !s.sure { it.on = false }
        if let h = hand[c.path], !h.byHand { it.stem = h.stem; it.named = true } else if let h = hand[c.path] { it.folder = h.folder; it.stem = h.stem; it.byHand = true; it.on = h.on || h.barred }
        return it
    }
    keepTogether(&out, alike, ctx); return out
}
/// Final names for everything that is switched on. Call again after any change.
public func settle(_ items: [TrayItem], root: String, existing: [String], disk: Disk = Disk()) -> [TrayItem] {
    var out = items, taken: [String: [String]] = [:]
    var asked: [String: Bool] = [:] // each folder is looked at once, not once for each file
    for i in out.indices { let f = matchFolder(cleanFolder(out[i].folder), existing), no = asked[f] ?? (!f.isEmpty && disk.walls.coversReally(join(root, f))); asked[f] = no; out[i].folder = f; out[i].barred = no; if out[i].barred { out[i].on = false } }
    for f in Set(out.filter(\.on).map(\.folder)) { taken[f] = (try? disk.list(join(root, f))) ?? [] }
    let on = out.indices.filter { out[$0].on }
    // A file that stays in its folder does not clash with its own old name.
    let names = settleNames(on.map { NameWish(file: out[$0].card.name, folder: out[$0].folder, stem: out[$0].stem) }, taken: taken)
    for (k, i) in on.enumerated() { out[i].final = names[k].name; out[i].still = names[k].still }
    for i in out.indices where !out[i].on { let c = out[i].card.name; out[i].final = out[i].stem + String(c.dropFirst(stemOf(c).count)) }
    return out
}
/// A list that is open keeps its order: what is on it stays where it is, and what is new comes at the end.
public func keepPlaces(_ open: [String], _ now: [String]) -> [String] { let there = Set(open); return open + now.filter { !there.contains($0) } }
/// The steps for a run. Only what is switched on.
public func steps(_ items: [TrayItem], root: String) -> [Step] {
    items.filter { $0.on && !$0.still }.map { it in
        Step(from: it.card.path, to: join(join(root, it.folder), it.final), size: it.card.size, mtime: it.card.mtime, inode: it.card.inode, note: Note(kind: it.card.kind, sender: it.plan.sender, folder: it.folder, label: it.copyOf != nil ? "Copy" : it.plan.label, why: it.copyOf.map { ["The same file as \($0), byte for byte"] } ?? it.plan.why))
    }
}
/// Names only, each file in the folder where it already is: for "Rename with TidyFiles" in Finder.
public func renameTray(_ cards: [Card], ctx: Context) -> [TrayItem] {
    var c2 = ctx; c2.rename = .all; c2.rules = []
    return cards.map { c in var c = c; let s = c.suggest(c2); c.label(s); var it = TrayItem(card: c, plan: s, folder: "", stem: s.stem); it.on = s.renamed; return it }
}
