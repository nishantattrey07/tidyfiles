import AppKit
import TidyEngine

/// Opens made-up text files in the viewer, one after another and at several window sizes, and measures how long the window is stuck: used for testing, never in normal use.
/// `TIDYFILES_ONLY=viewer TIDYFILES_SUPPORT=<empty folder> TidyFiles --shots <folder> [--dark] [-AppleShowScrollBars Always]`
/// The log is written before each file is opened, so after a crash its last line names the file. `TIDYFILES_OPENS=<n>` sets how many files are opened (200).
@MainActor enum ViewerCheck {
    nonisolated static let on = CommandLine.arguments.contains("--shots") && ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "viewer"
    private static func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    private static func views<V: NSView>(_ v: NSView?) -> [V] { guard let v else { return [] }; return ((v as? V).map { [$0] } ?? []) + v.subviews.flatMap { views($0) as [V] } }
    /// The text beside the side panel, whoever shows it.
    static func text(_ w: NSWindow) -> NSTextView? { (views(w.contentView) as [NSTextView]).filter { $0.frame.width > 300 && !$0.isHiddenOrHasHiddenAncestor }.last }

    static func run(_ m: AppModel, note: @escaping (String) -> Void, memory: @escaping () -> Int) async {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { note("viewer: no window"); return }
        let root = join(m.support, "Practice/Viewer"), names = make(root), cards = names.map { n -> Card in var c = Card(FileInfo(path: join(root, n)), root: root), r = Reading(); r.text = String((contents[n] ?? "").prefix(4000)); c.keep(r); return c }
        let sizes = [(1300, 860), (1180, 760), (1512, 900), (1000, 640), (1247, 811), (1100, 700)], count = Int(ProcessInfo.processInfo.environment["TIDYFILES_OPENS"] ?? "") ?? 200
        note("viewer: \(names.count) made-up files, scroll bars \(NSScroller.preferredScrollerStyle == .legacy ? "always" : "when scrolling"), \(CommandLine.arguments.contains("--dark") ? "dark" : "light"), memory \(memory()) MB")
        var waits: [(Double, String)] = [], wrong: [String] = [], opened = 0, fast = 0; let whole = Speed.Meter()
        while opened < count {
            let round = opened / cards.count, i = opened % cards.count, z = sizes[round % sizes.count]; if i == 0 { w.setContentSize(NSSize(width: z.0, height: z.1)); await wait(200) }
            opened += 1; note("viewer: open \(opened) \(z.0)x\(z.1) \(cards[i].name)"); let meter = Speed.Meter()
            m.viewer = ViewerState(cards: cards, at: i); await wait(260)
            if let s = text(w)?.enclosingScrollView { for k in 1...3 { s.contentView.scroll(to: NSPoint(x: 0, y: k * 900)); s.reflectScrolledClipView(s.contentView); await wait(20) } }
            if opened % 5 == 0 { w.setContentSize(NSSize(width: z.0 - 37, height: z.1 - 21)); await wait(60); w.setContentSize(NSSize(width: z.0, height: z.1)); await wait(60) }
            waits.append((meter.end().longest, cards[i].name))
            if opened % 9 == 0 { for k in 1...8 { fast += 1; m.viewer = ViewerState(cards: cards, at: (i + k) % cards.count); await wait(k % 3 * 12) }; await wait(400); if let bad = other(w, cards[(i + 8) % cards.count].name) { wrong.append(bad) } } // as fast as a held arrow key
            if round % 2 == 1 { m.viewer = nil; await wait(300) }
        }
        m.viewer = nil; await wait(400); let all = waits.map(\.0).sorted(), r = whole.end()
        note(String(format: "viewer: finished without a crash: %d opened and %d passed quickly; longest wait %.0f ms, usual longest wait of a file %.0f ms, %d waits over 100 ms; memory %d MB", opened, fast, r.longest, all[all.count / 2], r.over, memory()))
        note("viewer: slowest: \(waits.sorted { $0.0 > $1.0 }.prefix(5).map { "\($0.1) \(Int($0.0)) ms" })"); note("viewer: another file's text after quick changes: \(wrong.isEmpty ? "never" : "\(wrong)")")
    }
    /// What is wrong when the text on the screen is not the start of this file.
    private static func other(_ w: NSWindow, _ name: String) -> String? {
        guard !name.hasSuffix(".rtf"), let t = text(w) else { return nil }; let start = String((contents[name] ?? "").prefix(200)); return t.string.hasPrefix(start) ? nil : "\(name) shows “\(t.string.prefix(30))”"
    }

    // MARK: Made-up files

    private static var contents: [String: String] = [:]
    private static func make(_ root: String) -> [String] {
        let words = "garden kettle window ladder river pencil station blanket copper market signal bridge".split(separator: " ").map(String.init); var seed: UInt64 = 4
        func pick(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        func say(_ n: Int) -> String { (0..<n).map { _ in words[pick(words.count)] }.joined(separator: " ") }
        func fill(_ size: Int, _ part: () -> String) -> String { var s = ""; while s.utf8.count < size { s += part() }; return s }
        func notes(_ i: Int, _ size: Int) -> String { "# Notes \(i)\n\n" + fill(size) { "## \(say(3))\n\n\(say([8, 40, 120][pick(3)]))\n\n- \(say(6))\n- \(say(30))\n\n| a | b |\n|---|---|\n| \(say(3)) | \(say(14)) |\n\n```\n  \(say(35))\n```\n\n" } }
        for (i, size) in [300, 1500, 3000, 7000, 13_000, 40_000].enumerated() { contents["notes \(i).txt"] = notes(i, size); contents["notes \(i).md"] = notes(i + 6, size) }
        for (i, size) in [600, 9000, 60_000].enumerated() {
            contents["list \(i).json"] = "{\n  \"file\": \(i),\n  \"items\": [\n" + fill(size) { "    { \"name\": \"\(say(2))\", \"note\": \"\(say(18))\", \"count\": \(pick(900)) },\n" } + "    {}\n  ]\n}\n"
            contents["table \(i).csv"] = "Name \(i),Amount,Note\n" + fill(size) { "\(say(1)),\(pick(900)).00,\(say(7))\n" }
            contents["run \(i).log"] = "start \(i)\n" + fill(size) { "2026-01-02 10:\(10 + pick(49)):\(10 + pick(49)) [\(say(1))] \(say(12 + pick(20)))\n" }
            contents["code \(i).swift"] = "// Sample \(i)\nimport Foundation\n\n" + fill(size) { "/// \(say(16))\nfunc \(say(1))\(pick(9000))(_ x: Int) -> String {\n    let \(say(1)) = \"\(say(24))\"\n    return x > \(pick(90)) ? \(say(1)) : \"\"\n}\n\n" }
            contents["letter \(i).rtf"] = #"{\rtf1\ansi\ansicpg1252{\fonttbl\f0\fswiss Helvetica;\f1\froman Times-Roman;}{\colortbl;\red174\green59\blue37;}"# + "\\f0\\fs32\\b Letter \(i)\\b0\\par\n" + fill(size) { "\\f\(pick(2))\\fs\(22 + pick(3) * 2) \(say(40)) \\cf1 \(say(3))\\cf0  \\i \(say(5))\\i0 .\\par\\par\n" } + "}"
        }
        let d = Disk(); try? d.mkdirAll(root); for (n, t) in contents { try? Data(t.utf8).write(to: URL(fileURLWithPath: join(root, n))) }; return contents.keys.sorted()
    }
}
