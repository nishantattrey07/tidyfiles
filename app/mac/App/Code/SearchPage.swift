import SwiftUI
import TidyEngine

struct SearchPage: View {
    @Environment(AppModel.self) var m; @State private var at: String?; @FocusState private var focus: Bool
    var body: some View {
        Scroll {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) {
                    if m.query.isEmpty { Heading(parts: [("Find it by ", false), ("what’s in it", true)]) } else if m.order != nil { Heading(parts: [("Look first, ", false), ("then do it", true)]) } else if m.answer != nil { Heading(parts: [("An answer ", false), ("from your files", true)]) } else { Heading(parts: [("Files about ", false), ("\(m.query)", true)]) }
                    Text(m.query.isEmpty ? "Ask in your own words. A name, an amount, a place, or a question." : m.order != nil ? "You typed “\(m.query)”. This is what it would do." : m.answer != nil ? "You asked “\(m.query)”" : m.found.isEmpty ? "Nothing matches yet." : "Best match first. Double-click to open, space to look.").type(13).foregroundStyle(Tint.soft)
                }; Spacer(); if !m.query.isEmpty { Button("Search in Finder") { NSWorkspace.shared.showSearchResults(forQueryString: m.query) }.buttonStyle(QuietButton()) }
            }
            if let o = m.order { OrderCard(order: o) }
            if let a = m.answer { AnswerCard(answer: a) }
            if m.query.isEmpty { ideas } else if m.found.isEmpty, m.order == nil, m.answer == nil { Empty(title: "I found nothing about that", text: "Try one word less, or a word that stands on the paper itself. I only search the folders in the sidebar.") }
            if m.order == nil { LazyVStack(spacing: 9) { ForEach(m.found) { f in FoundRow(found: f, on: at == f.id).onTapGesture(count: 2) { NSWorkspace.shared.open(URL(fileURLWithPath: f.card.path)) }.simultaneousGesture(TapGesture().onEnded { at = f.id; focus = true }) } } }
            if let i = m.indexing { HStack(spacing: 9) { ProgressView().controlSize(.small); Text("Still reading your files: \(i.0) of \(i.1). Search gets better as this goes on.").type(12).foregroundStyle(Tint.soft) } }
        }.focusable().focusEffectDisabled().focused($focus)
        .onKeyPress(.downArrow) { move(1) }.onKeyPress(.upArrow) { move(-1) }.onKeyPress(.space) { if let i = m.found.firstIndex(where: { $0.id == at }) { m.viewer = ViewerState(cards: m.found.map(\.card), at: i, moment: m.found[i].moment?.at); return .handled }; return .ignored }.onKeyPress(.return) { if let at { NSWorkspace.shared.open(URL(fileURLWithPath: at)); return .handled }; return .ignored }
    }
    private func move(_ d: Int) -> KeyPress.Result { guard !m.found.isEmpty else { return .ignored }; let i = m.found.firstIndex { $0.id == at } ?? -1; at = m.found[max(0, min(m.found.count - 1, i + d))].id; return .handled }
    /// Made from your own files, so every one of them finds something.
    private var examples: [String] {
        let c = m.cards; var o: [String] = []; func n(_ k: String...) -> [Card] { c.filter { k.contains($0.kind) } }
        if let t = n("ticket").lazy.compactMap({ route($0.text)?.to }).first { o.append(String(localized: "flight to \(t)")) }; if let s = n("receipt", "bill", "invoice").lazy.compactMap(\.sender).first { o.append(String(localized: "How much did I pay \(s)?")) }; if !n("contract").isEmpty { o.append(String(localized: "rent agreement")) }; if !n("screenshot").isEmpty { o.append(String(localized: "screenshots from last month")) }; if n("receipt", "bill", "invoice", "upi").count > 1 { o.append(String(localized: "How much did I spend this month?")) }; if n("photo").count > 0 { o.append(String(localized: "photos from this year")) }
        if !c.filter({ $0.kind == "screenshot" }).isEmpty { o.append(String(localized: "move screenshots older than 2 months to Set aside")) }; return Array(o.prefix(6))
    }
    private var ideas: some View { let e = examples; return VStack(alignment: .leading, spacing: 10) { if e.isEmpty { Empty(title: "Nothing to search yet", text: "I read the files in your folders first. That happens by itself, on this Mac.") } else { Text("Try one of these").type(12, .semibold).foregroundStyle(Tint.faint); ForEach(e, id: \.self) { x in Button { m.query = x } label: { HStack(spacing: 10) { Image(systemName: "magnifyingglass").foregroundStyle(Tint.green); Text(verbatim: x).type(13.5).foregroundStyle(Tint.ink); Spacer() }.padding(.horizontal, 14).frame(height: 42).panel(12) }.buttonStyle(.plain) } } } }
}
struct FoundRow: View {
    @Environment(AppModel.self) var m; var found: Found; var on: Bool; @State private var over = false
    var body: some View {
        let c = found.card
        HStack(alignment: .top, spacing: 14) {
            Thumb(card: c, size: 54)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: c.name).type(14, .semibold).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle)
                Dots(items: [c.label, c.sender ?? "", c.amount?.text ?? "", niceDate(c.day)]).lineLimit(1)
                if let s = found.moment { Button { m.viewer = ViewerState(cards: [c], at: 0, moment: s.at) } label: { HStack(spacing: 6) { Image(systemName: "play.circle.fill"); Text("Said at \(clock(s.at)): “\(s.text.prefix(80))”").lineLimit(1) }.type(12, .medium).foregroundStyle(Tint.green) }.buttonStyle(.plain) }
                else if !found.snippet.isEmpty { found.snippet.reduce(Text("")) { t, p in Text("\(t)\(Text(verbatim: p.text).foregroundStyle(p.on ? Tint.ink : Tint.soft).fontWeight(p.on ? .semibold : .regular))") }.type(12).lineLimit(2) } else if let a = c.about { Text(verbatim: a).type(12).foregroundStyle(Tint.soft).lineLimit(1) }
                Flow(spacing: 6) { ForEach(found.reasons, id: \.self) { r in Text(verbatim: r).type(11, .medium).foregroundStyle(Tint.green).padding(.horizontal, 8).frame(height: 20).background(Capsule().fill(Tint.green.opacity(0.10))) } }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 8) { FolderPill(folder: c.folder.isEmpty ? baseOf(c.root) : c.folder); if over || on { Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: c.path)]) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(RoundButton()).say(String(localized: "Show in Finder")) } }
        }.padding(13).panel(14).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Tint.green : .clear, lineWidth: 1.5)).onHover { over = $0 }.contentShape(Rectangle()).draggable(URL(fileURLWithPath: c.path)).accessibilityElement(children: .combine)
    }
}
struct AnswerCard: View {
    @Environment(AppModel.self) var m; var answer: Answer
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) { StoneShape().fill(Tint.green).frame(width: 12, height: 12); Text("From your files").type(11.5, .semibold).foregroundStyle(Tint.green); if m.answering { ProgressView().controlSize(.mini) } }
            Text(verbatim: answer.text).type(answer.quote ? 16 : 22, .medium, .serif).foregroundStyle(Tint.ink).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if let n = answer.note { Text(verbatim: n).type(12).foregroundStyle(Tint.soft) }
            Flow(spacing: 6) { ForEach(answer.from.prefix(8)) { c in Button { m.viewer = ViewerState(cards: answer.from, at: answer.from.firstIndex(of: c) ?? 0, moment: answer.moment?.at) } label: { HStack(spacing: 6) { Thumb(card: c, size: 18); Text(verbatim: c.name).type(11.5, .medium).lineLimit(1); if let a = c.amount, answer.from.count > 1 { Text(verbatim: a.text).type(11.5).foregroundStyle(Tint.soft) } }.foregroundStyle(Tint.ink).padding(.leading, 5).padding(.trailing, 9).frame(height: 26).background(Capsule().fill(Tint.well)) }.buttonStyle(.plain) } }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LinearGradient(colors: [Tint.green.opacity(0.13), Tint.card], startPoint: .topLeading, endPoint: .bottomTrailing))).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Tint.green.opacity(0.25))).accessibilityElement(children: .contain)
    }
}
/// A typed command: the list first, then one button.
struct OrderCard: View {
    @Environment(AppModel.self) var m; var order: Order; @State private var off = Set<String>(); @State private var busy = false
    private var picked: [Card] { order.cards.filter { !off.contains($0.path) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { VStack(alignment: .leading, spacing: 3) { Text(LocalizedStringKey(order.command.verb)).type(16, .medium, .serif).foregroundStyle(Tint.ink); Text(order.cards.isEmpty ? "No file fits “\(order.what)”." : "“\(order.what)” fits \(files(picked.count)). Nothing happens before you press the button.").type(12).foregroundStyle(Tint.soft) }; Spacer(); if !order.cards.isEmpty { Button(order.command == .rename ? "See the Names" : "Do It for \(picked.count)") { if order.command == .rename { Windows.open("rename") }; busy = true; Task { if order.command == .rename { m.rename = m.resettle(renameTray(picked, ctx: m.ctx)); m.query = ""; m.palette = false } else { await m.carryOut(order, Set(picked.map(\.path))) }; busy = false } }.buttonStyle(MainButton()).disabled(picked.isEmpty || busy) } }
            if !order.cards.isEmpty { ScrollView { LazyVStack(spacing: 4) { ForEach(order.cards) { c in HStack(spacing: 10) { Toggle(isOn: Binding(get: { !off.contains(c.path) }, set: { if $0 { off.remove(c.path) } else { off.insert(c.path) } })) { Text(verbatim: c.name) }.toggleStyle(.checkbox).labelsHidden(); Thumb(card: c, size: 24); Text(verbatim: c.name).type(12).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Spacer(); FolderPill(folder: c.folder) } } } }.frame(maxHeight: 190).fixedSize(horizontal: false, vertical: true) }
        }.padding(18).panel(16)
    }
}
/// Puts small things side by side and starts a new line when there is no room.
struct Flow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal p: ProposedViewSize, subviews s: Subviews, cache: inout ()) -> CGSize { let l = lay(p.width ?? 600, s); return CGSize(width: p.width ?? l.w, height: l.h) }
    func placeSubviews(in b: CGRect, proposal p: ProposedViewSize, subviews s: Subviews, cache: inout ()) { for (i, o) in lay(b.width, s).at.enumerated() { s[i].place(at: CGPoint(x: b.minX + o.x, y: b.minY + o.y), proposal: ProposedViewSize(width: min(b.width, s[i].sizeThatFits(.unspecified).width), height: nil)) } }
    private func lay(_ w: CGFloat, _ s: Subviews) -> (at: [CGPoint], w: CGFloat, h: CGFloat) { var x: CGFloat = 0; var y: CGFloat = 0; var row: CGFloat = 0; var most: CGFloat = 0; var o: [CGPoint] = []; for v in s { let z = v.sizeThatFits(.unspecified), q = min(z.width, w); if x > 0, x + q > w { x = 0; y += row + spacing; row = 0 }; o.append(CGPoint(x: x, y: y)); x += q + spacing; row = max(row, z.height); most = max(most, x) }; return (o, most, y + row) }
}

/// ⌘K: search and commands from anywhere.
struct Palette: View {
    @Environment(AppModel.self) var m; @FocusState private var typing: Bool; @State private var at = 0; @State private var tall: CGFloat = 820; @State private var keyed = 0
    private struct Go: Identifiable { var id: String; var icon: String; var title: String; var words: String? = nil; var run: () -> Void }
    private var every: [Go] {
        var l: [Go] = []
        if case .folder(let r) = m.page, m.desk(r).phase == .ready, !m.desk(r).ready.isEmpty { l.append(Go(id: "sort", icon: "square.grid.3x3.fill", title: String(localized: "Sort \(files(m.desk(r).ready.count)) in \(m.title(r))")) { Task { await m.sort(r) } }) }
        if let r = m.runs.first(where: { !$0.done.isEmpty }) { l.append(Go(id: "undo", icon: "arrow.uturn.backward", title: undoTitle(r), words: String(localized: "Undo the last sort (\(r.kind == "code" ? folders(r.done.count) : files(r.done.count)))")) { Task { await m.undo(r.id) } }) }
        l.append(Go(id: "auto", icon: "bolt", title: m.settings.auto ? String(localized: "Turn auto-sort off") : String(localized: "Turn auto-sort on")) { m.setAuto(!m.settings.auto) })
        l.append(Go(id: "private", icon: "lock", title: String(localized: "Make a folder private")) { m.privatesOpen = true })
        l.append(Go(id: "spending", icon: "creditcard", title: String(localized: "See where your money went")) { m.page = .spending }); l.append(Go(id: "details", icon: "tablecells", title: String(localized: "See the details of your papers in a table")) { m.page = .details }); l.append(Go(id: "clean", icon: "sparkles", title: String(localized: "Find files you may not need")) { m.page = .clean }); l.append(Go(id: "code", icon: "hammer", title: String(localized: "Clear space in code projects")) { m.page = .projects }); l.append(Go(id: "history", icon: "clock.arrow.circlepath", title: String(localized: "Open History")) { m.page = .history }); l.append(Go(id: "together", icon: "rectangle.stack", title: String(localized: "Trips, tax years and receipts")) { m.page = .together }); l.append(Go(id: "map", icon: "square.split.bottomrightquarter", title: String(localized: "Open the File Map")) { m.page = .map }); l.append(Go(id: "rules", icon: "text.badge.checkmark", title: String(localized: "Write a rule")) { m.page = .rules }); l.append(Go(id: "add", icon: "plus", title: String(localized: "Add a folder")) { m.addFolder() })
        return l
    }
    /// The folder and the time of the last sort do not count: "downloads" and Return must not undo it.
    private func matching(_ l: [Go]) -> [Go] { let q = fold(m.query); return q.isEmpty ? l : l.filter { fold($0.words ?? $0.title).contains(q) } }
    private func undoTitle(_ r: Run) -> String { let n = r.kind == "code" ? folders(r.done.count) : files(r.done.count); return r.inOneFolder ? String(localized: "Undo the last sort: \(m.title(r.root)), \(r.when()) (\(n))") : String(localized: "Undo the last sort: \(r.when()) (\(n))") }
    var body: some View {
        @Bindable var m = m; let every = every, g = matching(every), high = max(420, CGFloat(every.count) * 42 + 10), top = min(96, max(24, tall - 24 - 58 - high)), files = m.query.isEmpty ? [] : Array(m.found.prefix(7)), n = g.count + files.count
        // Every command fits: each is 36 high with 6 between them, under a search field of 58. In a low window the list sits higher; if that is not enough it scrolls, and the arrow keys take it along.
        VStack(spacing: 0) {
            HStack(spacing: 11) { Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(Tint.green); TextField("Find a file, ask a question, or say what to do", text: $m.query).textFieldStyle(.plain).type(17).focused($typing).onSubmit { go(g, files) }.onChange(of: m.query) { at = 0 } }.padding(18)
            if m.order != nil || m.answer != nil || n > 0 { Rectangle().fill(Tint.cardEdge).frame(height: 1) }
            ScrollViewReader { sc in ScrollView { VStack(alignment: .leading, spacing: 6) {
                if let o = m.order { OrderCard(order: o) }; if let a = m.answer { AnswerCard(answer: a) }
                ForEach(Array(g.enumerated()), id: \.element.id) { i, x in line(i, Image(systemName: x.icon), x.title, nil) { close(); x.run() }.id("line \(i)") }
                ForEach(Array(files.enumerated()), id: \.element.id) { i, f in Button { close(); m.viewer = ViewerState(cards: files.map(\.card), at: i, moment: f.moment?.at) } label: { HStack(spacing: 11) { Thumb(card: f.card, size: 28); Text(verbatim: f.card.name).type(13).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Spacer(); Text(verbatim: f.reasons.first ?? "").type(11).foregroundStyle(Tint.faint).lineLimit(1) }.padding(.horizontal, 10).frame(height: 40).background(RoundedRectangle(cornerRadius: 9).fill(at == g.count + i ? Tint.card : .clear)).contentShape(Rectangle()) }.buttonStyle(.plain).id("line \(g.count + i)") }
                if n == 0, m.order == nil, m.answer == nil { Text("Nothing matches. Try “rename receipts from last month”.").type(12.5).foregroundStyle(Tint.soft).padding(14) }
            }.padding(8) }.frame(maxHeight: max(160, min(high, tall - top - 58 - 24))).fixedSize(horizontal: false, vertical: true).onChange(of: keyed) { sc.scrollTo("line \(at)") } }
        }.frame(width: 620).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Tint.marble).shadow(color: .black.opacity(0.3), radius: 40, y: 18)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Tint.cardEdge)).padding(.top, top).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }.transition(.move(edge: .top).combined(with: .opacity))
            .onAppear { typing = true }.onKeyPress(.downArrow) { at = min(max(0, n - 1), at + 1); keyed += 1; return .handled }.onKeyPress(.upArrow) { at = max(0, at - 1); keyed += 1; return .handled }
    }
    private func close() { m.palette = false }
    private func go(_ g: [Go], _ f: [Found]) { if at < g.count { close(); g[at].run() } else if at - g.count < f.count { close(); m.viewer = ViewerState(cards: f.map(\.card), at: at - g.count, moment: f[at - g.count].moment?.at) } else if !m.query.isEmpty { close(); m.page = .search } }
    private func line(_ i: Int, _ icon: Image, _ t: String, _ d: String?, _ go: @escaping () -> Void) -> some View { Button(action: go) { HStack(spacing: 11) { icon.font(.system(size: 13, weight: .medium)).foregroundStyle(Tint.green).frame(width: 28); Text(verbatim: t).type(13).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Spacer() }.padding(.horizontal, 10).frame(height: 36).background(RoundedRectangle(cornerRadius: 9).fill(at == i ? Tint.card : .clear)).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { if $0 { at = i } } }
}
