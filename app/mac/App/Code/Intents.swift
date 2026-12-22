import AppIntents
import AppKit
import TidyEngine
import WidgetKit

// Three actions for the Shortcuts app, Spotlight and Siri.

enum WidgetPing { static func reload() { WidgetCenter.shared.reloadAllTimelines() } }

struct SortFolderIntent: AppIntent {
    static let title: LocalizedStringResource = "Sort a Folder"
    static let description = IntentDescription("Reads the loose files in a folder and files the ones TidyFiles is sure about. The rest stay. Undo is in History.")
    @Parameter(title: "Folder", supportedContentTypes: [.folder]) var folder: IntentFile
    static var parameterSummary: some ParameterSummary { Summary("Sort \(\.$folder)") }
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        guard let p = folder.fileURL?.path else { throw IntentProblem.folder }; let n = try await sortNow(p); return .result(value: n, dialog: "\(files(n)) sorted.")
    }
}
struct SortDownloadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Sort Downloads"
    static let description = IntentDescription("Files the loose files in your Downloads folder that TidyFiles is sure about.")
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog { let n = try await sortNow(join(NSHomeDirectory(), "Downloads")); return .result(value: n, dialog: "\(files(n)) sorted.") }
}
struct FindFilesIntent: AppIntent {
    static let title: LocalizedStringResource = "Find Files by What’s in Them"
    static let description = IntentDescription("Finds files in the folders you keep tidy, by words or by meaning.")
    @Parameter(title: "Looking for") var words: String
    static var parameterSummary: some ParameterSummary { Summary("Find files about \(\.$words)") }
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        let m = AppModel.shared; await m.look(words); return .result(value: m.found.prefix(20).map { IntentFile(fileURL: URL(fileURLWithPath: $0.card.path)) })
    }
}
enum IntentProblem: Error, CustomLocalizedStringResourceConvertible { case folder, refused(String)
    var localizedStringResource: LocalizedStringResource { switch self { case .folder: "Choose a folder on this Mac."; case .refused(let s): "\(s)" } }
}
/// A shortcut you run yourself is the go-ahead, so it files what it is sure about and leaves the rest.
@MainActor private func sortNow(_ raw: String) async throws -> Int {
    let m = AppModel.shared, p = (raw as NSString).resolvingSymlinksInPath; if let why = badRoot(p, home: NSHomeDirectory()) { throw IntentProblem.refused(why) }
    if !m.sources.contains(where: { $0.path == p }) { guard m.add(p, open: false) else { throw IntentProblem.refused(m.toast?.detail ?? "") } }
    await m.read(p); let d = m.desk(p); if let r = d.refused { throw IntentProblem.refused(r) }; await m.sort(p); return d.phase == .sorted ? d.landing.count : 0
}
struct TidyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SortDownloadsIntent(), phrases: ["Sort my downloads with \(.applicationName)", "Tidy downloads with \(.applicationName)"], shortTitle: "Sort Downloads", systemImageName: "arrow.down.circle")
        AppShortcut(intent: FindFilesIntent(), phrases: ["Find a file with \(.applicationName)"], shortTitle: "Find Files", systemImageName: "magnifyingglass")
        AppShortcut(intent: SortFolderIntent(), phrases: ["Sort a folder with \(.applicationName)"], shortTitle: "Sort a Folder", systemImageName: "folder")
    }
}
