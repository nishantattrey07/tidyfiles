import Foundation

// One question for several files that wait. They are put together only by something that has a name: the website they came from, or their type.
// After an answer, the app may ask whether to do it always. Only a rule decides; nothing here moves a file.

public struct GroupQuestion: Identifiable, Hashable, Sendable, Codable {
    public var site: String? = nil; public var kind: String? = nil
    public var files: [String]     // paths
    public var folders: [String]   // the folders to offer first
    public var id: String { site.map { "w:\($0)" } ?? "k:\(kind ?? "")" }
    public init(site: String? = nil, kind: String? = nil, files: [String], folders: [String]) { self.site = site; self.kind = kind; self.files = files; self.folders = folders }
}

/// A waiting file whose type is worth naming. A weaker guess would make the question sound wrong.
private func namedKind(_ i: TrayItem) -> String? { i.plan.conf >= 0.5 && i.plan.kind != "note" && KINDS[i.plan.kind] != nil ? i.plan.kind : nil }
private func website(_ c: Card) -> String? { c.site.flatMap { isWebsite($0) ? $0 : nil } }

/// The website first, because it is a fact and the type is a guess. Then the type, for the files that are left. A file is in one question at most.
public func groupQuestions(_ items: [TrayItem]) -> [GroupQuestion] {
    var out: [GroupQuestion] = [], left = items.filter { $0.waits && !$0.barred }
    func take(_ key: (TrayItem) -> String?, _ make: (String, [TrayItem]) -> GroupQuestion) {
        var by: [String: [TrayItem]] = [:]; for i in left { if let k = key(i) { by[k, default: []].append(i) } }
        let found = by.filter { $0.value.count > 1 }.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }
        for (k, l) in found { out.append(make(k, l)) }
        let used = Set(found.flatMap { $0.value.map(\.id) }); left.removeAll { used.contains($0.id) }
    }
    take({ website($0.card) }) { k, l in GroupQuestion(site: k, files: l.map(\.id), folders: likely(l, near: items.filter { !$0.waits && $0.card.site == k })) }
    take(namedKind) { k, l in GroupQuestion(kind: k, files: l.map(\.id), folders: likely(l, near: items.filter { !$0.waits && $0.plan.kind == k })) }
    return out
}
/// Three folders: what was guessed for these files, and where files like them go already.
private func likely(_ l: [TrayItem], near: [TrayItem]) -> [String] {
    var n: [String: Int] = [:]; for i in l { n[i.top, default: 0] += 2 }; for i in near.prefix(200) { n[i.top, default: 0] += 1 }
    var out = n.filter { !$0.key.isEmpty && $0.key != "Duplicates" && $0.key != HOLDING }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    for f in ["Documents", "Work", "Study"] where !out.contains(f) { out.append(f) }
    return Array(out.prefix(3))
}

/// The question after an answer, or nil when the files share nothing clear, when it would change nothing, or when it was answered not long ago.
/// `all` is the list after the answer. `filed` are files that lie in folders already.
public func alwaysOffer(_ q: GroupQuestion, ticked: Set<String>, folder: String, all: [TrayItem], filed: [Card] = [], memory: Memory, folderNames: [String: String] = [:], now: Double = Date().timeIntervalSince1970) -> RuleOffer? {
    let mine = all.filter { ticked.contains($0.id) }
    guard mine.count > 1, ticked.isSuperset(of: q.files) else { return nil } // a file that did not belong shows that what they share does not decide
    let kinds = Set(mine.map(namedKind)), one = kinds.count == 1 ? kinds.first! : nil
    if let k = one, let home = KINDS[k]?.folder, (folderNames[home] ?? home) == folder { return nil } // files of this type go there anyway
    let subject: String, id: String
    if let s = q.site, let k = one, let K = KINDS[k] { subject = "\(K.plural) from \(s)"; id = "w:\(s):\(k)" }
    else if let s = q.site { subject = "files from \(s)"; id = "w:\(s)" }
    else if let k = q.kind, let K = KINDS[k] { subject = K.plural; id = "k:\(k)" } else { return nil }
    guard !memory.rests(id, now), let o = RuleOffer(id: id, subject: subject, folder: folder, say: "\(mine.count) files are ready for \(folder).") else { return nil }
    // Many different files come from one website. When some of them clearly go elsewhere, the website does not decide the folder.
    if q.site != nil {
        let w = o.rule.when
        if all.contains(where: { !$0.waits && !$0.byHand && $0.copyOf == nil && $0.folder != folder && fits(w, $0) }) { return nil }
        if filed.contains(where: { $0.site == q.site && !$0.folder.isEmpty && $0.folder != folder && (w.kinds?.contains($0.kind) ?? true) }) { return nil }
    }
    return o
}
public func fits(_ w: Rule.When, _ i: TrayItem) -> Bool { matches(w, kind: i.plan.kind, ext: i.card.ext, name: i.card.name, text: i.card.text, sender: i.plan.sender ?? "", site: i.card.site, locked: i.card.locked) }
/// How many other files on the list a new rule would send to another folder.
public func changedBy(_ r: Rule, _ all: [TrayItem]) -> Int { all.filter { !$0.waits && !$0.byHand && $0.copyOf == nil && $0.folder != r.then.folder && fits(r.when, $0) }.count }

/// Puts a rule that you said yes to among the others. The first that fits wins, so one about a website or a sender stands before one about a type.
public func adding(_ r: Rule, to l: [Rule]) -> [Rule] {
    var l = l; if let i = l.firstIndex(where: { $0.when == r.when }) { l[i] = r; return l }
    if r.when.sender != nil { l.insert(r, at: 0) } else { l.append(r) }; return l
}
