import SwiftUI
import TidyEngine
import UserNotifications

/// Finds the dates on your papers away from the window, and reads each paper once.
private actor DateReader {
    struct Key: Equatable { var size: Int64, mtime: Double, read: Double, kind: String, date: String?, length: Int }
    private var kept: [String: (Key, PaperDates, String?)] = [:]; private var rows: [DetailRow] = []
    /// The deadlines, and the table of details when something in it changed.
    func read(_ cards: [Card], _ book: MoneyBook) -> ([Deadline], ([DetailRow], [DetailKind])?) {
        var next: [String: (Key, PaperDates, String?)] = [:]
        for c in cards { let k = Key(size: c.size, mtime: c.mtime, read: c.readAt, kind: c.kind, date: c.date, length: c.text.utf8.count); if let o = kept[c.path], o.0 == k { next[c.path] = o } else { next[c.path] = (k, paperDates(c), paperNumber(c)) } }
        kept = next; let dates = next.mapValues(\.1), l = detailRows(cards, book: book, dates: dates, numbers: next.compactMapValues(\.2)), new = l != rows; rows = l
        let kinds = Dictionary(grouping: l, by: \.kind).map { k, x in let n = KINDS[k]?.plural ?? k; return DetailKind(kind: k, name: n.prefix(1).uppercased() + n.dropFirst(), count: x.count) }.sorted { ($1.count, $0.name) < ($0.count, $1.name) }
        return (deadlines(book, cards, dates), new ? (l, kinds) : nil)
    }
}

@MainActor @Observable final class RemindersModel {
    private struct Kept: Codable { var on = false; var done: Set<String> = []; var late: [String: Date] = [:] }
    @ObservationIgnored private unowned let m: AppModel; @ObservationIgnored private let reader = DateReader(); @ObservationIgnored private var kept: Kept; @ObservationIgnored private var turn = 0
    private(set) var all: [Deadline] = []; private(set) var due: [String: String] = [:]; private(set) var done: Set<String>; private(set) var on: Bool
    /// For the Details page: every paper with what is printed on it, and how many there are of each kind.
    private(set) var details: [DetailRow] = []; private(set) var detailKinds: [DetailKind] = []; private(set) var turnOfDetails = 0
    /// What macOS was asked to say, and when.
    private(set) var planned: [Notice] = []
    /// A test never touches the notifications of the installed app: both have the same name for macOS.
    private static let quiet = Shots.on || Speed.on || ProcessInfo.processInfo.environment["TIDYFILES_SUPPORT"] != nil

    init(_ m: AppModel) { self.m = m; let k = m.store.load(Kept.self, "reminders.json") ?? Kept(); kept = k; done = k.done; on = k.on }
    private func save() { kept.on = on; kept.done = done; m.store.save(kept, "reminders.json") }
    var soon: [Deadline] { comingUp(all, today: isoLocal(Date())) }

    func finish(_ d: Deadline, _ yes: Bool = true) { if yes { done.insert(d.id) } else { done.remove(d.id) }; save(); plan() }
    func turnOn(_ yes: Bool) {
        if !yes || Self.quiet { on = yes; save(); plan(); return }
        Task { let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false; on = ok; save(); plan(); if !ok { m.toast = Toast(text: String(localized: "macOS does not allow notifications from TidyFiles"), detail: String(localized: "You can allow them in System Settings, under Notifications."), bad: true) } }
    }
    /// After each count, and once an hour for a new day.
    func refresh() async {
        turn += 1; let t = turn, (l, table) = await reader.read(m.cards, m.money.book); if let table { details = table.0; detailKinds = table.1; turnOfDetails += 1 }; guard t == turn else { return }
        if l != all { all = l; due = Dictionary(l.filter { $0.sort == .pay }.map { ($0.card.path, $0.day) }, uniquingKeysWith: { a, _ in a }) }; plan()
    }
    /// Nothing is planned while papers are still being read: the receipt for a bill may come last.
    private func plan() {
        guard m.money.counted, m.indexing == nil, m.money.unread.isEmpty || m.money.busy else { return }
        var late = kept.late; planned = on ? notices(all.filter { !done.contains($0.id) }, now: Date(), late: &late) : []; if late != kept.late { kept.late = late; save() }
        guard !Self.quiet else { return }; let l = planned
        Task { let c = UNUserNotificationCenter.current(), want = Set(l.map(\.id)), old = await c.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(NOTICE_ID) && !want.contains($0) }; c.removePendingNotificationRequests(withIdentifiers: old)
            for n in l { let x = UNMutableNotificationContent(); x.title = n.title; x.body = n.body; x.sound = .default; x.userInfo = ["page": "today"]; try? await c.add(UNNotificationRequest(identifier: n.id, content: x, trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: n.at), repeats: false))) } }
    }
}

/// On the Today page: bills to pay and papers that run out.
struct ComingUp: View {
    @Environment(AppModel.self) var m; @State private var all = false; @State private var old = false
    var body: some View {
        let r = m.reminders, l = r.soon, open = l.filter { !r.done.contains($0.id) }, done = l.filter { r.done.contains($0.id) }
        VStack(alignment: .leading, spacing: 9) {
            Text("Coming up").type(12, .semibold).foregroundStyle(Tint.faint).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                if open.isEmpty { Text("No bills or expiry dates in the next weeks. I only see dates that are printed on your papers.").type(12.5).foregroundStyle(Tint.soft).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 8) }
                ForEach(all ? open : Array(open.prefix(5))) { row($0, false) }
                if open.count > 5 { Button(all ? "Show Fewer" : "Show All \(open.count)") { withAnimation(.snappy) { all.toggle() } }.buttonStyle(LinkButton()).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 6) }
                if !done.isEmpty { Button(old ? "Hide what is done" : "Show \(done.count) done") { withAnimation(.snappy) { old.toggle() } }.buttonStyle(LinkButton(tint: Tint.soft)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 6); if old { ForEach(done) { row($0, true) } } }
                Rectangle().fill(Tint.cardEdge).frame(height: 1).padding(.vertical, 6)
                HStack(spacing: 10) {
                    Image(systemName: r.on ? "bell.fill" : "bell").font(.system(size: 14, weight: .medium)).foregroundStyle(r.on ? Tint.gold : Tint.faint).frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) { Text("Remind me").type(13, .medium).foregroundStyle(Tint.ink); Text("Bills 3 days before and on the day, expiry dates 30 and 7 days before. At 10 in the morning.").type(11.5).foregroundStyle(Tint.soft) }; Spacer()
                    Toggle("Remind me", isOn: Binding(get: { r.on }, set: { r.turnOn($0) })).toggleStyle(.switch).controlSize(.small).labelsHidden()
                }.padding(.horizontal, 10).padding(.vertical, 4)
            }.padding(8).panel(16)
        }
    }
    private func when(_ d: Deadline) -> String {
        let n = Int((((dateOf(iso: d.day)?.timeIntervalSince1970 ?? 0) - (dateOf(iso: isoLocal(Date()))?.timeIntervalSince1970 ?? 0)) / 86400).rounded()), day = niceDate(d.day), e = d.sort == .expires
        if n < 0 { return e ? String(localized: "Ran out on \(day)") : String(localized: "Was due on \(day)") }; let t = n == 0 ? String(localized: "today") : n == 1 ? String(localized: "tomorrow") : String(localized: "in \(n) days, \(day)"); return e ? String(localized: "Runs out \(t)") : String(localized: "Due \(t)")
    }
    private func row(_ d: Deadline, _ done: Bool) -> some View {
        HStack(spacing: 10) {
            Button { m.viewer = ViewerState(cards: [d.card], at: 0) } label: {
                HStack(spacing: 11) { Thumb(card: d.card, size: 32); VStack(alignment: .leading, spacing: 2) { Text(verbatim: d.title).type(13, .medium).foregroundStyle(done ? Tint.faint : Tint.ink).lineLimit(1).truncationMode(.middle); Dots(items: [when(d), d.sort == .pay ? String(localized: "No payment seen") : d.sort == .card ? String(localized: "Card bill, I can’t see if it is paid") : ""]).lineLimit(1) }; Spacer(minLength: 8); Text(verbatim: d.amount?.text ?? "").type(13, .semibold).monospacedDigit().foregroundStyle(Tint.ink) }.contentShape(Rectangle())
            }.buttonStyle(.plain).help(d.card.name)
            if done { Button("Take Back") { m.reminders.finish(d, false) }.buttonStyle(LinkButton()) } else {
                if d.sort == .pay, let l = m.money.book.line(d.card.path) { PaidButton(line: l); Button("Don’t Remind Me") { m.reminders.finish(d) }.buttonStyle(QuietButton()) } else { Button("Done") { m.reminders.finish(d) }.buttonStyle(QuietButton(tint: Tint.green)) }
            }
        }.padding(.horizontal, 10).padding(.vertical, 7).contextMenu { FileMenu(card: d.card) { m.viewer = ViewerState(cards: [d.card], at: 0) } }
    }
}
