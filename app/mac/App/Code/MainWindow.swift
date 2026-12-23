import SwiftUI
import TidyEngine

struct RootView: View {
    @Environment(AppModel.self) var m
    var body: some View {
        @Bindable var m = m
        ZStack(alignment: .topLeading) {
            Backdrop(season: m.settings.seasons ? .now : nil); MoneyWatch()
            HStack(spacing: 0) {
                if m.sidebar { Sidebar().frame(width: 218).transition(.move(edge: .leading)) }
                VStack(spacing: 0) { PageView().frame(maxWidth: .infinity, maxHeight: .infinity) }.overlay(alignment: .topLeading) { ToolPill().padding(.leading, m.sidebar ? 16 : 92).padding(.top, 12) }
            }.blur(radius: covered ? 7 : 0).allowsHitTesting(!covered).accessibilityHidden(covered)
            if covered { Color.black.opacity(0.14).ignoresSafeArea().onTapGesture { close() } }
            if let w = m.why { Sheet { WhySheet(state: w) } }
            if m.projects.preview { Sheet(width: 600) { MoveSheet() } }
            if m.privatesOpen { Sheet { PrivateFoldersSheet() } }
            if m.viewer != nil { ViewerSheet() }
            if m.palette { Palette() }
            if m.welcome { Welcome() }
            VStack { Spacer(); ToastView() }.frame(maxWidth: .infinity)
        }
        .ignoresSafeArea().frame(maxWidth: .infinity, maxHeight: .infinity).background(Tint.marble).tint(Tint.green)
        .animation(.snappy(duration: 0.28), value: m.sidebar).animation(.snappy(duration: 0.25), value: m.why).animation(.snappy(duration: 0.25), value: m.viewer).animation(.snappy(duration: 0.25), value: m.privatesOpen).animation(.snappy(duration: 0.2), value: m.palette)
        .onAppear { calm() }
        .onChange(of: m.welcome) { calm() }
        .onExitCommand { close() }
        .dropDestination(for: URL.self) { urls, _ in _ = m.refusePrivate(urls.map(\.path)); urls.filter { (try? m.disk.stat($0.path))?.isDir == true }.forEach { m.add($0.path) }; let f = urls.filter { (try? m.disk.stat($0.path))?.isFile == true }.map(\.path); if !f.isEmpty { Windows.open("rename"); Task { await m.startRename(f) } }; return true }
    }
    /// No text field takes the keys by itself, so the arrow keys and space work on the page.
    func calm() { Task { try? await Task.sleep(for: .milliseconds(250)); if !m.palette, m.query.isEmpty { NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true }?.makeFirstResponder(nil) } } }
    var covered: Bool { m.privatesOpen || m.projects.preview || m.why != nil || m.viewer != nil || m.palette || m.welcome }
    func close() { if m.projects.preview { m.projects.preview = false } else if m.why != nil { m.why = nil } else if m.viewer != nil { m.viewer = nil } else if m.palette { m.palette = false } else if m.privatesOpen { m.privatesOpen = false } }
}

/// A card over the page.
struct Sheet<C: View>: View {
    var width: CGFloat = 520; @ViewBuilder var content: C
    var body: some View { content.frame(maxWidth: width).background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Tint.marble).shadow(color: .black.opacity(0.28), radius: 40, y: 18)).overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Tint.cardEdge)).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)).padding(44).frame(maxWidth: .infinity, maxHeight: .infinity).transition(.scale(scale: 0.96).combined(with: .opacity)).accessibilityAddTraits(.isModal) }
}

struct PageView: View {
    @Environment(AppModel.self) var m
    var body: some View {
        switch m.page {
        case .folder(let r): SortPage(desk: m.desk(r)).id(r)
        case .search: SearchPage(); case .all: AllFilesPage(); case .together: TogetherPage(); case .spending: SpendingPage(); case .details: DetailsPage(); case .map: MapPage(); case .projects: ProjectsPage(); case .today: TodayPage(); case .history: HistoryPage(); case .clean: CleanPage(); case .rules: RulesPage()
        case nil: Color.clear
        }
    }
}
/// Every page scrolls the same way, with the same margins.
struct Scroll<C: View>: View { var width: CGFloat = 1000; @ViewBuilder var content: C; var body: some View { ScrollView { VStack(alignment: .leading, spacing: 22) { content }.frame(maxWidth: width, alignment: .leading).padding(.horizontal, 36).padding(.top, 66).padding(.bottom, 110).frame(maxWidth: .infinity) }.scrollContentBackground(.hidden) } }

struct ToolPill: View {
    @Environment(AppModel.self) var m; @Environment(\.openSettings) var openSettings
    var body: some View {
        HStack(spacing: 2) {
            if !m.sidebar { b("sidebar.left", String(localized: "Show the sidebar")) { m.sidebar = true } }
            b("gearshape", String(localized: "Settings")) { openSettings() }
            b("arrow.clockwise", m.page == .clean || m.page == .projects ? String(localized: "Look again") : String(localized: "Read again")) { m.refresh() }
            b("command", String(localized: "Search, or tell it what to do (⌘K)")) { m.palette = true }
        }.padding(3).glass()
    }
    func b(_ s: String, _ t: String, _ go: @escaping () -> Void) -> some View { Button(action: go) { Image(systemName: s).font(.system(size: 13, weight: .medium)).foregroundStyle(Tint.soft).frame(width: 32, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).say(t) }
}

struct Sidebar: View {
    @Environment(AppModel.self) var m; @FocusState private var typing: Bool
    var body: some View {
        @Bindable var m = m
        VStack(alignment: .leading, spacing: 0) {
            HStack { Spacer(); Button { m.sidebar = false } label: { Image(systemName: "sidebar.left").font(.system(size: 13, weight: .medium)).foregroundStyle(Tint.soft).frame(width: 30, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).say(String(localized: "Hide the sidebar")) }.frame(height: 52)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(Tint.faint)
                TextField("Find a file by what’s in it", text: $m.query).textFieldStyle(.plain).type(12.5).focused($typing).onSubmit { m.page = .search }.accessibilityLabel("Find a file by what’s in it")
                if !m.query.isEmpty { Button { m.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Tint.faint) }.buttonStyle(.plain).say(String(localized: "Clear")) }
            }.padding(.horizontal, 10).frame(height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Tint.card.opacity(0.75))).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(typing ? Tint.green : Tint.cardEdge, lineWidth: typing ? 1.5 : 1))
                .onChange(of: m.query) { if !m.query.isEmpty { m.page = .search } }.onChange(of: m.page) { if m.page == .search { typing = true } }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    title("Folders"); ForEach(m.sources) { s in SourceRow(source: s) }
                    SideRow(on: false, icon: m.privatesLost ? "exclamationmark.triangle" : "lock", title: Text("Private Folders"), count: m.privates.count) { m.privatesOpen = true }.help("Folders that TidyFiles never opens")
                    title("Browse"); row(.all, "square.grid.2x2", "All Files"); row(.together, "rectangle.stack", "Together"); row(.spending, "creditcard", "Spending", m.money.asks.count); row(.details, "tablecells", "Details"); row(.map, "square.split.bottomrightquarter", "File Map"); row(.projects, "hammer", "Code Projects")
                    title("Activity"); row(.today, "sun.horizon", "Today", today); row(.history, "clock.arrow.circlepath", "History"); row(.clean, "sparkles", "Clean Up", m.clean.reduce(0) { $0 + $1.items.count }); row(.rules, "text.badge.checkmark", "Rules", m.offers.count + m.olderRules.count)
                }.padding(.top, 6)
            }
            Button { m.addFolder() } label: { Label("Add Folder…", systemImage: "plus") }.buttonStyle(LinkButton()).padding(.vertical, 10)
            AutoCard()
            HStack(spacing: 6) { StoneShape().fill(m.modelState == .ready && m.settings.appleModel ? Tint.green : Tint.faint).frame(width: 10, height: 10); Text(m.settings.appleModel ? m.modelState.line : ModelState.off("").line).type(10.5).foregroundStyle(Tint.faint).lineLimit(2) }.padding(.top, 10).padding(.bottom, 14).accessibilityElement(children: .combine)
        }.padding(.horizontal, 14).background(Tint.side.opacity(0.82)).overlay(alignment: .trailing) { Rectangle().fill(Tint.cardEdge).frame(width: 1) }
    }
    var today: Int { let t = isoLocal(Date()); return m.filings.prefix { isoLocal($0.date) == t }.reduce(0) { $0 + $1.done.count } }
    func title(_ t: LocalizedStringKey) -> some View { Text(t).type(11, .semibold).foregroundStyle(Tint.faint).padding(.top, 14).padding(.bottom, 4).padding(.leading, 8).accessibilityAddTraits(.isHeader) }
    func row(_ p: Page, _ icon: String, _ t: LocalizedStringKey, _ n: Int = 0) -> some View { SideRow(on: m.page == p, icon: icon, title: Text(t), count: n) { m.page = p } }
}
struct SideRow: View {
    var on: Bool; var icon: String; var title: Text; var count: Int; var go: () -> Void; @State private var over = false
    var body: some View {
        Button(action: go) {
            HStack(spacing: 9) { Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(on ? Tint.green : Tint.soft).frame(width: 18); title.type(13, on ? .semibold : .regular).foregroundStyle(Tint.ink).lineLimit(1); Spacer(minLength: 4); if count > 0 { Text(count.formatted()).type(10.5, .semibold).monospacedDigit().foregroundStyle(on ? Tint.onGreen : Tint.soft).padding(.horizontal, 7).frame(minHeight: 17).background(Capsule().fill(on ? Tint.green : Tint.well)) } }
                .padding(.horizontal, 8).frame(minHeight: 30).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Tint.card : over ? Tint.well : .clear).shadow(color: .black.opacity(on ? 0.06 : 0), radius: 2, y: 1)).contentShape(Rectangle())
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
struct AutoCard: View {
    @Environment(AppModel.self) var m
    private var line: Text {
        let n = m.heldCount; if !m.settings.auto { return Text("Off") }; if m.sortingHeld, n > 0 { return Text("Sorting…") }; if m.settings.autoWhen == .once { return Text("Filing new files") }
        return n == 0 ? Text("No new files") : n == 1 ? Text("1 new file") : Text("\(n) new files")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                Image(systemName: m.settings.auto ? "bolt.fill" : "bolt").font(.system(size: 13, weight: .semibold)).foregroundStyle(m.settings.auto ? Tint.gold : Tint.faint)
                VStack(alignment: .leading, spacing: 1) { Text("Auto-sort").type(12.5, .semibold).foregroundStyle(Tint.ink); line.type(11).foregroundStyle(Tint.soft) }; Spacer()
                Toggle("Sort new files as they arrive", isOn: Binding(get: { m.settings.auto }, set: { m.setAuto($0) })).toggleStyle(.switch).controlSize(.mini).labelsHidden().help("Files new downloads by themselves. Files that are there already wait for you.")
            }
            if m.settings.auto, m.settings.autoWhen != .once, !m.nextText.isEmpty {
                Text("Next sort \(m.nextText)").type(11).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true)
                if m.heldCount > 0, !m.sortingHeld { Button("Sort Now") { Task { await m.sortHeld() } }.buttonStyle(LinkButton()) }
            }
        }.padding(11).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(m.settings.auto ? Tint.gold.opacity(0.13) : Tint.well))
    }
}

/// How long a message stays. Each message has a line of its own: it is as wide as that message and only shrinks, whatever stood there before.
private struct TimeLine: View {
    var seconds: Double; var tint: Color; @State private var left = 1.0
    var body: some View { Capsule().fill(tint).frame(height: 2).scaleEffect(x: left, anchor: .leading).onAppear { withAnimation(.linear(duration: seconds)) { left = 0 } }.accessibilityHidden(true) }
}
struct ToastView: View {
    @Environment(AppModel.self) var m
    var body: some View {
        if let t = m.toast {
            HStack(spacing: 12) {
                StoneShape().fill(t.bad ? Tint.red : Tint.green).frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 1) { Text(verbatim: t.text).type(13, .semibold).foregroundStyle(Tint.ink); if let d = t.detail { Text(verbatim: d).type(11.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) } }.frame(maxWidth: 420, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                if let r = t.run { Button("Undo") { m.toast = nil; Task { await m.undo(r) } }.buttonStyle(QuietButton(tint: Tint.green)) }
                if let r = t.root, t.run != nil { Button("Show in Finder") { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: r) }.buttonStyle(QuietButton()) }
                Button { m.toast = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Tint.faint).frame(width: 22, height: 22).contentShape(Rectangle()) }.buttonStyle(.plain).say(String(localized: "Close"))
            }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 11).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tint.card).shadow(color: .black.opacity(0.2), radius: 22, y: 8)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Tint.cardEdge))
                .overlay(alignment: .bottom) { TimeLine(seconds: t.run != nil ? 12 : 7, tint: t.bad ? Tint.red : Tint.green).id(t.id).padding(.horizontal, 16).padding(.bottom, 1) }
                .padding(.bottom, 26).transition(.move(edge: .bottom).combined(with: .opacity)).accessibilityElement(children: .contain)
                .task(id: t.id) { AccessibilityNotification.Announcement(t.text).post(); try? await Task.sleep(for: .seconds(t.run != nil ? 12 : 7)); if m.toast?.id == t.id { withAnimation { m.toast = nil } } }
        }
    }
}
