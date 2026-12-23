import SwiftUI
import TidyEngine

// MARK: History

struct HistoryPage: View {
    @Environment(AppModel.self) var m; @State private var open = Set<String>(); @State private var confirm = false
    var body: some View {
        let l = m.runs.filter { r in r.ops.contains { $0.state == .done || $0.state == .undone } }
        Scroll {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Every move, ", false), ("written down", true)]); Text("Undo puts files back where they were, with their old names.").type(13).foregroundStyle(Tint.soft) }; Spacer()
                if !l.isEmpty { HStack { Button("Tax Pack…") { m.page = .together; NotificationCenter.default.post(name: .init("TidyTab"), object: Pile.Sort.tax) }.buttonStyle(QuietButton()); Button("Export Receipts…") { m.page = .together; NotificationCenter.default.post(name: .init("TidyTab"), object: Pile.Sort.receipts) }.buttonStyle(QuietButton()) } }
            }
            if l.isEmpty { Empty(title: "No moves yet", text: "Each sort, rename and clean-up is listed here, and every one can be undone.") }
            LazyVStack(spacing: 14) { ForEach(l) { r in RunCard(run: r, open: open.contains(r.id)) { if open.contains(r.id) { open.remove(r.id) } else { open.insert(r.id) } } } }
            if l.count > 1 { HStack { Button("See Every File on the File Map") { m.page = .map }.buttonStyle(LinkButton()); Spacer(); Button("Forget Moves Older Than a Month…") { confirm = true }.buttonStyle(LinkButton(tint: Tint.soft)) } }
        }.confirmationDialog("Forget moves older than a month?", isPresented: $confirm) { Button("Forget Them") { m.forgetHistory(before: Date(timeIntervalSinceNow: -30 * 86400)) } } message: { Text("Your files stay where they are. You can no longer undo those moves. The records go to the Trash.") }
    }
}
struct RunCard: View {
    @Environment(AppModel.self) var m; var run: Run; var open: Bool; var toggle: () -> Void
    private var ops: [Op] { run.ops.filter { $0.state == .done || $0.state == .undone } }
    private var name: String { switch run.kind { case "auto": String(localized: "Filed as it arrived"); case "rename": String(localized: "New names"); case "clean": String(localized: "Cleaned up"); case "camera": String(localized: "Copied from a camera card"); case "command": String(localized: "Your command"); case "code": String(localized: "Cleared from code projects"); default: String(localized: "Sorted \(m.title(run.root))") } }
    var body: some View {
        let left = run.done.count, show = open ? ops : Array(ops.prefix(4))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) { VStack(alignment: .leading, spacing: 2) { Text(verbatim: name).type(15, .medium, .serif).foregroundStyle(Tint.ink); Text(verbatim: "\(run.kind == "code" ? folders(ops.count) : files(ops.count))  ·  \(when)\(left == 0 ? "  ·  \(String(localized: "undone"))" : "")").type(12).foregroundStyle(Tint.soft) }; Spacer(); if left > 0 { Button(left == ops.count ? "Undo" : "Undo the Other \(left)") { Task { await m.undo(run.id) } }.buttonStyle(QuietButton(tint: Tint.green)) } }.padding(15)
            Rectangle().fill(Tint.cardEdge).frame(height: 1)
            LazyVStack(spacing: 0) { ForEach(show) { o in OpRow(run: run, op: o) } }.padding(.vertical, 5)
            if ops.count > 4 { Button(open ? "Show Fewer" : "Show All \(ops.count)", action: toggle).buttonStyle(LinkButton()).padding(.horizontal, 15).padding(.bottom, 12).padding(.top, 3) }
        }.panel(16)
    }
    private var when: String { run.date.formatted(.relative(presentation: .named)) + ", " + run.date.formatted(date: .abbreviated, time: .shortened) }
}
struct OpRow: View {
    @Environment(AppModel.self) var m; var run: Run; var op: Op; @State private var over = false
    private var card: Card { let p = op.state == .undone ? (op.back ?? op.from) : op.to; if let c = m.shelf.cards[p] { return c }; var f = FileInfo(path: p); f.inode = op.inode; f.size = op.size; var c = Card(f, root: run.root); c.kind = op.note?.kind ?? "note"; return c }
    var body: some View {
        let c = card, new = op.to.isEmpty || op.folder ? baseOf(op.from) : baseOf(op.to), old = baseOf(op.from)
        HStack(spacing: 11) {
            if op.folder { Image(systemName: op.note?.kind == "worktree" ? "arrow.triangle.branch" : "folder").font(.system(size: 14, weight: .medium)).foregroundStyle(Tint.green).frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Tint.well)) } else { Thumb(card: c, size: 32) }
            VStack(alignment: .leading, spacing: 1) { if new != old { Text(verbatim: old).type(11.5).foregroundStyle(Tint.faint).strikethrough(op.state == .done).lineLimit(1).truncationMode(.middle) }; Text(verbatim: op.state == .undone ? old : new).type(13, .medium).foregroundStyle(op.state == .undone ? Tint.faint : Tint.green).lineLimit(1).truncationMode(.middle); if let w = op.undoWhy { Text(verbatim: w).type(11).foregroundStyle(Tint.red) } }.frame(maxWidth: .infinity, alignment: .leading)
            if op.state == .undone { Text("back where it was").type(11.5).foregroundStyle(Tint.faint) } else { if op.folder { Text(verbatim: "\(op.note?.folder ?? "")  ·  \(sizeText(op.size))").type(11.5).foregroundStyle(Tint.soft).lineLimit(1) } else { FolderPill(folder: op.note?.folder ?? "") } }
            HStack(spacing: 5) { if over, op.state == .done { if !op.folder { Button { m.why = WhyState(card: c, op: op) } label: { Image(systemName: "questionmark") }.buttonStyle(RoundButton(size: 25)).say(String(localized: "Why this name?")) }; Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: op.to)]) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(RoundButton(size: 25)).say(String(localized: "Show in Finder")); Button { Task { await m.undo(run.id, only: [op.i]) } } label: { Image(systemName: "arrow.uturn.backward") }.buttonStyle(RoundButton(size: 25)).say(String(localized: "Undo this one")) } }.frame(width: 88, alignment: .trailing)
        }.padding(.horizontal, 15).padding(.vertical, 5).contentShape(Rectangle()).background(over ? Tint.well : .clear).onHover { over = $0 }
            .contextMenu { if !op.folder { Button("Why This Name?") { m.why = WhyState(card: c, op: op) } }; Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: op.to)]) }; if op.state == .done { Button("Undo This One") { Task { await m.undo(run.id, only: [op.i]) } } } }
    }
}

// MARK: Clean up

struct CleanPage: View {
    @Environment(AppModel.self) var m; @State private var trash: [CleanItem]?
    var body: some View {
        let n = m.clean.reduce(0) { $0 + $1.items.count }, b = m.clean.reduce(Int64(0)) { $0 + $1.bytes }
        Scroll {
            VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Make some ", false), ("room", true)]); Text(m.cleaning && n == 0 ? "Looking through your folders…" : n == 0 ? "Nothing here looks like clutter." : "\(files(n)), \(sizeText(b)), that you may not need. Set them aside in one folder, or move them to the Trash. You can undo both.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) }
            if m.cleaning { ProgressView().controlSize(.small) } else if n == 0 { Empty(title: "Nothing to clear", text: "I look for installers you have used, exact copies, near-same photos, old screenshots, very large files and files you have not opened for months.") }
            ForEach(m.clean) { g in
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline) { Heading(parts: title(g.id), size: 18); Text(verbatim: "\(g.items.count) · \(sizeText(g.bytes))").type(12).foregroundStyle(Tint.faint); Spacer(); Button("Set All Aside") { Task { await m.setAside(g.items) } }.buttonStyle(LinkButton()); Button("Move All to Trash…") { trash = g.items }.buttonStyle(LinkButton(tint: Tint.soft)) }
                    LazyVStack(spacing: 8) { ForEach(g.items) { i in CleanRow(item: i) { trash = [i] } } }
                }
            }
        }
        .confirmationDialog(Text("Move \(files(trash?.count ?? 0)) to the Trash?"), isPresented: Binding(get: { trash != nil }, set: { if !$0 { trash = nil } })) { Button("Move to Trash", role: .destructive) { let l = trash ?? []; trash = nil; Task { await m.setAside(l, trash: true) } } } message: { Text("They stay in the Trash until you empty it. Undo is in History.") }
    }
    private func title(_ id: String) -> [(LocalizedStringKey, Bool)] { switch id { case "installers": [("Installers for ", false), ("apps you have", true)]; case "copies": [("Exact ", false), ("copies", true)]; case "alike": [("Nearly the same ", false), ("photo", true)]; case "screenshots": [("Old ", false), ("screenshots", true)]; case "large": [("Very ", false), ("large", true)]; default: [("Not opened for ", false), ("months", true)] } }
}
struct CleanRow: View {
    @Environment(AppModel.self) var m; var item: CleanItem; var trash: () -> Void; @State private var over = false
    var body: some View {
        let c = m.shelf.cards[item.file.path] ?? Card(item.file, root: "")
        HStack(spacing: 13) {
            Button { var l = [c]; if let k = item.keep, let x = m.shelf.cards[k] { l.append(x) }; m.viewer = ViewerState(cards: l, at: 0) } label: { Thumb(card: c, size: 40) }.buttonStyle(.plain).say(String(localized: "Look at it"))
            VStack(alignment: .leading, spacing: 2) { Text(verbatim: item.file.name).type(13.5, .semibold).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Text(verbatim: item.reason).type(12).foregroundStyle(Tint.soft).lineLimit(2) }.frame(maxWidth: .infinity, alignment: .leading)
            if over { Button("Keep") { m.settings.cleanIgnore.append(item.file.path); for i in m.clean.indices { m.clean[i].items.removeAll { $0.id == item.id } }; m.clean.removeAll { $0.items.isEmpty } }.buttonStyle(LinkButton(tint: Tint.soft)).help("Keep it, and don’t suggest it again") }
            Button("Set Aside") { Task { await m.setAside([item]) } }.buttonStyle(QuietButton()); Button(action: trash) { Image(systemName: "trash") }.buttonStyle(RoundButton()).say(String(localized: "Move to Trash…"))
        }.padding(12).panel(14).onHover { over = $0 }
    }
}

// MARK: Today

struct TodayPage: View {
    @Environment(AppModel.self) var m
    var body: some View {
        let t = isoLocal(Date()), runs = m.filings.filter { isoLocal($0.date) == t }, n = runs.reduce(0) { $0 + $1.done.count }, wait = m.sources.compactMap { m.desks[$0.path] }.filter { !$0.items.isEmpty }
        Scroll {
            VStack(alignment: .leading, spacing: 7) { Heading(parts: n == 0 ? [("A quiet day ", false), ("so far", true)] : [("\(files(n)) found ", false), (n == 1 ? "its place today" : "their place today", true)]); Text(Date().formatted(date: .complete, time: .omitted)).type(13).foregroundStyle(Tint.soft) }
            if let c = m.camera { CameraCard(plan: c) }
            ComingUp()
            HStack(spacing: 12) { stat("\(n)", "sorted today", Tint.green); stat("\(m.filings.filter { $0.date > Date(timeIntervalSinceNow: -7 * 86400) }.reduce(0) { $0 + $1.done.count })", "this week", Tint.blue); stat("\(wait.reduce(0) { $0 + $1.items.count })", "waiting for you", Tint.gold); Button { m.page = .clean } label: { stat(m.cleanedAt == nil ? String(localized: "Check") : sizeText(m.clean.reduce(0) { $0 + $1.bytes }), m.cleanedAt == nil ? "files you may not need" : "you may not need", Tint.red) }.buttonStyle(.plain) }
            week
            if !wait.isEmpty { VStack(alignment: .leading, spacing: 9) { Text("Waiting for you").type(12, .semibold).foregroundStyle(Tint.faint); ForEach(wait) { d in Button { m.page = .folder(d.root) } label: { HStack(spacing: 12) { StoneShape().fill(Tint.gold).frame(width: 20, height: 20); Text(verbatim: m.title(d.root)).type(13.5, .semibold).foregroundStyle(Tint.ink); Text(verbatim: [d.ready.isEmpty ? nil : String(localized: "\(d.ready.count) ready"), d.waiting.isEmpty ? nil : String(localized: "\(d.waiting.count) to check")].compactMap { $0 }.joined(separator: ", ")).type(12.5).foregroundStyle(Tint.soft); Spacer(); Image(systemName: "chevron.right").foregroundStyle(Tint.faint) }.padding(14).panel(14) }.buttonStyle(.plain) } } }
            if !runs.isEmpty { VStack(alignment: .leading, spacing: 9) { Text("Filed today").type(12, .semibold).foregroundStyle(Tint.faint); VStack(spacing: 0) { ForEach(runs.prefix(12)) { r in ForEach(r.done.prefix(8)) { OpRow(run: r, op: $0) } } }.padding(.vertical, 6).panel(16) } } else if wait.isEmpty { Empty(title: "Nothing filed yet today", text: "Turn on Auto-sort in the sidebar, and new files are filed as they arrive.") }
        }
    }
    private func stat(_ v: String, _ t: LocalizedStringKey, _ c: Color) -> some View { VStack(alignment: .leading, spacing: 5) { StoneShape().fill(c).frame(width: 13, height: 13); Text(verbatim: v).type(25, .medium, .serif).foregroundStyle(Tint.ink).lineLimit(1).minimumScaleFactor(0.6); Text(t).type(12).foregroundStyle(Tint.soft) }.padding(15).frame(maxWidth: .infinity, alignment: .leading).panel(14).accessibilityElement(children: .combine) }
    private var week: some View {
        let days = (0..<14).reversed().map { isoLocal(Date(timeIntervalSinceNow: -Double($0) * 86400)) }, by = Dictionary(grouping: m.filings, by: { isoLocal($0.date) }).mapValues { $0.reduce(0) { $0 + $1.done.count } }, top = max(1, days.map { by[$0] ?? 0 }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) { Text("The last two weeks").type(12, .semibold).foregroundStyle(Tint.faint); HStack(alignment: .bottom, spacing: 7) { ForEach(days, id: \.self) { d in let v = by[d] ?? 0; VStack(spacing: 5) { RoundedRectangle(cornerRadius: 4).fill(v == 0 ? Tint.well : d == days.last ? Tint.green : Tint.green.opacity(0.45)).frame(height: max(4, 74 * CGFloat(v) / CGFloat(top))); Text(verbatim: String(d.suffix(2))).type(10).foregroundStyle(Tint.faint) }.frame(maxWidth: .infinity).help("\(niceDate(d)): \(files(v))").accessibilityElement(children: .ignore).accessibilityLabel(Text("\(niceDate(d)): \(files(v))")) } }.frame(height: 98, alignment: .bottom) }.padding(16).panel(16)
    }
}
struct CameraCard: View { @Environment(AppModel.self) var m; var plan: CameraPlan
    var body: some View { HStack(spacing: 14) { Image(systemName: "sdcard").font(.system(size: 22)).foregroundStyle(Tint.stone("Photos")); VStack(alignment: .leading, spacing: 3) { Text("\(baseOf(plan.volume)) has \(photos(plan.steps.count)) that are new").type(14, .semibold).foregroundStyle(Tint.ink); Text("\(sizeText(plan.bytes)). I copy them into Photos by day and check each copy. The card stays as it is.").type(12).foregroundStyle(Tint.soft) }; Spacer(); if m.cameraBusy != nil { ProgressView().controlSize(.small) } else { Button("Not Now") { m.camera = nil }.buttonStyle(QuietButton()); Button("Copy Them") { Task { await m.bringPhotos() } }.buttonStyle(MainButton()) } }.padding(16).panel(16) } }

// MARK: Rules

struct RulesPage: View {
    @Environment(AppModel.self) var m; @State private var text = ""; @State private var changing: String?; @FocusState private var typing: Bool
    private var read: Result<Rule, RuleError>? { let t = text.trimmingCharacters(in: .whitespaces); guard t.count > 4 else { return nil }; do { return .success(try parseRule(t)) } catch { return .failure(error as! RuleError) } }
    var body: some View {
        @Bindable var m = m
        Scroll {
            VStack(alignment: .leading, spacing: 7) { Heading(parts: [("Rules in ", false), ("plain words", true)]); Text("A rule comes before everything else. The first one that fits a file wins.").type(13).foregroundStyle(Tint.soft) }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) { TextField("bank statements go to Finance by year", text: $text).textFieldStyle(.plain).type(15).focused($typing).onSubmit(add); if changing != nil { Button("Cancel") { changing = nil; text = "" }.buttonStyle(QuietButton()) }; Button(changing == nil ? "Add Rule" : "Save Rule", action: add).buttonStyle(MainButton()).disabled((try? read?.get()) == nil) }
                switch read { case .success(let r): let n = fits(r); HStack(spacing: 7) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Tint.green); Text("I read this as: \(explain(r))").type(12.5).foregroundStyle(Tint.ink); Text("Fits \(files(n)) now").type(12).foregroundStyle(Tint.faint) }
                case .failure(let e): HStack(spacing: 7) { Image(systemName: "questionmark.circle.fill").foregroundStyle(Tint.gold); Text(LocalizedStringKey(e.say)).type(12.5).foregroundStyle(Tint.soft) }
                case nil: Flow(spacing: 7) { ForEach(["bank statements go to Finance by year", "receipts from Swiggy go to Food by month", "leave .psd files alone", "anything that mentions “rent” goes to Home"], id: \.self) { s in Button { text = s; typing = true } label: { Text(verbatim: s).type(12).foregroundStyle(Tint.soft).padding(.horizontal, 10).frame(height: 25).background(Capsule().fill(Tint.well)) }.buttonStyle(.plain) } } }
            }.padding(18).panel(16)
            ForEach(m.offers) { OfferCard(offer: $0) }
            if m.settings.rules.isEmpty { Text("No rules yet. Move files of one kind or sender to the same folder twice, and I ask whether to do it always.").type(12.5).foregroundStyle(Tint.soft) }
            VStack(spacing: 8) { ForEach($m.settings.rules) { $r in HStack(spacing: 12) { Toggle(isOn: $r.on) { Text(verbatim: r.text) }.toggleStyle(.switch).controlSize(.mini).labelsHidden(); VStack(alignment: .leading, spacing: 2) { Text(verbatim: r.text).type(13.5, .medium).foregroundStyle(r.on ? Tint.ink : Tint.faint); Text(verbatim: explain(r)).type(11.5).foregroundStyle(Tint.soft) }; Spacer(); if m.settings.rules.first?.id != r.id { Button { if let i = m.settings.rules.firstIndex(where: { $0.id == r.id }), i > 0 { m.settings.rules.swapAt(i, i - 1) } } label: { Image(systemName: "arrow.up") }.buttonStyle(RoundButton()).say(String(localized: "Use this one earlier")) }; Button { text = r.text; changing = r.id; typing = true } label: { Image(systemName: "pencil") }.buttonStyle(RoundButton()).say(String(localized: "Change this rule")); Button { let id = r.id; if changing == id { changing = nil; text = "" }; m.settings.rules.removeAll { $0.id == id } } label: { Image(systemName: "xmark") }.buttonStyle(RoundButton()).say(String(localized: "Remove this rule")) }.padding(13).panel(14) } }
            if !m.settings.memory.sender.isEmpty || !m.settings.memory.kind.isEmpty { VStack(alignment: .leading, spacing: 8) { HStack { Text("What I learned from you").type(12, .semibold).foregroundStyle(Tint.faint); Spacer(); Button("Forget All of It") { let o = m.settings.memory; m.settings.memory = Memory(); m.settings.memory.offered = o.offered; m.settings.memory.later = o.later; m.offers = [] }.buttonStyle(LinkButton(tint: Tint.soft)) }; ForEach((m.settings.memory.sender.map { ($0.key.capitalizedFirst, $0.value) } + m.settings.memory.kind.map { ((KINDS[$0.key]?.plural ?? $0.key).capitalizedFirst, $0.value) }).sorted { $0.0 < $1.0 }, id: \.0) { k, v in HStack { Text(verbatim: k).type(12.5, .medium).foregroundStyle(Tint.ink); Image(systemName: "arrow.right").font(.system(size: 9)).foregroundStyle(Tint.faint); FolderPill(folder: v.folder); Text(v.n == 1 ? "seen once" : "seen \(v.n) times").type(11.5).foregroundStyle(Tint.faint); Spacer() } } }.padding(16).panel(16) }
        }
    }
    private func add() { if case .success(var r) = read { if let i = m.settings.rules.firstIndex(where: { $0.id == changing }) { r.id = m.settings.rules[i].id; r.on = m.settings.rules[i].on; m.settings.rules[i] = r } else { m.settings.rules.append(r) }; text = ""; changing = nil } }
    private func fits(_ r: Rule) -> Int { m.desks.values.flatMap(\.items).filter { matches(r.when, kind: $0.card.kind, ext: $0.card.ext, name: $0.card.name, text: $0.card.text, sender: $0.plan.sender ?? "", site: $0.card.site) }.count }
}
