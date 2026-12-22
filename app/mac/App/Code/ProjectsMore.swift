import SwiftUI
import TidyEngine

// The other parts of Code Projects: work that is only here, branches that are done, and caches that all projects share.

// MARK: Unfinished

struct WorkList: View {
    @Environment(AppModel.self) var m
    var body: some View {
        let p = m.projects, none = p.list.filter { !$0.hasGit && !$0.loose && $0.gitTop == nil }.count
        VStack(alignment: .leading, spacing: 12) {
            Text("Work that is on this Mac and nowhere else. Look here before you clear anything or change your Mac.").type(13).foregroundStyle(Tint.soft)
            if p.works.isEmpty { if p.reading { Wait("Asking Git…") } else { Empty(title: "Nothing is waiting", text: "Everything in your repositories is committed and on a remote.") } }
            else { VStack(spacing: 0) { ForEach(p.works) { w in if w.id != p.works.first?.id { Rectangle().fill(Tint.cardEdge).frame(height: 1) }; WorkLine(w: w) } }.panel(16) }
            if none > 0 { Text(none == 1 ? "1 project has no Git, so I can’t say anything about it." : "\(none) projects have no Git, so I can’t say anything about them.").type(12).foregroundStyle(Tint.faint) }
        }
    }
}
struct Wait: View { var t: LocalizedStringKey; init(_ t: LocalizedStringKey) { self.t = t }; var body: some View { HStack(spacing: 9) { ProgressView().controlSize(.small); Text(t).type(13).foregroundStyle(Tint.soft) }.padding(.vertical, 26).frame(maxWidth: .infinity) } }
private struct WorkLine: View {
    var w: DevWork; @State private var over = false
    private var facts: [(String, String)] {
        var l: [(String, String)] = []
        if w.changed > 0 { l.append(("pencil", w.changed == 1 ? String(localized: "1 file not committed") : String(localized: "\(w.changed) files not committed"))) }
        if w.commits > 0 { let on = w.branches.isEmpty ? "" : ": " + w.branches.prefix(3).joined(separator: ", ") + (w.branches.count > 3 ? " +\(w.branches.count - 3)" : ""); l.append(("arrow.up.circle", (w.commits == 1 ? String(localized: "1 commit on no remote") : String(localized: "\(w.commits) commits on no remote")) + on)) }
        if w.stashes > 0 { l.append(("tray", w.stashes == 1 ? String(localized: "1 stash") : String(localized: "\(w.stashes) stashes"))) }
        if !w.remote { l.append(("externaldrive.badge.xmark", String(localized: "No remote: the only copy is on this Mac"))) }
        if w.unknown { l.append(("questionmark.circle", String(localized: "Git could not answer everything here"))) }
        return l
    }
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) { Text(verbatim: w.name).type(14, .medium, .serif).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); if let r = w.worktreeOf { Text("worktree of \(baseOf(r))").type(11).foregroundStyle(Tint.faint) }; if let d = w.last { Text("worked on \(d.formatted(.relative(presentation: .named)))").type(11.5).foregroundStyle(Tint.faint) } }
                Flow(spacing: 14) { ForEach(facts, id: \.1) { f in HStack(spacing: 6) { Image(systemName: f.0).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Tint.gold); Text(verbatim: f.1).type(12).foregroundStyle(Tint.ink) } } }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button("Terminal") { NSWorkspace.shared.open([URL(fileURLWithPath: w.path)], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"), configuration: .init()) }.buttonStyle(QuietButton())
            Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: w.path)]) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(RoundButton()).say(String(localized: "Show in Finder"))
        }.padding(.horizontal, 16).padding(.vertical, 13).background(over ? Tint.well.opacity(0.5) : .clear).onHover { over = $0 }.contextMenu { Button("Copy Path") { copyText(w.path) } }
    }
}

// MARK: Old branches

struct BranchList: View {
    @Environment(AppModel.self) var m
    var body: some View {
        let p = m.projects, by = Dictionary(grouping: p.branches, by: \.repo).sorted { $0.key < $1.key }, ready = p.branches.filter { $0.state == .ready }
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                Text("Branches whose work is in the main branch already. Put Away hides one and keeps its commits in the repository until you put it back. Nothing changes on a remote.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0)
                if !p.branches.isEmpty { Button("Tick All Ready (\(ready.count))") { p.pickedBranches.formUnion(ready.map(\.id)) }.buttonStyle(QuietButton(tint: Tint.green)).disabled(ready.isEmpty || p.reading); Button(p.pickedBranches.count < 2 ? "Put Away" : "Put \(p.pickedBranches.count) Away") { Task { await p.putAway() } }.buttonStyle(QuietButton(tint: Tint.green)).disabled(p.pickedBranches.isEmpty) }
            }
            if p.branches.isEmpty { if p.reading { Wait("Asking Git…") } else if p.away.isEmpty { Empty(title: "No old branches", text: "Every branch here has work that is not in the main branch yet, or is one you keep.") } }
            ForEach(by, id: \.key) { repo, l in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) { Image(systemName: "arrow.triangle.branch").font(.system(size: 12, weight: .medium)).foregroundStyle(Tint.green); Text(verbatim: baseOf(repo)).type(15, .medium, .serif).foregroundStyle(Tint.ink); Spacer() }.padding(.horizontal, 16).padding(.vertical, 12)
                    ForEach(l) { b in
                        Rectangle().fill(Tint.cardEdge).frame(height: 1)
                        HStack(alignment: .top, spacing: 6) {
                            Tick(on: p.pickedBranches.contains(b.id), can: !p.reading, name: String(localized: "Tick \(b.name)")) { if $0 { p.pickedBranches.insert(b.id) } else { p.pickedBranches.remove(b.id) } }.padding(.top, -5)
                            VStack(alignment: .leading, spacing: 5) { HStack(spacing: 9) { Text(verbatim: b.name).type(13, .medium, .monospaced).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); StatePill(state: b.state) }; Dots(items: [b.last.map { String(localized: "last commit \($0.formatted(.relative(presentation: .named)))") } ?? "", b.onRemote ? String(localized: "also on a remote") : String(localized: "only on this Mac")]); ForEach(b.reasons, id: \.self) { Text(verbatim: words($0)).type(12).foregroundStyle(Tint.ink).fixedSize(horizontal: false, vertical: true) } }
                            Spacer(minLength: 0)
                        }.padding(.leading, 10).padding(.trailing, 16).padding(.vertical, 11)
                    }
                }.panel(16)
            }
            if !p.away.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) { Text("Put away").type(15, .medium, .serif).foregroundStyle(Tint.ink); Text("Kept in the repository until you put them back. They take almost no space.").type(12).foregroundStyle(Tint.soft) }.padding(16)
                    ForEach(p.away) { b in Rectangle().fill(Tint.cardEdge).frame(height: 1); HStack(spacing: 12) { VStack(alignment: .leading, spacing: 3) { Text(verbatim: b.name).type(13, .medium, .monospaced).foregroundStyle(Tint.ink).lineLimit(1).truncationMode(.middle); Dots(items: [baseOf(b.repo), String(b.head.prefix(8))]) }; Spacer(); Button("Put Back") { Task { await p.putBack(b) } }.buttonStyle(QuietButton(tint: Tint.green)) }.padding(.horizontal, 16).padding(.vertical, 10) }
                }.panel(16)
            }
            if p.openBranches > 0 { Text(p.openBranches == 1 ? "1 other branch is not in the main branch yet, so it is not on this list." : "\(p.openBranches) other branches are not in the main branch yet, so they are not on this list.").type(12).foregroundStyle(Tint.faint) }
            if p.unclearBranches > 0 { Text("Git could not tell for \(p.unclearBranches) more.").type(12).foregroundStyle(Tint.faint) }
        }
    }
}

// MARK: Shared caches

struct CacheList: View {
    @Environment(AppModel.self) var m; @State private var places = false
    var body: some View {
        let p = m.projects
        VStack(alignment: .leading, spacing: 14) {
            if let l = p.caches {
                HStack { Text("Downloads and build data that all your projects share. Each tool fills its cache again when it needs to.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true); Spacer(); if p.looking { ProgressView().controlSize(.small) } else { Button("Look Again") { Task { await p.look() } }.buttonStyle(QuietButton()) } }
                if l.isEmpty { Empty(title: "No shared caches", text: "None of the places I know exists on this Mac.") } else { VStack(spacing: 0) { ForEach(l) { c in if c.id != l.first?.id { Rectangle().fill(Tint.cardEdge).frame(height: 1) }; CacheLine(c: c) } }.panel(16) }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text("These are outside your chosen folders").type(17, .medium, .serif).foregroundStyle(Tint.ink)
                    Text("Tools such as Xcode, npm, Cargo and Gradle keep downloads for all projects in your home folder. They often take more space than the projects. I look only at the known places, and only when you press Look.").type(13).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 640, alignment: .leading)
                    HStack(spacing: 14) { if p.looking { ProgressView().controlSize(.small); Text("Looking…").type(13).foregroundStyle(Tint.soft) } else { Button("Look") { Task { await p.look() } }.buttonStyle(MainButton()) }; Button(places ? "Hide the Places" : "Show the \(DevCaches.all.count) Places") { withAnimation(.snappy(duration: 0.2)) { places.toggle() } }.buttonStyle(LinkButton()) }
                    if places { LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) { ForEach(DevCaches.all.flatMap(\.paths), id: \.self) { Text(verbatim: "~/" + $0).type(11.5, .regular, .monospaced).foregroundStyle(Tint.soft).lineLimit(1).truncationMode(.middle) } }.padding(.top, 2) }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading).panel(18)
            }
        }
    }
}
private struct CacheLine: View {
    @Environment(AppModel.self) var m; var c: DevCache
    var body: some View {
        let p = m.projects
        HStack(alignment: .top, spacing: 6) {
            Tick(on: p.picked.contains(c.id), can: c.state != .keep && !p.looking, name: String(localized: "Tick \(told(c.rule.tool) ?? "")")) { p.tick(c.id, $0) }.padding(.top, -5)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 9) { StoneShape().fill(Tint.language(c.rule.language)).frame(width: 10, height: 10); Text(verbatim: told(c.rule.tool) ?? "").type(13.5, .medium).foregroundStyle(Tint.ink); StatePill(state: c.state); Spacer(); Text(verbatim: sizeText(c.own)).type(13, .medium).monospacedDigit().foregroundStyle(Tint.ink) }
                Text(verbatim: (c.parts.isEmpty ? c.rule.paths.map { "~/" + $0 } : c.parts.map { "~" + $0.path.dropFirst(AppModel.home.count) }).joined(separator: ", ")).type(11.5, .regular, .monospaced).foregroundStyle(Tint.faint).lineLimit(1).truncationMode(.middle)
                ForEach(c.reasons, id: \.self) { r in HStack(alignment: .firstTextBaseline, spacing: 7) { Circle().fill(c.state == .keep ? Tint.soft : Tint.gold).frame(width: 4, height: 4).offset(y: -2); Text(verbatim: words(r)).type(12).foregroundStyle(Tint.ink).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) } }
                if let k = c.rule.command { Button("Copy the Command") { copyText(k) }.buttonStyle(LinkButton()) }
                else { Text("To fill it again: \(Bundle.main.localizedString(forKey: c.rule.back, value: c.rule.back, table: nil)). You lose: \(Bundle.main.localizedString(forKey: c.rule.lose, value: c.rule.lose, table: nil))").type(11.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) }
            }
        }.padding(.leading, 10).padding(.trailing, 16).padding(.vertical, 12)
            .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(c.parts.map { URL(fileURLWithPath: $0.path) }) }; if let u = URL(string: c.rule.source) { Button("Read the Official Page") { NSWorkspace.shared.open(u) } } }
    }
}

// MARK: The reminder

struct ReminderLine: View {
    @Environment(AppModel.self) var m
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: m.settings.devRemind ? "bell.fill" : "bell").font(.system(size: 14, weight: .medium)).foregroundStyle(m.settings.devRemind ? Tint.gold : Tint.faint).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) { Text("Remind me once a month").type(13, .medium).foregroundStyle(Tint.ink); Text("Only when projects you have not touched for 90 days hold 1 GB or more. It tells you and clears nothing. TidyFiles has to be running.").type(12).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true) }; Spacer()
            Toggle("Remind me once a month", isOn: Binding(get: { m.settings.devRemind }, set: { m.projects.setReminder($0) })).toggleStyle(.switch).controlSize(.small).labelsHidden()
        }.padding(16).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tint.well)).padding(.top, 6)
    }
}
