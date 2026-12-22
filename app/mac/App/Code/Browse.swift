import SwiftUI
import TidyEngine
import UniformTypeIdentifiers

// MARK: All files

struct AllFilesPage: View {
    @Environment(AppModel.self) var m; @State private var folder: String?; @State private var sort = "new"; @State private var grid = true; @State private var picked = Set<String>(); @State private var last: String?; @State private var columns = 5; @FocusState private var focus: Bool; @Environment(\.textScale) var k
    private var tall: CGFloat { 122 + 58 * k }
    private var list: [Card] {
        let l = m.cards.filter { folder == nil || (folder! == "" ? $0.folder.isEmpty : $0.folder == folder! || $0.folder.hasPrefix(folder! + "/")) }
        switch sort { case "name": return l.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }; case "size": return l.sorted { $0.size > $1.size }; case "day": return l.sorted { $0.day > $1.day }; default: return l.sorted { $0.birth > $1.birth } }
    }
    var body: some View {
        let l = list, tops = Dictionary(grouping: m.cards, by: { String($0.folder.split(separator: "/").first ?? "") }).mapValues(\.count).sorted { ($0.key.isEmpty ? 0 : 1, $0.key.lowercased()) < ($1.key.isEmpty ? 0 : 1, $1.key.lowercased()) }
        Scroll {
            HStack(alignment: .top) {
                Title("All Files") { Text("\(files(l.count)). Arrow keys to move, space to look, return to open.") }; Spacer()
                HStack(spacing: 10) {
                    Picker("Order", selection: $sort) { Text("Newest first").tag("new"); Text("By date on it").tag("day"); Text("By name").tag("name"); Text("Largest first").tag("size") }.labelsHidden().fixedSize()
                    Picker("View", selection: $grid) { Image(systemName: "square.grid.2x2").tag(true).accessibilityLabel("Grid"); Image(systemName: "list.bullet").tag(false).accessibilityLabel("List") }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }.padding(.top, 18)
            }
            if picked.count > 1 { HStack(spacing: 10) { Text("\(picked.count) chosen").label(17).foregroundStyle(Tint.ink); Button("New Names…") { m.rename = m.resettle(renameTray(l.filter { picked.contains($0.path) }, ctx: m.ctx)); Windows.open("rename") }.buttonStyle(QuietButton()); Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(picked.map { URL(fileURLWithPath: $0) }) }.buttonStyle(QuietButton()); Button("Set Aside") { let c = l.filter { picked.contains($0.path) }.map { CleanItem(file: $0.info, reason: String(localized: "You chose it")) }; picked = []; Task { await m.setAside(c) } }.buttonStyle(QuietButton()); Button("Clear") { picked = [] }.buttonStyle(LinkButton(tint: Tint.soft)) } }
            HStack(alignment: .top, spacing: 18) {
                if tops.count > 1 { VStack(spacing: 3) { door(nil, String(localized: "Everything"), m.cards.count); ForEach(tops, id: \.key) { k, n in door(k, k.isEmpty ? String(localized: "Loose") : k, n) } }.framed().frame(width: 200) }
                Group {
                    if l.isEmpty { Empty(title: "Nothing here yet", text: "Files show up as I read your folders.") }
                    else if grid {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5, alignment: .top), count: columns), spacing: 5) { ForEach(l) { c in cell(c, l) }; ForEach(0..<((columns - l.count % columns) % columns), id: \.self) { _ in Hole().clipShape(RoundedRectangle(cornerRadius: 2)).frame(height: tall) } }.framed()
                    } else { LazyVStack(spacing: 3) { ForEach(l) { c in row(c, l) } }.framed() }
                }.frame(maxWidth: .infinity, alignment: .top).onGeometryChange(for: Int.self) { max(1, Int(($0.size.width - 5) / (132 * max(1, k)))) } action: { columns = $0 }
            }
        }.focusable().focusEffectDisabled().focused($focus).onAppear { focus = true }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .space, .return], phases: [.down, .repeat]) { k in
            let i = l.firstIndex { $0.path == last } ?? -1
            func go(_ d: Int) -> KeyPress.Result { guard !l.isEmpty else { return .ignored }; let n = max(0, min(l.count - 1, i + d)); last = l[n].path; picked = [l[n].path]; return .handled }
            switch k.key { case .leftArrow: return go(-1); case .rightArrow: return go(1); case .upArrow: return go(grid ? -columns : -1); case .downArrow: return go(grid ? columns : 1); case .space: guard i >= 0 else { return .ignored }; m.viewer = ViewerState(cards: l, at: i); return .handled; default: guard let last else { return .ignored }; NSWorkspace.shared.open(URL(fileURLWithPath: last)); return .handled }
        }
    }
    private func door(_ f: String?, _ t: String, _ n: Int) -> some View { Button { folder = f } label: { Plate(t, n, look: folder == f ? .chosen : f == "" ? .needsYou : .folder).frame(minHeight: 24).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(folder == f ? .isSelected : []) }
    private func tap(_ c: Card) { focus = true; if NSEvent.modifierFlags.contains(.command) { if picked.contains(c.path) { picked.remove(c.path) } else { picked.insert(c.path) } } else if NSEvent.modifierFlags.contains(.shift), let a = list.firstIndex(where: { $0.path == last }), let b = list.firstIndex(of: c) { picked = Set(list[min(a, b)...max(a, b)].map(\.path)); return } else { picked = [c.path] }; last = c.path }
    private func cell(_ c: Card, _ l: [Card]) -> some View {
        let on = picked.contains(c.path)
        return VStack(spacing: 0) {
            Hole().overlay(alignment: .bottom) { Standing(card: c, width: 112, height: 106) }.frame(height: 122)
            VStack(alignment: .leading, spacing: 1) { Text(verbatim: c.name).type(12, .medium).foregroundStyle(on ? Tint.onMark : Tint.ink).lineLimit(2).truncationMode(.middle); Text(verbatim: c.sender ?? c.label).type(11.5).foregroundStyle(on ? Color(0xFFE9E3, 0xFFE9E3) : Tint.faint).lineLimit(1); Spacer(minLength: 0) }.padding(.horizontal, 8).padding(.top, 5).frame(maxWidth: .infinity, alignment: .leading).frame(height: 58 * k).background(on ? Tint.mark : Tint.panel)
        }.clipShape(RoundedRectangle(cornerRadius: 2)).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.white, lineWidth: on ? 2.5 : 0)).contentShape(Rectangle())
            .onTapGesture(count: 2) { NSWorkspace.shared.open(URL(fileURLWithPath: c.path)) }.simultaneousGesture(TapGesture().onEnded { tap(c) }).draggable(URL(fileURLWithPath: c.path)).contextMenu { FileMenu(card: c) { m.viewer = ViewerState(cards: l, at: l.firstIndex(of: c) ?? 0) } }.accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
    private func row(_ c: Card, _ l: [Card]) -> some View {
        let on = picked.contains(c.path)
        return HStack(spacing: 11) { Thumb(card: c, size: 28); Text(verbatim: c.name).type(12.5, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading); Text(verbatim: c.amount?.text ?? "").type(12).foregroundStyle(Tint.soft); FolderTag(folder: c.folder.isEmpty ? String(localized: "Loose") : c.folder); Text(verbatim: niceDate(c.day)).type(11.5).foregroundStyle(Tint.soft).frame(width: 88, alignment: .trailing); Text(verbatim: sizeText(c.size)).type(11.5).foregroundStyle(Tint.faint).frame(width: 66, alignment: .trailing) }.padding(.horizontal, 9).frame(height: 38).background(RoundedRectangle(cornerRadius: 2).fill(Tint.panel)).overlay(RoundedRectangle(cornerRadius: 2).fill(on ? Tint.mark.opacity(0.35) : .clear).allowsHitTesting(false)).contentShape(Rectangle()).onTapGesture(count: 2) { NSWorkspace.shared.open(URL(fileURLWithPath: c.path)) }.simultaneousGesture(TapGesture().onEnded { tap(c) }).contextMenu { FileMenu(card: c) { m.viewer = ViewerState(cards: l, at: l.firstIndex(of: c) ?? 0) } }
    }
}
struct FileMenu: View { @Environment(AppModel.self) var m; var card: Card; var look: () -> Void
    var body: some View { Button("Open") { NSWorkspace.shared.open(URL(fileURLWithPath: card.path)) }; Button("Look", action: look); Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: card.path)]) }; Divider(); Button("Why This Name?") { let hit = m.runs.lazy.compactMap { r in r.ops.first { $0.to == card.path && $0.state == .done } }.first; m.why = WhyState(card: card, op: hit) }; Button("New Name…") { m.rename = m.resettle(renameTray([card], ctx: m.ctx)); Windows.open("rename") }; Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(card.path, forType: .string) } }
}

// MARK: Together

struct TogetherPage: View {
    @Environment(AppModel.self) var m; @State private var tab = Pile.Sort.trip; @State private var open: Pile?; @State private var busy = false
    private var piles: [Pile] { let c = m.cards; switch tab { case .trip: return trips(c); case .tax: return taxYears(c, startMonth: m.settings.fyStart); case .receipts: return receiptMonths(c); case .study: return studies(c); case .day: return photoDays(c) } }
    var body: some View {
        let l = piles
        Scroll {
            HStack(alignment: .top) { Title("Together") { Text("Found from the dates, places and names inside your files. Nothing is moved.") }; Spacer(); if tab == .tax || tab == .receipts, !l.isEmpty { Button("Save All as a Zip…") { pack(l.flatMap(\.cards), String(localized: tab == .tax ? "Tax papers" : "Receipts")) }.buttonStyle(QuietButton()).disabled(busy).padding(.top, 16) } }
            Tabs(items: [(.trip, "Trips", 0), (.tax, "Tax years", 0), (.receipts, "Receipts", 0), (.study, "Study", 0), (.day, "Photo days", 0)], at: $tab)
            if l.isEmpty { Empty(title: "None found yet", text: empty) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 16)], alignment: .leading, spacing: 16) { ForEach(l) { p in TiedFiles(pile: p, open: { open = p }, pack: tab == .tax || tab == .receipts ? { pack(p.cards, p.title) } : nil) } }
        }.onReceive(NotificationCenter.default.publisher(for: .init("TidyTab"))) { if let t = $0.object as? Pile.Sort { tab = t } }
        .sheet(item: $open) { p in PileSheet(pile: p) { open = nil }.environment(m) }
    }
    private var empty: LocalizedStringKey { switch tab { case .trip: "Tickets and hotel bookings with dates make a trip here."; case .tax: "Bills, payslips, statements and tax forms with dates are put together by financial year."; case .receipts: "Receipts, bills and payments with dates are put together by month, with totals."; case .study: "Notes, papers and slides that share a topic are put together."; case .day: "Two or more photos from one day make a day here." } }
    private func pack(_ c: [Card], _ name: String) {
        let p = NSSavePanel(); p.nameFieldStringValue = "\(cleanStem(name)).zip"; p.allowedContentTypes = [.zip]; p.message = String(localized: "The zip holds a copy of each paper and a table with the totals. Your files stay where they are."); guard p.runModal() == .OK, let u = p.url else { return }
        busy = true; let by: PackBy = tab == .tax ? .year : .month, fy = m.settings.fyStart
        Task { defer { busy = false }; let r = await Task.detached { () -> Result<(count: Int, missed: [String]), Error> in Result { let t = u.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).zip"); defer { try? FileManager.default.removeItem(at: t) }; let r = try makePack(c, to: t.path, by: by, startMonth: fy); if FileManager.default.fileExists(atPath: u.path) { _ = try FileManager.default.replaceItemAt(u, withItemAt: t) } else { try FileManager.default.moveItem(at: t, to: u) }; return r } }.value
            switch r { case .success(let x): m.toast = Toast(text: String(localized: "Saved \(x.count) papers in \(u.lastPathComponent)"), detail: x.missed.isEmpty ? nil : String(localized: "\(x.missed.count) could not be read")); NSWorkspace.shared.activateFileViewerSelecting([u]); case .failure(let e): m.toast = Toast(text: String(localized: "The zip was not saved"), detail: plainError(e), bad: true) } }
    }
}
/// Files that belong together, tied with a string. The tag says what they are.
struct TiedFiles: View {
    var pile: Pile; var open: () -> Void; var pack: (() -> Void)?; @State private var over = false
    var body: some View {
        let l = Array(pile.cards.prefix(7)), n = l.count, wide = min(150, CGFloat(n) * 34)
        VStack(spacing: 0) {
            ZStack {
                ForEach(Array(l.enumerated()), id: \.element.id) { i, c in
                    let t: Double = n == 1 ? 0 : Double(i) / Double(n - 1) - 0.5
                    Standing(card: c, width: 92, height: 104).shadow(color: .black.opacity(0.3), radius: 2, y: 1).rotationEffect(.degrees(n == 1 ? -4 : t * (over ? 36 : 26))).offset(x: CGFloat(t) * wide * (over ? 1.2 : 1), y: abs(CGFloat(t)) * 18)
                }
                StringBow().stroke(Color(0xC4432F, 0xE2553D), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).frame(width: n == 1 ? 124 : wide + 116, height: 44).offset(y: 26)
            }.frame(maxWidth: .infinity).frame(height: 178).clipped()
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { Text(verbatim: pile.title).label(23).foregroundStyle(Tint.onPlate).lineLimit(1).minimumScaleFactor(0.75); Spacer(minLength: 4); if !pile.totals.isEmpty { Text(verbatim: pile.totals.map(\.text).joined(separator: " + ")).label(18).foregroundStyle(Tint.plateCount).lineLimit(1).fixedSize() } }
                HStack(alignment: .bottom) { Text(verbatim: pile.detail).type(12.5).foregroundStyle(Tint.plateSoft).lineLimit(2, reservesSpace: true); Spacer(minLength: 4); if let pack { Button("Zip…", action: pack).buttonStyle(LinkButton(tint: Tint.plateCount)) } }
            }.padding(.leading, 30).padding(.trailing, 12).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).background(TagShape().fill(Tint.plate, style: FillStyle(eoFill: true))).overlay(TagShape().stroke(Tint.line, lineWidth: 1)).padding(.horizontal, 14).padding(.bottom, 14)
        }.panel().overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Tint.frame, lineWidth: over ? 2 : 0)).contentShape(Rectangle()).onTapGesture(perform: open).onHover { h in withAnimation(.snappy) { over = h } }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction(.default, open)
    }
}
struct PileSheet: View { @Environment(AppModel.self) var m; var pile: Pile; var close: () -> Void
    var body: some View { VStack(alignment: .leading, spacing: 0) { HStack { VStack(alignment: .leading, spacing: 3) { Text(verbatim: pile.title).label(28).foregroundStyle(Tint.ink); Text(verbatim: ([pile.detail] + pile.totals.map(\.text)).joined(separator: "  ·  ")).type(12.5).foregroundStyle(Tint.soft) }; Spacer(); Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(pile.cards.map { URL(fileURLWithPath: $0.path) }) }.buttonStyle(QuietButton()); Button("Done", action: close).buttonStyle(QuietButton()).keyboardShortcut(.defaultAction) }.padding(20); Divider(); ScrollView { LazyVStack(spacing: 2) { ForEach(pile.cards) { c in Button { close(); m.viewer = ViewerState(cards: pile.cards, at: pile.cards.firstIndex(of: c) ?? 0) } label: { HStack(spacing: 12) { Thumb(card: c, size: 36); VStack(alignment: .leading, spacing: 1) { Text(verbatim: c.name).type(13, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Dots(items: [c.label, niceDate(c.day)]) }; Spacer(); if let a = c.amount { Text(verbatim: a.text).type(13, .semibold).foregroundStyle(Tint.ink) } }.padding(.horizontal, 12).padding(.vertical, 6).contentShape(Rectangle()) }.buttonStyle(.plain) } }.padding(8) } }.frame(width: 600, height: 520).background(Tint.page) }
}

// MARK: File map: every file is a letter in the hole of its folder. Folders with more files get wider holes.

struct MapPage: View {
    @Environment(AppModel.self) var m; @State private var bySize = false
    var body: some View {
        let cards = m.cards.filter { !$0.folder.isEmpty }
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) { Title("File Map") { Text("\(files(cards.count)). Each letter is one file. Point at one to see it, click to look.") }; Spacer(); Tabs(items: [(false, "By number", 0), (true, "By size on disk", 0)], at: $bySize, size: 16).padding(.top, 14) }
            if cards.isEmpty { Empty(title: "The map is empty", text: "Sort a folder and its files take their places here.") } else {
                Flow(spacing: 18) { ForEach(Post.allCases, id: \.self) { k in HStack(spacing: 6) { LetterView(kind: k).frame(width: 14, height: 10); Text(k.name).type(12.5).foregroundStyle(Tint.soft) } } }
                GeometryReader { g in MapWall(cards: cards, size: g.size, bySize: bySize) }
                    .accessibilityElement().accessibilityLabel(Text("Map of \(files(cards.count)). Use All Files for a list."))
            }
        }.padding(.horizontal, 32).padding(.top, 4).padding(.bottom, 24).frame(maxWidth: 1500).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
private struct MapWall: View {
    @Environment(AppModel.self) var m; @Environment(\.textScale) var k; var cards: [Card]; var size: CGSize; var bySize: Bool; @State private var over: (Card, CGRect)?; @State private var plan = Plan()
    struct Field { var name: String; var hole: CGRect; var letters: [(Card, CGRect)] }
    /// The places are worked out once for each list and size, not once for each move of the pointer.
    final class Plan { var key = 0; var fields: [Field] = []; var letter = CGSize.zero }
    private let gap: CGFloat = 6; private var low: CGFloat { 26 * k }
    var body: some View {
        let l = fields()
        ZStack(alignment: .topLeading) {
            Canvas { ctx, s in
                let box = CGRect(origin: .zero, size: s); ctx.clip(to: Path(roundedRect: box, cornerRadius: 4)); ctx.fill(Path(box), with: .color(Tint.frame)); ctx.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: 2.5)), with: .color(Tint.frameTop))
                var sheets: [Post: Path] = [:], folds: [Post: Path] = [:]
                for f in l {
                    let h = f.hole; ctx.fill(Path(roundedRect: h, cornerRadius: 2), with: .color(Tint.hole)); ctx.fill(Path(CGRect(x: h.minX, y: h.maxY - low, width: h.width, height: low)), with: .color(Tint.frameLow))
                    ctx.fill(Path(CGRect(x: h.minX, y: h.minY, width: h.width, height: h.height * 0.4)), with: .linearGradient(Gradient(colors: [.black.opacity(0.6), .clear]), startPoint: h.origin, endPoint: CGPoint(x: h.minX, y: h.minY + h.height * 0.4)))
                    for (c, r) in f.letters { let p = Post.of(c); sheets[p, default: Path()].addPath(Letter.sheet(r)); folds[p, default: Path()].addPath(Letter.fold(r)) }
                }
                for p in Post.allCases { if let q = sheets[p] { ctx.fill(q, with: .color(p.color)) }; if let q = folds[p] { ctx.stroke(q, with: .color(p.fold), lineWidth: max(0.7, plan.letter.width / 18)) } }
            }
            ForEach(l, id: \.name) { f in Plate(f.name, f.letters.count).frame(width: f.hole.width - 8, height: low - 6).offset(x: f.hole.minX + 4, y: f.hole.maxY - low + 3).allowsHitTesting(false) }
            if let (c, r) = over { RoundedRectangle(cornerRadius: 2).strokeBorder(.white, lineWidth: 2).frame(width: r.width + 6, height: r.height + 6).offset(x: r.minX - 3, y: r.minY - 3).allowsHitTesting(false); note(c, r) }
        }.contentShape(Rectangle())
            .onContinuousHover { p in if case .active(let q) = p { let hit: (Card, CGRect)? = l.first { $0.hole.contains(q) }?.letters.min { hypot($0.1.midX - q.x, $0.1.midY - q.y) < hypot($1.1.midX - q.x, $1.1.midY - q.y) }.flatMap { x -> (Card, CGRect)? in hypot(x.1.midX - q.x, x.1.midY - q.y) < 24 ? x : nil }; if hit?.0.path != over?.0.path { over = hit } } else { over = nil } }
            .onTapGesture { if let o = over?.0 { m.viewer = ViewerState(cards: [o], at: 0) } }.contextMenu { if let o = over?.0 { FileMenu(card: o) { m.viewer = ViewerState(cards: [o], at: 0) } } }
            .onChange(of: cards.count) { over = nil }.onChange(of: size) { over = nil }.onReceive(NotificationCenter.default.publisher(for: .init("TidyPoint"))) { _ in over = l.first?.letters.last }
    }
    private func note(_ c: Card, _ r: CGRect) -> some View {
        let w: CGFloat = 280, h: CGFloat = 82, above = r.minY > h + 14
        return HStack(spacing: 11) { Standing(card: c, width: 74, height: 64); VStack(alignment: .leading, spacing: 2) { Text(verbatim: c.name).label(16).foregroundStyle(Tint.onPlate).lineLimit(2).truncationMode(.middle); Text(verbatim: "\(niceDate(c.day)), \(sizeText(c.size))").type(12).foregroundStyle(Tint.plateSoft); Text(verbatim: c.folder.replacingOccurrences(of: "/", with: " › ")).type(12).foregroundStyle(Tint.plateSoft).lineLimit(1) }; Spacer(minLength: 0) }
            .padding(9).frame(width: w, height: h).background(RoundedRectangle(cornerRadius: 3).fill(Tint.plate).shadow(color: .black.opacity(0.45), radius: 12, y: 5)).offset(x: max(6, min(size.width - w - 6, r.midX - 40)), y: above ? r.minY - h - 9 : r.maxY + 9).allowsHitTesting(false)
    }
    private func weight(_ c: [Card]) -> CGFloat { bySize ? CGFloat(Double(c.reduce(0) { $0 + $1.size }).squareRoot()) : CGFloat(c.count) }
    private func fields() -> [Field] {
        _ = Face.label(12); var key = Hasher(); key.combine(size.width); key.combine(size.height); key.combine(bySize); key.combine(k); for c in cards { key.combine(c.path) }; let now = key.finalize(); if plan.key == now { return plan.fields }
        let g = Dictionary(grouping: cards) { String($0.folder.split(separator: "/").first ?? "") }.map { ($0.key, $0.value) }.sorted { weight($0.1) != weight($1.1) ? weight($0.1) > weight($1.1) : $0.0 < $1.0 }
        let font = NSFont(name: "BarlowCondensed-SemiBold", size: 15.5 * k) ?? .systemFont(ofSize: 14 * k), least: [CGFloat] = g.map { x in let name = (x.0 as NSString).size(withAttributes: [.font: font]).width; return (name + CGFloat(String(x.1.count).count) * 8 * k + 38).rounded(.up) }, all = max(1, g.reduce(CGFloat(0)) { $0 + weight($1.1) })
        var best: (letter: CGFloat, rows: [Range<Int>], widths: [CGFloat])?
        for n in 1...max(1, min(9, g.count)) { // so many rows that the letters are as large as they can be
            let rows = split(g.map { weight($0.1) / all + 0.012 }, n); var widths: [CGFloat] = [], ok = true
            for r in rows { let room = size.width - gap * CGFloat(r.count + 1), need = least[r].reduce(0, +); if need > room, r.count > 1 { ok = false; break }; let sum = max(0.001, r.reduce(CGFloat(0)) { $0 + weight(g[$1].1) }); for i in r { widths.append(need > room ? room : least[i] + (room - need) * weight(g[i].1) / sum) } }
            guard ok else { continue }; let free = size.height - gap * CGFloat(rows.count + 1) - low * CGFloat(rows.count); var u: CGFloat = 84
            while u > 3 { let need = rows.reduce(CGFloat(0)) { $0 + CGFloat(lines(g, $1, widths, u)) * u * 0.8 + 14 }; if need <= free { break }; u *= 0.94 }
            if best == nil || u > best!.letter { best = (u, rows, widths) }
        }
        guard let best else { return [] }; let u = best.letter, v = u * 0.8, count = CGFloat(best.rows.count), used: [CGFloat] = best.rows.map { CGFloat(lines(g, $0, best.widths, u)) * v + 14 }
        let taken: CGFloat = gap * (count + 1) + low * count + used.reduce(0, +), extra = max(0, size.height - taken) / count, letter = CGSize(width: u * 0.84, height: u * 0.61)
        var out: [Field] = [], y = gap
        for (row, r) in best.rows.enumerated() {
            let h = used[row] + extra + low; var x = gap
            for i in r {
                let w = best.widths[i], hole = CGRect(x: x, y: y, width: w, height: h), n = max(1, Int((w - 12) / u)), foot = hole.maxY - low - 3
                var letters: [(Card, CGRect)] = []
                for (j, c) in g[i].1.sorted(by: { $0.day > $1.day }).enumerated() { letters.append((c, CGRect(origin: CGPoint(x: x + 7 + CGFloat(j % n) * u, y: foot - CGFloat(j / n + 1) * v + v * 0.18), size: letter))) }
                out.append(Field(name: g[i].0, hole: hole, letters: letters)); x += w + gap
            }
            y += h + gap
        }
        plan.key = now; plan.fields = out; plan.letter = letter; return out
    }
    private func lines(_ g: [(String, [Card])], _ r: Range<Int>, _ w: [CGFloat], _ u: CGFloat) -> Int { r.map { i in let n = max(1, Int((w[i] - 12) / u)); return (g[i].1.count + n - 1) / n }.max() ?? 1 }
    /// Cuts the list into rows of about the same weight, in order.
    private func split(_ w: [CGFloat], _ n: Int) -> [Range<Int>] {
        var out: [Range<Int>] = [], from = 0, left = w.reduce(0, +)
        for row in 0..<n { let rest = n - row; if rest == 1 { out.append(from..<w.count); break }; let aim = left / CGFloat(rest); var sum: CGFloat = 0, to = from; while to < w.count - (rest - 1), to == from || sum + w[to] / 2 < aim { sum += w[to]; to += 1 }; out.append(from..<to); left -= sum; from = to }
        return out
    }
}
