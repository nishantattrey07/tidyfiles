import SwiftUI
import TidyEngine

struct RulesPage: View {
    @Environment(AppModel.self) var m; @State private var text = ""; @State private var changing: String?; @FocusState private var typing: Bool
    @State private var read: Result<RuleReading, RuleError>?; @State private var fits: Fits?; @State private var open = false
    enum Cursor { case there, away }
    /// The files that a sentence fits, counted away from the window.
    private struct Fits { var when: Rule.When; var files: [TrayItem] }
    private struct Ask: Equatable { var when: Rule.When?; var changes: Int; var number: Int }
    private var reading: RuleReading? { try? read?.get() }
    private var found: [TrayItem]? { fits.flatMap { $0.when == reading?.rule.when ? $0.files : nil } }
    /// A guess is only saved when a file shows that it is right.
    private var ready: Bool { guard let r = reading else { return false }; return r.guess == nil || found?.isEmpty == false }
    var body: some View {
        Scroll {
            VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Rules in ", false), ("plain words", true)]); Text("A rule comes before everything else. The first one that fits a file wins.").type(13).foregroundStyle(Tint.soft) }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) { TextField("bank statements go to Finance by year", text: $text, axis: .vertical).lineLimit(1...4).textFieldStyle(.plain).type(15).focused($typing).onSubmit(add); if changing != nil { Button("Cancel") { changing = nil; text = "" }.buttonStyle(QuietButton()) }; Button(changing == nil ? "Add Rule" : "Save Rule", action: add).buttonStyle(MainButton()).disabled(!ready) }
                switch read {
                case .success(let r): understood(r)
                case .failure(let e): line("questionmark.circle.fill", Tint.gold) { (e.part == nil ? Text(LocalizedStringKey(e.say)) : Text(verbatim: e.say)).type(12.5).foregroundStyle(Tint.ink) }
                case nil: Flow(spacing: 7) { ForEach(["bank statements go to Finance by year", "receipts from Swiggy go to Food by month", "leave .psd files alone", "anything that mentions “rent” goes to Home"], id: \.self) { s in Button { text = s; typing = true } label: { Text(verbatim: s).type(12).foregroundStyle(Tint.soft).padding(.horizontal, 10).frame(height: 25).background(Capsule().fill(Tint.well)) }.buttonStyle(.plain) } }
                }
            }.padding(18).panel(16)
            ForEach(m.offers) { OfferCard(offer: $0) }
            if m.settings.rules.isEmpty { Text("No rules yet. Move files of one kind or sender to the same folder twice, and I ask whether to do it always.").type(12.5).foregroundStyle(Tint.soft) }
            VStack(spacing: 8) { ForEach(m.settings.rules) { r in RuleRow(rule: r) { text = r.text; changing = r.id; typing = true } removed: { if changing == r.id { changing = nil; text = "" } } } }
            if !m.settings.memory.sender.isEmpty || !m.settings.memory.kind.isEmpty { VStack(alignment: .leading, spacing: 8) { HStack { Text("What I learned from you").type(12, .semibold).foregroundStyle(Tint.faint); Spacer(); Button("Forget All of It") { let o = m.settings.memory; m.settings.memory = Memory(); m.settings.memory.offered = o.offered; m.settings.memory.later = o.later; m.offers = [] }.buttonStyle(LinkButton(tint: Tint.soft)) }; ForEach((m.settings.memory.sender.map { ($0.key.capitalizedFirst, $0.value) } + m.settings.memory.kind.map { ((KINDS[$0.key]?.plural ?? $0.key).capitalizedFirst, $0.value) }).sorted { $0.0 < $1.0 }, id: \.0) { k, v in HStack { Text(verbatim: k).type(12.5, .medium).foregroundStyle(Tint.ink); Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(Tint.faint); FolderPill(folder: v.folder); Text(v.n == 1 ? "seen once" : "seen \(v.n) times").type(11.5).foregroundStyle(Tint.faint); Spacer() } } }.padding(16).panel(16) }
        }
        .onChange(of: text) { open = false; let t = text.trimmingCharacters(in: .whitespaces); if t.count < 5 { read = nil } else { do { read = .success(try readRule(t)) } catch { read = (error as? RuleError).map { .failure($0) } } } }
        .task(id: Ask(when: reading?.rule.when, changes: m.changes, number: m.number)) {
            guard let w = reading?.rule.when else { fits = nil; return }; try? await Task.sleep(for: .milliseconds(120)); if Task.isCancelled { return }
            let l = m.desks.values.flatMap(\.items), f = await Task.detached(priority: .userInitiated) { l.filter { TidyEngine.fits(w, $0) } }.value; if !Task.isCancelled { fits = Fits(when: w, files: f) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .init("TidyRule"))) { n in if let t = n.object as? String { text = t } else if let c = n.object as? RulesPage.Cursor { typing = c == .there } else if let o = n.object as? Bool { open = o } else { add() } } // for the pictures
    }
    private func line<C: View>(_ icon: String, _ tint: Color, @ViewBuilder _ c: () -> C) -> some View { HStack(alignment: .firstTextBaseline, spacing: 7) { Image(systemName: icon).foregroundStyle(tint); c().fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) } }
    @ViewBuilder private func understood(_ r: RuleReading) -> some View {
        if let g = r.guess, found?.isEmpty == true {
            line("questionmark.circle.fill", Tint.gold) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("I can only guess what “\(g)” means, and no file fits. Did you mean this?").type(12.5).foregroundStyle(Tint.ink)
                    if let c = r.clear { Text(verbatim: c).type(12.5, .medium).foregroundStyle(Tint.soft); Button("Yes, Write It This Way") { text = c; typing = true }.buttonStyle(QuietButton(tint: Tint.green)) }
                }
            }
        } else {
            line("checkmark.circle.fill", Tint.green) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("I read this as: \(explain(r.rule))").type(12.5).foregroundStyle(Tint.ink)
                    if let g = r.guess { Text("“\(g)” is my guess. Look at the files before you add it.").type(12).foregroundStyle(Tint.soft) }
                    if let f = found {
                        if f.isEmpty { Text("Fits no files now. You can still add it. It will work for files that come later.").type(12).foregroundStyle(Tint.soft) }
                        else { Button { open.toggle() } label: { HStack(spacing: 5) { Text("Fits \(files(f.count)) now"); Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .semibold)) } }.buttonStyle(LinkButton()).say(open ? String(localized: "Hide the files") : String(localized: "Show the files")) }
                    }
                }
            }
            if open, let f = found, !f.isEmpty { list(f) }
        }
    }
    /// The files, and where each one goes now, before the rule.
    private func list(_ f: [TrayItem]) -> some View {
        ScrollView { LazyVStack(spacing: 2) { ForEach(Array(f.enumerated()), id: \.element.id) { n, i in
            Button { m.viewer = ViewerState(cards: f.map(\.card), at: n) } label: { HStack(spacing: 9) { Thumb(card: i.card, size: 26); Text(verbatim: i.card.name).type(12.5, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Spacer(minLength: 8); if i.waits { Text("to check").type(11.5).foregroundStyle(Tint.faint) } else { FolderPill(folder: i.folder) } }.padding(.horizontal, 8).padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(.plain)
        } } }.frame(height: min(CGFloat(f.count) * 36, 216)).padding(6).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Tint.well))
    }
    private func add() {
        guard ready, var r = reading?.rule else { return }
        if let i = m.settings.rules.firstIndex(where: { $0.id == changing }) { r.id = m.settings.rules[i].id; r.on = m.settings.rules[i].on; m.settings.rules[i] = r } else { m.settings.rules.append(r) }; text = ""; changing = nil
    }
}
private struct RuleRow: View {
    @Environment(AppModel.self) var m; var rule: Rule; var change: () -> Void; var removed: () -> Void
    private func edit(_ f: (inout Rule) -> Void) { if let i = m.settings.rules.firstIndex(where: { $0.id == rule.id }) { f(&m.settings.rules[i]) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                Toggle(isOn: Binding(get: { rule.on }, set: { v in edit { $0.on = v } })) { Text(verbatim: rule.text) }.toggleStyle(.switch).controlSize(.mini).labelsHidden()
                VStack(alignment: .leading, spacing: 2) { Text(verbatim: rule.text).type(13.5, .medium).foregroundStyle(rule.on ? Tint.ink : Tint.faint); Text(verbatim: explain(rule)).type(11.5).foregroundStyle(Tint.soft) }; Spacer()
                if m.settings.rules.first?.id != rule.id { Button { if let i = m.settings.rules.firstIndex(where: { $0.id == rule.id }), i > 0 { m.settings.rules.swapAt(i, i - 1) } } label: { Image(systemName: "arrow.up") }.buttonStyle(RoundButton()).say(String(localized: "Use this one earlier")) }
                Button(action: change) { Image(systemName: "pencil") }.buttonStyle(RoundButton()).say(String(localized: "Change this rule"))
                Button { removed(); m.settings.rules.removeAll { $0.id == rule.id } } label: { Image(systemName: "xmark") }.buttonStyle(RoundButton()).say(String(localized: "Remove this rule"))
            }
            if let n = m.olderRules[rule.id] {
                HStack(alignment: .firstTextBaseline, spacing: 7) { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Tint.gold); Text(verbatim: n).type(12).foregroundStyle(Tint.ink).fixedSize(horizontal: false, vertical: true) }
                HStack { Button("Write It Again", action: change).buttonStyle(QuietButton(tint: Tint.green)); Button("Keep It Like This") { edit { $0.reader = RULE_READER } }.buttonStyle(QuietButton()) }
            }
        }.padding(13).panel(14)
    }
}
