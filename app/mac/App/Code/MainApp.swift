import AppKit
import SwiftUI
import UserNotifications
import TidyEngine

@main enum Start {
    static func main() {
        if !Set(CommandLine.arguments).isDisjoint(with: ["--reader", "--read"]) { stayHidden() }
        if CommandLine.arguments.contains("--reader") { runReaderHelper() }
        if let i = CommandLine.arguments.firstIndex(of: "--read") { readAndPrint(Array(CommandLine.arguments[(i + 1)...])) }
        TidyFilesApp.main()
    }
    /// A reader is this same app, and macOS shows it in the Dock as soon as it opens a PDF. So before anything is opened, it says that it only works in the background.
    private static func stayHidden() {
        // Apple does not promise that this list can be changed, and changing one that can't be would stop the reader. So only the kind that surely can.
        if let i = CFBundleGetInfoDictionary(CFBundleGetMainBundle()) as AnyObject?, NSStringFromClass(object_getClass(i)!) == "__NSDictionaryM", let l = i as? NSMutableDictionary { l["LSBackgroundOnly"] = true; return }
        var me = ProcessSerialNumber(highLongOfPSN: 0, lowLongOfPSN: UInt32(kCurrentProcess)); TransformProcessType(&me, ProcessApplicationTransformState(kProcessTransformToBackgroundApplication)) // the slower way: the icon may show for a moment
    }
}

struct TidyFilesApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @State private var model = AppModel.shared
    var body: some Scene {
        Window("TidyFiles", id: "main") { RootView().environment(model).environment(\.textScale, model.settings.textScale).frame(minWidth: 880, minHeight: 600).onAppear { model.applyLook() } }
            .windowStyle(.hiddenTitleBar).defaultSize(width: 1180, height: 780).windowResizability(.contentMinSize).defaultLaunchBehavior(.presented)
            .commands { MenuCommands(model: model) }
        Window("Rename with TidyFiles", id: "rename") { RenameWindow().environment(model).environment(\.textScale, model.settings.textScale) }
            .windowStyle(.hiddenTitleBar).defaultSize(width: 720, height: 520).defaultPosition(.center).commandsRemoved().defaultLaunchBehavior(.suppressed).restorationBehavior(.disabled)
        SwiftUI.Settings { SettingsView().environment(model).environment(\.textScale, model.settings.textScale) }
        MenuBarExtra(isInserted: Binding(get: { model.settings.menuBar }, set: { if model.settings.menuBar != $0 { model.settings.menuBar = $0 } })) { MenuBarPanel().environment(model) } label: { MenuMark(model: model) }
            .menuBarExtraStyle(.window)
    }
}

struct MenuMark: View { let model: AppModel; var body: some View { Image(nsImage: MenuIcon.image(on: model.settings.auto)).accessibilityLabel("TidyFiles") } }

/// The menu bar mark: the eight-point star, filled when new files are filed by themselves.
enum MenuIcon {
    private static let off = draw(false), full = draw(true) // one picture each: a new one on every look would make the menu bar draw for ever
    static func image(on: Bool) -> NSImage { on ? full : off }
    private static func draw(_ on: Bool) -> NSImage {
        let i = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { r in
            let p = NSBezierPath(cgPath: StoneShape().path(in: r.insetBy(dx: 1.8, dy: 1.8)).cgPath); NSColor.black.set(); p.lineWidth = 1.4; p.stroke()
            let q = NSBezierPath(cgPath: StoneShape().path(in: r.insetBy(dx: on ? 4.4 : 6.6, dy: on ? 4.4 : 6.6)).cgPath); q.fill(); return true
        }
        i.isTemplate = true; return i
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        let m = AppModel.shared; m.begin(); NSApp.servicesProvider = self; NSUpdateDynamicServices(); UNUserNotificationCenter.current().delegate = self; Shots.startIfAsked(m)
        let e = NSAppleEventManager.shared().currentAppleEvent, atLogin = e?.eventID == AEEventID(kAEOpenApplication) && e?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        Task { try? await Task.sleep(for: .milliseconds(500)); let w = NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true }
            if atLogin, m.settings.menuBar, !m.welcome { w?.close() } else if w?.isVisible != true { Windows.open("main") } }
    }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async { let page = r.notification.request.content.userInfo["page"] as? String; await MainActor.run { if page == "projects" { AppModel.shared.projects.openQuiet() } else { Windows.open("main") } } }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list] }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { let s = AppModel.shared.settings; return !s.menuBar && !s.auto }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows v: Bool) -> Bool { if !v { Windows.open("main") }; return true }
    func applicationDidBecomeActive(_ n: Notification) { let m = AppModel.shared; m.checkDay(); m.modelState = AppleModel.state; m.voiceReady = Voice.ready(m.settings.speech); m.applyLook(); m.followPrivates() }
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply { // never stop in the middle of a sort
        let m = AppModel.shared; Task { @MainActor in
            while m.desks.values.contains(where: { $0.phase == .sorting }) || m.projects.moving { try? await Task.sleep(for: .milliseconds(100)) }
            // What the second look found is saved first. A disk that does not answer must not keep the app open.
            await withTaskGroup(of: Void.self) { g in g.addTask { await m.finishSaving() }; g.addTask { try? await Task.sleep(for: .seconds(5)) }; await g.next(); a.reply(toApplicationShouldTerminate: true); g.cancelAll() }
        }; return .terminateLater
    }
    /// tidyfiles://open, tidyfiles://search?q=…, or a folder dropped on the Dock icon. A link can open pages; it can never move a file.
    func application(_ a: NSApplication, open urls: [URL]) {
        let m = AppModel.shared; Windows.open("main")
        for u in urls { if u.isFileURL { let s = try? m.disk.stat(u.path); if s?.isDir == true { m.add(u.path) } else { rename([u.path]); return } } else if u.host() == "search", let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "q" })?.value { m.page = .search; m.query = String(q.prefix(200)) } else if u.host() == "today" { m.page = .today } }
    }

    // Finder, right-click: "Sort with TidyFiles" and "Rename with TidyFiles"
    private func paths(_ b: NSPasteboard) -> [String] { (b.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.map(\.path) ?? [] }
    @objc func sortWithTidyFiles(_ b: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let m = AppModel.shared, l = paths(b).filter { (try? m.disk.stat($0))?.isDir == true }; Windows.open("main"); for p in l { m.add(p) }
        if m.refusePrivate(paths(b)) { return }; if l.isEmpty, let p = paths(b).first { m.add(dirOf(p)) }
    }
    @objc func renameWithTidyFiles(_ b: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) { rename(paths(b)) }
    private func rename(_ l: [String]) {
        let m = AppModel.shared, files = l.flatMap { p in (try? m.disk.stat(p))?.isDir == true ? ((try? scan(p))?.files.map(\.path) ?? []) : [p] }
        Windows.open("rename"); Task { await m.startRename(files) }
    }
}

/// Opens a window from anywhere, also from code that is not a view.
@MainActor enum Windows {
    static var opener: OpenWindowAction?; static var settings: OpenSettingsAction?
    static func open(_ id: String) { NSApp.activate(ignoringOtherApps: true); if let o = opener { o(id: id) } else { NSApp.windows.first { $0.identifier?.rawValue.contains(id) == true }?.makeKeyAndOrderFront(nil) } }
}

struct MenuCommands: Commands {
    @Bindable var model: AppModel; @Environment(\.openWindow) private var openWindow; @Environment(\.openSettings) private var openSettings
    var body: some Commands {
        let _ = Windows.opener = openWindow, _ = Windows.settings = openSettings // the menu is always there, so a window can open even when none did at the start
        CommandGroup(after: .appInfo) { Button("Check for Updates…") { About.openDownloads() } }
        CommandGroup(replacing: .newItem) {
            Button("Add Folder…") { model.addFolder() }.keyboardShortcut("o"); Divider()
            Button("Sort This Folder") { if case .folder(let r) = model.page { Task { await model.sort(r) } } }.keyboardShortcut(.return, modifiers: .command)
            Button("Read Again") { model.refresh() }.keyboardShortcut("r")
            Button("Rename Files…") { pickToRename() }.keyboardShortcut("n")
        }
        CommandGroup(replacing: .undoRedo) { Button("Undo Last Sort") { if let r = model.runs.first(where: { !$0.done.isEmpty }) { Task { await model.undo(r.id) } } }.keyboardShortcut("z").disabled(!model.runs.contains { !$0.done.isEmpty }) }
        CommandGroup(after: .textEditing) { Button("Search or Tell…") { model.palette.toggle() }.keyboardShortcut("k"); Button("Find") { model.page = .search }.keyboardShortcut("f") }
        CommandGroup(after: .sidebar) {
            Button(model.sidebar ? "Hide Sidebar" : "Show Sidebar") { withAnimation(.snappy) { model.sidebar.toggle() } }.keyboardShortcut("s", modifiers: [.command, .control]); Divider()
            ForEach(Array(model.sources.prefix(5).enumerated()), id: \.element.id) { i, s in Button(s.name) { model.page = .folder(s.path) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)"))) }
            Button("All Files") { model.page = .all }.keyboardShortcut("6"); Button("Together") { model.page = .together }.keyboardShortcut("7"); Button("Today") { model.page = .today }.keyboardShortcut("8"); Button("History") { model.page = .history }.keyboardShortcut("9"); Button("Clean Up") { model.page = .clean }.keyboardShortcut("0"); Button("Code Projects") { model.page = .projects }.keyboardShortcut("p", modifiers: [.command, .shift]); Divider()
            Button("Larger Text") { model.settings.textScale = min(1.4, model.settings.textScale + 0.1) }.keyboardShortcut("+"); Button("Smaller Text") { model.settings.textScale = max(0.9, model.settings.textScale - 0.1) }.keyboardShortcut("-"); Divider()
        }
        CommandGroup(replacing: .help) { Button("See It Work on Practice Files") { Windows.open("main"); Task { await model.startPractice() } }; Button("Show the Undo Records in Finder") { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: model.mover.runs) } }
    }
    private func pickToRename() { let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.canChooseDirectories = false; p.prompt = String(localized: "Read and Name"); if p.runModal() == .OK { Windows.open("rename"); Task { await model.startRename(p.urls.map(\.path)) } } }
}
