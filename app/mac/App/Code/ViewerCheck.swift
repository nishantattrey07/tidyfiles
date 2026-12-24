import AppKit
import TidyEngine

/// Opens made-up text files in the viewer, one after another and at several window sizes, and measures how long the window is stuck: used for testing, never in normal use.
/// `TIDYFILES_ONLY=viewer TIDYFILES_SUPPORT=<empty folder> TidyFiles --shots <folder> [--dark] [-AppleShowScrollBars Always]`
/// The log is written before each file is opened, so after a crash its last line names the file. `TIDYFILES_OPENS=<n>` sets how many files are opened (200).
/// `TIDYFILES_FILES=notes 1.txt,*.md` takes only these files.
/// `TIDYFILES_VIEWER=pictures` takes a picture of one file of each kind instead (`TIDYFILES_SIZE=880x620` sets the window; without `pictures` it stands for the smallest sizes) and `TIDYFILES_VIEWER=keys` clicks in a text and presses the keys.
@MainActor enum ViewerCheck {
    nonisolated static let on = CommandLine.arguments.contains("--shots") && ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "viewer"
    private static func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    private static func views<V: NSView>(_ v: NSView?) -> [V] { guard let v else { return [] }; return ((v as? V).map { [$0] } ?? []) + v.subviews.flatMap { views($0) as [V] } }
    /// The text beside the side panel, whoever shows it.
    static func text(_ w: NSWindow) -> NSTextView? { let l = (views(w.contentView) as [NSTextView]).filter { $0.frame.width > 300 && !$0.isHiddenOrHasHiddenAncestor }; return l.last { !$0.string.isEmpty } ?? l.last }

    static func run(_ m: AppModel, note: @escaping (String) -> Void, memory: @escaping () -> Int, picture: (NSWindow, String) -> Void) async {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { note("viewer: no window"); return }
        let root = join(m.support, "Practice/Viewer"), names = asked(make(root) + odd(root) + marks(root)), cards = names.map { n -> Card in var c = Card(FileInfo(path: join(root, n)), root: root), r = Reading(); r.text = String((contents[n] ?? "").prefix(4000)); c.keep(r); return c }
        switch ProcessInfo.processInfo.environment["TIDYFILES_VIEWER"] { case "pictures": await pictures(m, w, root, picture); return; case "keys": await keys(m, w, cards, note); return; default: break }
        if cards.isEmpty { note("viewer: NO SUCH FILE"); return }
        let small = ProcessInfo.processInfo.environment["TIDYFILES_SIZE"] != nil, sizes = small ? [(880, 620), (1000, 640), (900, 620), (960, 700)] : [(1300, 860), (1180, 760), (1512, 900), (1000, 640), (1247, 811), (1100, 700)], count = Int(ProcessInfo.processInfo.environment["TIDYFILES_OPENS"] ?? "") ?? 200
        note("viewer: \(names.count) made-up files, scroll bars \(NSScroller.preferredScrollerStyle == .legacy ? "always" : "when scrolling"), \(CommandLine.arguments.contains("--dark") ? "dark" : "light"), memory \(memory()) MB")
        for (what, name) in [("text", "code 0.swift"), ("page", "notes 1.md"), ("table", "table 0.csv")] where names.contains(name) { let meter = Speed.Meter(); m.viewer = ViewerState(cards: cards.filter { $0.name == name }, at: 0); await wait(1000); note(String(format: "viewer: the very first %@: longest wait %.0f ms", what, meter.end().longest)); m.viewer = nil; await wait(400) }
        var waits: [(Double, String)] = [], wrong: [String] = [], opened = 0, fast = 0, quick: [Double] = [], shows: [(Double, String)] = []; let whole = Speed.Meter()
        /// Until the text of this file is there; how long that took.
        func there(_ name: String) async -> Double? { if name.hasSuffix(".csv") || starts[name]?.isEmpty != false { return nil }; let t = Date(); while text(w)?.string.hasPrefix(starts[name] ?? "") != true, Date().timeIntervalSince(t) < 5 { await wait(5) }; return Date().timeIntervalSince(t) * 1000 }
        while opened < count {
            let round = opened / cards.count, i = opened % cards.count, z = sizes[round % sizes.count]; if i == 0 { w.setContentSize(NSSize(width: z.0, height: z.1)); await wait(200) }
            opened += 1; note("viewer: open \(opened) \(z.0)x\(z.1) \(cards[i].name)"); let meter = Speed.Meter()
            m.viewer = ViewerState(cards: cards, at: i); await wait(10); if let ms = await there(cards[i].name) { shows.append((ms + 10, cards[i].name)) }
            await wait(260)
            if let s = text(w)?.enclosingScrollView, abs(s.contentView.bounds.minY + s.contentView.contentInsets.top) > 4 { wrong.append("\(cards[i].name) does not start at the top but at \(s.contentView.bounds.minY)") } // plain text has a margin of 3 points
            if let s = text(w)?.enclosingScrollView { for k in 1...3 { s.contentView.scroll(to: NSPoint(x: 0, y: k * 900)); s.reflectScrolledClipView(s.contentView); await wait(20) } }
            if opened % 5 == 0 { w.setContentSize(NSSize(width: z.0 - 37, height: z.1 - 21)); await wait(60); w.setContentSize(NSSize(width: z.0, height: z.1)); await wait(60) }
            waits.append((meter.end().longest, cards[i].name)); if let bad = await other(w, root, cards[i].name) { wrong.append(bad) }
            if opened % 9 == 0 { let meter = Speed.Meter(); defer { quick.append(meter.end().longest) }; for k in 1...8 { fast += 1; m.viewer = ViewerState(cards: cards, at: (i + k) % cards.count); await wait(k % 3 * 12) }; await wait(400); _ = await there(cards[(i + 8) % cards.count].name); if let bad = await other(w, root, cards[(i + 8) % cards.count].name) { wrong.append(bad) } } // as fast as a held arrow key
            if round % 2 == 1 { m.viewer = nil; await wait(300) }
        }
        m.viewer = nil; await wait(400); let all = waits.map(\.0).sorted(), r = whole.end()
        note(String(format: "viewer: finished without a crash: %d opened and %d passed quickly; longest wait %.0f ms, usual longest wait of a file %.0f ms, %d waits over 100 ms; memory %d MB", opened, fast, r.longest, all[all.count / 2], r.over, memory()))
        for (what, l) in [("text files", waits.filter { !$0.1.hasSuffix(".csv") }.map(\.0)), ("tables", waits.filter { $0.1.hasSuffix(".csv") }.map(\.0)), ("quick changes", quick)] { note("viewer: longest waits, \(what): \(l.sorted(by: >).prefix(6).map { Int($0) }) ms") }
        note("viewer: longest until the text is there: \(shows.sorted { $0.0 > $1.0 }.prefix(6).map { "\($0.1) \(Int($0.0)) ms" }), usually \(Int(shows.map(\.0).sorted().dropFirst(shows.count / 2).first ?? 0)) ms")
        note("viewer: slowest: \(waits.sorted { $0.0 > $1.0 }.prefix(5).map { "\($0.1) \(Int($0.0)) ms" })"); note("viewer: another file's text, after opening or quick changes: \(wrong.isEmpty ? "never" : "\(wrong)")")
    }
    /// What is wrong when the text on the screen is not the start of this file.
    private static func other(_ w: NSWindow, _ root: String, _ name: String) async -> String? {
        guard let shown = text(w)?.string else { return name.hasSuffix(".csv") ? nil : "\(name) shows no text" }; if name.hasSuffix(".csv") { return "\(name) still has a text over it: “\(shown.prefix(30))”" }
        guard let start = starts[name] else { return "\(name) has no known start" }; if start.isEmpty { return shown.isEmpty ? nil : "\(name) shows “\(shown.prefix(30))”" }
        if !shown.hasPrefix(start) { return "\(name) shows “\(shown.prefix(30))”" }; if !isMarkdown(name) { return nil }
        return await Task.detached { if case .plain(let t) = readLook(join(root, name)).body, keepsLetters(t, in: shown) { return nil }; return "\(name) HAS LOST LETTERS" }.value // away from the main thread, so that it is not measured
    }
    /// The files named in `TIDYFILES_FILES`; "*.md" stands for all with that ending.
    private static func asked(_ all: [String]) -> [String] { guard let l = ProcessInfo.processInfo.environment["TIDYFILES_FILES"]?.split(separator: ",").map(String.init) else { return all }; return all.filter { n in l.contains { $0 == n || $0.hasPrefix("*") && n.hasSuffix($0.dropFirst()) } } }
    private static func pictures(_ m: AppModel, _ w: NSWindow, _ root: String, _ picture: (NSWindow, String) -> Void) async {
        let size = (ProcessInfo.processInfo.environment["TIDYFILES_SIZE"] ?? "").split(separator: "x").compactMap { Double($0) }; w.setContentSize(size.count == 2 ? NSSize(width: size[0], height: size[1]) : NSSize(width: 1300, height: 860))
        for n in ProcessInfo.processInfo.environment["TIDYFILES_FILES"] != nil ? asked(make(root) + odd(root) + marks(root)) : ["notes 1.txt", "notes 1.md", "letter 1.rtf", "list 1.json", "table 1.csv", "run 1.log", "code 1.swift"] + odd(root) + marks(root) + ["gone.txt"] { m.viewer = ViewerState(cards: [Card(FileInfo(path: join(root, n)), root: root)], at: 0); await wait(1500); picture(w, n.replacingOccurrences(of: " ", with: "-")); m.viewer = nil; await wait(400) }
    }
    /// Presses the keys as a person would, before and after a click in the text.
    private static func keys(_ m: AppModel, _ w: NSWindow, _ files: [Card], _ note: (String) -> Void) async {
        Speed.pdf("A made-up page", join(files[0].root, "page.pdf")); let text = files.filter { $0.ext == "txt" }, page = Card(FileInfo(path: join(files[0].root, "page.pdf")), root: files[0].root), cards = [text[4], text[5], page, text[3]]
        w.makeKeyAndOrderFront(nil); await wait(800); var behind = false // a click in a window behind another app only brings it to the front: then the text is given the keys as a click would
        func press(_ code: UInt16, _ s: String, _ flags: NSEvent.ModifierFlags = []) async { for t in [NSEvent.EventType.keyDown, .keyUp] { if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: (123...126).contains(code) ? flags.union([.function, .numericPad]) : flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code) { NSApp.postEvent(e, atStart: false) } }; await wait(500) }
        func click(_ v: NSView) async { let p = v.convert(NSPoint(x: v.visibleRect.midX, y: v.visibleRect.minY + 60), to: nil); for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { if let e = NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.postEvent(e, atStart: false) } }; await wait(400); if w.firstResponder !== v { behind = true; w.makeFirstResponder(v) } }
        func at(_ s: String, _ want: Int?) { note("keys: \(m.viewer?.at == want ? "ok" : "WRONG, at \(m.viewer.map { "\($0.at)" } ?? "closed")"): \(s)") }
        let right: UInt16 = 124, left: UInt16 = 123, down: UInt16 = 125, up: UInt16 = 126
        m.viewer = ViewerState(cards: cards, at: 0); await wait(900); await press(right, "\u{F703}"); at("right arrow before a click", 1); await press(left, "\u{F702}"); at("left arrow before a click", 0)
        if let t = Self.text(w) { await click(t); note("keys: \(behind ? "the window is behind another app, so the text got the keys without a click" : "the click went into the text")") } else { note("keys: NO TEXT TO CLICK") }
        await press(down, "\u{F701}"); at("down arrow after a click", 1); await press(right, "\u{F703}"); at("on to a PDF", 2); await press(right, "\u{F703}"); at("past the PDF", 3); await press(up, "\u{F700}"); at("back to the PDF", 2); await press(left, "\u{F702}"); at("back to the text", 1)
        if let t = Self.text(w) { await click(t); let was = t.string; await press(0, "a"); note("keys: a letter changes nothing: \(t.string == was)"); if !behind { await press(0, "a", .command); note("keys: Command-A marks all: \(t.selectedRange().length == (t.string as NSString).length)") }; at("still the same file", 1); await click(t); await press(right, "\u{F703}", .shift); note("keys: Shift and an arrow mark letters: \(t.selectedRange().length), the text has the keys: \(w.firstResponder === t)"); at("still the same file", 1) }
        await press(49, " "); at("space closes after a click", nil)
        m.viewer = ViewerState(cards: cards, at: 0); await wait(900); if let t = Self.text(w) { await click(t) }; await press(53, "\u{1B}"); at("Escape closes after a click", nil)
        m.viewer = ViewerState(cards: [cards[0]], at: 0); await wait(900); if let t = Self.text(w) { await click(t) }; await press(49, " "); at("space closes a single file", nil)
        m.viewer = ViewerState(cards: cards, at: 0); await wait(900); await press(49, " "); at("space closes before a click", nil)
        // from a formatted page to plain text and back: the view with the text on the screen must have the keys each time
        let mixed = ["notes 1.md", "notes 2.txt", "everything.md", "too deep.md", "notes 0.md"].compactMap { n in files.first { $0.name == n } }; m.viewer = ViewerState(cards: mixed, at: 0); await wait(900); if let t = Self.text(w) { await click(t) }
        func has(_ k: Int) async {
            at("\(mixed[k].name)", k); guard let t = Self.text(w) else { note("keys: NO TEXT"); return }; let here = w.firstResponder === t || !(w.firstResponder is NSTextView); t.selectAll(nil); let all = t.selectedRange().length == (t.string as NSString).length && t.selectedRange().length > 0
            note("keys: \(here && all && t.string.hasPrefix(starts[mixed[k].name] ?? "?") ? "ok" : "WRONG"): \(mixed[k].name) is on the screen, no hidden text has the keys (\(w.firstResponder === t ? "the text" : "the window") has them), all of it can be marked, \(t.textLayoutManager == nil ? "a page" : "plain")")
            t.setSelectedRange(NSRange(location: 0, length: 0))
        }
        await has(0); for k in 1..<mixed.count { await press(right, "\u{F703}"); await has(k) }; if let t = Self.text(w) { await click(t) }; for k in (0..<mixed.count - 1).reversed() { await press(left, "\u{F702}"); await has(k) }
        if let t = Self.text(w) { await click(t); await press(right, "\u{F703}", .shift); note("keys: \(t.selectedRange().length > 0 ? "ok" : "WRONG"): Shift and an arrow mark letters in a page"); at("still the same page", 0) }; await press(53, "\u{1B}"); at("Escape closes a page after a click", nil)
        m.viewer = ViewerState(cards: mixed, at: 0); await wait(900); if let t = Self.text(w) { await click(t) }; await press(49, " "); at("space closes a page after a click", nil)
    }

    // MARK: Made-up files

    private static var contents: [String: String] = [:]
    /// How the text of each file begins on the screen; no two files begin alike. Empty where a sentence is shown instead of a text.
    private static var starts: [String: String] = [:]
    /// The files that are hard to show: very long, not text, or of a kind that has to be read whole.
    private static func odd(_ root: String) -> [String] {
        let hindi = "बगीचे की केतली नदी के पास रखी है और खिड़की खुली है ", white = NSAttributedString(string: "White letters on black paper.\n", attributes: [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 14)]), black = NSAttributedString(string: "A heading\nand a line below it.\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 15)])
        func rich(_ a: NSAttributedString, _ t: NSAttributedString.DocumentType, _ paper: NSColor = .white) -> Data { (try? a.data(from: NSRange(location: 0, length: a.length), documentAttributes: [.documentType: t, .backgroundColor: paper])) ?? Data() }
        let files: [String: Data] = ["empty.txt": Data(), "not text.txt": Data((0..<3000).map { UInt8($0 % 256) }), "README": Data("A file without an ending.\nIts second line.\n".utf8), "settings.yaml": Data("garden: kettle\nlist:\n  - ladder\n".utf8),
            "one line.json": Data(("{\"list\": [" + String(repeating: "{\"name\": \"kettle\", \"count\": 12}, ", count: 40_000) + "{}]}").utf8), "one line in Hindi.txt": Data(("एक " + String(repeating: hindi, count: 3000)).utf8), "long in Hindi.txt": Data(("दो\n" + String(repeating: hindi + hindi + "\n", count: 8000)).utf8), "very long.log": Data(String(repeating: "2026-01-02 10:00:00 [river] the kettle is on the ladder\n", count: 100_000).utf8),
            "dark paper.rtf": rich(white, .rtf, .black), "one line in Hindi.rtf": rich(NSAttributedString(string: "Start\n" + String(repeating: hindi, count: 3000) + "\nEnd\n", attributes: [.font: NSFont.systemFont(ofSize: 13)]), .rtf), "page.odt": rich(NSAttributedString(string: "An open document\nand a line below it.\n"), .openDocument), "settings.plist": (try? PropertyListSerialization.data(fromPropertyList: ["garden": "kettle"], format: .binary, options: 0)) ?? Data(), "very long.rtf": Data((#"{\rtf1\ansi{\fonttbl\f0\fswiss Helvetica;}\f0\fs24 "# + String(repeating: #"The \b kettle\b0  is on the ladder.\par "#, count: 60_000) + "}").utf8)]
        for (n, d) in files { try? d.write(to: URL(fileURLWithPath: join(root, n))) }; try? black.rtfdFileWrapper(from: NSRange(location: 0, length: black.length))?.write(to: URL(fileURLWithPath: join(root, "page.rtfd")), options: .atomic, originalContentsURL: nil)
        starts.merge(["empty.txt": "", "not text.txt": "", "README": "A file without", "settings.yaml": "garden: kettle", "one line.json": "{\"list\": [", "one line in Hindi.txt": "एक बगीचे", "long in Hindi.txt": "दो\n", "very long.log": "2026-01-02 10:00:00 [river] the", "dark paper.rtf": "White letters", "one line in Hindi.rtf": "Start\nबगीचे", "page.odt": "An open document", "page.rtfd": "A heading", "settings.plist": "<?xml", "very long.rtf": "The kettle"]) { $1 }
        return files.keys.sorted() + ["page.rtfd"]
    }
    /// Markdown files that are hard to show as a page. The ones that are too much for a page are shown as they are written.
    private static func marks(_ root: String) -> [String] {
        let hindi = "बगीचे की केतली नदी के पास रखी है और खिड़की खुली है ", arabic = "الغلاية على السلم بجانب النهر والنافذة مفتوحة ", part = "## The ladder\n\nThe **kettle** is *on* the `ladder` by the [river](https://river.example/a).\n\n- one\n- two\n  - three\n\n| a | b |\n|---|---|\n| copper | signal |\n\n```\ncode\n```\n\n> a quote\n\n"
        func rows(_ n: Int, _ c: Int, _ cell: (Int, Int) -> String) -> String { "|" + (0..<c).map { " Column \($0) |" }.joined() + "\n|" + String(repeating: "---|", count: c) + "\n" + (0..<n).map { r in "|" + (0..<c).map { " \(cell(r, $0)) |" }.joined() + "\n" }.joined() }
        let files: [(String, String, String)] = [
            ("everything.md", "Everything\n", "# Everything\n\nWith **bold**, *italic*, ~~struck~~, `code`, a [link](https://garden.example/x) and ![a red kettle](kettle.png).\n\n- a point\n  1. a number inside\n- [ ] to do\n- [x] done\n\n> A quote\n>\n> > in a quote\n\n| Name | Amount | Where |\n|:--|--:|:-:|\n| Kettle | 12.50 | station |\n| Ladder, with a long description that has to wrap inside its cell, because it is too long for one line | 40 | |\n\n---\n\n### Third\n#### Fourth\n##### Fifth\n###### Sixth\n\n```swift\nlet kettle = 1\n    // indented\n```\n\n<div>HTML as text</div>\n"),
            ("broken.md", "Broken\n", "# Broken\n\n**never closed *and `not this\n\n| a | b\n|--|\n| c |\n\n[no address](\n\n![\n\n> - > 1.\n\n<div <b>\n\n```\nnever closed **either**\n"),
            ("deep.md", "Deep\n", "# Deep\n\n" + (0..<60).map { String(repeating: "  ", count: $0) + "- step \($0)\n" }.joined() + "\n" + String(repeating: "> ", count: 60) + "bottom\n"), ("too deep.md", "# Too deep", "# Too deep\n\n" + String(repeating: ">", count: 5000) + " bottom\n"),
            ("huge table.md", "Huge table\n", "# Huge table\n\n" + rows(1500, 3) { "cell \($0) \($1) garden" }), ("wide table.md", "Wide table\n", "# Wide table\n\n" + rows(60, 40) { "cell \($0) \($1)" }), ("too many cells.md", "# Too many", "# Too many cells\n\n" + rows(4000, 4) { "\($0) \($1)" }),
            ("long words.md", "Long words\n", "# Long words\n\n" + rows(12, 3) { r, c in c == 1 ? String(repeating: "kettleladder", count: 5 + r * 8) : "short \(r)" }), ("only a table.md", "Column 0\n", rows(3, 2) { "cell \($0) \($1)" }),
            ("one line.md", "One line\n", "# One line\n\n" + String(repeating: "garden kettle ", count: 30_000)), ("one paragraph.md", "# One paragraph", "# One paragraph\n\n" + String(repeating: "garden kettle window\n", count: 3000)),
            ("languages.md", "भाषाएँ\n", "# भाषाएँ\n\n" + String(repeating: hindi, count: 30) + "\n\n" + String(repeating: arabic, count: 20) + "\n\n- " + hindi + "\n- " + arabic + "\n- 🎉 👩‍👩‍👧 🇮🇳\n\n| नाम | اسم |\n|---|---|\n| केतली | غلاية |\n"), ("long in Hindi.md", "लंबा\n", "# लंबा\n\n" + String(repeating: hindi + hindi + hindi + "\n\n", count: 480)),
            ("deep points.md", "Points\n", "# Points\n\n" + String(repeating: "> - ", count: 2400) + "bottom\n"), ("many languages.md", "# नदी\n", "# नदी\n\n" + (1...25).map { "## Part \($0)\n\n" + String(repeating: hindi, count: 12) + "\n\n" + String(repeating: arabic, count: 12) + "\n\n- " + arabic + "\n- 🎉 👩‍👩‍👧 🇮🇳 " + hindi + "\n\n| नाम | اسم |\n|---|---|\n| केतली | غلاية |\n\n" }.joined()),
            ("front matter.md", "title: Kettle\n", "---\ntitle: Kettle\ntags: [garden, river]\n---\n\n# After the facts\n\nText.\n"), ("empty.md", "", ""), ("long code.md", "Long code\n", "# Long code\n\n```\n" + String(repeating: "let kettle = ladder(river: 12) // garden\n", count: 4600) + "```\n"),
            ("nearly too long.md", "Nearly\n", "# Nearly\n\n" + String(repeating: part, count: 195_000 / part.utf8.count)), ("1 MB.md", "# One", "# One megabyte\n\n" + String(repeating: part, count: 990_000 / part.utf8.count))]
        for (n, start, t) in files { contents[n] = t; starts[n] = start; try? Data(t.utf8).write(to: URL(fileURLWithPath: join(root, n))) }; return files.map(\.0)
    }
    private static func make(_ root: String) -> [String] {
        let words = "garden kettle window ladder river pencil station blanket copper market signal bridge".split(separator: " ").map(String.init); var seed: UInt64 = 4
        func pick(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        func say(_ n: Int) -> String { (0..<n).map { _ in words[pick(words.count)] }.joined(separator: " ") }
        func fill(_ size: Int, _ part: () -> String) -> String { var s = ""; while s.utf8.count < size { s += part() }; return s }
        contents = [:]
        func notes(_ i: Int, _ size: Int) -> String { "# Notes \(i)\n\n" + fill(size) { "## \(say(3))\n\n\(say([8, 40, 120][pick(3)]))\n\n- \(say(6))\n- \(say(30))\n\n| a | b |\n|---|---|\n| \(say(3)) | \(say(14)) |\n\n```\n  \(say(35))\n```\n\n" } }
        for (i, size) in [300, 1500, 3000, 7000, 13_000, 40_000].enumerated() { contents["notes \(i).txt"] = notes(i, size); contents["notes \(i).md"] = notes(i + 6, size) }
        for (i, size) in [600, 9000, 60_000].enumerated() {
            contents["list \(i).json"] = "{\n  \"file\": \(i),\n  \"items\": [\n" + fill(size) { "    { \"name\": \"\(say(2))\", \"note\": \"\(say(18))\", \"count\": \(pick(900)) },\n" } + "    {}\n  ]\n}\n"
            contents["table \(i).csv"] = "Name \(i),Amount,Note\n" + fill(size) { "\(say(1)),\(pick(900)).00,\(say(7))\n" }
            contents["run \(i).log"] = "start \(i)\n" + fill(size) { "2026-01-02 10:\(10 + pick(49)):\(10 + pick(49)) [\(say(1))] \(say(12 + pick(20)))\n" }
            contents["code \(i).swift"] = "// Sample \(i)\nimport Foundation\n\n" + fill(size) { "/// \(say(16))\nfunc \(say(1))\(pick(9000))(_ x: Int) -> String {\n    let \(say(1)) = \"\(say(24))\"\n    return x > \(pick(90)) ? \(say(1)) : \"\"\n}\n\n" }
            contents["letter \(i).rtf"] = #"{\rtf1\ansi\ansicpg1252{\fonttbl\f0\fswiss Helvetica;\f1\froman Times-Roman;}{\colortbl;\red174\green59\blue37;}"# + "\\f0\\fs32\\b Letter \(i)\\b0\\par\n" + fill(size) { "\\f\(pick(2))\\fs\(22 + pick(3) * 2) \(say(40)) \\cf1 \(say(3))\\cf0  \\i \(say(5))\\i0 .\\par\\par\n" } + "}"
        }
        for (n, t) in contents { starts[n] = n.hasPrefix("letter") ? "Letter \(n.filter(\.isNumber))\n" : isMarkdown(n) ? String(t.dropFirst(2).prefix { $0 != "\n" }) + "\n" : String(t.prefix(200)) }
        let d = Disk(); try? d.mkdirAll(root); for (n, t) in contents { try? Data(t.utf8).write(to: URL(fileURLWithPath: join(root, n))) }; return contents.keys.sorted()
    }
}
