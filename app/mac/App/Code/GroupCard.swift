import SwiftUI
import TidyEngine

// One question for several files that wait, and after the answer: always, or just this time. Nothing moves before you press Sort.

extension Desk {
    /// The questions that still make sense: at least two of their files wait, and you did not choose "one by one" for them.
    var openQuestions: [GroupQuestion] {
        if phase == .sorting { return askedBefore } // the card keeps its room until the files have landed
        guard phase == .ready, !looking, !questions.isEmpty else { return [] }; let w = Set(waiting.map(\.id))
        return questions.filter { !oneByOne.contains($0.id) }.compactMap { q in var q = q; q.files = q.files.filter(w.contains); return q.files.count > 1 ? q : nil }
    }
}
extension AppModel {
    /// The ticked files go to one folder. All at once, so the names are settled only once. Whether to do it always is worked out away from the window.
    func answer(_ d: Desk, _ q: GroupQuestion, _ ticked: Set<String>, _ folder: String) {
        let f = cleanFolder(folder), ids = ticked.intersection(d.waiting.map(\.id)); guard !f.isEmpty, !ids.isEmpty, !refusePrivate([join(d.root, matchFolder(f, d.existing))]) else { return }
        change(d, ids) { $0.folder = f; $0.byHand = true; $0.on = true }; follow(d, ids)
        if ids.count < q.files.count { d.oneByOne.insert(q.id) } // the files you left out wait one by one
        let all = d.items, to = all.first { ids.contains($0.id) }?.folder ?? f, memory = settings.memory, names = settings.folderNames, filed = shelf.all.filter { $0.site != nil && $0.site == q.site && $0.root == d.root }
        Task { let o = await Task.detached(priority: .userInitiated) { alwaysOffer(q, ticked: ids, folder: to, all: all, filed: filed, memory: memory, folderNames: names) }.value; if let o { d.ask = o } }
    }
}

struct GroupCard: View {
    @Environment(AppModel.self) var m; var desk: Desk; var question: GroupQuestion; var more: Int
    private var out: Set<String> { desk.unticked }
    var body: some View {
        let l = desk.items.filter { question.files.contains($0.id) }, ticked = Set(question.files).subtracting(out)
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 11) {
                ZStack { StoneShape().fill(Tint.gold).frame(width: 28, height: 28); Image(systemName: question.site != nil ? "globe" : "square.stack").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white) }
                VStack(alignment: .leading, spacing: 2) { title(l.count).type(13, .semibold).foregroundStyle(Tint.ink).fixedSize(horizontal: false, vertical: true); Text("Where should they go? Untick any that don’t belong.").type(11.5).foregroundStyle(Tint.soft) }
                Spacer(minLength: 0); if more > 0 { Text(more == 1 ? "1 more question" : "\(more) more questions").type(11.5).foregroundStyle(Tint.faint) }
            }
            ScrollView { LazyVStack(alignment: .leading, spacing: 2) { ForEach(l) { row($0, l) } } }.frame(height: CGFloat(min(l.count, 5)) * 34).scrollBounceBehavior(.basedOnSize)
            Flow(spacing: 8) {
                ForEach(question.folders, id: \.self) { f in Button { m.answer(desk, question, ticked, f) } label: { HStack(spacing: 6) { StoneShape().fill(Tint.stone(f)).frame(width: 10, height: 10); Text(verbatim: f) } }.buttonStyle(QuietButton(tint: Tint.green)) }
                other(ticked)
            }.disabled(ticked.isEmpty)
            Button("Ask Me One by One") { desk.oneByOne.insert(question.id) }.buttonStyle(LinkButton(tint: Tint.soft))
        }.padding(13).frame(maxWidth: .infinity, alignment: .leading).panel().accessibilityElement(children: .contain)
    }
    private func title(_ n: Int) -> Text { question.site.map { Text("These \(n) files came from \($0)") } ?? Text("These \(n) files look like \(KINDS[question.kind ?? ""]?.plural ?? "")") }
    private func row(_ i: TrayItem, _ l: [TrayItem]) -> some View {
        HStack(spacing: 9) {
            Toggle(isOn: Binding(get: { !out.contains(i.id) }, set: { if $0 { desk.unticked.remove(i.id) } else { desk.unticked.insert(i.id) } })) { Text(verbatim: i.card.name) }.toggleStyle(.checkbox).labelsHidden()
            Button { m.viewer = ViewerState(cards: l.map(\.card), at: l.firstIndex(of: i) ?? 0) } label: { HStack(spacing: 9) { Thumb(card: i.card, size: 26); Text(verbatim: i.card.name).type(12.5, .medium).foregroundStyle(out.contains(i.id) ? Tint.faint : Tint.ink).lineLimit(1).truncationMode(.middle); Spacer(minLength: 0) }.contentShape(Rectangle()) }.buttonStyle(.plain).help("Look at it")
        }.frame(height: 32)
    }
    private func other(_ ticked: Set<String>) -> some View {
        let used = Array(Set(desk.items.map(\.top) + desk.existing + m.settings.rules.compactMap(\.then.folder))).filter { !$0.isEmpty && $0 != HOLDING && $0 != "Duplicates" }.sorted()
        return Menu("Other Folder…") {
            ForEach(used, id: \.self) { f in Button { m.answer(desk, question, ticked, f) } label: { Text(verbatim: f) } }; Divider()
            Menu("More Folders") { ForEach(FOLDERS.filter { !used.contains($0) && $0 != "Duplicates" }, id: \.self) { f in Button { m.answer(desk, question, ticked, f) } label: { Text(LocalizedStringKey(f)) } } }
            Button("New Folder…") { if let n = askText(String(localized: "Name of the new folder"), String(localized: "It is made inside “\(desk.name)” when you sort.")) { m.answer(desk, question, ticked, n) } }
        }.menuStyle(.button).buttonStyle(QuietButton()).fixedSize()
    }
}
/// "Always put meeting notes in Minutes?" It says how many other files on the lists a yes would change.
struct OfferCard: View {
    @Environment(AppModel.self) var m; var offer: RuleOffer; var done: () -> Void = {}; @State private var others = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(verbatim: offer.ask).type(13, .semibold).foregroundStyle(Tint.ink).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: offer.say + (others == 0 ? "" : " " + String(localized: "A yes also changes \(files(others)) on your list."))).type(11.5).foregroundStyle(Tint.soft).fixedSize(horizontal: false, vertical: true)
            HStack { Button("Yes, Always") { m.accept(offer); done() }.buttonStyle(QuietButton(tint: Tint.green)); Button("Just This Time") { m.decline(offer); done() }.buttonStyle(QuietButton()) }
        }.padding(13).frame(maxWidth: .infinity, alignment: .leading).panel()
        .task(id: offer) { let r = offer.rule, l = m.desks.values.flatMap(\.items); others = await Task.detached { changedBy(r, l) }.value }
    }
}
