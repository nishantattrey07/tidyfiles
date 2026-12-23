import SwiftUI
import TidyEngine

/// The main page: loose files in the middle, folders around them, one button. Press it and each file flies to its place.
struct SortPage: View {
    @Environment(AppModel.self) var m; @Bindable var desk: Desk
    @State private var open: String?; @State private var frames: [String: CGRect] = [:]; @State private var width: CGFloat = 1000
    private var margin: CGFloat { width < 760 ? 22 : 34 }
    private var moving: Bool { desk.phase == .sorting }
    private var shown: [TrayItem] { desk.phase == .sorting || desk.phase == .sorted ? desk.landing : desk.items.filter { $0.on } }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    if desk.denied { denied } else if let r = desk.refused { Empty(title: "I left this folder alone", text: "\(r)") } else if nothing { Empty(title: "Nothing loose here", text: "Every file in this folder is in a folder already. New files show up here.") } else { board }
                    if !desk.left.isEmpty, desk.phase != .sorting { LeftAloneView(left: desk.left) }
                }.padding(.horizontal, margin).padding(.top, 64).padding(.bottom, 110).frame(maxWidth: 1280).frame(maxWidth: .infinity)
                    .coordinateSpace(.named("board")).overlayPreferenceValue(SlotKey.self) { a in GeometryReader { g in let f = a.mapValues { g[$0] }; PiecesLayer(items: shown, frames: f, desk: desk, motion: m.settings.motion).onChange(of: f, initial: true) { frames = f; if Shots.on { Shots.frames = f } } } }
            }.scrollContentBackground(.hidden).blur(radius: open == nil ? 0 : 7).allowsHitTesting(open == nil).accessibilityHidden(open != nil)
            if let f = open { Color.black.opacity(0.1).ignoresSafeArea().onTapGesture { open = nil }; Sheet(width: 640) { FolderSheet(desk: desk, folder: f) { open = nil } }.onExitCommand { open = nil } }
        }.animation(.snappy(duration: 0.25), value: open).frame(minWidth: 0, maxWidth: .infinity) // the window decides the width, never the columns inside
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: m.page) { open = nil }
        .onReceive(NotificationCenter.default.publisher(for: .init("TidyOpenCard"))) { n in open = n.object as? String }
    }
    private var nothing: Bool { desk.phase == .ready && desk.items.isEmpty }

    // MARK: Top line

    private var header: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                switch desk.phase {
                case .sorting: Heading(parts: [("Everything is going ", false), ("to its place", true)])
                case .sorted: Heading(parts: [("\(name) is ", false), ("in order", true)])
                case .idle, .reading: Heading(parts: [("Reading ", false), ("\(name)", true)])
                case .ready: Heading(parts: desk.items.isEmpty ? [("\(name) is ", false), ("tidy", true)] : [("\(name), ", false), ("ready to sort", true)])
                }
                HStack(spacing: 8) { StoneShape().fill(dot).frame(width: 9, height: 9); Text(verbatim: line).type(13).foregroundStyle(Tint.soft).contentTransition(.numericText()) }.accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            Group {
                switch desk.phase {
                case .sorting: Button("Sorting…") {}.buttonStyle(MainButton()).disabled(true)
                case .sorted: HStack(spacing: 10) { if let r = desk.runID { Button("Undo") { Task { await m.undo(r) } }.buttonStyle(QuietButton(tint: Tint.green)) }; if !desk.items.isEmpty { Button("See What’s Left") { Task { await m.read(desk.root) } }.buttonStyle(MainButton()) } }
                default: if !desk.items.isEmpty { let n = desk.ready.count, old = desk.phase == .ready && desk.madeFrom != m.number; Button(old ? "Updating the list…" : n == 1 ? "Sort 1 File" : "Sort \(n) Files") { Task { await m.sort(desk.root) } }.buttonStyle(MainButton()).disabled(desk.phase != .ready || n == 0 || old).help("Nothing moves before you press this") }
                }
            }.padding(.top, 4)
        }
    }
    private var name: String { m.title(desk.root, full: true) }
    private var dot: Color { switch desk.phase { case .sorted: Tint.green; case .ready: desk.waiting.isEmpty ? Tint.green : Tint.gold; default: Tint.gold } }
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
            if m.privatesLost { Text("I open no folder at the moment").type(19, .medium, .serif).foregroundStyle(Tint.ink); Text("The list of private folders can’t be read. Open Settings, Folders, and start a new list.").type(13).foregroundStyle(Tint.soft); Button("Try Again") { Task { await m.read(desk.root) } }.buttonStyle(QuietButton()) } else {
            Text("macOS has not let me look in this folder yet").type(19, .medium, .serif).foregroundStyle(Tint.ink)
            Text("Open System Settings, Privacy & Security, Files and Folders, and switch on this folder for TidyFiles. Then press Try Again.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true)
            HStack { Button("Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!) }.buttonStyle(MainButton()); Button("Try Again") { Task { await m.read(desk.root) } }.buttonStyle(QuietButton()) }
            }
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    // MARK: The board

    private var groups: [(String, [TrayItem])] {
        let d = Dictionary(grouping: shown, by: \.folder), order = FOLDERS + [HOLDING]
        func rank(_ f: String) -> Int { order.firstIndex(of: String(f.split(separator: "/").first ?? "")) ?? 50 }
        return d.sorted { rank($0.key) != rank($1.key) ? rank($0.key) < rank($1.key) : $0.key < $1.key }
    }
    /// Exact copies have a card of their own in the middle. A folder of that name without a copy is a folder like any other.
    private func isCopies(_ g: (String, [TrayItem])) -> Bool { nameKey(g.0) == nameKey(matchFolder(cleanFolder(m.settings.folderNames["Duplicates"] ?? "Duplicates"), desk.existing)) && g.1.contains { $0.copyOf != nil } }
    /// Equal columns. The pile lies over the two in the middle, and the folders fill all of them, so no column ends long before the others.
    private var board: some View {
        let all = groups, copies = all.first(where: isCopies), g = all.filter { !isCopies($0) }, small = width < 940, left = !small && g.count > 1 ? 1 : 0, right = g.isEmpty ? 0 : small || g.count < 5 ? 1 : 2, n = left + 2 + right
        let gap: CGFloat = small ? 12 : 16, one = max(120, (min(width, 1280) - margin * 2 - gap * CGFloat(n - 1)) / CGFloat(n)), offer = desk.phase == .ready ? m.offers.first : nil, asked = desk.openQuestions, always = desk.phase == .ready || desk.phase == .sorting ? desk.ask : nil, card: CGFloat = always != nil ? 112 : asked.first.map { 182 + CGFloat(min($0.files.count, 5)) * 34 } ?? 0, c = columns(g, left: left, n: n, wide: one, card: card + (copies.map { 74 + gap + Slots.height($0.1.count, one * 2 + gap - 22) } ?? 0))
        func stack(_ k: Int) -> some View { VStack(spacing: gap) { ForEach(c[k], id: \.0) { f, i in FolderCard(folder: f, items: i, desk: desk) { open = f } } }.frame(width: one) }
        @ViewBuilder func question() -> some View { // it keeps its room too when the sort starts
            if let always { OfferCard(offer: always) { desk.ask = nil }.opacity(desk.phase == .sorting ? 0 : 1).disabled(desk.phase == .sorting) } else if let q = asked.first { GroupCard(desk: desk, question: q, more: asked.count - 1).id(q.id).opacity(desk.phase == .sorting ? 0 : 1).disabled(desk.phase == .sorting) }
        }
        return HStack(alignment: .top, spacing: gap) {
            if left > 0 { stack(0) }
            VStack(spacing: gap) {
                Pool(desk: desk).frame(height: 380)
                if !desk.waiting.isEmpty { question() }
                if !desk.waiting.isEmpty { WaitCard(desk: desk) { open = "?" }.opacity(desk.phase == .sorting ? 0 : 1).disabled(desk.phase == .sorting) } // keeps its room, so nothing jumps when the sort starts
                if let copies { FolderCard(folder: copies.0, items: copies.1, desk: desk) { open = copies.0 } }
                if desk.waiting.isEmpty { question() }
                HStack(alignment: .top, spacing: gap) { stack(left); stack(left + 1) }
                if let offer { OfferCard(offer: offer) } // last, so no folder moves when it comes or goes
            }.frame(width: one * 2 + gap)
            ForEach(0..<right, id: \.self) { stack(left + 2 + $0) }
        }
    }
    /// Each folder goes into the column that is shortest so far, in order. Pictures begin on the left and the others on the right.
    private func columns(_ g: [(String, [TrayItem])], left: Int, n: Int, wide: CGFloat, card: CGFloat) -> [[(String, [TrayItem])]] {
        var out = [[(String, [TrayItem])]](repeating: [], count: n), high = (0..<n).map { $0 == left || $0 == left + 1 ? CGFloat(desk.waiting.isEmpty ? 396 : 483) + card : 0 }; let middle = [left, left + 1], sides = Array((left + 2)..<max(left + 2, n))
        func pictures(_ f: String) -> Bool { f.hasPrefix("Photos") || f.hasPrefix("Screenshots") }
        for x in g.filter({ pictures($0.0) }) + g.filter({ !pictures($0.0) }) {
            let may = pictures(x.0) && left > 0 ? [0] + middle : sides + middle + (left > 0 ? [0] : []), k = may.min { high[$0] < high[$1] } ?? left
            out[k].append(x); high[k] += 74 + Slots.height(x.1.count, wide - 22)
        }
        return out
    }
}

// MARK: Cards

struct SlotKey: PreferenceKey { static let defaultValue: [String: Anchor<CGRect>] = [:]; static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { _, b in b } } }
enum Slots {
    static let size: CGFloat = 30, gap: CGFloat = 5, rows = 3
    static func columns(_ w: CGFloat) -> Int { max(1, Int((w + gap) / (size + gap))) }
    static func rect(_ i: Int, in r: CGRect) -> CGRect? { let c = columns(r.width), y = i / c; return y < rows ? CGRect(x: r.minX + CGFloat(i % c) * (size + gap), y: r.minY + CGFloat(y) * (size + gap), width: size, height: size) : nil }
    static func height(_ n: Int, _ w: CGFloat) -> CGFloat { let r = min(rows, max(1, (n + columns(w) - 1) / columns(w))); return CGFloat(r) * (size + gap) - gap }
}
struct FolderCard: View {
    var folder: String; var items: [TrayItem]; var desk: Desk; var go: () -> Void; @State private var over = false; @State private var width: CGFloat = 170
    var body: some View {
        let last = folder.split(separator: "/").last.map(String.init) ?? folder, parent = folder.contains("/") ? folder.split(separator: "/").dropLast().joined(separator: " › ") : nil
        Button(action: go) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    ZStack { StoneShape().fill(Tint.stone(folder)).frame(width: 26, height: 26); Image(systemName: Tint.symbol(folder)).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white) }
                    VStack(alignment: .leading, spacing: 0) { Text(verbatim: last).type(13, .semibold).foregroundStyle(Tint.ink).lineLimit(1).minimumScaleFactor(width > 240 ? 1 : 0.75); if let parent { Text(verbatim: parent).type(10).foregroundStyle(Tint.faint).lineLimit(1) } }.frame(maxWidth: .infinity, alignment: .leading)
                    Counter(items: items, desk: desk)
                }
                Color.clear.frame(height: Slots.height(items.count, width)).frame(maxWidth: .infinity).anchorPreference(key: SlotKey.self, value: .bounds) { [folder: $0] }.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            }.padding(11).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tint.card.opacity(0.94)).shadow(color: .black.opacity(over ? 0.10 : 0.045), radius: over ? 10 : 4, y: over ? 4 : 2)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(over ? Tint.stone(folder).opacity(0.55) : Tint.cardEdge))
        }.buttonStyle(.plain).onHover { over = $0 }.accessibilityLabel(Text("\(folder), \(files(items.count)). Open to see their new names."))
    }
}
/// The number on a card. While files fly it counts the ones that have landed.
struct Counter: View {
    var items: [TrayItem]; var desk: Desk
    var body: some View { TimelineView(.animation(minimumInterval: 1 / 15, paused: desk.phase != .sorting)) { t in let n = desk.phase == .sorting ? items.filter { Flight.at(desk, $0.id, t.date) >= 1 }.count : items.count; Text(n.formatted()).type(12, .semibold).monospacedDigit().foregroundStyle(desk.phase == .sorted || n == items.count && desk.phase == .sorting ? Tint.green : Tint.soft) } }
}
struct WaitCard: View {
    var desk: Desk; var go: () -> Void; @State private var over = false
    var body: some View {
        Button(action: go) { HStack(spacing: 11) { ZStack { StoneShape().strokeBorderCompat(Tint.gold).frame(width: 28, height: 28); Text(verbatim: "?").type(14, .bold, .serif).foregroundStyle(Tint.gold) }; VStack(alignment: .leading, spacing: 2) { Text("\(desk.waiting.count) to check").type(13, .semibold).foregroundStyle(Tint.ink); Text("I’m not sure about these, so they stay until you say where they go.").type(11.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading) }; Spacer(); Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Tint.faint) }.padding(13).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tint.card)).overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(over ? Tint.gold : Tint.gold.opacity(0.4))) }.buttonStyle(.plain).onHover { over = $0 }
    }
}
extension Shape { func strokeBorderCompat(_ c: Color) -> some View { stroke(c, lineWidth: 1.6) } }
// MARK: The middle

struct Pool: View {
    @Environment(AppModel.self) var m; var desk: Desk
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear.anchorPreference(key: SlotKey.self, value: .bounds) { ["": $0] }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: desk.phase != .sorting)) { t in
                let done = desk.phase == .sorted ? 1 : desk.phase == .sorting ? Flight.total(desk.landing, desk.started, t.date) : 0
                ZStack { Medallion(counts: Dictionary(grouping: desk.landing, by: \.top).mapValues(\.count), done: done).opacity(desk.phase == .sorting || desk.phase == .sorted ? 1 : 0.55).padding(30) }
            }
            Group {
                switch desk.phase {
                case .sorted: Text("All in place").type(17, .medium, .serif).italic().foregroundStyle(Tint.green)
                case .sorting: TimelineView(.animation(minimumInterval: 1 / 12)) { t in label(desk.landing.filter { Flight.at(desk, $0.id, t.date) < 0.12 }.count) }
                case .reading(let n, let of) where of > 0: VStack(spacing: 6) { ProgressView(value: Double(n), total: Double(of)).progressViewStyle(.linear).tint(Tint.green).frame(width: 150); Text("Reading \(n) of \(of)").type(12).monospacedDigit().foregroundStyle(Tint.soft) }
                case .ready: label(desk.ready.count)
                default: EmptyView()
                }
            }.padding(.horizontal, 14).padding(.vertical, 7).background(Capsule().fill(Tint.card.opacity(0.92)).shadow(color: .black.opacity(0.07), radius: 6, y: 2)).padding(.bottom, 4)
        }
    }
    func label(_ n: Int) -> some View { Text(n == 1 ? "1 file to place" : "\(files(n)) to place").type(12.5, .medium).monospacedDigit().foregroundStyle(Tint.soft) }
}

/// When each piece leaves and lands.
enum Flight {
    static let one = 0.72
    static func spread(_ n: Int) -> Double { min(1.75, Double(n) * 0.06) }
    @MainActor static func at(_ d: Desk, _ id: String, _ now: Date) -> Double { guard let start = d.started, let i = d.order[id] else { return 0 }; return at(i, d.landing.count, now.timeIntervalSince(start)) }
    static func at(_ i: Int, _ n: Int, _ t: Double) -> Double { let lead = 0.12 + spread(n) * Double(i) / Double(max(1, n - 1)); return min(1, max(0, (t - lead) / one)) }
    static func total(_ l: [TrayItem], _ start: Date?, _ now: Date) -> Double { guard let start, !l.isEmpty else { return 0 }; let t = now.timeIntervalSince(start); return min(1, max(0, (t - 0.5) / (spread(l.count) + one - 0.2))) }
}
/// Draws every thumbnail: faint where it will go, bright where it is now. One canvas, so hundreds of files stay smooth.
struct PiecesLayer: View {
    var items: [TrayItem]; var frames: [String: CGRect]; var desk: Desk; var motion: Bool
    @State private var thumbs = Thumbs.shared; @Environment(\.accessibilityReduceMotion) var still; private let MAX = 260
    var body: some View {
        let list = Array(items.prefix(MAX)), slots = slotNumbers(items), waiting = desk.phase == .ready || isReading ? desk.items.filter { !$0.on }.prefix(40).map { $0 } : []
        TimelineView(.animation(paused: desk.phase != .sorting)) { t in
            Canvas { ctx, _ in
                _ = thumbs.turn; let now = desk.started.map { t.date.timeIntervalSince($0) } ?? 0, pool = frames[""] ?? .zero, n = list.count + waiting.count
                for (i, it) in list.enumerated() { // the places that wait for a piece
                    guard let f = frames[it.folder], let s = slots[it.id], let r = Slots.rect(s, in: f) else { continue }; let p = progress(i, list.count, now)
                    if p < 1 { ctx.opacity = 0.30 * (1 - p); draw(ctx, it, r, 0, gray: true); ctx.opacity = 1 }
                }
                for (i, it) in list.enumerated() {
                    let home = place(i, n, pool), p = progress(i, list.count, now); let f = frames[it.folder], slot = f.flatMap { f in slots[it.id].flatMap { Slots.rect($0, in: f) } }
                    let end = slot ?? f.map { CGRect(x: $0.maxX - 24, y: $0.maxY - 24, width: 20, height: 20) } ?? home
                    if p <= 0 { draw(ctx, it, home, turn(i)) } else if p >= 1 { if slot != nil { draw(ctx, it, end, 0) } } else {
                        let e = p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2, a = CGPoint(x: home.midX, y: home.midY), b = CGPoint(x: end.midX, y: end.midY), lift = min(120, hypot(b.x - a.x, b.y - a.y) * 0.28), c = CGPoint(x: (a.x + b.x) / 2, y: min(a.y, b.y) - lift + CGFloat(i % 5) * 9)
                        let q = 1 - e, x = q * q * a.x + 2 * q * e * c.x + e * e * b.x, y = q * q * a.y + 2 * q * e * c.y + e * e * b.y, k = home.width + (end.width - home.width) * e + sin(e * .pi) * 12
                        draw(ctx, it, CGRect(x: x - k / 2, y: y - k / 2, width: k, height: k), turn(i) * (1 - e) + sin(e * .pi) * (i % 2 == 0 ? 14 : -14), lifted: true)
                    }
                }
                for (k, it) in waiting.enumerated() { ctx.opacity = 0.75; draw(ctx, it, place(list.count + k, n, pool), turn(k + 3), mark: true); ctx.opacity = 1 }
                for (folder, f) in frames where !folder.isEmpty { // "+12" when a card holds more than it can show
                    let all = items.filter { $0.folder == folder }.count, room = Slots.columns(f.width) * Slots.rows
                    if all > room { let r = Slots.rect(room - 1, in: f)!; ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Tint.card.opacity(0.88))); ctx.draw(Text(verbatim: "+\(all - room + 1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(Tint.soft), at: CGPoint(x: r.midX, y: r.midY)) }
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true).task(id: items.count) { for i in items.prefix(MAX) + waiting { thumbs.want(i.card) } }
    }
    private var isReading: Bool { if case .reading = desk.phase { return true }; return false }
    private func progress(_ i: Int, _ n: Int, _ t: Double) -> Double { switch desk.phase { case .sorted: 1; case .sorting: !motion || (still && !Shots.on) ? 1 : Flight.at(i, n, t); default: 0 } }
    private func slotNumbers(_ l: [TrayItem]) -> [String: Int] { var c: [String: Int] = [:]; var o: [String: Int] = [:]; for i in l { o[i.id] = c[i.folder, default: 0]; c[i.folder, default: 0] += 1 }; return o }
    private func turn(_ i: Int) -> Double { [-7, 5, -3, 8, -5, 2, 6, -8][i % 8] }
    /// Rings of 8, 16, 24… around the middle: the same order as the stones.
    private func place(_ i: Int, _ n: Int, _ pool: CGRect) -> CGRect {
        guard pool.width > 0 else { return .zero }; if n == 1 { return CGRect(x: pool.midX - 32, y: pool.midY - 40, width: 64, height: 64) }
        var ring = 1; var first = 0; while i >= first + ring * 8 { first += ring * 8; ring += 1 }; var rings = 1; var room = 8; while room < n { rings += 1; room += rings * 8 }
        let inRing = min(ring * 8, n - first), R = min(pool.width, pool.height - 46) / 2 - 24, r = R * (CGFloat(ring) - 0.25) / (CGFloat(rings) - 0.25 + (rings == 1 ? 0.35 : 0)), size = max(20, min(54, 2.3 * R / CGFloat(rings * 2 + 1)))
        let a = Double(i - first) / Double(inRing) * 2 * .pi - .pi / 2 + Double(ring) * 0.2; return CGRect(x: pool.midX + cos(a) * r - size / 2, y: pool.midY - 20 + sin(a) * r - size / 2, width: size, height: size)
    }
    private func draw(_ g: GraphicsContext, _ it: TrayItem, _ r: CGRect, _ deg: Double, gray: Bool = false, lifted: Bool = false, mark: Bool = false) {
        var ctx = g; ctx.translateBy(x: r.midX, y: r.midY); ctx.rotate(by: .degrees(deg)); let b = CGRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height), shape = Path(roundedRect: b, cornerRadius: max(4, r.width * 0.17))
        if !gray { ctx.fill(shape.offsetBy(dx: 0, dy: lifted ? 5 : 1), with: .color(.black.opacity(lifted ? 0.16 : 0.09))) }
        ctx.fill(shape, with: .color(Tint.card))
        if let i = thumbs.image(it.card) { var c = ctx; c.clip(to: shape); if gray { c.addFilter(.grayscale(0.9)) }; let s = i.size, k = max(b.width / max(1, s.width), b.height / max(1, s.height)), w = s.width * k, h = s.height * k; c.draw(Image(nsImage: i), in: CGRect(x: -w / 2, y: h > b.height ? b.minY : -h / 2, width: w, height: h)) }
        else { ctx.fill(shape, with: .color(Tint.stone(it.folder).opacity(0.16))); ctx.draw(Text(Image(systemName: Tint.symbol(it.folder))).font(.system(size: r.width * 0.42)).foregroundStyle(Tint.stone(it.folder)), at: .zero) }
        ctx.stroke(shape, with: .color(mark ? Tint.gold : Tint.cardEdge), lineWidth: mark ? 1.4 : 0.8)
    }
}

struct LeftAloneView: View {
    var left: [LeftAlone]; @State private var open = false
    var body: some View {
        let l = left.filter { $0.kind != "folder" && $0.kind != "hidden" }, folders = left.filter { $0.kind == "folder" }.count
        if !l.isEmpty || folders > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation(.snappy) { open.toggle() } } label: { HStack(spacing: 6) { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(open ? 90 : 0)); Text("Left alone: \(l.count) items and \(folders) folders").type(12, .medium) }.foregroundStyle(Tint.soft).contentShape(Rectangle()) }.buttonStyle(.plain)
                if open { VStack(alignment: .leading, spacing: 5) { LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 20, alignment: .topLeading)], alignment: .leading, spacing: 12) { ForEach(l.prefix(40), id: \.name) { x in VStack(alignment: .leading, spacing: 1) { Text(verbatim: x.name).type(12, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle).help(Text(verbatim: x.name)); Text(verbatim: x.why).type(11.5).foregroundStyle(Tint.soft).lineLimit(2) } } }; if l.isEmpty { Text("Only folders. I sort loose files and never open up a folder you made.").type(12).foregroundStyle(Tint.soft) } }.padding(14).frame(maxWidth: .infinity, alignment: .leading).panel(12) }
            }
        }
    }
}
