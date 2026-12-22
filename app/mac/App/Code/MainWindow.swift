import SwiftUI
import TidyEngine

struct RootView: View {
    @Environment(AppModel.self) var m
    var body: some View {
        @Bindable var m = m
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                if m.sidebar { Sidebar().frame(width: 218).transition(.move(edge: .leading)) }
                VStack(spacing: 0) { ToolRow().padding(.leading, m.sidebar ? 26 : 92).padding(.trailing, 26).frame(height: 44); PageView().frame(maxWidth: .infinity, maxHeight: .infinity).clipped() }
            }.blur(radius: covered ? 5 : 0).allowsHitTesting(!covered).accessibilityHidden(covered)
            if covered { Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { close() } }
            if let w = m.why { Sheet { WhySheet(state: w) } }
            if m.projects.preview { Sheet(width: 600) { MoveSheet() } }
            if m.viewer != nil { ViewerSheet() }
            if m.palette { Palette() }
            if m.welcome { Welcome() }
            VStack { Spacer(); ToastView() }.frame(maxWidth: .infinity)
        }
        .ignoresSafeArea().frame(maxWidth: .infinity, maxHeight: .infinity).background(Tint.page).tint(Tint.mark)
        .animation(.snappy(duration: 0.28), value: m.sidebar).animation(.snappy(duration: 0.25), value: m.why).animation(.snappy(duration: 0.25), value: m.viewer).animation(.snappy(duration: 0.2), value: m.palette)
        .onAppear { calm() }
        .onChange(of: m.welcome) { calm() }
        .onExitCommand { close() }
        .dropDestination(for: URL.self) { urls, _ in urls.filter { (try? m.disk.stat($0.path))?.isDir == true }.forEach { m.add($0.path) }; let f = urls.filter { (try? m.disk.stat($0.path))?.isFile == true }.map(\.path); if !f.isEmpty { Windows.open("rename"); Task { await m.startRename(f) } }; return true }
    }
    /// No text field takes the keys by itself, so the arrow keys and space work on the page.
    func calm() { Task { try? await Task.sleep(for: .milliseconds(250)); if !m.palette, m.query.isEmpty { NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true }?.makeFirstResponder(nil) } } }
    var covered: Bool { m.projects.preview || m.why != nil || m.viewer != nil || m.palette || m.welcome }
    func close() { if m.projects.preview { m.projects.preview = false } else if m.why != nil { m.why = nil } else if m.viewer != nil { m.viewer = nil } else if m.palette { m.palette = false } }
}

/// A card over the page.
struct Sheet<C: View>: View {
    var width: CGFloat = 520; @ViewBuilder var content: C
    var body: some View { content.frame(maxWidth: width).background(Tint.page).overlay(alignment: .top) { Tint.frame.frame(height: 4) }.clipShape(RoundedRectangle(cornerRadius: 3)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Tint.line)).shadow(color: .black.opacity(0.35), radius: 34, y: 16).padding(44).frame(maxWidth: .infinity, maxHeight: .infinity).transition(.scale(scale: 0.97).combined(with: .opacity)).accessibilityAddTraits(.isModal) }
}

struct PageView: View {
    @Environment(AppModel.self) var m
    var body: some View {
        switch m.page {
        case .folder(let r): SortPage(desk: m.desk(r)).id(r)
        case .search: SearchPage(); case .all: AllFilesPage(); case .together: TogetherPage(); case .map: MapPage(); case .projects: ProjectsPage(); case .today: TodayPage(); case .history: HistoryPage(); case .clean: CleanPage(); case .rules: RulesPage()
        case nil: Color.clear
        }
    }
}
/// Every page scrolls the same way, with the same margins.
struct Scroll<C: View>: View { var width: CGFloat = 1100; @ViewBuilder var content: C; var body: some View { ScrollView { VStack(alignment: .leading, spacing: 20) { content }.frame(maxWidth: width, alignment: .leading).padding(.horizontal, 32).padding(.top, 4).padding(.bottom, 60).frame(maxWidth: .infinity) }.scrollContentBackground(.hidden) } }

/// The signs at the top of every page. They have a row of their own, so nothing is behind them.
struct ToolRow: View {
    @Environment(AppModel.self) var m; @Environment(\.openSettings) var openSettings
    var body: some View {
        HStack(spacing: 2) {
            if !m.sidebar { b("sidebar.left", String(localized: "Show the sidebar")) { m.sidebar = true } }
            Spacer(minLength: 0)
            b("gearshape", String(localized: "Settings")) { openSettings() }
            b("arrow.clockwise", m.page == .clean || m.page == .projects ? String(localized: "Look again") : String(localized: "Read again")) { m.refresh() }
            b("command", String(localized: "Search, or tell it what to do (⌘K)")) { m.palette = true }
        }
    }
    func b(_ s: String, _ t: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: s).font(.system(size: 13, weight: .medium)).foregroundStyle(Tint.soft).frame(width: 30, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).say(t) }
}

struct Sidebar: View {
    @Environment(AppModel.self) var m; @FocusState private var typing: Bool
    var body: some View {
        @Bindable var m = m
        VStack(alignment: .leading, spacing: 0) {
            HStack { Spacer(); Button { m.sidebar = false } label: { Image(systemName: "sidebar.left").font(.system(size: 13, weight: .medium)).foregroundStyle(Tint.soft).frame(width: 30, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).say(String(localized: "Hide the sidebar")) }.frame(height: 44).padding(.trailing, 4)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(Tint.faint)
                TextField("Find a file by what’s in it", text: $m.query).textFieldStyle(.plain).type(12.5).focused($typing).onSubmit { m.page = .search }.accessibilityLabel("Find a file by what’s in it")
                if !m.query.isEmpty { Button { m.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Tint.faint) }.buttonStyle(.plain).say(String(localized: "Clear")) }
            }.padding(.horizontal, 8).frame(height: 29).background(RoundedRectangle(cornerRadius: 3).fill(Tint.panel)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(typing ? Tint.accent : Tint.line, lineWidth: typing ? 1.5 : 1)).padding(.horizontal, 4)
                .onChange(of: m.query) { if !m.query.isEmpty { m.page = .search } }.onChange(of: m.page) { if m.page == .search { typing = true } }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 1) {
                    title("Folders"); ForEach(m.sources) { s in SourceRow(source: s) }
                    title("Browse"); row(.all, "square.grid.2x2", "All Files"); row(.together, "rectangle.stack", "Together"); row(.map, "square.split.bottomrightquarter", "File Map"); row(.projects, "hammer", "Code Projects")
                    title("Activity"); row(.today, "sun.horizon", "Today", today); row(.history, "clock.arrow.circlepath", "History"); row(.clean, "sparkles", "Clean Up", m.clean.reduce(0) { $0 + $1.items.count }); row(.rules, "text.badge.checkmark", "Rules", m.offers.count)
                }.padding(.top, 6)
            }
            Button { m.addFolder() } label: { Label("Add Folder…", systemImage: "plus") }.buttonStyle(LinkButton()).padding(.vertical, 11).padding(.leading, 9)
            Tint.line.frame(height: 1).padding(.horizontal, 4); AutoRow()
            Text(m.settings.appleModel ? m.modelState.line : ModelState.off("").line).type(11.5).foregroundStyle(Tint.faint).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.leading, 9).padding(.bottom, 14)
        }.padding(.horizontal, 8).background(Tint.side)
    }
    var today: Int { let t = isoLocal(Date()); return m.filings.prefix { isoLocal($0.date) == t }.reduce(0) { $0 + $1.done.count } }
    func title(_ t: LocalizedStringKey) -> some View { Text(t).label(14).foregroundStyle(Tint.faint).padding(.top, 16).padding(.bottom, 4).padding(.leading, 9).accessibilityAddTraits(.isHeader) }
    func row(_ p: Page, _ icon: String, _ t: LocalizedStringKey, _ n: Int = 0) -> some View { SideRow(on: m.page == p, icon: icon, title: Text(t), count: n) { m.page = p } }
}
struct SideRow: View {
    var on: Bool; var icon: String; var title: Text; var count: Int; var go: () -> Void; @State private var over = false
    var body: some View {
        Button(action: go) {
            HStack(spacing: 9) { Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(on ? Tint.onMark : Tint.soft).frame(width: 18); title.label(16).foregroundStyle(on ? Tint.onMark : Tint.ink).lineLimit(1); Spacer(minLength: 4); if count > 0 { Text(count.formatted()).label(16).monospacedDigit().foregroundStyle(on ? Tint.onMark : Tint.soft) } }
                .padding(.horizontal, 10).frame(minHeight: 30).background(RoundedRectangle(cornerRadius: 3).fill(on ? Tint.mark : over ? Tint.well : .clear)).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }.accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct SourceRow: View {
    @Environment(AppModel.self) var m; var source: Source
    var body: some View {
        SideRow(on: m.page == .folder(source.path), icon: source.note == "practice" ? "graduationcap" : source.name == "Downloads" ? "arrow.down.circle" : source.name == "Desktop" ? "menubar.dock.rectangle" : "folder", title: source.note == "practice" ? Text("Practice folder") : Text(verbatim: source.name), count: m.desks[source.path]?.items.count ?? 0) { m.page = .folder(source.path) }
            .contextMenu {
                Button("Read Again") { Task { await m.read(source.path) } }; Button("Show in Finder") { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: source.path) }; Divider()
                if source.note == "practice" { Button("Remove the Practice Folder") { m.endPractice() } } else { Button("Stop Keeping This Folder Tidy") { m.remove(source) } }
            }
    }
}
struct AutoRow: View {
    @Environment(AppModel.self) var m
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: m.settings.auto ? "bolt.fill" : "bolt").font(.system(size: 13, weight: .semibold)).foregroundStyle(m.settings.auto ? Tint.warn : Tint.soft).frame(width: 18)
            HStack(alignment: .firstTextBaseline, spacing: 7) { Text("Auto-sort").label(16).foregroundStyle(Tint.ink); Text(m.settings.auto ? "Filing new files" : "Off").type(11.5).foregroundStyle(Tint.soft).lineLimit(1).minimumScaleFactor(0.8) }; Spacer(minLength: 2)
            Toggle("Sort new files as they arrive", isOn: Binding(get: { m.settings.auto }, set: { m.setAuto($0) })).toggleStyle(.switch).controlSize(.mini).labelsHidden().help("Files new downloads by themselves. Files that are there already wait for you.")
        }.padding(.horizontal, 10).padding(.vertical, 11)
    }
}

struct ToastView: View {
    @Environment(AppModel.self) var m; @State private var left = 1.0
    var body: some View {
        if let t = m.toast {
            HStack(spacing: 12) {
                ZStack { RoundedRectangle(cornerRadius: 2).fill(t.bad ? Tint.yellow : Tint.mark).frame(width: 20, height: 20); Image(systemName: t.bad ? "exclamationmark" : "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(t.bad ? Tint.onYellow : Tint.onMark) }
                VStack(alignment: .leading, spacing: 1) { Text(verbatim: t.text).type(13, .semibold).foregroundStyle(Tint.ink); if let d = t.detail { Text(verbatim: d).type(11.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) } }.frame(maxWidth: 420, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                if let r = t.run { Button("Undo") { m.toast = nil; Task { await m.undo(r) } }.buttonStyle(QuietButton(tint: Tint.accent)) }
                if let r = t.root, t.run != nil { Button("Show in Finder") { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: r) }.buttonStyle(QuietButton()) }
                Button { m.toast = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Tint.faint).frame(width: 22, height: 22).contentShape(Rectangle()) }.buttonStyle(.plain).say(String(localized: "Close"))
            }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 11).background(RoundedRectangle(cornerRadius: 3).fill(Tint.panel).shadow(color: .black.opacity(0.3), radius: 20, y: 8)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Tint.line))
                .overlay(alignment: .bottomLeading) { GeometryReader { g in Rectangle().fill(t.bad ? Tint.yellow : Tint.mark).frame(width: max(0, g.size.width * left), height: 3).offset(y: g.size.height - 3) } }
                .padding(.bottom, 26).transition(.move(edge: .bottom).combined(with: .opacity)).accessibilityElement(children: .contain)
                .task(id: t.id) { left = 1; AccessibilityNotification.Announcement(t.text).post(); withAnimation(.linear(duration: t.run != nil ? 12 : 7)) { left = 0 }; try? await Task.sleep(for: .seconds(t.run != nil ? 12 : 7)); if m.toast?.id == t.id { withAnimation { m.toast = nil } } }
        }
    }
}
