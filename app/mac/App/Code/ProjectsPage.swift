import SwiftUI
import TidyEngine

// Code Projects: what your code takes on the disk, what can be made again, and the worktrees.

/// Every sentence that explains a label.
/// An engine message in the language of the window.
func told(_ s: String?) -> String? { s.map { Bundle.main.localizedString(forKey: $0, value: $0, table: nil) } }
func words(_ r: DevReason) -> String {
    let d = r.detail
    switch r.code {
    case "link": return String(localized: "It is a link to another place.")
    case "tracked": return String(localized: "Files in it are committed to Git, so it is part of your work.")
    case "key": return String(localized: "It holds a key that may exist nowhere else: \(d)")
    case "yours": return String(localized: "It holds a file that no tool can make again: \(d)")
    case "repo": return String(localized: "Another repository is inside it, with work of its own: \(d)")
    case "cloud": return String(localized: "Part of it is only in the cloud, not on this Mac.")
    case "unread": return String(localized: "I could not read all of it.")
    case "git": return String(localized: "Git could not answer, so I can’t tell what is in it.")
    case "shown": return String(localized: "Git does not ignore it. Look inside before you clear it.")
    case "nogit": return String(localized: "This project has no Git, so nothing shows whether your own files are in it.")
    case "nolock": return String(localized: "There is no list of exact versions, so you may get other versions back.")
    case "program": return String(localized: "\(d) is running in this project now.")
    case "data": return String(localized: "It holds a database or settings: \(d)")
    case "rule": return Bundle.main.localizedString(forKey: d, value: d, table: nil)
    case "changed": return d == "1" ? String(localized: "1 file is not committed.") : String(localized: "\(d) files are not committed.")
    case "hidden": return String(localized: "Git was told not to look at some files that are changed here.")
    case "unfinished": return String(localized: "A \(d) is not finished.")
    case "locked": return d.isEmpty ? String(localized: "It is locked in Git.") : String(localized: "It is locked in Git: \(d)")
    case "alone": return String(localized: "It is on no branch, and its last commit is on no branch or tag.")
    case "secret": return String(localized: "It has its own secret or data file: \(d)")
    case "inside": return String(localized: "A folder in it has to stay: \(d)")
    case "submodules": return String(localized: "It has submodules.")
    case "outside": return String(localized: "It is outside your chosen folders: \(d)")
    case "unpushed": return d == "1" ? String(localized: "1 commit is only on this Mac. It stays in the repository.") : String(localized: "\(d) commits are only on this Mac. They stay in the repository.")
    case "unknown": return String(localized: "Git ignores files here that I don’t know: \(d)")
    case "checkInside": return String(localized: "Look at this folder in it first: \(d)")
    case "command": return String(localized: "Only the tool itself may clear this. Run: \(d)")
    case "open": return String(localized: "\(d) is running now and uses it.")
    case "squashed": return String(localized: "It came into the main branch as one commit. Its single commits are only on this branch.")
    case "shell": return String(localized: "A Terminal window is open in it.")
    default: return d
    }
}

extension Tint {
    /// Each language has its own colour, in the bar and in front of its name.
    static func language(_ l: String) -> Color {
        switch l {
        case "JavaScript and TypeScript": Color(0xB98A12, 0xECCB5E); case "Rust": Color(0xA5492B, 0xE0936C); case "Python": Color(0x2C5E9E, 0x7FB0F2); case "Go": Color(0x1D7F92, 0x5CC7D4); case "Swift and Objective-C": Color(0xC2562A, 0xF2A65E)
        case "Java and Kotlin": Color(0x7A4A9E, 0xB7A2F0); case "C and C++": Color(0x4A6170, 0x93ADBC); case "C# and .NET": Color(0x5A3E99, 0xA68CE6); case "PHP": Color(0x5B63A0, 0x9AA2E0); case "Ruby": Color(0x9B2335, 0xE3798A); case "Dart": Color(0x166A8F, 0x62B6DE)
        case "HTML and CSS": Color(0xB04C78, 0xEF98B8); case "Shell": Color(0x4F7A35, 0x97C878); case "Game engines": Color(0x3C4450, 0x9AA5B4)
        default: { let c = [Color(0x2C6B3F, 0x7FD09A), Color(0x7A4A9E, 0xC9A2E8), Color(0x8A5A00, 0xE3B765), Color(0x1D6E7F, 0x7CCBD6)]; return c[l.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % c.count] }()
        }
    }
}

struct ProjectsPage: View {
    @Environment(AppModel.self) var m; @State private var at: String?; @FocusState private var on: Bool
    var body: some View {
        @Bindable var p = m.projects
        ScrollViewReader { reader in
        Scroll {
            HStack(alignment: .top, spacing: 20) {
                Title("Code Projects") {
                    if p.list.isEmpty { Text("Packages, build output and old worktrees. A tick and one press send them to the Trash, and Undo brings them back.") }
                    else { Text("\(Text("Your code takes \(sizeText(p.total)). "))\(Text("\(sizeText(p.rebuildable)) can be made again").fontWeight(.semibold).foregroundStyle(Tint.ink)). \(Text("Ticked folders go to the Trash, and Undo brings them back."))") }
                }
                Spacer(minLength: 0)
                if p.reading { HStack(spacing: 9) { ProgressView().controlSize(.small); Text("\(p.list.count) read").type(12).monospacedDigit().foregroundStyle(Tint.soft); Button("Stop") { p.stop() }.buttonStyle(QuietButton()) }.padding(.top, 14) }
            }
            if p.roots.isEmpty { ProjectsIntro() } else {
                ViewThatFits(in: .horizontal) { HStack(alignment: .top, spacing: 14) { if !p.list.isEmpty { tabs(p) }; Spacer(minLength: 0); RootPills(flow: false) }; VStack(alignment: .leading, spacing: 10) { if !p.list.isEmpty { tabs(p) }; RootPills(flow: true) } }.id("tabs")
                if p.git == nil { Label("There is no Git on this Mac that I can ask, so every project that uses Git stays as it is. Xcode’s command line tools bring it.", systemImage: "info.circle").type(12.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) }
                if !p.list.isEmpty { content(p) } else if !p.reading { Empty(title: "No code here", text: "I found no project in these folders. Add the folder that holds yours.") }
                ReminderLine()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if p.pickedCount > 0 { PickBar().transition(.move(edge: .bottom).combined(with: .opacity)) } }
        .animation(.snappy(duration: 0.22), value: p.pickedCount > 0)
        .focusable().focused($on).focusEffectDisabled().onAppear { p.readIfOld(); Task { try? await Task.sleep(for: .milliseconds(400)); on = true } }
        .onChange(of: at) { if let at { withAnimation(.snappy(duration: 0.2)) { reader.scrollTo(at) } } }.onReceive(NotificationCenter.default.publisher(for: .init("TidyScroll"))) { n in reader.scrollTo(n.object as? String ?? "list", anchor: .top) }
        .onKeyPress(.downArrow) { step(1) }.onKeyPress(.upArrow) { step(-1) }.onKeyPress(.space) { toggle() }.onKeyPress(.return) { openIt() }
        }
    }
    @ViewBuilder private func content(_ p: ProjectsModel) -> some View { switch p.tab { case .projects: LanguageCard(); ProjectList(at: at).id("list"); case .trees: TreeList(at: at); case .work: WorkList(); case .branches: BranchList(); case .caches: CacheList() } }
    private func tabs(_ p: ProjectsModel) -> some View { Tabs(items: ProjectsModel.Tab.allCases.map { ($0, name($0), count(p, $0)) }, at: Binding(get: { p.tab }, set: { p.tab = $0; at = nil })) }
    private func name(_ t: ProjectsModel.Tab) -> LocalizedStringKey { switch t { case .projects: "Projects"; case .trees: "Worktrees"; case .work: "Unfinished"; case .branches: "Old Branches"; case .caches: "Shared Caches" } }
    private func count(_ p: ProjectsModel, _ t: ProjectsModel.Tab) -> Int { switch t { case .projects: p.list.filter { !$0.loose }.count; case .trees: p.trees.count + p.records.count; case .work: p.works.count; case .branches: p.branches.count; case .caches: p.caches?.count ?? 0 } }

    // MARK: Keys

    private var ids: [String] { let p = m.projects; return p.tab != .projects && p.tab != .trees ? [] : p.tab == .trees ? p.trees.map(\.id) : p.listed.flatMap { x in [x.id] + (p.open.contains(x.id) ? x.folders.map(\.id) : []) } }
    private func step(_ n: Int) -> KeyPress.Result { let l = ids; guard !l.isEmpty else { return .ignored }; let i = at.flatMap { l.firstIndex(of: $0) }; at = l[min(l.count - 1, max(0, i.map { $0 + n } ?? 0))]; return .handled }
    private func toggle() -> KeyPress.Result {
        let p = m.projects; guard let at else { return .ignored }
        if p.tab == .trees { if let t = p.trees.first(where: { $0.id == at }), t.state != .keep { p.tick(at, !p.picked.contains(at)) }; return .handled }
        if let x = p.list.first(where: { $0.id == at }) { p.tick(x, !x.folders.contains { p.picked.contains($0.id) }) } else if let f = p.list.lazy.flatMap(\.folders).first(where: { $0.id == at }), f.state != .keep { p.tick(at, !p.picked.contains(at)) }; return .handled
    }
    private func openIt() -> KeyPress.Result { let p = m.projects; guard let at, p.list.contains(where: { $0.id == at }) else { return .ignored }; if !p.open.insert(at).inserted { p.open.remove(at) }; return .handled }
}

/// Before the first folder: what this page does and the usual places to start.
private struct ProjectsIntro: View {
    @Environment(AppModel.self) var m
    var body: some View {
        let offers = m.projects.offers
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 26) {
                line("shippingbox", "Folders that tools can make again", "node_modules, target, .next, .venv and more than 50 others. Each one needs proof, not only the right name.")
                line("arrow.triangle.branch", "Worktrees you forgot", "What is not committed, not pushed or only there, before you decide.")
                line("arrow.uturn.backward", "Always a way back", "Everything goes to the Trash. Undo puts it back where it was.")
            }
            Tint.line.frame(height: 1)
            VStack(alignment: .leading, spacing: 11) {
                Text(offers.isEmpty ? "Where is your code? I look only in the folders you choose." : "Where is your code? These folders exist on your Mac. I look only in the ones you choose.").type(13).foregroundStyle(Tint.soft)
                Flow(spacing: 8) { ForEach(offers, id: \.self) { o in Button { m.projects.add(o) } label: { Label { Text(verbatim: "~" + o.dropFirst(AppModel.home.count)) } icon: { Image(systemName: "plus") } }.buttonStyle(QuietButton(tint: Tint.accent)) }; Button("Choose a Folder…") { m.projects.pick() }.buttonStyle(QuietButton()) }
            }
        }.padding(22).panel()
    }
    private func line(_ icon: String, _ t: LocalizedStringKey, _ d: LocalizedStringKey) -> some View { VStack(alignment: .leading, spacing: 7) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(Tint.accent).frame(height: 22); Text(t).label(18).foregroundStyle(Tint.ink); Text(d).type(12).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .topLeading).accessibilityElement(children: .combine) }
}

private struct RootPills: View {
    @Environment(AppModel.self) var m; var flow: Bool
    var body: some View { if flow { Flow(spacing: 8) { parts } } else { HStack(spacing: 8) { parts }.fixedSize() } }
    @ViewBuilder private var parts: some View {
        ForEach(m.projects.roots, id: \.self) { r in
            HStack(spacing: 7) { Image(systemName: "folder").font(.system(size: 11)).foregroundStyle(Tint.soft); Text(verbatim: r.hasPrefix(AppModel.home + "/") ? "~" + r.dropFirst(AppModel.home.count) : r).type(12, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle).frame(maxWidth: 260).fixedSize(horizontal: true, vertical: false)
                Button { m.projects.drop(r) } label: { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Tint.faint).frame(width: 18, height: 18).contentShape(Rectangle()) }.buttonStyle(.plain).say(String(localized: "Stop looking in \(baseOf(r))")) }
                .padding(.leading, 10).padding(.trailing, 5).frame(height: 31).panel()
        }
        Button { m.projects.pick() } label: { Label("Add Folder", systemImage: "plus") }.buttonStyle(LinkButton()).frame(height: 31).padding(.leading, 4)
    }
}

/// One bar for the whole disk space of your code, in the red frame. Striped can be made again, solid is yours.
private struct LanguageCard: View {
    @Environment(AppModel.self) var m; @State private var all = false
    var body: some View {
        let p = m.projects, l = p.languages, total = max(1, Double(p.total)), rest = p.history + p.other, shown = all ? l : Array(l.prefix(6))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) { Small("Space by language"); Spacer(); key(true, "can be made again"); key(false, "your own files") }
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(l.filter { Double($0.all) / total > 0.004 }) { x in
                        HStack(spacing: 0) { Hatch(color: Tint.language(x.name)).frame(width: max(0, (g.size.width - 24) * Double(x.made) / total)); Rectangle().fill(Tint.language(x.name)).frame(width: max(x.own > 0 ? 2 : 0, (g.size.width - 24) * Double(x.own) / total)) }
                            .opacity(p.language == nil || p.language == x.name ? 1 : 0.3).help("\(name(x.name)): \(sizeText(x.all))")
                    }
                    Rectangle().fill(Color.white.opacity(0.2)).help("Git history and other files: \(sizeText(rest))")
                }.environment(\.colorScheme, .dark)
            }.frame(height: 34).background(Tint.hole).clipShape(RoundedRectangle(cornerRadius: 2)).framed(6).accessibilityHidden(true)
            VStack(spacing: 2) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 18)], spacing: 0) { ForEach(shown) { x in row(x, p) } }
                HStack(spacing: 7) { Text("Git history").type(12).foregroundStyle(Tint.soft); Text(verbatim: sizeText(p.history)).type(12, .medium).monospacedDigit().foregroundStyle(Tint.ink); Text("Other files").type(12).foregroundStyle(Tint.soft).padding(.leading, 12); Text(verbatim: sizeText(p.other)).type(12, .medium).monospacedDigit().foregroundStyle(Tint.ink); Spacer(); if l.count > 6 { Button(all ? "Show Fewer" : "Show All \(l.count)") { withAnimation(.snappy(duration: 0.2)) { all.toggle() } }.buttonStyle(LinkButton()) } }.padding(.horizontal, 6).frame(height: 26)
            }
        }
    }
    private func key(_ made: Bool, _ t: LocalizedStringKey) -> some View { HStack(spacing: 6) { Group { if made { Hatch(color: Tint.soft) } else { Tint.soft } }.frame(width: 14, height: 12).clipShape(RoundedRectangle(cornerRadius: 1)); Text(t).type(12).foregroundStyle(Tint.soft) }.accessibilityElement(children: .combine) }
    private func row(_ x: ProjectsModel.Lang, _ p: ProjectsModel) -> some View {
        Button { p.language = p.language == x.name ? nil : x.name; p.tab = .projects } label: {
            HStack(spacing: 8) { Dab(color: Tint.language(x.name)); Text(verbatim: name(x.name)).type(12.5, .medium).foregroundStyle(Tint.ink).lineLimit(1); if p.language == x.name { Image(systemName: "line.3.horizontal.decrease.circle.fill").font(.system(size: 11)).foregroundStyle(Tint.accent) }; Spacer(minLength: 6)
                Text("\(sizeText(x.own)) yours").type(11.5).monospacedDigit().foregroundStyle(Tint.faint).lineLimit(1); Text(verbatim: x.made == 0 ? "–" : sizeText(x.made)).label(16.5).monospacedDigit().foregroundStyle(x.made == 0 ? Tint.faint : Tint.ink).frame(minWidth: 58, alignment: .trailing) }
                .padding(.horizontal, 6).frame(height: 26).background(RoundedRectangle(cornerRadius: 3).fill(p.language == x.name ? Tint.well : .clear)).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Show only projects with \(name(x.name))").accessibilityLabel(Text("\(name(x.name)): \(sizeText(x.made)) can be made again, \(sizeText(x.own)) yours")).accessibilityAddTraits(p.language == x.name ? .isSelected : [])
    }
    private func name(_ l: String) -> String { Bundle.main.localizedString(forKey: l, value: l, table: nil) }
}

/// The word and shape of a label. The colour only helps.
struct StatePill: View {
    var state: DevState
    var body: some View {
        let (t, i, c): (LocalizedStringKey, String, Color) = switch state { case .ready: ("Ready", "checkmark", Tint.good); case .check: ("Check first", "eye", Tint.warn); case .keep: ("Keep", "lock.fill", Tint.soft) }
        HStack(spacing: 5) { Image(systemName: i).font(.system(size: 9, weight: .bold)); Text(t).label(14) }.foregroundStyle(state == .check ? Tint.onYellow : c).padding(.horizontal, 7).padding(.vertical, 1.5).background(RoundedRectangle(cornerRadius: 2).fill(state == .check ? Tint.yellow : c.opacity(0.14))).fixedSize()
    }
}
/// A tick box in the app's own shape. The dash means "some of it".
struct Tick: View {
    var on: Bool; var some = false; var can = true; var name: String; var go: (Bool) -> Void
    var body: some View {
        Button { go(!(on || some)) } label: {
            ZStack { RoundedRectangle(cornerRadius: 2).fill(on || some ? Tint.button : Tint.panel); RoundedRectangle(cornerRadius: 2).strokeBorder(on || some ? .clear : Tint.faint, lineWidth: 1.4); if on || some { Image(systemName: on ? "checkmark" : "minus").font(.system(size: 10, weight: .heavy)).foregroundStyle(Tint.onMark) } }.frame(width: 18, height: 18).padding(6).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!can).opacity(can ? 1 : 0.3).accessibilityLabel(Text(verbatim: name)).accessibilityAddTraits(.isToggle).accessibilityValue(on ? Text("on") : some ? Text("partly on") : Text("off"))
    }
}

private struct ProjectList: View {
    @Environment(AppModel.self) var m; var at: String?
    var body: some View {
        @Bindable var p = m.projects; let l = p.listed, quiet = p.quiet, ready = p.ready
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Picker("Not touched for", selection: $p.age) { Text("Any time").tag(0); Text("Not touched for 30 days").tag(30); Text("Not touched for 90 days").tag(90); Text("Not touched for 180 days").tag(180) }.labelsHidden().fixedSize()
                Picker("Order", selection: $p.order) { Text("Largest first").tag(ProjectsModel.Order.size); Text("Oldest first").tag(ProjectsModel.Order.age); Text("By name").tag(ProjectsModel.Order.name) }.labelsHidden().fixedSize()
                if let l = p.language { Button { p.language = nil } label: { HStack(spacing: 5) { Text(verbatim: Bundle.main.localizedString(forKey: l, value: l, table: nil)); Image(systemName: "xmark").font(.system(size: 8, weight: .bold)) } }.buttonStyle(QuietButton(tint: Tint.accent)) }
                Spacer()
                Button("Tick All Ready (\(sizeText(ready.reduce(0) { $0 + $1.own })))") { p.tickReady() }.buttonStyle(QuietButton(tint: Tint.accent)).disabled(ready.isEmpty || p.reading)
            }
            if l.isEmpty { Text("No project fits this.").type(13).foregroundStyle(Tint.soft).padding(.vertical, 24).frame(maxWidth: .infinity) }
            if !l.isEmpty { let most = max(1, l.map(\.rebuildable).max() ?? 1); LazyVStack(spacing: 4) { ForEach(l) { ProjectCard(p: $0, at: at, most: most).id($0.id) } }.framed() }
            if !quiet.isEmpty {
                Button { withAnimation(.snappy(duration: 0.25)) { p.quietOpen.toggle() } } label: {
                    HStack(spacing: 7) { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(p.quietOpen ? 90 : 0)); Text(quiet.count == 1 ? "1 project has nothing to make again" : "\(quiet.count) projects have nothing to make again").label(15.5) }.foregroundStyle(Tint.soft).padding(.horizontal, 6).padding(.vertical, 5).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
}
private struct ProjectCard: View {
    @Environment(AppModel.self) var m; var p: DevProject; var at: String?; var most: Int64; @State private var over = false
    var body: some View {
        let q = m.projects, open = q.open.contains(p.id), ready = p.folders.filter { $0.state == .ready }, n = p.folders.filter { q.picked.contains($0.id) }.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Tick(on: n > 0 && n == p.folders.filter { $0.state != .keep }.count, some: n > 0, can: (!ready.isEmpty || n > 0) && !q.reading, name: String(localized: "Tick what is ready in \(p.name)")) { q.tick(p, $0) }
                Button { withAnimation(.snappy(duration: 0.2)) { if !q.open.insert(p.id).inserted { q.open.remove(p.id) } } } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) { Text(verbatim: p.name).label(19).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); if let w = p.worktreeOf { Text("worktree of \(baseOf(w))").type(11).foregroundStyle(Tint.faint).lineLimit(1) } }
                            HStack(spacing: 10) { ForEach(p.languages.prefix(3), id: \.self) { l in HStack(spacing: 5) { Dab(color: Tint.language(l), size: 8); Text(verbatim: Bundle.main.localizedString(forKey: l, value: l, table: nil)).type(11.5).foregroundStyle(Tint.soft) } }; if let d = p.lastWork { Text("worked on \(d.formatted(.relative(presentation: .named)))").type(11.5).foregroundStyle(Tint.faint) } }.lineLimit(1)
                        }
                        Spacer(minLength: 12)
                        if p.rebuildable > 0 { Hatch(color: Tint.language(p.languages.first ?? "")).frame(width: max(3, 190 * CGFloat(p.rebuildable) / CGFloat(most)), height: 14).clipShape(RoundedRectangle(cornerRadius: 1)).accessibilityHidden(true) }
                        VStack(alignment: .trailing, spacing: 1) { Text(verbatim: sizeText(p.rebuildable)).label(19).monospacedDigit().foregroundStyle(p.rebuildable == 0 ? Tint.faint : Tint.ink); Text("\(sizeText(p.ownTotal + p.history)) stays").type(11.5).monospacedDigit().foregroundStyle(Tint.faint) }.frame(minWidth: 92, alignment: .trailing)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Tint.faint).rotationEffect(.degrees(open ? 90 : 0)).opacity(p.folders.isEmpty ? 0 : 1)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(p.folders.isEmpty)
            }.padding(.leading, 8).padding(.trailing, 14).padding(.vertical, 8)
            if open { ForEach(p.folders) { f in Rectangle().fill(Tint.line).frame(height: 1).padding(.leading, 42); FolderLine(f: f, on: at == f.id).id(f.id) } }
        }.background(RoundedRectangle(cornerRadius: 2).fill(Tint.panel)).overlay { if n > 0 { RoundedRectangle(cornerRadius: 2).fill(Tint.mark.opacity(0.13)).allowsHitTesting(false) } }.overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(at == p.id ? .white : .clear, lineWidth: 2).allowsHitTesting(false))
            .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p.path)]) }; Button("Copy Path") { copyText(p.path) } }
    }
}
@MainActor func copyText(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string) }

private struct FolderLine: View {
    @Environment(AppModel.self) var m; var f: DevFolder; var on: Bool; @State private var copied = false
    var body: some View {
        let q = m.projects
        HStack(alignment: .top, spacing: 6) {
            Tick(on: q.picked.contains(f.id), can: f.state != .keep && !q.reading, name: String(localized: "Tick \(f.name)")) { q.tick(f.id, $0) }.padding(.top, -5)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 9) { Text(verbatim: f.name).type(13, .medium, .monospaced).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); StatePill(state: f.state); Text(verbatim: f.rule.tool).type(11.5).foregroundStyle(Tint.faint).lineLimit(1); Spacer(); Text(f.own + f.shared == 0 ? "" : f.own == 0 ? "shared" : "\(sizeText(f.own))").type(13, .medium).monospacedDigit().foregroundStyle(Tint.ink) }
                ForEach(f.reasons, id: \.self) { r in HStack(alignment: .firstTextBaseline, spacing: 7) { Circle().fill(f.state == .keep ? Tint.soft : Tint.warn).frame(width: 4, height: 4).offset(y: -2); Text(verbatim: words(r)).type(12).foregroundStyle(Tint.ink).fixedSize(horizontal: false, vertical: true) } }
                if f.shared > 0 { Text("\(sizeText(f.shared)) more is shared with a package store and stays on the disk.").type(11.5).foregroundStyle(Tint.soft) }
                if f.state != .keep {
                    HStack(spacing: 8) { Text("Get it back with").type(11.5).foregroundStyle(Tint.soft); Text(verbatim: f.rebuild).type(11.5, .regular, .monospaced).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle).textSelection(.enabled).padding(.horizontal, 7).frame(height: 20).background(RoundedRectangle(cornerRadius: 3).fill(Tint.well)); Button { copyText(f.rebuild); copied = true; Task { try? await Task.sleep(for: .seconds(1.4)); copied = false } } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 10.5)).foregroundStyle(copied ? Tint.good : Tint.soft).frame(width: 22, height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).say(String(localized: "Copy the command")) }
                    Text("You lose: \(Bundle.main.localizedString(forKey: f.rule.lose, value: f.rule.lose, table: nil))").type(11.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }.padding(.leading, 10).padding(.trailing, 38).padding(.vertical, 12).background(on ? Tint.mark.opacity(0.14) : .clear)
            .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: f.path)]) }; Button("Copy Path") { copyText(f.path) }; if let u = URL(string: f.rule.source) { Button("Read the Official Page") { NSWorkspace.shared.open(u) } } }
    }
}

// MARK: Worktrees

private struct TreeList: View {
    @Environment(AppModel.self) var m; var at: String?
    var body: some View {
        @Bindable var p = m.projects; let by = Dictionary(grouping: p.trees, by: \.repo).sorted { $0.value.reduce(0) { $0 + $1.own } > $1.value.reduce(0) { $0 + $1.own } }
        VStack(alignment: .leading, spacing: 14) {
            if p.trees.isEmpty, p.records.isEmpty { if p.reading { Text("Looking for worktrees…").type(13).foregroundStyle(Tint.soft).padding(.vertical, 24).frame(maxWidth: .infinity) } else { Empty(title: "No worktrees", text: "Your repositories have one working copy each.") } }
            ForEach(by, id: \.key) { repo, l in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) { Image(systemName: "arrow.triangle.branch").font(.system(size: 12, weight: .medium)).foregroundStyle(Tint.accent); Text(verbatim: baseOf(repo)).label(19).foregroundStyle(Tint.ink); Text(l.count == 1 ? "1 worktree" : "\(l.count) worktrees").type(12).foregroundStyle(Tint.soft); Spacer(); Text(verbatim: sizeText(l.reduce(0) { $0 + $1.own })).type(13, .medium).monospacedDigit().foregroundStyle(Tint.soft) }.padding(.horizontal, 16).padding(.vertical, 13)
                    ForEach(l) { t in Rectangle().fill(Tint.line).frame(height: 1); TreeLine(t: t, on: at == t.id).id(t.id) }
                }.panel()
            }
            if !p.records.isEmpty { Records() }
        }
        .confirmationDialog("Tidy Git’s record of this worktree?", isPresented: Binding(get: { p.tidy != nil }, set: { if !$0 { p.tidy = nil } }), presenting: p.tidy) { r in Button("Tidy Record") { Task { await p.dropRecord(r) } } } message: { r in Text(p.inTrash(r) == nil ? "Is it still in the Trash? After this, putting it back gives a broken worktree. This can’t be undone. The branch and its commits stay." : "The folder is gone from the Trash. This can’t be undone. The branch and its commits stay.") }
    }
}
private struct TreeLine: View {
    @Environment(AppModel.self) var m; var t: DevTree; var on: Bool
    var body: some View {
        let q = m.projects
        HStack(alignment: .top, spacing: 6) {
            Tick(on: q.picked.contains(t.id), can: t.state != .keep && !q.reading, name: String(localized: "Tick \(t.name)")) { q.tick(t.id, $0) }.padding(.top, -5)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 9) { Text(verbatim: t.name).type(13, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); StatePill(state: t.state); Spacer(); if t.inRoots { Text(verbatim: sizeText(t.own)).type(13, .medium).monospacedDigit().foregroundStyle(Tint.ink) } }
                Dots(items: [t.branch ?? String(localized: "no branch"), t.lastWork.map { String(localized: "worked on \($0.formatted(.relative(presentation: .named)))") } ?? "", t.merged == true ? String(localized: "everything in it is in the main branch") : t.merged == false ? String(localized: "not in the main branch yet") : ""]).lineLimit(1).truncationMode(.middle)
                ForEach(t.reasons, id: \.self) { r in HStack(alignment: .firstTextBaseline, spacing: 7) { Circle().fill(t.state == .keep ? Tint.soft : Tint.warn).frame(width: 4, height: 4).offset(y: -2); Text(verbatim: words(r)).type(12).foregroundStyle(Tint.ink).fixedSize(horizontal: false, vertical: true) } }
                if !t.inRoots { Button("Add Its Folder") { q.add(dirOf(t.path)) }.buttonStyle(LinkButton()) }
            }
        }.padding(.leading, 10).padding(.trailing, 16).padding(.vertical, 12).background(on ? Tint.mark.opacity(0.14) : .clear)
            .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: t.path)]) }; Button("Copy Path") { copyText(t.path) } }
    }
}
/// Worktrees that Git remembers and whose folder is gone.
private struct Records: View {
    @Environment(AppModel.self) var m
    var body: some View {
        let q = m.projects
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) { Text("Left-over records").label(19).foregroundStyle(Tint.ink); Text("The folders are gone, and Git still remembers them. While it does, their branches can’t be deleted.").type(12).foregroundStyle(Tint.soft) }.padding(16)
            ForEach(q.records) { r in
                Rectangle().fill(Tint.line).frame(height: 1)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) { Text(verbatim: baseOf(r.path)).type(13, .medium).foregroundStyle(Tint.ink); Dots(items: [baseOf(r.repo), r.branch ?? ""]) }; Spacer()
                    if r.ours { if q.inTrash(r) == true, let (run, op) = q.run(of: r) { Text("in the Trash").type(12).foregroundStyle(Tint.faint); Button("Put It Back") { Task { await m.undo(run.id, only: [op.i]) } }.buttonStyle(QuietButton(tint: Tint.accent)) } else { Button("Tidy Record…") { q.tidy = r }.buttonStyle(QuietButton()) } }
                    else { Text("TidyFiles did not move this one").type(12).foregroundStyle(Tint.faint); Button("Copy the Command") { copyText("git -C '\(r.repo.replacingOccurrences(of: "'", with: "'\\''"))' worktree remove '\(r.path.replacingOccurrences(of: "'", with: "'\\''"))'") }.buttonStyle(QuietButton()).help("Use it only if the folder is really gone, not on a disk that is unplugged.") }
                }.padding(.horizontal, 16).padding(.vertical, 11)
            }
        }.panel()
    }
}

// MARK: What is ticked, and the last look before it moves

struct PickBar: View {
    @Environment(AppModel.self) var m
    var body: some View {
        let q = m.projects
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) { Text(verbatim: folders(q.pickedCount)).label(19).foregroundStyle(Tint.ink); Text("up to \(sizeText(q.pickedSize))").type(12).monospacedDigit().foregroundStyle(Tint.soft).contentTransition(.numericText()) }
            Spacer(); Button("Clear Ticks") { q.picked = [] }.buttonStyle(QuietButton())
            if q.moving { ProgressView().controlSize(.small).frame(width: 120) } else { Button("Move to Trash…") { q.preview = true }.buttonStyle(MainButton()).keyboardShortcut(.delete, modifiers: .command) }
        }.padding(.horizontal, 32).padding(.vertical, 11).frame(maxWidth: 1164).frame(maxWidth: .infinity).background(Tint.side).overlay(alignment: .top) { Tint.frame.frame(height: 2) }.accessibilityElement(children: .contain)
    }
}
struct MoveSheet: View {
    @Environment(AppModel.self) var m
    var body: some View {
        let q = m.projects, f = q.pickedFolders, t = q.pickedTrees, c = q.pickedCaches, packs = f.contains { $0.0.rule.kind == .packages }, checks = f.filter { $0.0.state == .check }.count + t.filter { $0.state == .check }.count + c.filter { $0.state == .check }.count
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) { Heading(parts: ["\(folders(q.pickedCount)) ", "to the Trash"], size: 30); Text("Up to \(sizeText(q.pickedSize)) comes back when you empty the Trash. Until then, Undo puts everything back.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) }
            ScrollView { LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(t) { x in line(x.name, String(localized: "worktree of \(baseOf(x.repo))"), x.own, x.state) }
                ForEach(f, id: \.0.id) { x, p in line(p.name + " / " + x.name, x.rebuild, x.own, x.state) }
                ForEach(c) { x in line(told(x.rule.tool) ?? "", x.parts.map { "~" + $0.path.dropFirst(AppModel.home.count) }.joined(separator: ", "), x.own, x.state) }
            } }.frame(maxHeight: 300).fixedSize(horizontal: false, vertical: true).background(RoundedRectangle(cornerRadius: 3).fill(Tint.well))
            VStack(alignment: .leading, spacing: 7) {
                if checks > 0 { note("eye", checks == 1 ? "1 of them says “Check first”. You ticked it yourself." : "\(checks) of them say “Check first”. You ticked them yourself.") }
                if packs { note("pencil.slash", "Edits made by hand inside installed packages are lost with them.") }
                if !t.isEmpty { note("arrow.triangle.branch", "Branches and commits stay in their repository. Git keeps its record of each worktree, locked, so Undo works.") }
                note("arrow.clockwise", "Each folder is checked once more, just before it moves. If something changed, it stays.")
            }
            HStack { Spacer(); Button("Cancel") { q.preview = false }.buttonStyle(QuietButton()).keyboardShortcut(.cancelAction); Button("Move to Trash") { Task { await q.move() } }.buttonStyle(MainButton()).keyboardShortcut(.defaultAction) }
        }.padding(26)
    }
    private func note(_ i: String, _ t: LocalizedStringKey) -> some View { HStack(alignment: .firstTextBaseline, spacing: 9) { Image(systemName: i).font(.system(size: 11, weight: .medium)).foregroundStyle(Tint.accent).frame(width: 16); Text(t).type(12).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) } }
    private func line(_ n: String, _ d: String, _ s: Int64, _ state: DevState) -> some View { HStack(spacing: 10) { VStack(alignment: .leading, spacing: 2) { Text(verbatim: n).type(12.5, .medium).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Text(verbatim: d).type(11).foregroundStyle(Tint.soft).lineLimit(1).truncationMode(.middle) }; Spacer(); if state == .check { StatePill(state: state) }; Text(verbatim: sizeText(s)).type(12).monospacedDigit().foregroundStyle(Tint.soft) }.padding(.horizontal, 13).padding(.vertical, 7).accessibilityElement(children: .combine) }
}
