import SwiftUI
import TidyEngine

struct SettingsView: View {
    static let tabs = ["general", "folders", "names", "reading", "arrivals", "privacy", "about"]
    @Environment(AppModel.self) var m; @State private var tab = "general"
    var body: some View {
        TabView(selection: $tab) {
            Tab("General", systemImage: "gearshape", value: "general") { GeneralTab() }; Tab("Folders", systemImage: "folder", value: "folders") { FoldersTab() }; Tab("Names", systemImage: "character.cursor.ibeam", value: "names") { NamesTab() }; Tab("Reading", systemImage: "text.viewfinder", value: "reading") { ReadingTab() }; Tab("New files", systemImage: "bolt", value: "arrivals") { ArrivalsTab() }; Tab("Privacy", systemImage: "hand.raised", value: "privacy") { PrivacyTab() }; Tab("About", systemImage: "info.circle", value: "about") { AboutTab() }
        }.frame(width: 640, height: 520).tint(Tint.green).onReceive(NotificationCenter.default.publisher(for: .init("TidySettingsTab"))) { if let t = $0.object as? String { tab = t } }
    }
}
private func note(_ t: LocalizedStringKey) -> some View { Text(t).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }

private struct GeneralTab: View {
    @Environment(AppModel.self) var m
    var body: some View {
        @Bindable var m = m
        Form {
            Picker("Look", selection: $m.settings.look) { Text("Same as the Mac").tag("auto"); Text("Light").tag("light"); Text("Dark").tag("dark") }.onChange(of: m.settings.look) { m.applyLook() }
            LabeledContent("Icon in the Dock") { HStack(spacing: 10) { ForEach(["marble", "night", "sandstone", "malachite"], id: \.self) { i in Button { m.settings.icon = i; m.applyLook() } label: { if let p = Bundle.main.path(forResource: "icon-\(i)", ofType: "png"), let n = NSImage(contentsOfFile: p) { Image(nsImage: n).resizable().frame(width: 44, height: 44).padding(3).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(m.settings.icon == i ? Tint.green : .clear, lineWidth: 2)) } }.buttonStyle(.plain).accessibilityLabel(Text(verbatim: i)).accessibilityAddTraits(m.settings.icon == i ? .isSelected : []) } } }
            LabeledContent("Text size") { HStack { Text("A").font(.system(size: 11)); Slider(value: $m.settings.textScale, in: 0.9...1.4, step: 0.1).frame(width: 180).accessibilityLabel("Text size"); Text("A").font(.system(size: 17)) } }
            Toggle("Colours change with the seasons", isOn: $m.settings.seasons); Toggle("Files fly to their folders", isOn: $m.settings.motion); Toggle("Soft sounds", isOn: $m.settings.sounds)
            Toggle("Star in the menu bar", isOn: $m.settings.menuBar)
            Toggle("Open when I log in", isOn: Binding(get: { m.settings.atLogin }, set: { m.setLogin($0) })); note("Auto-sort needs TidyFiles to be running. With the star in the menu bar it keeps running when you close the window.")
        }.formStyle(.grouped)
    }
}
private struct FoldersTab: View {
    @Environment(AppModel.self) var m
    var body: some View {
        @Bindable var m = m
        Form {
            Section("Folders to keep tidy") { ForEach($m.settings.sources) { $s in HStack { VStack(alignment: .leading) { Text(verbatim: m.title(s.path)); Text(verbatim: (s.path as NSString).abbreviatingWithTildeInPath).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }; Spacer(); Toggle("Auto-sort here", isOn: Binding(get: { s.auto }, set: { m.setAuto(s.path, $0) })).toggleStyle(.checkbox); Button { m.remove(s) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain).accessibilityLabel("Remove") } }; Button("Add Folder…") { m.addFolder() } }
            PrivateFoldersSection()
            Section("Names of the folders I make") { ForEach(FOLDERS, id: \.self) { f in LabeledContent { TextField("", text: Binding(get: { m.settings.folderNames[f] ?? "" }, set: { let c = cleanFolder($0); m.settings.folderNames[f] = c.isEmpty || c == f ? nil : c }), prompt: Text(verbatim: f)).frame(width: 220).accessibilityLabel(Text(verbatim: f)) } label: { Label { Text(verbatim: f) } icon: { StoneShape().fill(Tint.stone(f)).frame(width: 11, height: 11) } } }; Toggle("Sort photos into smaller folders by what they show", isOn: $m.settings.photoGroups); note("Two folders with the same name become one. A folder that is there already is used as it is.") }
            Section { Toggle("Offer to copy photos when I put in a camera card", isOn: $m.settings.camera); Toggle("Copy attachments that I open in Mail into the first folder", isOn: Binding(get: { m.settings.mail }, set: { m.settings.mail = $0; m.watch() })); if m.settings.mail { note("Mail keeps its files in a protected place. For this one, macOS needs Full Disk Access for TidyFiles: System Settings, Privacy & Security, Full Disk Access."); Button("Open That Setting") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!) } } }
        }.formStyle(.grouped)
    }
}
private struct NamesTab: View {
    @Environment(AppModel.self) var m
    private var sample: String { let s = "Nimbus Broadband bill ₹1,178"; switch m.settings.dateAt { case .start: return "2026-12-04 \(s).pdf"; case .end: return "\(s) 2026-12-04.pdf"; case .none: return "\(s).pdf" } }
    var body: some View {
        @Bindable var m = m
        Form {
            Section { Picker("Give new names to", selection: $m.settings.rename) { Text("Only files with unclear names").tag(RenameWhich.unclear); Text("Every file I can name well").tag(RenameWhich.all); Text("No file").tag(RenameWhich.never) }; note("IMG_4114, scan0007 and document (3) are unclear. “Trip plan Goa” is clear, so it stays.") }
            Section { Picker("Date in the name", selection: $m.settings.dateAt) { Text("At the start").tag(DateAt.start); Text("At the end").tag(DateAt.end); Text("No date").tag(DateAt.none) }.pickerStyle(.segmented); LabeledContent("Looks like") { Text(verbatim: sample).font(.system(.body, design: .monospaced)).textSelection(.enabled) } }
            Section { Picker("Financial year starts in", selection: $m.settings.fyStart) { Text("January").tag(1); Text("April (India)").tag(4); Text("July").tag(7); Text("October").tag(10) }; note("Used for “by financial year” in rules, and for the tax pack.") }
        }.formStyle(.grouped)
    }
}
private struct ReadingTab: View {
    @Environment(AppModel.self) var m; @State private var busy = false; @State private var say: String?
    var body: some View {
        @Bindable var m = m
        Form {
            Section("Papers, scans and pictures") { note("Your Mac’s own tools read these. They are always on. Apple’s picture reader does not know Hindi, so TidyFiles brings a small reader of its own for Hindi in photos and scans (Tesseract, a free program).") }
            Section("Second opinion") { Toggle("Ask Apple’s on-device model when I’m not sure", isOn: $m.settings.appleModel); if case .off(let why) = m.modelState { Label { Text(LocalizedStringKey(why)) } icon: { Image(systemName: "info.circle") }.font(.callout).foregroundStyle(.secondary) } else { Label("Ready on this Mac", systemImage: "checkmark.circle").font(.callout).foregroundStyle(.secondary) } }
            Section("Search by meaning") { Toggle("Find files with other words than the ones they use", isOn: $m.settings.meaning); note("English uses the word model that comes with macOS. Hindi uses a list of everyday words."); note("After you add a folder, this gets ready quietly in the background for a few minutes. It pauses in Low Power Mode.")
                if m.settings.meaning { if let p = m.prepared { Label("\(p.0) of \(p.1) files ready", systemImage: "hourglass").font(.callout).foregroundStyle(.secondary) } else if m.indexing == nil { Label("Ready", systemImage: "checkmark.circle").font(.callout).foregroundStyle(.secondary) } } }
            Section("Voice notes and films") {
                Picker("Language spoken", selection: $m.settings.speech) { Text("English (India)").tag("en-IN"); Text("English (US)").tag("en-US"); Text("English (UK)").tag("en-GB"); Text("Hindi").tag("hi-IN"); Text("German").tag("de-DE"); Text("Spanish").tag("es-ES"); Text("French").tag("fr-FR"); Text("Japanese").tag("ja-JP") }.onChange(of: m.settings.speech) { m.voiceReady = Voice.ready(m.settings.speech) }
                if m.voiceReady { Label("I can listen to these on this Mac", systemImage: "checkmark.circle").font(.callout).foregroundStyle(.secondary) } else { note("Off until you turn it on. macOS asks for permission and may get speech files from Apple. The sound itself never leaves this Mac."); Button("Turn On Listening") { busy = true; Task { let ok = await Voice.ask(); if ok { try? await Voice.fetch(m.settings.speech) }; m.voiceReady = Voice.ready(m.settings.speech); say = m.voiceReady ? nil : ok ? String(localized: "This Mac has no on-device speech for that language yet. Add it in System Settings, Keyboard, Dictation.") : String(localized: "macOS did not give permission. You can change that in System Settings, Privacy & Security, Speech Recognition."); busy = false } }.disabled(busy); if let say { note(LocalizedStringKey(say)) } }
            }
            Section("Photos") { Toggle("Name photos after what was in my calendar", isOn: Binding(get: { m.settings.eventsForPhotos }, set: { on in if on { Task { m.settings.eventsForPhotos = await Events.ask() } } else { m.settings.eventsForPhotos = false } })); note("A photo taken during “Asha’s birthday” gets that name. The calendar is only read.") }
        }.formStyle(.grouped)
    }
}
private struct ArrivalsTab: View {
    @Environment(AppModel.self) var m
    var body: some View {
        @Bindable var m = m
        Form {
            Section { Toggle("Sort new files as they arrive", isOn: Binding(get: { m.settings.auto }, set: { m.setAuto($0) })); AutoWhenRows(); note("Only files that arrive after you turn this on. A file I’m not sure about stays, and I tell you. A download is left alone until it is complete.") }
            Section { Picker("Tell me about it", selection: $m.settings.arrivals) { Text("At the top of the screen").tag("top"); Text("As a notification").tag("note"); Text("Not at all").tag("none") }.onChange(of: m.settings.arrivals) { if m.settings.arrivals == "note" { ArrivalPanel.askForNotes() } }; Toggle("Stay quiet while an app fills the screen", isOn: $m.settings.quietFull); Toggle("Stay quiet in Focus", isOn: $m.settings.quietFocus); note("macOS does not tell every app about Focus. When it does not, use “As a notification”: macOS holds those back in Focus by itself.") }
        }.formStyle(.grouped)
    }
}
private struct PrivacyTab: View {
    @Environment(AppModel.self) var m; @State private var ask = false
    var body: some View {
        @Bindable var m = m
        Form {
            Section { note("Nothing in this app goes online: no account, no upload, no counting of what you do. Check for Updates only opens a page in your browser. What it read is kept in your Library folder, and only you can open it."); Button("Show What Is Kept") { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: m.support) } }
            Section { LabeledContent("Private folders") { Button(m.privates.isEmpty ? "Choose Folders…" : "Show \(m.privates.count)…") { NotificationCenter.default.post(name: .init("TidySettingsTab"), object: "folders") } }; note("Folders that TidyFiles never opens.") }
            Section { Toggle("Hide this window from screenshots and screen sharing", isOn: $m.settings.hideFromCapture).onChange(of: m.settings.hideFromCapture) { m.applyLook() } }
            Section { Button("Forget Everything I Read in Your Files…", role: .destructive) { ask = true }.confirmationDialog("Forget everything?", isPresented: $ask) { Button("Forget It", role: .destructive) { m.forgetReadings() } } message: { Text("Your files and the undo records stay. I read your folders again when you need them.") } }
        }.formStyle(.grouped)
    }
}
