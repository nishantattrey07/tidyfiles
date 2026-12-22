import AppKit
import SwiftUI
import TidyEngine

// Private folders: what the window does around the list that the engine keeps.

extension AppModel {
    nonisolated static func isPrivate(_ p: String) -> Bool { PrivateFolders.shared.coversReally(p) }
    private var walls: PrivateFolders { .shared }
    func showPrivates() { privates = walls.all; privatesLost = walls.unreadable }

    /// Makes a folder private and forgets what was read in it. Says what is wrong, or nothing when it is done.
    @discardableResult func addPrivate(_ raw: String) -> String? {
        if moving { return String(localized: "Files are being moved right now. Try again when that is done.") }
        do {
            let path = try walls.folder(from: raw, home: Self.home, support: support); try walls.add(path); let (n, kept) = forgetPrivates()
            var say = [n == 0 ? String(localized: "TidyFiles does not open it any more.") : String(localized: "I forgot what I had read in \(files(n)).")]; if !kept.isEmpty { say.append(String(localized: "I also stopped keeping \(kept.map { "“\(baseOf($0))”" }.joined(separator: ", ")) tidy.")) }
            toast = Toast(text: String(localized: "“\(baseOf(path))” is private now"), detail: say.joined(separator: " ")); return nil
        } catch let e as PrivateFolders.Problem {
            switch e {
            case .empty: return String(localized: "Paste the path of a folder first.")
            case .missing: return String(localized: "I can’t find that folder, so nothing is private yet. Check the path, or use Choose.")
            case .file: return String(localized: "That is a file. Give me the folder it is in.")
            case .tooBig: return String(localized: "Your whole home folder is in there. Pick a folder inside it.")
            case .own: return String(localized: "TidyFiles keeps its own notes in there, and Undo needs them.")
            case .already(let p): return String(localized: "It is private already, because of “\(baseOf(p))”.")
            }
        } catch { return String(localized: "I could not save the list, so nothing changed: \(plainError(error))") }
    }
    func removePrivate(_ f: PrivateFolder) {
        do { try walls.remove(f.path) } catch { toast = Toast(text: String(localized: "It stays private"), detail: plainError(error), bad: true); return }
        toast = Toast(text: String(localized: "“\(baseOf(f.path))” is not private any more"), detail: String(localized: "I may open it again when it is in a folder I keep tidy.")); opened()
    }
    func startPrivatesAgain() { do { try walls.startAgain(); opened() } catch { toast = Toast(text: String(localized: "I could not start a new list"), detail: plainError(error), bad: true) } }
    /// A folder can get a new name in Finder while the app runs.
    func followPrivates() { guard !walls.isEmpty, !moving else { return }; Task { if await Task.detached(operation: { PrivateFolders.shared.refresh() }).value { forgetPrivates() } } }
    /// True, with a word about it, when any of these may not be touched.
    func refusePrivate(_ paths: [String]) -> Bool {
        guard let p = paths.first(where: Self.isPrivate) else { return false }
        toast = Toast(text: String(localized: "“\(baseOf(p))” is private, so I left it alone"), detail: privatesLost ? String(localized: "The list of private folders can’t be read. See Settings, Folders.") : String(localized: "You can change that in Settings, Folders."), bad: true); return true
    }
    func pickPrivate() -> String? {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.prompt = String(localized: "Make Private"); p.message = String(localized: "Choose a folder that TidyFiles must never open."); p.directoryURL = URL(fileURLWithPath: join(Self.home, "Downloads"))
        return p.runModal() == .OK ? p.url.flatMap { addPrivate($0.path) } : nil
    }
    private var moving: Bool { desks.values.contains { $0.phase == .sorting } || projects.moving || cameraBusy != nil }
    private func opened() { showPrivates(); readAgain(); projects.privacyChanged(); Task { while indexing != nil { try? await Task.sleep(for: .milliseconds(300)) }; await indexAll() } }

    /// Takes everything about private files out of the lists, the search and what is saved. The record that Undo needs stays.
    @discardableResult func forgetPrivates() -> (files: Int, sources: [String]) {
        let gone: @Sendable (String) -> Bool = { PrivateFolders.shared.covers($0) }; showPrivates()
        let l = shelf.cards.keys.filter(gone); for p in l { shelf.drop(p) }; let mine = settings.sources.filter { gone($0.path) }; for s in mine { remove(s) }
        for d in desks.values { d.found = d.found.filter { !gone($0.key) }; d.items.removeAll { gone($0.id) }; d.landing.removeAll { gone($0.id) } }
        if let v = viewer, v.cards.contains(where: { gone($0.path) }) { viewer = nil }; if let w = why, gone(w.card.path) { why = nil }
        rename.removeAll { gone($0.id) }; arrived.removeAll { gone($0.path) }; found.removeAll { gone($0.card.path) }; clean = []; cleanedAt = nil
        for r in runs { let s = Set(r.ops.filter { gone($0.from) || gone($0.to) }.map(\.i)); if !s.isEmpty { settings.memory.unlearn(r.id, s) } }
        let m = maker; Task { await m.forget(where: gone) }; Thumbs.shared.forget(); searchAgain(); saveCards(); publishWidget(); readAgain(); projects.privacyChanged(); if page == .clean { Task { await findClean() } }
        return (l.count, mine.map(\.path))
    }
    private func readAgain() {
        for d in desks.values where d.phase == .ready || d.isReading { d.turnOver(); d.phase = .idle }
        if case .folder(let r) = page, desk(r).phase == .idle { Task { await read(r) } }
    }
}

struct PrivateFoldersSection: View {
    var titled = true; @Environment(AppModel.self) var m; @State private var path = ""; @State private var problem: String?
    var body: some View {
        Section {
            if m.privatesLost {
                VStack(alignment: .leading, spacing: 8) { Label("The list of private folders can’t be read, so I open no folder at all.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Tint.red); Button("Start a New List") { m.startPrivatesAgain() }; Text("After that, add your private folders again. Until then I would not know them.").font(.callout).foregroundStyle(.secondary) }
            } else {
                ForEach(m.privates) { f in
                    HStack { Image(systemName: "lock.fill").foregroundStyle(Tint.green).accessibilityHidden(true); VStack(alignment: .leading) { Text(verbatim: baseOf(f.path)); Text(verbatim: (f.path as NSString).abbreviatingWithTildeInPath).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(Text(verbatim: f.path)) }; Spacer(); Button { m.removePrivate(f) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain).help("Not private any more").accessibilityLabel(Text("Not private any more: \(baseOf(f.path))")) }
                }
                HStack { TextField("Path of a folder", text: $path, prompt: Text("Paste the path of a folder")).labelsHidden().textFieldStyle(.roundedBorder).onSubmit(add).onChange(of: path) { problem = nil }; Button("Add", action: add).disabled(path.trimmingCharacters(in: .whitespaces).isEmpty); Button("Choose…") { problem = m.pickPrivate() } }
                if let problem { Text(verbatim: problem).font(.callout).foregroundStyle(Tint.red).fixedSize(horizontal: false, vertical: true) }
            }
        } header: { if titled { Text("Private folders") } } footer: { Text("TidyFiles never opens these folders or anything in them: not to sort, read, search or clean up. The folder around one is still kept tidy.").frame(maxWidth: .infinity, alignment: .leading) }
    }
    private func add() { problem = m.addPrivate(path); if problem == nil { path = "" } }
}
/// The same list as in Settings, one click away from the sidebar.
struct PrivateFoldersSheet: View {
    @Environment(AppModel.self) var m
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Private folders").type(20, .medium, .serif).foregroundStyle(Tint.ink); Spacer(); Button("Done") { m.privatesOpen = false }.buttonStyle(MainButton()) }.padding(.horizontal, 22).padding(.top, 20)
            Form { PrivateFoldersSection(titled: false) }.formStyle(.grouped).scrollContentBackground(.hidden).frame(height: min(430, 152 + CGFloat(m.privates.count) * 54))
        }
    }
}
/// For the right-click menu of a folder on a page.
struct MakePrivateButtons: View { @Environment(AppModel.self) var m; var folder: String
    var body: some View { let l = Set(m.cards.lazy.filter { $0.folder == folder || $0.folder.hasPrefix(folder + "/") }.map(\.root)).sorted(); ForEach(l, id: \.self) { r in Button(l.count == 1 ? String(localized: "Make This Folder Private") : String(localized: "Make “\(folder)” in “\(m.title(r))” Private")) { if let w = m.addPrivate(join(r, folder)) { m.toast = Toast(text: String(localized: "It is not private"), detail: w, bad: true) } } } }
}
