import SwiftUI
import TidyEngine

/// Auto-sort once an hour or in the evening: new files wait where they are, then they are filed together.
extension AppModel {
    var heldCount: Int { held.values.reduce(0, +) }
    func setAutoWhen(_ w: AutoWhen) {
        guard w != settings.autoWhen else { return }; settings.autoWhen = w; settings.autoLast = Date().timeIntervalSince1970
        planAuto(); Task { if w == .once { await sortHeld() } else { await countHeld() } }
    }
    func setAutoAt(_ d: Date) { let c = Calendar.current.dateComponents([.hour, .minute], from: d); settings.autoAt = (c.hour ?? 19) * 60 + (c.minute ?? 0); settings.autoLast = Date().timeIntervalSince1970; planAuto() }
    /// Waits for the next time. It looks at the clock every quarter of an hour: the clock can change, and the Mac can sleep.
    func planAuto() {
        autoTimer?.cancel(); autoTimer = nil; guard settings.auto, let n = nextSort(settings.autoWhen, last: Date(timeIntervalSince1970: settings.autoLast), minute: settings.autoAt) else { nextText = ""; return }
        let left = n.timeIntervalSinceNow, time = n.formatted(date: .omitted, time: .shortened), text = Calendar.current.isDateInToday(n) || left <= 0 ? String(localized: "at \(time)") : String(localized: "tomorrow at \(time)"); if text != nextText { nextText = text }
        autoTimer = Task { if left > 0 { try? await Task.sleep(for: .seconds(min(left + 0.5, 900))) } else { await sortHeld(due: true) }; if !Task.isCancelled { planAuto() } }
    }
    /// Files everything that waited, and says it once.
    func sortHeld(due: Bool = false, only: String? = nil) async {
        while sortingHeld { try? await Task.sleep(for: .milliseconds(300)) }
        guard settings.auto else { return }; sortingHeld = true; let start = Date().timeIntervalSince1970, when = settings.autoWhen; var got: [Arrived] = []
        for s in settings.sources where s.auto && (only == nil || only == s.path) {
            var l = await arrive(s.path, held: true), n = 0
            while l == nil, n < 240 { n += 1; try? await Task.sleep(for: .milliseconds(500)); l = await arrive(s.path, held: true) } // the folder is being read or sorted by hand
            got += l ?? []
        }
        if due, settings.autoWhen == when { settings.autoLast = max(settings.autoLast, start) }
        sortingHeld = false; if !got.isEmpty { tell(got) }; await countHeld()
    }
    private func tell(_ l: [Arrived]) {
        guard l.count > 1 else { arrivals.show(l[0], self); Sound.play("set", settings); return }
        let need = l.filter(\.waits), done = l.count - need.count; var a = need.first ?? l[0]; a.group = l.count; a.folder = ""; a.run = nil; a.waits = !need.isEmpty
        let wait = need.count == 1 ? String(localized: "1 needs you") : String(localized: "\(need.count) need you")
        a.name = done == 0 ? String(localized: "\(files(need.count)) need you") : String(localized: "\(files(done)) filed"); a.was = done == 0 || need.isEmpty ? "" : wait
        arrivals.show(a, self); Sound.play("set", settings)
    }
}

/// When new files are sorted, in Settings.
struct AutoWhenRows: View {
    @Environment(AppModel.self) var m
    var body: some View {
        Picker("When to sort", selection: Binding(get: { m.settings.autoWhen }, set: { m.setAutoWhen($0) })) { Text("At once").tag(AutoWhen.once); Text("Every hour").tag(AutoWhen.hour); Text("In the evening").tag(AutoWhen.evening) }.disabled(!m.settings.auto)
        if m.settings.autoWhen == .evening { DatePicker("Time", selection: Binding(get: { Calendar.current.date(bySettingHour: m.settings.autoAt / 60, minute: m.settings.autoAt % 60, second: 0, of: Date()) ?? Date() }, set: { m.setAutoAt($0) }), displayedComponents: .hourAndMinute).disabled(!m.settings.auto) }
        if m.settings.autoWhen != .once { Text("Until then new files stay where they are, and you can sort them yourself at any time. If the Mac was asleep or TidyFiles was closed, I sort as soon as I can.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
    }
}
