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
/// Four pigeonholes with a letter in each: the app's mark.
struct Mark: Shape { func path(in r: CGRect) -> Path { let s = min(r.width, r.height), t = s * 0.1, w = (s - 3 * t) / 2; var p = Path(roundedRect: CGRect(x: r.minX, y: r.minY, width: s, height: s), cornerRadius: s * 0.12); for i in 0..<4 { let h = CGRect(x: r.minX + t + CGFloat(i % 2) * (w + t), y: r.minY + t + CGFloat(i / 2) * (w + t), width: w, height: w); p.addRect(h); p.addRect(CGRect(x: h.minX + w * 0.16, y: h.maxY - w * 0.52, width: w * 0.68, height: w * 0.52)) }; return p } }
struct TidyWidgetView: View {
    @Environment(\.widgetFamily) var size; @Environment(\.colorScheme) var scheme; var e: Moment
    private func rgb(_ v: UInt32) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    private var accent: Color { scheme == .dark ? rgb(0xFF9D84) : rgb(0xA5301D) }
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) { Mark().fill(accent, style: FillStyle(eoFill: true)).frame(width: 24, height: 24); Spacer(minLength: 0); Text(e.facts.waiting.formatted()).font(.system(size: 42, weight: .semibold)).fontWidth(.condensed).minimumScaleFactor(0.6); Text(e.facts.waiting == 1 ? "loose file" : "loose files").font(.system(size: 12)).foregroundStyle(.secondary); Text("\(e.facts.sortedToday) filed today").font(.system(size: 11, weight: .medium)).foregroundStyle(accent) }.frame(maxWidth: size == .systemSmall ? .infinity : 104, alignment: .leading)
            if size != .systemSmall { VStack(alignment: .leading, spacing: 6) { Text("Filed last").font(.system(size: 12, weight: .semibold)).fontWidth(.condensed).foregroundStyle(.secondary); if e.facts.last.isEmpty { Text("Nothing yet").font(.system(size: 12)).foregroundStyle(.secondary) }; ForEach(Array(zip(e.facts.last, e.facts.folders).prefix(4).enumerated()), id: \.offset) { _, x in HStack(spacing: 6) { Text(verbatim: x.0).font(.system(size: 11.5, weight: .medium)).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading); Text(verbatim: x.1.split(separator: "/").last.map(String.init) ?? x.1).font(.system(size: 11, weight: .semibold)).fontWidth(.condensed).lineLimit(1).foregroundStyle(rgb(0x1E1514)).padding(.horizontal, 5).padding(.vertical, 1.5).background(RoundedRectangle(cornerRadius: 2).fill(rgb(0xF3EAD8))).layoutPriority(1) } } }.frame(maxWidth: .infinity, alignment: .leading) }
        }.containerBackground(for: .widget) { scheme == .dark ? rgb(0x1E1514) : rgb(0xF7F4F1) }.widgetURL(URL(string: "tidyfiles://today"))
    }
}
@main struct TidyWidget: Widget { var body: some WidgetConfiguration { StaticConfiguration(kind: "TidyFiles", provider: Provider()) { TidyWidgetView(e: $0) }.configurationDisplayName("TidyFiles").description("Loose files, and what was filed last.").supportedFamilies([.systemSmall, .systemMedium]) } }
