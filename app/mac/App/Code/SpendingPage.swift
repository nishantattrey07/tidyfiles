import SwiftUI
import TidyEngine

/// Where the money went: a month, the year around it, who was paid, what is still to pay, and what is not clear.
struct SpendingPage: View {
    @Environment(AppModel.self) var m; @State private var month: String?; @State private var sign: String?; @State private var allAsks = false; @State private var allBills = false; @State private var allPapers = false; @State private var others = false; @State private var naming = false; @State private var width: CGFloat = 900

    private var money: MoneyModel { m.money }
    private struct Shop: Identifiable { var id: String; var name: String; var sum: Double; var lines: [MoneyLine] }

    var body: some View {
        let spent = money.lines(.spent), signs = money.page.signs, cur = sign.flatMap { signs.contains($0) ? $0 : nil } ?? signs.first ?? "", mine = money.page.months[cur] ?? [:]
        let by = mine.mapValues(\.sum), now = isoLocal(Date()).head(7), latest = by.keys.filter { $0 <= now }.max() ?? by.keys.max() ?? now, at = month ?? latest, here = mine[at]?.lines ?? []
        let asks = money.asks, bills = money.lines(.toPay), back = money.lines(.cameBack).filter { $0.month == at }, not = money.lines(.notCounted), loose = money.page.loose[cur] ?? []
        Scroll {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Where your money ", false), ("went", true)]); Text("Added up from the papers in your folders. Cash without a receipt is not in it. Nothing is moved.").type(13).foregroundStyle(Tint.soft) }
                Spacer(); if signs.count > 1 { Picker("Currency", selection: Binding(get: { cur }, set: { sign = $0 })) { ForEach(signs, id: \.self) { Text(verbatim: $0.trimmingCharacters(in: .whitespaces)).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize() }
                if !spent.isEmpty { Button("Save as a Table…") { export(spent) }.buttonStyle(QuietButton(tint: Tint.green)) }
            }
            if money.busy { Text("Apple’s model gives no answers right now. I ask again later. Until then you can check the unclear papers yourself.").type(12.5).foregroundStyle(Tint.soft) } else if !money.unread.isEmpty || !money.counted || m.indexing != nil { HStack(spacing: 8) { ProgressView().controlSize(.small); Text(money.unread.isEmpty ? "Looking through your papers…" : money.unread.count == 1 ? "Reading 1 more paper on this Mac. The numbers can still change." : "Reading \(money.unread.count) more papers on this Mac. The numbers can still change.").type(12.5).foregroundStyle(Tint.soft) }.accessibilityElement(children: .combine) }
            if money.counted, spent.isEmpty, bills.isEmpty, asks.isEmpty, not.isEmpty { Empty(title: "No payments found yet", text: "Receipts, bills and payment pictures in your folders are added up here.") } else if money.counted {
                top(at, by, cur, latest)
                if !asks.isEmpty { section("Please check", asks.count, "Not counted until you say what it is.") { rows(asks, allAsks) { ask($0) }; more(asks.count, $allAsks) } }
                let pair = width >= 760 ? AnyLayout(HStackLayout(alignment: .top, spacing: 18)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
                if !here.isEmpty || !bills.isEmpty { pair { if !here.isEmpty { shops(here, cur) }; if !bills.isEmpty { section("To pay", bills.count, "I found no payment for these.") { rows(bills, allBills) { bill($0) }; more(bills.count, $allBills) } } } }
                if !here.isEmpty { section("Paid in \(monthName(at))", here.count) { rows(here, allPapers) { paid($0) }; more(here.count, $allPapers) } }
                if !loose.isEmpty { section("Paid, without a date", loose.count, "Not in any month.") { rows(loose, true) { paid($0) } } }
                if !back.isEmpty { section("Money that came back", back.count) { rows(back, true) { l in line(l) { EmptyView() } } } }
                if !not.isEmpty { VStack(alignment: .leading, spacing: 10) { Button { withAnimation(.snappy) { others.toggle() } } label: { Label(others ? "Hide what is not counted" : not.count == 1 ? "Show 1 paper that is not counted, and why" : "Show \(not.count) papers that are not counted, and why", systemImage: others ? "chevron.down" : "chevron.right") }.buttonStyle(LinkButton()); if others { VStack(spacing: 0) { rows(not, true) { skipped($0) } }.padding(8).panel() } } }
            }
            HStack(spacing: 8) { Text(money.name.isEmpty ? "I don’t know your name, so I can’t tell invoices you sent from those you got." : "I take it that you are \(money.name). It tells me who paid whom.").type(12).foregroundStyle(Tint.faint); Button("Change…") { naming = true }.buttonStyle(LinkButton()).popover(isPresented: $naming, arrowEdge: .bottom) { NameField(name: money.name) { money.setName($0); naming = false } } }
        }.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
    private func sum(_ l: [MoneyLine]) -> Double { MoneyPage.sum(l) }

    // MARK: The month and the year around it

    private func step(_ ym: String, _ n: Int) -> String { let y = Int(ym.head(4)) ?? 2026, k = y * 12 + (Int(ym.suffix(2)) ?? 1) - 1 + n; return String(format: "%04d-%02d", k / 12, k % 12 + 1) }
    private func top(_ at: String, _ by: [String: Double], _ cur: String, _ latest: String) -> some View {
        let now = isoLocal(Date()).head(7), last = max(now, latest), first = by.keys.min() ?? last, end = at < step(last, -11) ? step(at, 11) : last, year = (0..<12).map { step(end, $0 - 11) }, most = max(year.map { by[$0] ?? 0 }.max() ?? 0, 1), total = by[at] ?? 0, before = by[step(at, -1)], small = width < 760
        let lay = small ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 34))
        return lay {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Button { month = step(at, -1) } label: { Image(systemName: "chevron.left") }.buttonStyle(RoundButton()).disabled(at <= first).opacity(at <= first ? 0.35 : 1).say(String(localized: "The month before"))
                    Text(verbatim: monthName(at)).type(14, .semibold).foregroundStyle(Tint.ink).frame(minWidth: 116)
                    Button { month = step(at, 1) } label: { Image(systemName: "chevron.right") }.buttonStyle(RoundButton()).disabled(at >= last).opacity(at >= last ? 0.35 : 1).say(String(localized: "The month after"))
                }
                Text(verbatim: formatMoney(cur, total)).type(40, .medium, .serif).foregroundStyle(Tint.ink).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                Text(change(total, before, step(at, -1), cur, at == now)).type(12.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true)
            }.frame(width: small ? nil : 250, alignment: .leading)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(year, id: \.self) { ym in let v = by[ym] ?? 0, on = ym == at
                    Button { withAnimation(.snappy) { month = ym } } label: {
                        VStack(spacing: 6) { UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5).fill(on ? Tint.green : Tint.green.opacity(v > 0 ? 0.32 : 0.12)).frame(height: max(3, 116 * v / most)); Text(verbatim: String(monthName(ym).prefix(3))).type(10.5, on ? .semibold : .regular).foregroundStyle(on ? Tint.ink : Tint.faint).lineLimit(1) }.frame(maxWidth: .infinity, minHeight: 140, alignment: .bottom).contentShape(Rectangle())
                    }.buttonStyle(.plain).say("\(monthName(ym)): \(formatMoney(cur, v))").accessibilityAddTraits(on ? .isSelected : [])
                }
            }.frame(maxWidth: .infinity)
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading).panel(16)
    }
    private func change(_ t: Double, _ b: Double?, _ ym: String, _ cur: String, _ running: Bool) -> String {
        let n = String(monthName(ym).split(separator: " ").first ?? ""); guard let b, b > 0 else { return String(localized: "Nothing to compare with in \(n)") }; let d = ((t - b) * 100).rounded() / 100
        if d == 0 { return String(localized: "The same as in \(n)") }; let s = d > 0 ? String(localized: "\(formatMoney(cur, d)) more than in \(n)") : String(localized: "\(formatMoney(cur, -d)) less than in \(n)"); return running ? s + String(localized: ", and the month is not over") : s
    }

    // MARK: Who was paid

    private func shops(_ l: [MoneyLine], _ cur: String) -> some View {
        let g = Dictionary(grouping: l) { $0.who.map(shopKey) ?? "" }.map { k, x in Shop(id: k, name: k.isEmpty ? String(localized: "No name on the paper") : x.compactMap(\.who).min { ($0.count, $0) < ($1.count, $1) } ?? k, sum: sum(x), lines: x) }.sorted { ($0.sum, $1.name) > ($1.sum, $0.name) }, most = max(g.first?.sum ?? 1, 1)
        return section("Who you paid", g.count) {
            ForEach(g.prefix(6)) { s in Button { let c = s.lines.map(\.card); m.viewer = ViewerState(cards: c, at: 0) } label: {
                VStack(alignment: .leading, spacing: 5) { HStack { Text(verbatim: s.name).type(13, .medium).foregroundStyle(Tint.ink).lineLimit(1); if s.lines.count > 1 { Text(verbatim: "×\(s.lines.count)").type(11.5).foregroundStyle(Tint.faint) }; Spacer(); Text(verbatim: formatMoney(cur, s.sum)).type(13, .semibold).monospacedDigit().foregroundStyle(Tint.ink) }
                    GeometryReader { r in Capsule().fill(Tint.green.opacity(0.55)).frame(width: max(4, r.size.width * max(0, s.sum) / most)) }.frame(height: 5) }.padding(.horizontal, 10).padding(.vertical, 8).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton) }
            if g.count > 6 { Text("and \(g.count - 6) more").type(12).foregroundStyle(Tint.faint).padding(.horizontal, 10).padding(.vertical, 6) }
        }
    }

    // MARK: Lists of papers

    private func section<C: View>(_ t: LocalizedStringKey, _ n: Int, _ why: LocalizedStringKey? = nil, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text(t).type(19, .medium, .serif).foregroundStyle(Tint.ink).accessibilityAddTraits(.isHeader); Text(n.formatted()).type(12).foregroundStyle(Tint.faint); if let why { Text(why).type(12).foregroundStyle(Tint.soft).lineLimit(1) } }
            VStack(alignment: .leading, spacing: 0) { c() }.padding(8).frame(maxWidth: .infinity, alignment: .leading).panel()
        }.frame(maxWidth: .infinity, alignment: .topLeading)
    }
    @ViewBuilder private func rows<R: View>(_ l: [MoneyLine], _ all: Bool, @ViewBuilder _ row: @escaping (MoneyLine) -> R) -> some View { let s = all ? l : Array(l.prefix(5)); if s.count > 40 { LazyVStack(spacing: 0) { ForEach(s) { row($0) } } } else { VStack(spacing: 0) { ForEach(s) { row($0) } } } } // a long list is drawn as you scroll
    @ViewBuilder private func more(_ n: Int, _ all: Binding<Bool>) -> some View { if n > 5 { Button(all.wrappedValue ? "Show Fewer" : "Show All \(n)") { withAnimation(.snappy) { all.wrappedValue.toggle() } }.buttonStyle(LinkButton()).padding(.horizontal, 10).padding(.vertical, 8) } }
    private func line<B: View>(_ l: MoneyLine, below: Bool = false, @ViewBuilder _ buttons: () -> B) -> some View {
        let lay = below ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return lay {
            Button { m.viewer = ViewerState(cards: [l.card] + l.with, at: 0) } label: {
                HStack(spacing: 11) { Thumb(card: l.card, size: 32)
                    VStack(alignment: .leading, spacing: 2) { Text(verbatim: l.who ?? l.card.name).type(13, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Dots(items: [l.day.map(niceDate) ?? "", l.with.isEmpty ? "" : String(localized: "\(l.with.count + 1) papers, counted once"), l.back > 0 ? String(localized: "\(formatMoney(l.amount?.sign ?? "", l.back)) came back") : "", l.place == .toPay && m.reminders.due[l.id] != nil ? String(localized: "Due \(niceDate(m.reminders.due[l.id]!))") : l.place == .spent && money.fix(l.card) == nil ? "" : NSLocalizedString(l.why, comment: "")]).lineLimit(1) }
                    Spacer(minLength: 8); Text(verbatim: l.amount?.text ?? "").type(13, .semibold).monospacedDigit().foregroundStyle(l.place == .notCounted ? Tint.faint : Tint.ink) }.contentShape(Rectangle())
            }.buttonStyle(.plain).help(l.card.name)
            HStack(spacing: 6) { buttons() }.padding(.leading, below ? 43 : 0)
        }.padding(.horizontal, 10).padding(.vertical, 7).contextMenu { FileMenu(card: l.card) { m.viewer = ViewerState(cards: [l.card] + l.with, at: 0) } }
    }
    private func ask(_ l: MoneyLine) -> some View { line(l, below: width < 860) { PaidButton(line: l); Button("I Sent This") { money.say(.sent, l.card) }.buttonStyle(QuietButton()); Button("Don’t Count This") { money.say(.skip, l.card) }.buttonStyle(QuietButton()) } }
    private func bill(_ l: MoneyLine) -> some View { line(l) { PaidButton(line: l); MoreButton(card: l.card) } }
    private func paid(_ l: MoneyLine) -> some View { line(l) { if money.fix(l.card) != nil { takeBack(l) } else { MoreButton(card: l.card) } } }
    private func skipped(_ l: MoneyLine) -> some View { line(l) { if money.fix(l.card) != nil { takeBack(l) } else if l.why != "A statement repeats other payments" { PaidButton(line: l) } } }
    private func takeBack(_ l: MoneyLine) -> some View { Button("Take Back") { money.say(nil, l.card) }.buttonStyle(LinkButton()).help("Forget what you said about this paper") }

    private func export(_ l: [MoneyLine]) {
        let p = NSSavePanel(); p.nameFieldStringValue = "Spending.csv"; p.allowedContentTypes = [.commaSeparatedText]; p.message = String(localized: "A table of every payment that was counted. Numbers and Excel can open it."); guard p.runModal() == .OK, let u = p.url else { return }
        do { try Data(spendingCSV(l).utf8).write(to: u, options: .atomic); m.toast = Toast(text: String(localized: "Saved \(u.lastPathComponent)")); NSWorkspace.shared.activateFileViewerSelecting([u]) } catch { m.toast = Toast(text: String(localized: "The table was not saved"), detail: plainError(error), bad: true) }
    }
}
/// The two other answers. A plain button: a system menu in each row makes the page slow to draw.
private struct MoreButton: View {
    @Environment(AppModel.self) var m; var card: Card; @State private var open = false
    var body: some View {
        Button { open = true } label: { Image(systemName: "ellipsis").foregroundStyle(Tint.green).frame(width: 22, height: 22).contentShape(Rectangle()) }.buttonStyle(.plain).say(String(localized: "More")).popover(isPresented: $open, arrowEdge: .bottom) { VStack(alignment: .leading, spacing: 10) { Button("Don’t Count This") { open = false; m.money.say(.skip, card) }; Button("I Sent This") { open = false; m.money.say(.sent, card) } }.buttonStyle(LinkButton(tint: Tint.ink)).padding(14) }
    }
}
/// "I paid this". When no amount could be read, it asks for it.
struct PaidButton: View {
    @Environment(AppModel.self) var m; var line: MoneyLine; @State private var typing = false; @State private var text = ""
    private var sign: String { line.amount?.sign ?? spentSums(m.money.lines(.spent)).first?.sign ?? "" }
    private var value: Double? { let t = text.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces); return Double(t).flatMap { $0 > 0 && $0 < 1e9 ? $0 : nil } }
    var body: some View {
        Button("I Paid This") { if line.amount == nil { typing = true } else { m.money.say(.paid, line.card) } }.buttonStyle(QuietButton(tint: Tint.green)).popover(isPresented: $typing, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) { Text("How much did you pay?").type(13, .semibold); HStack { Text(verbatim: sign); TextField("Amount", text: $text).textFieldStyle(.roundedBorder).frame(width: 130).onSubmit(done); Button("Save", action: done).disabled(value == nil) } }.padding(16)
        }
    }
    private func done() { if let v = value { m.money.say(.paid, line.card, amount: Money(sign: sign, value: v)); typing = false } }
}
private struct NameField: View {
    @State var name: String; var done: (String) -> Void
    var body: some View { VStack(alignment: .leading, spacing: 10) { Text("Your name, as it stands on your papers").type(13, .semibold); HStack { TextField("Name", text: $name).textFieldStyle(.roundedBorder).frame(width: 200).onSubmit { done(name) }; Button("Save") { done(name) } }; Text("It stays on this Mac. Your papers are read once more.").type(11.5).foregroundStyle(Tint.soft) }.padding(16) }
}
