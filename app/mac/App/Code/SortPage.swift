import SwiftUI
import TidyEngine

/// The main page: loose files in a pile, a wall with one pigeonhole for each folder, and one button. Press it and each file flies into its hole.
struct SortPage: View {
    @Environment(AppModel.self) var m; @Environment(\.textScale) var k; @Bindable var desk: Desk
    @State private var open: String?; @State private var frames: [String: CGRect] = [:]; @State private var size = CGSize(width: 1000, height: 760)
    private var shown: [TrayItem] { desk.phase == .sorting || desk.phase == .sorted ? desk.landing : desk.items.filter { $0.on } }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if desk.denied { denied } else if let r = desk.refused { Empty(title: "I left this folder alone", text: "\(r)") } else if nothing { Empty(title: "Nothing loose here", text: "Every file in this folder is in a folder already. New files show up here.") } else { board; if desk.phase == .ready, let o = m.offers.first { OfferCard(offer: o) } }
                    if !desk.left.isEmpty, desk.phase != .sorting { LeftAloneView(left: desk.left) }
                }.padding(.horizontal, margin).padding(.top, 4).padding(.bottom, 28).frame(maxWidth: 1500).frame(maxWidth: .infinity)
                    .overlayPreferenceValue(SlotKey.self) { a in GeometryReader { g in let f = a.mapValues { g[$0] }; PiecesLayer(items: shown, frames: f, desk: desk, motion: m.settings.motion).onChange(of: f, initial: true) { frames = f } } }
            }.scrollContentBackground(.hidden).blur(radius: open == nil ? 0 : 5).allowsHitTesting(open == nil).accessibilityHidden(open != nil)
            if let f = open { Color.black.opacity(0.3).padding(.top, -44).ignoresSafeArea().onTapGesture { open = nil }; Sheet(width: 640) { FolderSheet(desk: desk, folder: f) { open = nil } }.onExitCommand { open = nil } }
        }.animation(.snappy(duration: 0.25), value: open).onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onChange(of: m.page) { open = nil }
        .onReceive(NotificationCenter.default.publisher(for: .init("TidyOpenCard"))) { n in open = n.object as? String }
    }
    private var margin: CGFloat { size.width < 760 ? 22 : 32 }
    private var nothing: Bool { desk.phase == .ready && desk.items.isEmpty }

    // MARK: Top line

    private var header: some View {
        HStack(alignment: .top, spacing: 20) {
            Title(heading) { Text(verbatim: line).contentTransition(.numericText()) }
            Spacer(minLength: 0)
            Group {
                switch desk.phase {
                case .sorting: Button("Sorting…") {}.buttonStyle(MainButton(size: 20)).disabled(true)
                case .sorted: HStack(spacing: 10) { if let r = desk.runID { Button("Undo") { Task { await m.undo(r) } }.buttonStyle(QuietButton()) }; if !desk.items.isEmpty { Button("See What’s Left") { Task { await m.read(desk.root) } }.buttonStyle(MainButton()) } }
                default: if !desk.items.isEmpty { let n = desk.ready.count, old = desk.phase == .ready && desk.madeFrom != m.number; Button(old ? "Updating the list…" : n == 1 ? "Sort 1 File" : "Sort \(n) Files") { Task { await m.sort(desk.root) } }.buttonStyle(MainButton(size: 20)).disabled(desk.phase != .ready || n == 0 || old).help("Nothing moves before you press this") }
                }
            }.fixedSize().padding(.top, 10)
        }
    }
    private var heading: Heading {
        switch desk.phase {
        case .sorting: Heading(parts: ["Everything is going ", "to its place"])
        case .sorted: Heading(parts: ["\(name) is ", "in order"])
        case .ready where desk.items.isEmpty: Heading(parts: ["\(name) is ", "tidy"])
        default: Heading(verbatim: name)
        }
    }
    private var name: String { m.title(desk.root, full: true) }
    private var line: String {
        switch desk.phase {
        case .idle: return String(localized: "Looking…")
        case .reading(let n, let of): return of == 0 ? String(localized: "Looking…") : String(localized: "\(n) of \(files(of)) read on this Mac")
        case .sorting: return String(localized: "\(files(desk.landing.count)), each written down before it moves")
        case .sorted: return [String(localized: "Sorted \(files(desk.landing.count))"), desk.failures.isEmpty ? "" : String(localized: "\(desk.failures.count) stayed: \(desk.failures[0].1)")].filter { !$0.isEmpty }.joined(separator: " · ")
        case .ready:
            if desk.items.isEmpty { return String(localized: "No loose files") }; let f = Set(desk.ready.map(\.folder)).count
            var l = [String(localized: "\(files(desk.ready.count)) into \(folders(f))")]; if !desk.waiting.isEmpty { l.append(String(localized: "\(desk.waiting.count) to check")) }; if !desk.copies.isEmpty { l.append(plural(desk.copies.count, String(localized: "copy"), String(localized: "copies"))) }; if desk.looking { l.append(String(localized: "second look \(desk.looked.0) of \(desk.looked.1)")) }; return l.joined(separator: " · ")
        }
    }
    private var denied: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("macOS has not let me look in this folder yet").label(24).foregroundStyle(Tint.ink)
            Text("Open System Settings, Privacy & Security, Files and Folders, and switch on this folder for TidyFiles. Then press Try Again.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true)
            HStack { Button("Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!) }.buttonStyle(MainButton()); Button("Try Again") { Task { await m.read(desk.root) } }.buttonStyle(QuietButton()) }
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    // MARK: The board

    private var groups: [(String, [TrayItem])] {
        let d = Dictionary(grouping: shown, by: \.folder), order = FOLDERS + [HOLDING]
        func rank(_ f: String) -> Int { order.firstIndex(of: String(f.split(separator: "/").first ?? "")) ?? 14 }
        return d.sorted { rank($0.key) != rank($1.key) ? rank($0.key) < rank($1.key) : $0.key < $1.key }
    }
    /// All holes have the same size. Together they fill the page when they can, and the page scrolls when they can't.
    private var board: some View {
        let g = groups, pile: CGFloat = size.width < 760 ? 200 : 262, gap: CGFloat = 7, between: CGFloat = size.width < 760 ? 14 : 22
        let room = min(size.width, 1500) - margin * 2 - pile - between - gap, columns = max(2, Int(room / (150 * max(1, k) + gap))), rows = max(2, (g.count + columns - 1) / columns)
        let low = 88 + 24 * k, tall = min(196, max(low, ((size.height - 118 - 48 * k - gap) / CGFloat(rows) - gap).rounded(.down)))
        return HStack(alignment: .top, spacing: between) {
            PileCard(desk: desk) { open = "?" }.frame(width: pile, height: max(380, min(size.height - 118 - 48 * k, CGFloat(rows) * (tall + gap) + gap)))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: columns), spacing: gap) {
                ForEach(g, id: \.0) { f, i in FolderHole(folder: f, items: i, desk: desk) { open = f }.frame(height: tall) }
                ForEach(0..<max(0, rows * columns - g.count), id: \.self) { _ in Hole().clipShape(RoundedRectangle(cornerRadius: 2)).frame(height: tall) }
            }.framed(gap).frame(width: room + gap)
        }
    }
}

// MARK: The wall

struct SlotKey: PreferenceKey { static let defaultValue: [String: Anchor<CGRect>] = [:]; static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { _, b in b } } }
/// How files stand in a pigeonhole. The fuller the hole, the more files: 4 leave room, 84 fill it.
enum Stand {
    static let most = 16
    static func fit(_ s: CGSize, _ w: CGFloat, _ h: CGFloat) -> CGSize { let k = min(w / max(1, s.width), h / max(1, s.height)); return CGSize(width: s.width * k, height: s.height * k) }
    static func rect(_ slot: Int, of n: Int, _ own: CGSize, front: CGSize, in r: CGRect) -> CGRect {
        let w = min(r.width * 0.56, r.height * 1.05), h = r.height * 0.84, z = fit(own, w, h), f = fit(front, w, h).width, seen = min(n, most), full = CGFloat(min(1, (Double(n) / 84).squareRoot()))
        let used: CGFloat = max(0, r.width - 14 - f) * full, at: CGFloat = seen > 1 ? 1 - CGFloat(min(slot, seen - 1)) / CGFloat(seen - 1) : 0
        return CGRect(x: r.minX + 7 + used * at, y: r.maxY - z.height, width: z.width, height: z.height)
    }
}
struct FolderHole: View {
    var folder: String; var items: [TrayItem]; var desk: Desk; var go: () -> Void; @State private var over = false
    var body: some View {
        let (name, parent) = plateNames(folder)
        Button(action: go) {
            VStack(spacing: 0) {
                Tint.hole.anchorPreference(key: SlotKey.self, value: .bounds) { [folder: $0] }
                Plate(name, parent: parent) { Counter(items: items, desk: desk) }.padding(.horizontal, 4).padding(.vertical, 3).background(Tint.frameLow)
            }.clipShape(RoundedRectangle(cornerRadius: 2)).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.white, lineWidth: over ? 2 : 0)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }.help(Text(verbatim: folder.replacingOccurrences(of: "/", with: " › "))).accessibilityLabel(Text("\(folder), \(files(items.count)). Open to see their new names."))
    }
}
/// The number on a plate. While files fly it counts the ones that have landed.
struct Counter: View {
    var items: [TrayItem]; var desk: Desk
    var body: some View { TimelineView(.animation(minimumInterval: 1 / 15, paused: desk.phase != .sorting)) { t in Text(verbatim: (desk.phase == .sorting ? items.filter { Flight.at(desk, $0.id, t.date) >= 1 }.count : items.count).formatted()) } }
}
struct OfferCard: View {
    @Environment(AppModel.self) var m; var offer: RuleOffer
    var body: some View { HStack(spacing: 14) { VStack(alignment: .leading, spacing: 3) { Text(verbatim: offer.say).type(13, .medium).foregroundStyle(Tint.ink); Text("Do this from now on?").type(12).foregroundStyle(Tint.soft) }; Spacer(); Button("Yes, Make It a Rule") { m.accept(offer) }.buttonStyle(QuietButton(tint: Tint.accent)); Button("No") { m.decline(offer) }.buttonStyle(QuietButton()) }.padding(14).frame(maxWidth: .infinity, alignment: .leading).panel().overlay(alignment: .leading) { Tint.yellow.frame(width: 3) } }
}

// MARK: The pile

/// Loose files, as they lie. Below them: what waits for you.
struct PileCard: View {
    var desk: Desk; var check: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.clear.anchorPreference(key: SlotKey.self, value: .bounds) { ["": $0] }
                switch desk.phase {
                case .sorted where desk.items.isEmpty: VStack(spacing: 10) { MarkView(size: 38); Text("All in place").label(24).foregroundStyle(Tint.ink) }
                case .reading(let n, let of) where of > 0: VStack(spacing: 8) { ProgressView(value: Double(n), total: Double(of)).progressViewStyle(.linear).tint(Tint.mark).frame(width: 150); Text("Reading \(n) of \(of)").type(12).monospacedDigit().foregroundStyle(Tint.soft) }.padding(12).background(RoundedRectangle(cornerRadius: 3).fill(Tint.panel))
                default: EmptyView()
                }
            }.frame(maxHeight: .infinity)
            foot
        }.panel()
    }
    @ViewBuilder private var foot: some View {
        if !desk.waiting.isEmpty, desk.phase != .sorting {
            Tint.yellow.frame(height: 3)
            VStack(alignment: .leading, spacing: 9) {
                Sticker("\(desk.waiting.count) to check", size: 20)
                Text("I’m not sure about these, so they stay until you say where they go.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true)
                Button("Check Them", action: check).buttonStyle(QuietButton())
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            switch desk.phase {
            case .ready: note(desk.ready.count)
            case .sorting: TimelineView(.animation(minimumInterval: 1 / 12)) { t in note(desk.landing.filter { Flight.at(desk, $0.id, t.date) < 0.12 }.count) }
            default: EmptyView()
            }
        }
    }
    private func note(_ n: Int) -> some View { VStack(spacing: 0) { Tint.line.frame(height: 1); Text(n == 1 ? "1 file to place" : "\(files(n)) to place").label(16).monospacedDigit().foregroundStyle(Tint.soft).padding(.vertical, 10) } }
}

/// When each piece leaves and lands.
enum Flight {
    static let one = 0.72
    static func spread(_ n: Int) -> Double { min(1.75, Double(n) * 0.06) }
    @MainActor static func at(_ d: Desk, _ id: String, _ now: Date) -> Double { guard let start = d.started, let i = d.order[id] else { return 0 }; return at(i, d.landing.count, now.timeIntervalSince(start)) }
    static func at(_ i: Int, _ n: Int, _ t: Double) -> Double { let lead = 0.12 + spread(n) * Double(i) / Double(max(1, n - 1)); return min(1, max(0, (t - lead) / one)) }
    static func total(_ l: [TrayItem], _ start: Date?, _ now: Date) -> Double { guard let start, !l.isEmpty else { return 0 }; let t = now.timeIntervalSince(start); return min(1, max(0, (t - 0.5) / (spread(l.count) + one - 0.2))) }
}
/// Draws every file: loose in the pile, standing in a hole, or on its way. One canvas, so hundreds of files stay smooth.
struct PiecesLayer: View {
    var items: [TrayItem]; var frames: [String: CGRect]; var desk: Desk; var motion: Bool
    @State private var thumbs = Thumbs.shared; @Environment(\.accessibilityReduceMotion) var still; private let MAX = 260, SEEN = 140
    var body: some View {
        let list = Array(items.prefix(MAX)), slots = slotNumbers(items), by = Dictionary(grouping: items, by: \.folder), waiting = desk.phase == .idle ? [] : desk.items.filter { desk.phase == .sorted || !$0.on }.prefix(40).map { $0 }
        TimelineView(.animation(paused: desk.phase != .sorting)) { t in
            Canvas { ctx, _ in
                _ = thumbs.turn; let now = desk.started.map { t.date.timeIntervalSince($0) } ?? 0, pile = frames[""] ?? .zero, n = list.count
                let order = desk.phase == .sorting ? Dictionary(list.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a }) : [:]
                for (folder, f) in frames where !folder.isEmpty { // each hole, from the back to the front
                    guard let l = by[folder], f.height > 20 else { continue }; var c = ctx; c.clip(to: Path(f)); let front = size(l[0])
                    for s in stride(from: min(l.count, Stand.most) - 1, through: 0, by: -1) where desk.phase != .sorting || order[l[s].id].map({ progress($0, n, now) >= 1 }) ?? true { draw(c, l[s], Stand.rect(s, of: l.count, size(l[s]), front: front, in: f), 0) }
                    c.fill(Path(CGRect(x: f.minX, y: f.minY, width: f.width, height: f.height * 0.42)), with: .linearGradient(Gradient(colors: [.black.opacity(0.6), .clear]), startPoint: f.origin, endPoint: CGPoint(x: f.minX, y: f.minY + f.height * 0.42)))
                }
                if desk.phase != .sorted { for (i, it) in list.enumerated() where i >= n - SEEN && progress(i, n, now) <= 0 { let (r, a) = place(i, min(n, SEEN) + waiting.count, it, pile); draw(ctx, it, r, a) } }
                for (k, it) in waiting.enumerated() { let (r, a) = desk.phase == .sorted ? place(k, waiting.count, it, pile) : place(min(n, SEEN) + k, min(n, SEEN) + waiting.count, it, pile, whole: true); draw(ctx, it, r, a, mark: true) }
                guard desk.phase == .sorting else { return }
                for (i, it) in list.enumerated() { // on its way
                    let p = progress(i, n, now); guard p > 0, p < 1, let f = frames[it.folder], let l = by[it.folder] else { continue }
                    let (home, tilt) = place(i, min(n, SEEN) + waiting.count, it, pile), end = Stand.rect(slots[it.id] ?? 0, of: l.count, size(it), front: size(l[0]), in: f), e = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2, q = 1 - e
                    let a = CGPoint(x: home.midX, y: home.midY), b = CGPoint(x: end.midX, y: end.midY), c = CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - min(120, hypot(b.x - a.x, b.y - a.y) * 0.28) + CGFloat(i % 5) * 9), x = q * q * a.x + 2 * q * e * c.x + e * e * b.x, y = q * q * a.y + 2 * q * e * c.y + e * e * b.y, w = home.width + (end.width - home.width) * e, h = home.height + (end.height - home.height) * e
                    draw(ctx, it, CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), tilt * q + sin(e * .pi) * (i % 2 == 0 ? 10 : -10), lifted: true)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true).task(id: items.count) { for i in items.prefix(MAX) + waiting { thumbs.want(i.card) }; for l in by.values { for i in l.prefix(Stand.most) { thumbs.want(i.card) } } }
    }
    private func progress(_ i: Int, _ n: Int, _ t: Double) -> Double { switch desk.phase { case .sorted: 1; case .sorting: !motion || (still && !Shots.on) ? 1 : Flight.at(i, n, t); default: 0 } }
    private func slotNumbers(_ l: [TrayItem]) -> [String: Int] { var c: [String: Int] = [:]; var o: [String: Int] = [:]; for i in l { o[i.id] = c[i.folder, default: 0]; c[i.folder, default: 0] += 1 }; return o }
    private func size(_ i: TrayItem) -> CGSize { thumbs.image(i.card)?.size ?? CGSize(width: 40, height: 29) }
    /// Always the same number between 0 and 1 for the same place, so the pile lies still.
    private func chance(_ i: Int, _ k: Double) -> Double { let x = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return x - x.rounded(.down) }
    /// Where a file lies in the pile. The first files lie at the top. A few files make a low pile.
    private func place(_ i: Int, _ n: Int, _ it: TrayItem, _ p: CGRect, whole: Bool = false) -> (CGRect, Double) {
        guard p.width > 0 else { return (.zero, 0) }; let i = whole ? i : i % max(1, min(n, SEEN)), side: CGFloat = n < 8 ? 86 : n < 40 ? 72 : 58, z = Stand.fit(size(it), side, side)
        let high = min(p.height - side - 24, 30 + CGFloat(n) * 14), y = p.maxY - 12 - side / 2 - high * CGFloat(1 - pow((Double(i) + 0.5) / Double(max(1, n)), 0.8)), x = p.midX + CGFloat(chance(i, 1) + chance(i, 2) - 1) * (p.width - side - 20) * 0.5
        return (CGRect(x: x - z.width / 2, y: y - z.height / 2, width: z.width, height: z.height), (chance(i, 3) - 0.5) * 64)
    }
    private func draw(_ g: GraphicsContext, _ it: TrayItem, _ r: CGRect, _ deg: Double, lifted: Bool = false, mark: Bool = false) {
        var c = g; c.translateBy(x: r.midX, y: r.midY); if deg != 0 { c.rotate(by: .degrees(deg)) }; let b = CGRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height), shape = Path(roundedRect: b, cornerRadius: 1.5)
        c.fill(shape.offsetBy(dx: 0, dy: lifted ? 5 : 1.2), with: .color(.black.opacity(lifted ? 0.28 : 0.22)))
        if let i = thumbs.image(it.card) { c.fill(shape, with: .color(.white)); c.draw(Image(nsImage: i), in: b); c.stroke(shape, with: .color(.black.opacity(0.28)), lineWidth: 0.6) } else { Letter.draw(c, b, Post.of(it.folder)) }
        if mark { c.stroke(shape, with: .color(Tint.yellow), lineWidth: 2) }
    }
}

struct LeftAloneView: View {
    var left: [LeftAlone]; @State private var open = false
    var body: some View {
        let l = left.filter { $0.kind != "folder" && $0.kind != "hidden" }, folders = left.filter { $0.kind == "folder" }.count
        if !l.isEmpty || folders > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation(.snappy) { open.toggle() } } label: { HStack(spacing: 6) { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(open ? 90 : 0)); Text("Left alone: \(l.count) items and \(folders) folders").label(15.5) }.foregroundStyle(Tint.soft).contentShape(Rectangle()) }.buttonStyle(.plain)
                if open { VStack(alignment: .leading, spacing: 5) { ForEach(l.prefix(40), id: \.name) { x in HStack(alignment: .firstTextBaseline, spacing: 10) { Text(verbatim: x.name).type(12, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Text(verbatim: x.why).type(11.5).foregroundStyle(Tint.soft) } }; if l.isEmpty { Text("Only folders. I sort loose files and never open up a folder you made.").type(12).foregroundStyle(Tint.soft) } }.padding(14).frame(maxWidth: .infinity, alignment: .leading).panel() }
            }
        }
    }
}
