import SwiftUI
import TidyEngine

/// First start: what it does in three lines, a practice folder, and which folders to keep tidy.
struct Welcome: View {
    @Environment(AppModel.self) var m; @State private var pick = Set<String>(); @State private var step = 0; @State private var set = 0.0
    private var places: [(String, String, String)] { // path, name, why
        let h = NSHomeDirectory(), shots = (UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")).map { ($0 as NSString).expandingTildeInPath }, cloud = join(h, "Library/Mobile Documents/com~apple~CloudDocs/Downloads")
        var l = [(join(h, "Downloads"), String(localized: "Downloads"), String(localized: "where most clutter starts")), (join(h, "Desktop"), String(localized: "Desktop"), String(localized: "screenshots and quick saves"))]
        if let s = shots, !l.contains(where: { $0.0 == s }), FileManager.default.fileExists(atPath: s), badRoot(s, home: h) == nil { l.append((s, baseOf(s), String(localized: "where your screenshots go"))) }
        if FileManager.default.fileExists(atPath: cloud) { l.append((cloud, String(localized: "iCloud Downloads"), String(localized: "downloads from your iPhone"))) }
        return l
    }
    var body: some View {
        ZStack {
            Color.black.opacity(0.16).ignoresSafeArea()
            HStack(spacing: 0) {
                ZStack { LinearGradient(colors: [Tint.green.opacity(0.16), Tint.marbleEdge], startPoint: .top, endPoint: .bottom); Medallion(counts: [:], done: set).padding(26) }.frame(width: 300).onAppear { withAnimation(m.settings.motion ? .easeOut(duration: 2.4) : nil) { set = 1 } }
                VStack(alignment: .leading, spacing: 16) {
                    if step == 0 {
                        Heading(parts: [("Every file ", false), ("in its place", true)], size: 30)
                        line("doc.text.magnifyingglass", "It reads your files", "What is inside a PDF, a scan, a screenshot or a voice note gives the file a clear name and a folder."); line("hand.raised", "Nothing moves before you say so", "You see the whole list first. It never deletes and never overwrites, and every move can be undone."); line("lock", "It stays on this Mac", "There is no account and no upload. The app has no part that goes online.")
                        Spacer(minLength: 4)
                        HStack { Button("Try It on Practice Files") { Task { await m.startPractice() } }.buttonStyle(QuietButton(tint: Tint.green)); Spacer(); Button("Choose Folders") { withAnimation(.snappy) { step = 1 } }.buttonStyle(MainButton()).keyboardShortcut(.defaultAction) }
                    } else {
                        Heading(parts: [("Which folders ", false), ("get messy?", true)], size: 28); Text("macOS asks you once for each of them. You can add more later.").type(13).foregroundStyle(Tint.soft)
                        ForEach(places, id: \.0) { p, n, w in Button { if pick.contains(p) { pick.remove(p) } else { pick.insert(p) } } label: { HStack(spacing: 12) { ZStack { StoneShape().fill(pick.contains(p) ? Tint.green : Tint.well).frame(width: 24, height: 24); if pick.contains(p) { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Tint.onGreen) } }; VStack(alignment: .leading, spacing: 1) { Text(verbatim: n).type(13.5, .semibold).foregroundStyle(Tint.ink); Text(verbatim: w).type(12).foregroundStyle(Tint.soft) }; Spacer() }.padding(11).panel(12) }.buttonStyle(.plain).accessibilityAddTraits(pick.contains(p) ? .isSelected : []) }
                        Button { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.prompt = String(localized: "Choose"); if p.runModal() == .OK, let u = p.url, m.add(u.path, open: true) { m.welcome = false } } label: { Label("Another folder…", systemImage: "plus") }.buttonStyle(LinkButton())
                        Spacer(minLength: 4)
                        HStack { Button("Back") { withAnimation(.snappy) { step = 0 } }.buttonStyle(QuietButton()); Spacer(); Button("Start") { m.welcome = false; let l = places.map(\.0).filter(pick.contains); for p in l { m.add(p, open: false) }; if let f = l.first { m.page = .folder(f); Task { await m.indexAll() } } }.buttonStyle(MainButton()).disabled(pick.isEmpty).keyboardShortcut(.defaultAction) }
                    }
                }.padding(28).frame(width: 440)
            }.frame(height: 440).background(Tint.marble).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Tint.cardEdge)).shadow(color: .black.opacity(0.3), radius: 44, y: 20)
        }.onAppear { pick = [places[0].0] }.accessibilityAddTraits(.isModal)
    }
    private func line(_ i: String, _ t: LocalizedStringKey, _ d: LocalizedStringKey) -> some View { HStack(alignment: .top, spacing: 13) { Image(systemName: i).font(.system(size: 16)).foregroundStyle(Tint.green).frame(width: 24); VStack(alignment: .leading, spacing: 2) { Text(t).type(13.5, .semibold).foregroundStyle(Tint.ink); Text(d).type(12.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) } }.accessibilityElement(children: .combine) }
}
