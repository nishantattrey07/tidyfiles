import SwiftUI
import WidgetKit

// A small and a wide widget: how many files wait, and what was filed last.

struct Facts: Codable { var waiting = 0; var sortedToday = 0; var last: [String] = []; var folders: [String] = []; var at = 0.0
    static func read() -> Facts { let home = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory(); return FileManager.default.contents(atPath: home + "/Library/Application Support/TidyFiles/widget.json").flatMap { try? JSONDecoder().decode(Facts.self, from: $0) } ?? Facts() } }
struct Moment: TimelineEntry { var date: Date; var facts: Facts }
struct Provider: TimelineProvider {
    func placeholder(in c: Context) -> Moment { Moment(date: .now, facts: Facts(waiting: 12, sortedToday: 8, last: ["Rent agreement.pdf", "Kaveri Cafe receipt.jpg"], folders: ["Documents", "Finance"])) }
    func getSnapshot(in c: Context, completion: @escaping (Moment) -> Void) { completion(c.isPreview ? placeholder(in: c) : Moment(date: .now, facts: .read())) }
    func getTimeline(in c: Context, completion: @escaping (Timeline<Moment>) -> Void) { completion(Timeline(entries: [Moment(date: .now, facts: .read())], policy: .after(.now.addingTimeInterval(1800)))) }
}
struct Star: Shape { func path(in r: CGRect) -> Path { var p = Path(); let R = min(r.width, r.height) / 2; for i in 0..<16 { let a = Double(i) * .pi / 8 - .pi / 2, q = i % 2 == 0 ? R : R * 0.7654, t = CGPoint(x: r.midX + cos(a) * q, y: r.midY + sin(a) * q); i == 0 ? p.move(to: t) : p.addLine(to: t) }; p.closeSubpath(); return p } }
struct TidyWidgetView: View {
    @Environment(\.widgetFamily) var size; @Environment(\.colorScheme) var scheme; var e: Moment
    private var green: Color { scheme == .dark ? Color(red: 0.30, green: 0.80, blue: 0.63) : Color(red: 0.04, green: 0.42, blue: 0.31) }
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) { Star().fill(green).frame(width: 24, height: 24); Spacer(minLength: 0); Text(e.facts.waiting.formatted()).font(.system(size: 36, weight: .medium, design: .serif)).minimumScaleFactor(0.6); Text(e.facts.waiting == 1 ? "loose file" : "loose files").font(.system(size: 12)).foregroundStyle(.secondary); Text("\(e.facts.sortedToday) filed today").font(.system(size: 11, weight: .medium)).foregroundStyle(green) }.frame(maxWidth: size == .systemSmall ? .infinity : 104, alignment: .leading)
            if size != .systemSmall { VStack(alignment: .leading, spacing: 7) { Text("Filed last").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary); if e.facts.last.isEmpty { Text("Nothing yet").font(.system(size: 12)).foregroundStyle(.secondary) }; ForEach(Array(zip(e.facts.last, e.facts.folders).prefix(4).enumerated()), id: \.offset) { _, x in VStack(alignment: .leading, spacing: 0) { Text(verbatim: x.0).font(.system(size: 11.5, weight: .medium)).lineLimit(1).truncationMode(.middle); Text(verbatim: x.1).font(.system(size: 10)).foregroundStyle(.secondary) } } }.frame(maxWidth: .infinity, alignment: .leading) }
        }.containerBackground(for: .widget) { LinearGradient(colors: scheme == .dark ? [Color(red: 0.09, green: 0.12, blue: 0.11), Color(red: 0.05, green: 0.06, blue: 0.06)] : [Color(red: 0.96, green: 0.97, blue: 0.95), Color(red: 0.89, green: 0.91, blue: 0.89)], startPoint: .topLeading, endPoint: .bottomTrailing) }.widgetURL(URL(string: "tidyfiles://today"))
    }
}
@main struct TidyWidget: Widget { var body: some WidgetConfiguration { StaticConfiguration(kind: "TidyFiles", provider: Provider()) { TidyWidgetView(e: $0) }.configurationDisplayName("TidyFiles").description("Loose files, and what was filed last.").supportedFamilies([.systemSmall, .systemMedium]) } }
