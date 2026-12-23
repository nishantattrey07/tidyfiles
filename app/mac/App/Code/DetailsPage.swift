import SwiftUI
import TidyEngine
import UniformTypeIdentifiers

/// The facts on your papers in one table: who, when, how much, the number, when it is due and when it runs out.
struct DetailsPage: View {
    /// A place in the table. After sorting, the places stay and only what stands in them changes: moving 1,500 rows one by one would stop the window.
    private struct Place: Identifiable { let id: Int; let row: DetailRow }
    private struct Ask: Hashable { var kind: String?; var words: String; var by: DetailColumn; var up: Bool; var turn: Int }
    @Environment(AppModel.self) var m; @State private var kind: String?; @State private var words = ""; @State private var by = DetailColumn.day; @State private var up = false; @State private var shown: [Place] = []; @State private var ready = false; @State private var width: CGFloat = 900; @FocusState private var typing: Bool

    private var ask: Ask { Ask(kind: kind, words: words, by: by, up: up, turn: m.reminders.turnOfDetails) }

    var body: some View {
        let all = m.reminders.details
        VStack(alignment: .leading, spacing: 18) {
            let row = width >= 760 ? AnyLayout(HStackLayout(alignment: .top, spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            row {
                VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Your papers, ", false), ("line by line", true)]); Text("What I read on each paper. A box stays empty when it is not printed, or not clear. Nothing is moved.").type(13).foregroundStyle(Tint.soft) }
                if width >= 760 { Spacer(minLength: 12) }
                HStack(spacing: 12) { HStack(spacing: 7) { Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(Tint.faint); TextField("Search the table", text: $words).textFieldStyle(.plain).type(12.5).focused($typing); if !words.isEmpty { Button { words = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Tint.faint) }.buttonStyle(.plain).say(String(localized: "Clear")) } }.padding(.horizontal, 12).frame(width: 190, height: 30).background(Capsule().fill(Tint.card)).overlay(Capsule().strokeBorder(Tint.cardEdge))
                Button("Export…") { export(shown.map(\.row)) }.buttonStyle(QuietButton(tint: Tint.green)).disabled(shown.isEmpty).help("Save the rows you see as a table for Numbers or Excel") }
            }
            if all.isEmpty { Empty(title: m.money.counted && m.indexing == nil ? "No papers yet" : "Reading your papers…", text: "Bills, receipts, policies and other papers from your folders show up here."); Spacer() } else {
                Flow(spacing: 7) { chip(nil, String(localized: "All"), all.count); ForEach(m.reminders.detailKinds, id: \.kind) { k in chip(k.kind, k.name, k.count) } }
                table.overlay { if ready, shown.isEmpty { Text("No paper here has that.").type(13).foregroundStyle(Tint.soft) } }
                Text(shown.count == 1 ? "1 paper. Click it to open it." : "\(shown.count) papers. Click one to open it, or a column title to sort by it.").type(12).foregroundStyle(Tint.faint)
            }
        }.padding(.horizontal, 36).padding(.top, 66).padding(.bottom, 20).frame(maxWidth: 1400, maxHeight: .infinity, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .leading).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .task(id: ask) { let a = ask, l = all; if ready, a.words != "" { try? await Task.sleep(for: .milliseconds(120)); if Task.isCancelled { return } }; let r = await Task.detached(priority: .userInitiated) { pickDetails(l, kind: a.kind, words: a.words, by: a.by, up: a.up).enumerated().map { Place(id: $0.offset, row: $0.element) } }.value; if !Task.isCancelled { shown = r; ready = true } }
        .onChange(of: m.reminders.turnOfDetails) { if let k = kind, !m.reminders.detailKinds.contains(where: { $0.kind == k }) { kind = nil } }
        .onReceive(NotificationCenter.default.publisher(for: .init("TidyDetails"))) { n in guard Shots.on else { return }; if let w = n.object as? String { if w.hasPrefix("kind:") { let k = String(w.dropFirst(5)); kind = k.isEmpty ? nil : k } else if w == "sort:amount" { by = .amount; up = false } else if w == "sort:due" { by = .due; up = true } else if w == "open" { open(1) } else { words = w } } }
    }
    private struct Column { var by: DetailColumn; var title: LocalizedStringKey; var part: CGFloat; var right = false }
    private static let columns: [Column] = [Column(by: .name, title: "Name", part: 0.205), Column(by: .type, title: "Type", part: 0.12), Column(by: .who, title: "From", part: 0.155), Column(by: .day, title: "Date", part: 0.1), Column(by: .amount, title: "Amount", part: 0.095, right: true), Column(by: .number, title: "Number", part: 0.115), Column(by: .due, title: "Due", part: 0.1), Column(by: .expires, title: "Runs out", part: 0.11)]
    /// Drawn as you scroll, and each row is one plain view: the table of the system needs a view for every box and is slow to scroll.
    private var table: some View {
        GeometryReader { g in let wide = max(g.size.width, 860), w = wide - 32
            ScrollView(.horizontal) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) { ForEach(Self.columns, id: \.by) { title($0, w) } }.padding(.horizontal, 16).frame(height: 38)
                    Rectangle().fill(Tint.cardEdge).frame(height: 1)
                    ScrollView { LazyVStack(spacing: 0) { ForEach(shown) { p in line(p, w) } }.padding(.vertical, 5) }.id("\(kind ?? "") \(by) \(up)") // a new order starts at the top
                }.frame(width: wide, height: g.size.height)
            }.scrollDisabled(g.size.width >= 860)
        }.panel(16).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func title(_ c: Column, _ w: CGFloat) -> some View {
        let on = by == c.by
        return Button { if on { up.toggle() } else { by = c.by; up = ![.day, .amount].contains(c.by) } } label: { HStack(spacing: 4) { if c.right { Spacer(minLength: 0) }; Text(c.title).type(11.5, .semibold).foregroundStyle(on ? Tint.ink : Tint.faint).lineLimit(1); if on { Image(systemName: up ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(Tint.green) }; if !c.right { Spacer(minLength: 0) } }.padding(.trailing, c.right ? 18 : 8).frame(width: w * c.part, height: 38).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityHint(Text("Sorts by this column")).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func line(_ p: Place, _ w: CGFloat) -> some View {
        let r = p.row, n = Self.columns.map { w * $0.part }
        return Button { open(p.id) } label: {
            HStack(spacing: 0) {
                HStack(spacing: 9) { Thumb(card: r.card, size: 24); Text(verbatim: r.name).type(12.5, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle) }.padding(.trailing, 10).frame(width: n[0], alignment: .leading)
                box(r.type, n[1]); box(r.who, n[2]); box(date(r.day), n[3]); Text(verbatim: r.amount?.text ?? "").type(12.5, .semibold).monospacedDigit().foregroundStyle(Tint.ink).lineLimit(1).minimumScaleFactor(0.8).padding(.trailing, 18).frame(width: n[4], alignment: .trailing); box(r.number, n[5]); box(date(r.due), n[6]); box(date(r.expires), n[7])
            }.padding(.horizontal, 16).frame(height: 36).contentShape(Rectangle())
        }.buttonStyle(RowButton()).help(r.name).contextMenu { FileMenu(card: r.card) { open(p.id) } }.accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
    private func box(_ s: String, _ w: CGFloat) -> some View { Text(verbatim: s).type(12.5).monospacedDigit().foregroundStyle(Tint.soft).lineLimit(1).truncationMode(.middle).padding(.trailing, 8).frame(width: w, alignment: .leading) }
    private func date(_ s: String) -> String { s.isEmpty ? "" : niceDate(s) }
    private func open(_ i: Int) { if i < shown.count { m.viewer = ViewerState(cards: shown.map(\.row.card), at: i) } }
    private func chip(_ k: String?, _ t: String, _ n: Int) -> some View {
        let on = kind == k
        return Button { kind = k } label: { HStack(spacing: 6) { Text(verbatim: t).type(12, .medium); Text(n.formatted()).type(11).foregroundStyle(on ? Tint.onGreen.opacity(0.8) : Tint.faint) }.foregroundStyle(on ? Tint.onGreen : Tint.ink).padding(.horizontal, 11).frame(height: 27).background(Capsule().fill(on ? Tint.green : Tint.card)).overlay(Capsule().strokeBorder(on ? .clear : Tint.cardEdge)) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func export(_ l: [DetailRow]) {
        let p = NSSavePanel(); p.nameFieldStringValue = "Papers.csv"; p.allowedContentTypes = [.commaSeparatedText]; p.message = String(localized: "The rows you see now. Numbers and Excel can open it."); guard p.runModal() == .OK, let u = p.url else { return }
        do { try Data(detailsCSV(l).utf8).write(to: u, options: .atomic); m.toast = Toast(text: String(localized: "Saved \(u.lastPathComponent)")); NSWorkspace.shared.activateFileViewerSelecting([u]) } catch { m.toast = Toast(text: String(localized: "The table was not saved"), detail: plainError(error), bad: true) }
    }
}
struct DetailKind: Hashable, Sendable { var kind: String; var name: String; var count: Int }
private struct RowButton: ButtonStyle { @State private var over = false; func makeBody(configuration c: Configuration) -> some View { c.label.background(over || c.isPressed ? Tint.well : .clear).onHover { over = $0 } } }
