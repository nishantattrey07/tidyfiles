import Foundation
import SwiftUI
import TidyEngine
#if canImport(FoundationModels)
import FoundationModels
#endif

// Keeps the Spending page up to date: asks Apple's model once for each paper about money, and has everything counted away from the window.

/// Everything the page shows, sorted and added up beforehand: drawing only looks it up.
struct MoneyPage: Sendable {
    struct Month: Sendable { var lines: [MoneyLine] = []; var sum = 0.0 }
    var places: [MoneyPlace: [MoneyLine]] = [:]; var signs: [String] = []; var months: [String: [String: Month]] = [:]; var loose: [String: [MoneyLine]] = [:]
    init(_ b: MoneyBook = MoneyBook()) {
        places = Dictionary(grouping: b.lines, by: \.place); let s = places[.spent] ?? []; signs = spentSums(s).map(\.sign)
        for l in s { let c = l.amount?.sign ?? ""; if let k = l.month { months[c, default: [:]][k, default: Month()].lines.append(l) } else { loose[c, default: []].append(l) } }
        for (c, all) in months { for (k, x) in all { months[c]![k]!.sum = Self.sum(x.lines) } }
    }
    static func sum(_ l: [MoneyLine]) -> Double { (l.reduce(0) { $0 + ($1.amount?.value ?? 0) - $1.back } * 100).rounded() / 100 }
}
/// Counts, and keeps what it found for each paper until the paper or your answer changes.
private actor MoneyCounter {
    struct Key: Equatable { var size: Int64, mtime: Double, kind: String, date: String?, amount: Money?, sender: String?, read: Double, length: Int, says: MoneyMeaning?, fix: MoneyFix?, typed: Money?, owner: [String] }
    private var kept: [String: (Key, MoneyLine?)] = [:]
    func count(_ cards: [Card], says: [String: MoneyMeaning], fixes: [String: MoneyFix], typed: [String: Money], owner: [String]) -> (MoneyBook, MoneyPage) {
        var next: [String: (Key, MoneyLine?)] = [:], l: [MoneyLine] = []
        for c in cards {
            let k = Key(size: c.size, mtime: c.mtime, kind: c.kind, date: c.date, amount: c.amount, sender: c.sender, read: c.readAt, length: c.text.utf8.count, says: says[c.path], fix: fixes[c.path], typed: typed[c.path], owner: owner)
            var x: MoneyLine?; if let o = kept[c.path], o.0 == k { x = o.1; x?.card = c } else if k.fix != nil || mayBeMoney(c) { x = moneyLine(c, says: k.says, owner: owner, fix: k.fix, typed: k.typed) }
            next[c.path] = (k, x); if let x { l.append(x) }
        }
        kept = next; let b = MoneyBook(joinPayments(l)); return (b, MoneyPage(b))
    }
}

@MainActor @Observable final class MoneyModel {
    private struct Said: Codable { var asked: String; var says: MoneyMeaning? }
    private struct Kept: Codable { var said: [String: Said] = [:]; var fixes: [String: MoneyFix] = [:]; var typed: [String: Money] = [:]; var name: String? = nil }
    @ObservationIgnored private unowned let m: AppModel; @ObservationIgnored private let counter = MoneyCounter(); @ObservationIgnored private var kept: Kept
    @ObservationIgnored private var counting: Task<Void, Never>?; @ObservationIgnored private var asking: Task<Void, Never>?; @ObservationIgnored private var turn = 0
    private(set) var book = MoneyBook(); private(set) var page = MoneyPage(); private(set) var counted = false
    /// Papers that Apple's model has not seen yet. They are not put before you while it can still find out by itself.
    private(set) var unread: Set<String> = []
    /// Apple's model gives no answers at the moment. Unclear papers are put before you, and it is asked again later.
    private(set) var busy = false
    private(set) var name: String

    init(_ m: AppModel) { self.m = m; let k = m.store.load(Kept.self, "money.json") ?? Kept(); kept = k; name = k.name ?? NSFullUserName() }
    private func save() { m.store.save(kept, "money.json") }
    private var owner: [String] { let n = name.trimmingCharacters(in: .whitespaces); return n.count > 2 ? [n] : [] }
    private var question: String { "\(MONEY_ASK)|\(owner.first ?? "")" }
    private var canAsk: Bool { m.settings.appleModel && m.modelState == .ready && !Speed.on }
    /// The same file after a move or a new name; another one after it was changed.
    private func text(_ c: Card) -> String { "\(c.inode)-\(c.size)-\(Int(c.mtime))" }
    private func file(_ c: Card) -> String { "\(c.inode)-\(Int(c.birth))" }

    var asks: [MoneyLine] { lines(.check).filter { busy || !unread.contains($0.id) } }
    func lines(_ p: MoneyPlace) -> [MoneyLine] { page.places[p] ?? [] }
    func fix(_ c: Card) -> MoneyFix? { kept.fixes[file(c)] }

    // MARK: Your answers

    func say(_ f: MoneyFix?, _ c: Card, amount: Money? = nil) { kept.fixes[file(c)] = f; kept.typed[file(c)] = f == .paid ? amount : nil; save(); count(after: 0) }
    func setName(_ n: String) { let n = squash(n); guard n != name else { return }; name = n; kept.name = n; save(); count(after: 0) }
    func forget() { kept.said = [:]; save(); book = MoneyBook(); page = MoneyPage(); unread = []; count() }

    // MARK: Counting

    /// Many changes in a row are counted once. The priority is set here, or a count that the quiet asking below starts would be as slow as the asking.
    func count(after s: Double = 0.7) { turn += 1; let t = turn; counting?.cancel(); counting = Task(priority: .userInitiated) { try? await Task.sleep(for: .seconds(s)); if !Task.isCancelled { await countNow(t) } } }
    private func countNow(_ t: Int) async {
        let cards = m.cards, q = question; var says: [String: MoneyMeaning] = [:], fixes: [String: MoneyFix] = [:], typed: [String: Money] = [:], new = Set<String>()
        for c in cards { if let s = kept.said[text(c)], s.asked == q { says[c.path] = s.says } else { new.insert(c.path) }; if let f = kept.fixes[file(c)] { fixes[c.path] = f; typed[c.path] = kept.typed[file(c)] } }
        let (b, p) = await counter.count(cards, says: says, fixes: fixes, typed: typed, owner: owner); guard t == turn else { return }
        let changed = b.lines != book.lines; book = b; page = p; counted = true; if changed { m.answerAgain() }; unread = canAsk ? Set(b.lines.flatMap { [$0.card] + $0.with }.filter { new.contains($0.path) && fixes[$0.path] == nil }.map(\.path)) : []
        Task { await m.reminders.refresh() }
        if !unread.isEmpty, asking == nil { asking = Task(priority: .utility) { await ask(); asking = nil } }
    }
    /// One paper after the other, newest first. Reading, sorting and the second look come before it.
    private func ask() async {
        var since = 0, failed = 0
        while canAsk {
            if failed >= 3 { busy = true; try? await Task.sleep(for: .seconds(120)); failed = 0; continue }
            guard let c = book.lines.lazy.flatMap({ [$0.card] + $0.with }).first(where: { self.unread.contains($0.path) }) else { break }
            while ProcessInfo.processInfo.isLowPowerModeEnabled || [.serious, .critical].contains(ProcessInfo.processInfo.thermalState) || m.desks.values.contains(where: { $0.isReading || $0.looking || $0.phase == .sorting }) { try? await Task.sleep(for: .seconds(1)) }
            let q = question, a = await MoneyAsk.meaning(c, owner: owner); guard q == question else { continue }
            guard case .said(let s) = a else { failed += 1; try? await Task.sleep(for: .seconds(5)); continue } // busy now: asked again later
            failed = 0; busy = false; kept.said[text(c)] = Said(asked: q, says: s); unread.remove(c.path); since += 1
            if since % 8 == 0 { save(); count(after: 0) }; try? await Task.sleep(for: .milliseconds(150))
        }
        busy = false; if since > 0 { save(); count(after: 0) }
    }
}
/// Tells the model above that a file changed, without drawing the window again.
struct MoneyWatch: View { @Environment(AppModel.self) var m; var body: some View { Color.clear.frame(width: 0, height: 0).onChange(of: m.changes, initial: true) { m.money.count() }.onChange(of: m.indexing == nil) { m.money.count() }.onChange(of: m.settings.appleModel) { m.money.count() }.onChange(of: m.modelState) { m.money.count() }.accessibilityHidden(true) } }

private enum MoneyAsk {
    enum Reply { case said(MoneyMeaning?), later }
    /// One choice from a fixed list. No amount and no sum is ever asked for.
    static func meaning(_ c: Card, owner: [String]) async -> Reply {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { return .later }
        let p = moneyPrompt(c, owner: owner), list = DynamicGenerationSchema(name: "Answer", anyOf: MoneyMeaning.allCases.map(\.rawValue)), root = DynamicGenerationSchema(name: "Meaning", properties: [.init(name: "answer", schema: list)])
        do {
            let r = try await LanguageModelSession(instructions: p.instructions).respond(to: p.text, schema: GenerationSchema(root: root, dependencies: []), options: GenerationOptions(temperature: 0))
            return .said(MoneyMeaning(rawValue: try r.content.value(String.self, forProperty: "answer")))
        } catch let e as LanguageModelSession.GenerationError { switch e { case .rateLimited, .concurrentRequests, .assetsUnavailable: return .later; default: return await AppleModel.tooBusy() ? .later : .said(nil) } } catch { return await AppleModel.tooBusy() ? .later : .said(nil) } // no answer is an answer too, or it would be asked for ever
        #else
        return .later
        #endif
    }
}
