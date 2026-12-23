import SwiftUI
import TidyEngine
import UniformTypeIdentifiers

// MARK: All files

struct AllFilesPage: View {
    @Environment(AppModel.self) var m; @State private var folder: String?; @State private var site: String?; @State private var sort = "new"; @State private var grid = true; @State private var picked = Set<String>(); @State private var last: String?; @State private var columns = 6; @FocusState private var focus: Bool
    private var list: [Card] {
        let l = m.cards.filter { (folder == nil || (folder! == "" ? $0.folder.isEmpty : $0.folder == folder! || $0.folder.hasPrefix(folder! + "/"))) && (site == nil || $0.site == site) }
        switch sort { case "name": return l.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }; case "size": return l.sorted { $0.size > $1.size }; case "day": return l.sorted { $0.day > $1.day }; default: return l.sorted { $0.birth > $1.birth } }
    }
    var body: some View {
        let l = list, tops = Dictionary(grouping: m.cards, by: { String($0.folder.split(separator: "/").first ?? "") }).mapValues(\.count).sorted { $0.key < $1.key }, sites = Dictionary(grouping: m.cards.filter { $0.site != nil }, by: { $0.site! }).mapValues(\.count).sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(40)
        Scroll {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Everything, ", false), ("in one place", true)]); Text("\(files(l.count)). Arrow keys to move, space to look, return to open.").type(13).foregroundStyle(Tint.soft) }; Spacer()
                if !sites.isEmpty || site != nil { Picker("Source", selection: $site) { Text("Any source").tag(String?.none); ForEach(sites, id: \.key) { s, n in Text(verbatim: "\(s)  \(n.formatted())").tag(String?.some(s)) } }.labelsHidden().frame(maxWidth: 190).help(Text("Show only files from one website, from WhatsApp, or screenshots")) }
                Picker("Order", selection: $sort) { Text("Newest first").tag("new"); Text("By date on it").tag("day"); Text("By name").tag("name"); Text("Largest first").tag("size") }.labelsHidden().fixedSize()
                Picker("View", selection: $grid) { Image(systemName: "square.grid.2x2").tag(true).accessibilityLabel("Grid"); Image(systemName: "list.bullet").tag(false).accessibilityLabel("List") }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Flow(spacing: 7) { chip(nil, String(localized: "All"), m.cards.count); ForEach(tops, id: \.key) { k, n in chip(k, k.isEmpty ? String(localized: "Loose") : k, n) } }
            if picked.count > 1 { HStack(spacing: 10) { Text("\(picked.count) chosen").type(12.5, .semibold).foregroundStyle(Tint.ink); Button("New Names…") { m.rename = m.resettle(renameTray(l.filter { picked.contains($0.path) }, ctx: m.ctx)); Windows.open("rename") }.buttonStyle(QuietButton()); Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(picked.map { URL(fileURLWithPath: $0) }) }.buttonStyle(QuietButton()); Button("Set Aside") { let c = l.filter { picked.contains($0.path) }.map { CleanItem(file: $0.info, reason: String(localized: "You chose it")) }; picked = []; Task { await m.setAside(c) } }.buttonStyle(QuietButton()); Button("Clear") { picked = [] }.buttonStyle(LinkButton(tint: Tint.soft)) } }
            if l.isEmpty { if site != nil { Empty(title: "No files here", text: "No file from this source is in this folder.") } else { Empty(title: "Nothing here yet", text: "Files show up as I read your folders.") } }
            if grid { LazyVGrid(columns: [GridItem(.adaptive(minimum: 128, maximum: 180), spacing: 12, alignment: .top)], spacing: 14) { ForEach(l) { c in cell(c, l) } }.onGeometryChange(for: Int.self) { max(1, Int(($0.size.width + 12) / 140)) } action: { columns = $0 } } else { LazyVStack(spacing: 2) { ForEach(l) { c in row(c, l) } }.padding(8).panel(16) }
        }.focusable().focusEffectDisabled().focused($focus).onAppear { focus = true }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .space, .return], phases: [.down, .repeat]) { k in
            let i = l.firstIndex { $0.path == last } ?? -1
            func go(_ d: Int) -> KeyPress.Result { guard !l.isEmpty else { return .ignored }; let n = max(0, min(l.count - 1, i + d)); last = l[n].path; picked = [l[n].path]; return .handled }
            switch k.key { case .leftArrow: return go(-1); case .rightArrow: return go(1); case .upArrow: return go(grid ? -columns : -1); case .downArrow: return go(grid ? columns : 1); case .space: guard i >= 0 else { return .ignored }; m.viewer = ViewerState(cards: l, at: i); return .handled; default: guard let last else { return .ignored }; NSWorkspace.shared.open(URL(fileURLWithPath: last)); return .handled }
        }
    }
    private func chip(_ f: String?, _ t: String, _ n: Int) -> some View { Button { folder = f } label: { HStack(spacing: 6) { if let f, !f.isEmpty { StoneShape().fill(Tint.stone(f)).frame(width: 9, height: 9) }; Text(verbatim: t).type(12, .medium); Text(n.formatted()).type(11).foregroundStyle(folder == f ? Tint.onGreen.opacity(0.8) : Tint.faint) }.foregroundStyle(folder == f ? Tint.onGreen : Tint.ink).padding(.horizontal, 11).frame(height: 27).background(Capsule().fill(folder == f ? Tint.green : Tint.card)).overlay(Capsule().strokeBorder(Tint.cardEdge)) }.buttonStyle(.plain).accessibilityAddTraits(folder == f ? .isSelected : []).contextMenu { if let f, !f.isEmpty { MakePrivateButtons(folder: f) } } }
    private func tap(_ c: Card) { focus = true; if NSEvent.modifierFlags.contains(.command) { if picked.contains(c.path) { picked.remove(c.path) } else { picked.insert(c.path) } } else if NSEvent.modifierFlags.contains(.shift), let a = list.firstIndex(where: { $0.path == last }), let b = list.firstIndex(of: c) { picked = Set(list[min(a, b)...max(a, b)].map(\.path)); return } else { picked = [c.path] }; last = c.path }
    private func cell(_ c: Card, _ l: [Card]) -> some View {
        let on = picked.contains(c.path)
        return VStack(spacing: 8) { Thumb(card: c, size: 104).shadow(color: .black.opacity(0.10), radius: 5, y: 3); Text(verbatim: c.name).type(11.5, .medium).foregroundStyle(on ? Tint.onGreen : Tint.ink).lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle).padding(.horizontal, 6).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 5).fill(on ? Tint.green : .clear)); Text(verbatim: c.sender ?? c.label).type(10.5).foregroundStyle(Tint.faint).lineLimit(1) }.frame(maxWidth: .infinity).padding(8).background(RoundedRectangle(cornerRadius: 12).fill(on ? Tint.green.opacity(0.10) : .clear)).contentShape(Rectangle())
            .onTapGesture(count: 2) { NSWorkspace.shared.open(URL(fileURLWithPath: c.path)) }.simultaneousGesture(TapGesture().onEnded { tap(c) }).draggable(URL(fileURLWithPath: c.path)).contextMenu { FileMenu(card: c) { m.viewer = ViewerState(cards: l, at: l.firstIndex(of: c) ?? 0) } }.accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
    private func row(_ c: Card, _ l: [Card]) -> some View {
        let on = picked.contains(c.path)
        return HStack(spacing: 11) { Thumb(card: c, size: 28); Text(verbatim: c.name).type(12.5, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading); Text(verbatim: c.amount?.text ?? "").type(12).foregroundStyle(Tint.soft); FolderPill(folder: c.folder.isEmpty ? String(localized: "Loose") : c.folder); Text(verbatim: niceDate(c.day)).type(11.5).foregroundStyle(Tint.soft).frame(width: 88, alignment: .trailing); Text(verbatim: sizeText(c.size)).type(11.5).foregroundStyle(Tint.faint).frame(width: 66, alignment: .trailing) }.padding(.horizontal, 9).frame(height: 38).background(RoundedRectangle(cornerRadius: 8).fill(on ? Tint.green.opacity(0.15) : .clear)).contentShape(Rectangle()).onTapGesture(count: 2) { NSWorkspace.shared.open(URL(fileURLWithPath: c.path)) }.simultaneousGesture(TapGesture().onEnded { tap(c) }).contextMenu { FileMenu(card: c) { m.viewer = ViewerState(cards: l, at: l.firstIndex(of: c) ?? 0) } }
    }
}
struct FileMenu: View { @Environment(AppModel.self) var m; var card: Card; var look: () -> Void
    var body: some View { Button("Open") { NSWorkspace.shared.open(URL(fileURLWithPath: card.path)) }; Button("Look", action: look); Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: card.path)]) }; Divider(); Button("Why This Name?") { let hit = m.runs.lazy.compactMap { r in r.ops.first { $0.to == card.path && $0.state == .done } }.first; m.why = WhyState(card: card, op: hit) }; Button("New Name…") { m.rename = m.resettle(renameTray([card], ctx: m.ctx)); Windows.open("rename") }; Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(card.path, forType: .string) } }
}

// MARK: Together

struct TogetherPage: View {
    @Environment(AppModel.self) var m; @State private var tab = Pile.Sort.trip; @State private var open: Pile?; @State private var busy = false
    private var piles: [Pile] { let c = m.cards, b = m.money.book; switch tab { case .trip: return trips(c, book: b); case .tax: return taxYears(c, startMonth: m.settings.fyStart, book: b); case .receipts: return receiptMonths(c, book: b); case .study: return studies(c); case .day: return photoDays(c) } }
    var body: some View {
        let l = piles
        Scroll {
            HStack(alignment: .top) { VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Files that ", false), ("belong together", true)]); Text("Found from the dates, places and names inside your files. Nothing is moved.").type(13).foregroundStyle(Tint.soft) }; Spacer(); if tab == .tax || tab == .receipts, !l.isEmpty { Button("Save All as a Zip…") { pack(l.flatMap(\.cards), String(localized: tab == .tax ? "Tax papers" : "Receipts")) }.buttonStyle(QuietButton(tint: Tint.green)).disabled(busy) } }
            Picker("Show", selection: $tab) { Text("Trips").tag(Pile.Sort.trip); Text("Tax years").tag(Pile.Sort.tax); Text("Receipts").tag(Pile.Sort.receipts); Text("Study").tag(Pile.Sort.study); Text("Photo days").tag(Pile.Sort.day) }.pickerStyle(.segmented).labelsHidden().fixedSize()
            if tab == .tax || tab == .receipts, !m.money.asks.isEmpty { HStack(spacing: 10) { Text(m.money.asks.count == 1 ? "Totals are what you paid. 1 paper is not clear and not counted." : "Totals are what you paid. \(m.money.asks.count) papers are not clear and not counted.").type(12.5).foregroundStyle(Tint.soft); Button("Check Them") { m.page = .spending }.buttonStyle(LinkButton()) } }
            if l.isEmpty { Empty(title: "None found yet", text: empty) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 14)], alignment: .leading, spacing: 14) { ForEach(l) { p in PileCard(pile: p, open: { open = p }, pack: tab == .tax || tab == .receipts ? { pack(p.cards, p.title) } : nil) } }
        }.onReceive(NotificationCenter.default.publisher(for: .init("TidyTab"))) { if let t = $0.object as? Pile.Sort { tab = t } }
        .sheet(item: $open) { p in PileSheet(pile: p) { open = nil }.environment(m) }
    }
    private var empty: LocalizedStringKey { switch tab { case .trip: "Tickets and hotel bookings with dates make a trip here."; case .tax: "Bills, payslips, statements and tax forms with dates are put together by financial year."; case .receipts: "Receipts, bills and payments with dates are put together by month, with totals."; case .study: "Notes, papers and slides that share a topic are put together."; case .day: "Two or more photos from one day make a day here." } }
    private func pack(_ c: [Card], _ name: String) {
        let p = NSSavePanel(); p.nameFieldStringValue = "\(cleanStem(name)).zip"; p.allowedContentTypes = [.zip]; p.message = String(localized: "The zip holds a copy of each paper and a table with the totals. Your files stay where they are."); guard p.runModal() == .OK, let u = p.url else { return }
        busy = true; let by: PackBy = tab == .tax ? .year : .month, fy = m.settings.fyStart, book = m.money.book
        Task { defer { busy = false }; let r = await Task.detached { () -> Result<(count: Int, missed: [String]), Error> in Result { let t = u.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).zip"); defer { try? FileManager.default.removeItem(at: t) }; let r = try makePack(c, to: t.path, by: by, startMonth: fy, book: book); if FileManager.default.fileExists(atPath: u.path) { _ = try FileManager.default.replaceItemAt(u, withItemAt: t) } else { try FileManager.default.moveItem(at: t, to: u) }; return r } }.value
            switch r { case .success(let x): m.toast = Toast(text: String(localized: "Saved \(x.count) papers in \(u.lastPathComponent)"), detail: x.missed.isEmpty ? nil : String(localized: "\(x.missed.count) could not be read")); NSWorkspace.shared.activateFileViewerSelecting([u]); case .failure(let e): m.toast = Toast(text: String(localized: "The zip was not saved"), detail: plainError(e), bad: true) } }
    }
}
struct PileCard: View {
    var pile: Pile; var open: () -> Void; var pack: (() -> Void)?; @State private var over = false
    var body: some View {
        Button(action: open) { VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: -10) { ForEach(Array(pile.cards.prefix(5).enumerated()), id: \.element.id) { i, c in Thumb(card: c, size: 52).background(RoundedRectangle(cornerRadius: 9).fill(Tint.card)).rotationEffect(.degrees(over ? Double(i - 2) * 4 : Double(i % 2 == 0 ? -2 : 2))).shadow(color: .black.opacity(0.12), radius: 3, y: 2) }; Spacer(minLength: 0) }.padding(.top, 4)
            VStack(alignment: .leading, spacing: 3) { Text(verbatim: pile.title).type(17, .medium, .serif).foregroundStyle(Tint.ink); Text(verbatim: pile.detail).type(12).foregroundStyle(Tint.soft) }
            HStack { if !pile.totals.isEmpty { Text(verbatim: pile.totals.map(\.text).joined(separator: " + ")).type(13, .semibold).foregroundStyle(Tint.green) }; Spacer(); if let pack { Button("Zip…", action: pack).buttonStyle(LinkButton()) } }.frame(minHeight: 16)
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).panel(16) }.buttonStyle(.plain).onHover { h in withAnimation(.snappy) { over = h } }
    }
}
struct PileSheet: View { @Environment(AppModel.self) var m; var pile: Pile; var close: () -> Void
    var body: some View { VStack(alignment: .leading, spacing: 0) { HStack { VStack(alignment: .leading, spacing: 3) { Text(verbatim: pile.title).type(22, .medium, .serif).foregroundStyle(Tint.ink); Text(verbatim: ([pile.detail] + pile.totals.map(\.text)).joined(separator: "  ·  ")).type(12.5).foregroundStyle(Tint.soft) }; Spacer(); Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(pile.cards.map { URL(fileURLWithPath: $0.path) }) }.buttonStyle(QuietButton()); Button("Done", action: close).buttonStyle(QuietButton(tint: Tint.green)).keyboardShortcut(.defaultAction) }.padding(20); Divider(); ScrollView { LazyVStack(spacing: 2) { ForEach(pile.cards) { c in Button { close(); m.viewer = ViewerState(cards: pile.cards, at: pile.cards.firstIndex(of: c) ?? 0) } label: { HStack(spacing: 12) { Thumb(card: c, size: 36); VStack(alignment: .leading, spacing: 1) { Text(verbatim: c.name).type(13, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Dots(items: [c.label, niceDate(c.day)]) }; Spacer(); if let a = c.amount { Text(verbatim: a.text).type(13, .semibold).foregroundStyle(Tint.green) } }.padding(.horizontal, 12).padding(.vertical, 6).contentShape(Rectangle()) }.buttonStyle(.plain) } }.padding(8) } }.frame(width: 600, height: 520).background(Tint.marble) }
}

// MARK: File map: every file as a stone, folders as fields. Large folders get large fields.

struct MapPage: View {
    @Environment(AppModel.self) var m; @State private var over: Card?; @State private var point = CGPoint.zero; @State private var bySize = false; @State private var thumbs = Thumbs.shared
    var body: some View {
        let cards = m.cards.filter { !$0.folder.isEmpty }
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) { VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Where everything ", false), ("is", true)]); Text(verbatim: over.map { "\($0.name)  ·  \($0.folder)  ·  \(sizeText($0.size))" } ?? String(localized: "\(files(cards.count)). Each stone is one file. Point at one to see it, click to look.")).type(13).foregroundStyle(over == nil ? Tint.soft : Tint.ink).lineLimit(1).truncationMode(.middle) }; Spacer(); Picker("Size of each field", selection: $bySize) { Text("By number").tag(false); Text("By size on disk").tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize() }
            if cards.isEmpty { Empty(title: "The map is empty", text: "Sort a folder and its files take their places here.") } else {
                GeometryReader { g in let l = fields(cards, g.size); Canvas { ctx, _ in
                    for f in l { ctx.fill(Path(roundedRect: f.rect, cornerRadius: 14), with: .color(Tint.card)); ctx.stroke(Path(roundedRect: f.rect, cornerRadius: 14), with: .color(Tint.cardEdge), lineWidth: 1); if f.rect.width > 70 { ctx.draw(Text(verbatim: f.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(Tint.ink), in: CGRect(x: f.rect.minX + 12, y: f.rect.minY + 9, width: f.rect.width - 24, height: 18)) }
                        for (c, r) in f.stones { let on = c.path == over?.path, q = on ? r.insetBy(dx: -2.5, dy: -2.5) : r; ctx.fill(StoneShape().path(in: q), with: .color(Tint.stone(f.name).opacity(on ? 1 : 0.62 + 0.38 * Double(c.name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % 100) / 100))); if q.width > 26 { ctx.draw(Text(Image(systemName: Tint.symbol(c.folder))).font(.system(size: q.width * 0.36, weight: .semibold)).foregroundStyle(.white), at: CGPoint(x: q.midX, y: q.midY)) } } }
                }.onContinuousHover { p in if case .active(let q) = p { point = q; over = l.first { $0.rect.contains(q) }?.stones.min { hypot($0.1.midX - q.x, $0.1.midY - q.y) < hypot($1.1.midX - q.x, $1.1.midY - q.y) }.flatMap { hypot($0.1.midX - q.x, $0.1.midY - q.y) < 22 ? $0.0 : nil } } else { over = nil } }
                    .onTapGesture { if let o = over { m.viewer = ViewerState(cards: [o], at: 0) } }.contextMenu { if let o = over { FileMenu(card: o) { m.viewer = ViewerState(cards: [o], at: 0) } } }
                    .overlay(alignment: .topLeading) { if let o = over { Thumb(card: o, size: 92).shadow(color: .black.opacity(0.3), radius: 12, y: 6).offset(x: min(g.size.width - 100, point.x + 16), y: min(g.size.height - 100, point.y + 16)).allowsHitTesting(false) } } }
                .accessibilityElement().accessibilityLabel(Text("Map of \(files(cards.count)). Use All Files for a list."))
            }
        }.frame(maxWidth: 1160).padding(.horizontal, 36).padding(.top, 66).padding(.bottom, 30).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    private struct Field { var name: String; var rect: CGRect; var stones: [(Card, CGRect)] }
    private func fields(_ c: [Card], _ size: CGSize) -> [Field] {
        let g = Dictionary(grouping: c) { String($0.folder.split(separator: "/").first ?? "") }.sorted { weight($0.value) != weight($1.value) ? weight($0.value) > weight($1.value) : $0.key < $1.key }, total = g.reduce(0) { $0 + weight($1.value) }
        let l = zip(g, split(g.map { weight($0.value) / total }, CGRect(origin: .zero, size: size))).map { x, r in let r = r.insetBy(dx: 5, dy: 5); return (x, r, CGRect(x: r.minX + 11, y: r.minY + 34, width: max(8, r.width - 20), height: max(8, r.height - 42))) }
        // One size of stone for the whole map, as large as the fullest field allows.
        let s = l.map { x, _, box in var s: CGFloat = 54; while s > 5, CGFloat((x.value.count + max(1, Int(box.width / s)) - 1) / max(1, Int(box.width / s))) * s > box.height { s *= 0.94 }; return s }.min() ?? 20
        return l.map { x, r, box in let cols = max(1, Int(box.width / s)); return Field(name: x.key, rect: r, stones: x.value.sorted { $0.day > $1.day }.enumerated().compactMap { i, c in let y = box.minY + CGFloat(i / cols) * s; return y + s > box.maxY + 2 ? nil : (c, CGRect(x: box.minX + CGFloat(i % cols) * s, y: y, width: s * 0.86, height: s * 0.86)) }) }
    }
    private func weight(_ c: [Card]) -> Double { bySize ? Double(c.reduce(0) { $0 + $1.size }).squareRoot() + 200 : Double(c.count).squareRoot() + 0.8 }
    /// Cuts the space so that every field stays close to a square.
    private func split(_ w: [Double], _ r: CGRect) -> [CGRect] {
        guard w.count > 1 else { return [r] }; let sum = w.reduce(0, +); var a = 0.0; var k = 0; while k < w.count - 1, k == 0 || a + w[k] / 2 < sum / 2 { a += w[k]; k += 1 }; let f = CGFloat(a / sum)
        let (x, y) = r.width > r.height ? (CGRect(x: r.minX, y: r.minY, width: r.width * f, height: r.height), CGRect(x: r.minX + r.width * f, y: r.minY, width: r.width * (1 - f), height: r.height)) : (CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * f), CGRect(x: r.minX, y: r.minY + r.height * f, width: r.width, height: r.height * (1 - f)))
        return split(Array(w[..<k]), x) + split(Array(w[k...]), y)
    }
}
