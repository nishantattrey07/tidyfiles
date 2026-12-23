import AppKit
import SwiftUI
import TidyEngine
import UserNotifications

// MARK: New names, from Finder's right-click or from the window

struct RenameWindow: View {
    @Environment(AppModel.self) var m; @Environment(\.dismissWindow) var dismiss; @State private var editing: String?; @State private var text = ""; @FocusState private var typing: Bool
    var body: some View {
        @Bindable var m = m; let on = m.rename.filter { $0.on && !$0.still }
        VStack(spacing: 0) {
            HStack(alignment: .bottom) { VStack(alignment: .leading, spacing: 5) { Heading(parts: m.renameBusy ? [("Reading ", false), ("your files", true)] : [(on.count == 1 ? "1 new " : "\(on.count) new ", false), (on.count == 1 ? "name" : "names", true)], size: 24); Text("The files stay in their folders. Click a name to change it.").type(12.5).foregroundStyle(Tint.soft) }; Spacer(); if m.renameBusy { ProgressView().controlSize(.small) }; Picker("Date", selection: $m.settings.dateAt) { Text("Date first").tag(DateAt.start); Text("Date last").tag(DateAt.end); Text("No date").tag(DateAt.none) }.labelsHidden().fixedSize().onChange(of: m.settings.dateAt) { m.rename = m.resettle(renameTray(m.rename.map(\.card), ctx: m.ctx)) } }.padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 16)
            Rectangle().fill(Tint.cardEdge).frame(height: 1)
            if m.rename.isEmpty, !m.renameBusy { Empty(title: "No files here", text: "In Finder, choose some files, right-click, and pick “Rename with TidyFiles”. You can also drop files on this window.") }
            ScrollView { LazyVStack(spacing: 4) { ForEach(m.rename) { it in row(it) } }.padding(12) }.frame(maxHeight: .infinity)
            Rectangle().fill(Tint.cardEdge).frame(height: 1)
            HStack { Text(m.rename.count > on.count ? m.rename.count - on.count == 1 ? "1 file keeps its name" : "\(m.rename.count - on.count) files keep their names" : "You can undo this in History.").type(12).foregroundStyle(Tint.soft); Spacer(); Button("Cancel") { m.rename = []; dismiss(id: "rename") }.buttonStyle(QuietButton()).keyboardShortcut(.cancelAction); Button(on.count == 1 ? "Rename 1 File" : "Rename \(on.count) Files") { Task { await m.renameNow(); dismiss(id: "rename") } }.buttonStyle(MainButton()).disabled(on.isEmpty || m.renameBusy).keyboardShortcut(.defaultAction) }.padding(16)
        }.background(Backdrop(season: m.settings.seasons ? .now : nil)).frame(minWidth: 560, minHeight: 380).ignoresSafeArea().tint(Tint.green)
            .dropDestination(for: URL.self) { u, _ in Task { await m.startRename(u.map(\.path)) }; return true }
    }
    private func row(_ it: TrayItem) -> some View {
        HStack(spacing: 12) {
            Toggle(isOn: Binding(get: { it.on }, set: { v in edit(it) { $0.on = v } })) { Text(verbatim: it.card.name) }.toggleStyle(.checkbox).labelsHidden(); Thumb(card: it.card, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                if editing == it.id { TextField("New name", text: $text).textFieldStyle(.plain).type(13.5, .semibold).focused($typing).onSubmit { let s = cleanStem(text, ext: it.card.ext); if !s.isEmpty { edit(it) { $0.stem = s; $0.byHand = true; $0.on = true } }; editing = nil }.onExitCommand { editing = nil }.onAppear { text = it.stem; typing = true } }
                else { Text(verbatim: it.final).type(13.5, .semibold).foregroundStyle(it.on && !it.still ? Tint.green : Tint.ink).lineLimit(1).truncationMode(.middle).onTapGesture { editing = it.id } }
                Text(verbatim: it.still || !it.renamed ? String(localized: "Its name is clear, or I found nothing better") : it.card.name).type(11.5).foregroundStyle(Tint.soft).lineLimit(1).truncationMode(.middle)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { m.why = WhyState(item: it); Windows.open("main") } label: { Image(systemName: "questionmark") }.buttonStyle(RoundButton(size: 25)).say(String(localized: "Why this name?"))
        }.padding(9).panel(12)
    }
    private func edit(_ it: TrayItem, _ fn: (inout TrayItem) -> Void) { if let i = m.rename.firstIndex(where: { $0.id == it.id }) { fn(&m.rename[i]); m.rename = m.resettle(m.rename) } }
}

// MARK: Menu bar

struct MenuBarPanel: View {
    @Environment(AppModel.self) var m; @Environment(\.openSettings) var openSettings
    var body: some View {
        let last = m.filings.flatMap { r in r.done.filter { !PrivateFolders.shared.covers($0.to) }.prefix(6).map { (r, $0) } }.prefix(5)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) { StoneShape().fill(Tint.green).frame(width: 18, height: 18); Text(verbatim: "TidyFiles").type(14, .medium, .serif); Spacer(); Toggle("Auto-sort", isOn: Binding(get: { m.settings.auto }, set: { m.setAuto($0) })).toggleStyle(.switch).controlSize(.mini) }
            if last.isEmpty { Text("Nothing filed yet.").type(12).foregroundStyle(.secondary) } else {
                VStack(spacing: 2) { ForEach(Array(last), id: \.1.to) { r, o in Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: o.to)]) } label: { HStack(spacing: 9) { StoneShape().fill(Tint.stone(o.note?.folder ?? "")).frame(width: 12, height: 12); VStack(alignment: .leading, spacing: 0) { Text(verbatim: baseOf(o.to.isEmpty ? o.from : o.to)).type(12, .medium).lineLimit(1).truncationMode(.middle); Text(verbatim: o.note?.folder ?? "").type(10.5).foregroundStyle(.secondary) }; Spacer(); Button { Task { await m.undo(r.id, only: [o.i]) } } label: { Image(systemName: "arrow.uturn.backward") }.buttonStyle(.plain).foregroundStyle(.secondary).say(String(localized: "Undo this one")) }.padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(.plain) } }
            }
            ForEach(m.sources.filter { !(m.desks[$0.path]?.items.isEmpty ?? true) }) { s in Button { m.page = .folder(s.path); Windows.open("main") } label: { HStack { Text("\(m.desks[s.path]!.items.count) loose in \(s.name)").type(12.5, .medium); Spacer(); Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)) }.foregroundStyle(Tint.green).contentShape(Rectangle()) }.buttonStyle(.plain) }
            Divider(); HStack { Button("Open TidyFiles") { Windows.open("main") }; Spacer(); Button("Settings…") { NSApp.activate(ignoringOtherApps: true); openSettings() }; Button("Quit") { NSApp.terminate(nil) } }.buttonStyle(LinkButton(tint: Tint.ink))
        }.padding(15).frame(width: 310)
    }
}

// MARK: "Filed": a small black panel at the top of the screen, around the notch when there is one

@MainActor final class ArrivalPanel {
    private var panel: NSPanel?; private var hide: Task<Void, Never>?; private var state = ArrivalState()
    @MainActor @Observable final class ArrivalState { var item: Arrived?; var open = false; var over = false; var notch: CGFloat = 0 }
    static func askForNotes() { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }

    func show(_ a: Arrived, _ m: AppModel) {
        guard m.settings.arrivals != "none" else { return }
        if m.settings.quietFocus, Quiet.focusOn { return }; if m.settings.quietFull, Quiet.fullScreen { return }
        if m.settings.arrivals == "note" { let c = UNMutableNotificationContent(); c.title = a.group > 0 ? a.name : a.waits ? String(localized: "A new file needs you") : String(localized: "Filed in \(a.folder)"); c.body = a.group > 0 ? a.was : a.name; UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: a.id.uuidString, content: c, trigger: nil)); return }
        guard let s = NSScreen.main else { return }; let notch = s.safeAreaInsets.top; state.notch = notch
        let w: CGFloat = 470, h: CGFloat = 92 + notch; let p = panel ?? make(); panel = p
        p.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h), display: true); p.sharingType = m.settings.hideFromCapture ? .none : .readOnly
        state.item = a; p.orderFrontRegardless(); withAnimation(.spring(duration: 0.45, bounce: 0.22)) { state.open = true }
        AccessibilityNotification.Announcement(a.waits ? "\(a.name)" : "\(a.name), \(a.folder)").post(); hide?.cancel()
        hide = Task { [weak self] in try? await Task.sleep(for: .seconds(6)); while self?.state.over == true { try? await Task.sleep(for: .milliseconds(600)) }; if !Task.isCancelled { self?.close() } }
    }
    func close() { withAnimation(.easeIn(duration: 0.25)) { state.open = false }; Task { try? await Task.sleep(for: .milliseconds(300)); if !state.open { panel?.orderOut(nil) } } }
    private func make() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.level = .statusBar; p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]; p.isReleasedWhenClosed = false
        p.contentView = NSHostingView(rootView: ArrivalView(state: state) { [weak self] in self?.close() }.environment(AppModel.shared)); return p
    }
}
struct ArrivalView: View {
    @Environment(AppModel.self) var m; var state: ArrivalPanel.ArrivalState; var close: () -> Void
    var body: some View {
        VStack { if let a = state.item, state.open {
            HStack(spacing: 13) {
                Thumb(card: m.shelf.cards[a.path] ?? Card(FileInfo(path: a.path), root: a.root), size: 46)
                VStack(alignment: .leading, spacing: 2) { Text(a.group > 0 ? "New files" : a.waits ? "I’m not sure about this one" : a.folder == "Duplicates" ? "You have this file already" : "Filed").font(.system(size: 11, weight: .semibold)).foregroundStyle(a.waits ? Color(red: 0.94, green: 0.75, blue: 0.33) : Color(red: 0.30, green: 0.80, blue: 0.63)); Text(verbatim: a.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1).truncationMode(.middle); if a.was != a.name, !a.was.isEmpty { Text(verbatim: a.was).font(.system(size: 11)).strikethrough(a.group == 0).foregroundStyle(.white.opacity(0.5)).lineLimit(1).truncationMode(.middle) } }.frame(maxWidth: .infinity, alignment: .leading)
                if a.group > 0, !a.waits { pill("Show") { m.page = .today; Windows.open("main"); close() } } else if a.waits { pill("Choose") { m.page = .folder(a.root); Windows.open("main"); close() } } else { HStack(spacing: 5) { StoneShape().fill(Tint.stone(a.folder)).frame(width: 9, height: 9); Text(verbatim: a.folder.split(separator: "/").last.map(String.init) ?? a.folder).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1) }.padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(.white.opacity(0.13))).fixedSize(); pill("Undo") { if let r = a.run { Task { await m.undo(r) } }; close() } }
            }.padding(.horizontal, 20).padding(.top, max(13, state.notch + 4)).padding(.bottom, 15).background(UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26, style: .continuous).fill(.black).shadow(color: .black.opacity(0.35), radius: 16, y: 6)).transition(.move(edge: .top).combined(with: .opacity)).onHover { state.over = $0 }.environment(\.colorScheme, .dark)
        }; Spacer(minLength: 0) }.padding(.horizontal, 12)
    }
    private func pill(_ t: LocalizedStringKey, _ go: @escaping () -> Void) -> some View { Button(action: go) { Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 26).background(Capsule().fill(.white.opacity(0.2))) }.buttonStyle(.plain).fixedSize() }
}
/// When not to show anything.
@MainActor enum Quiet {
    static var fullScreen: Bool {
        guard let a = NSWorkspace.shared.frontmostApplication, a.processIdentifier != getpid(), let s = NSScreen.main, let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        return l.contains { w in guard w[kCGWindowOwnerPID as String] as? pid_t == a.processIdentifier, w[kCGWindowLayer as String] as? Int == 0, let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { return false }; return (b["Width"] ?? 0) >= s.frame.width && (b["Height"] ?? 0) >= s.frame.height - s.safeAreaInsets.top - 1 && NSApp.currentSystemPresentationOptions.contains(.fullScreen) }
    }
    /// macOS writes the active Focus here. Without Full Disk Access it can't be read, and then this says no.
    static var focusOn: Bool { guard let d = FileManager.default.contents(atPath: join(NSHomeDirectory(), "Library/DoNotDisturb/DB/Assertions.json")), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let l = j["data"] as? [[String: Any]] else { return false }; return l.contains { !(($0["storeAssertionRecords"] as? [Any]) ?? []).isEmpty } }
}
