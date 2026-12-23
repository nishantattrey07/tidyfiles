import AppKit
import PDFKit
import SwiftUI
import TidyEngine

/// Walks through every page on the practice files and saves a picture of each: used by the test machine, never in normal use.
/// `TidyFiles --shots <folder> [--dark]`
@MainActor enum Shots {
    static let on = CommandLine.arguments.contains("--shots")
    private static var dir = ""; private static var log = ""
    static func startIfAsked(_ m: AppModel) { let a = CommandLine.arguments; guard let i = a.firstIndex(of: "--shots"), i + 1 < a.count else { return }; dir = a[i + 1]; try? Disk().mkdirAll(dir); if a.contains("--dark") { m.settings.look = "dark" } else { m.settings.look = "light" }; m.settings.icon = "marble"; m.applyLook(); note("started"); Task { await run(m); note("done"); await m.finishSaving(); exit(0) } }
    private static func note(_ s: String) { log += "\(Date().formatted(date: .omitted, time: .standard)) \(s)\n"; try? log.write(toFile: join(dir, "log.txt"), atomically: true, encoding: .utf8) }
    private static func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    private static func until(_ limit: Double, _ ok: () -> Bool) async -> Bool { let end = Date().addingTimeInterval(limit); while Date() < end { if ok() { return true }; await wait(0.1) }; return ok() }
    private static func snap(_ name: String, _ id: String = "main") async {
        await wait(0.5); guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains(id) == true && $0.isVisible }) ?? NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) && (id != "settings" || $0.title != "TidyFiles") }) else { note("no window for \(name)"); return }
        shoot(w, name)
    }
    private static func shoot(_ w: NSWindow, _ name: String) {
        let to = join(dir, "\(name).png"); try? FileManager.default.removeItem(atPath: to) // an old picture must not pass for a new one
        w.displayIfNeeded(); let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-o", "-l\(w.windowNumber)", to]; try? p.run(); let end = Date().addingTimeInterval(5); while p.isRunning, Date() < end { usleep(20_000) }; if p.isRunning { p.terminate(); note("\(name): the screen tool did not answer") }
        // A window that waits at the side of the screen gives a small, tilted picture. Then the window draws itself.
        let wide = NSImageRep(contentsOfFile: to)?.pixelsWide ?? 0
        if CGFloat(wide) < w.frame.width * 0.95, let v = w.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: to)); note("\(name): ok, drawn by the window") } else { note("\(name): ok") }
    }
    /// A picture of every page of Settings: the largest window that is not the main one.
    private static func settings() async {
        Windows.settings?(); await wait(1.4)
        for (k, tab) in SettingsView.tabs.enumerated() { NotificationCenter.default.post(name: .init("TidySettingsTab"), object: tab); await wait(0.7); if let w = NSApp.windows.filter({ $0.isVisible && $0.styleMask.contains(.titled) && $0.identifier?.rawValue.contains("main") != true && $0.identifier?.rawValue.contains("rename") != true }).max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) { shoot(w, "2\(3 + k)-settings-\(tab)") } else { note("settings did not open"); break } }
    }
    private static func run(_ m: AppModel) async {
        NSApp.activate(ignoringOtherApps: true); await wait(1.2); if let w = NSApp.windows.first(where: { $0.styleMask.contains(.titled) && $0.isVisible }) { w.setFrame(NSRect(x: 40, y: 60, width: 1240, height: 820), display: true) } else { note("the window did not open") }
        if Speed.on { await Speed.run(m, note: note, memory: memory); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "settings" { m.welcome = false; await settings(); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "saving" { m.welcome = false; await saving(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "private" { m.welcome = false; await privates(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "cards" { m.welcome = false; await cards(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "board" { m.welcome = false; await board(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "alike" { m.welcome = false; await alike(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "numbers" { m.welcome = false; await numbers(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "rules" { m.welcome = false; await rules(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "sites" { m.welcome = false; await sites(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "arrivals" { m.welcome = false; await arrivals(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "reminders" { m.welcome = false; await reminders(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "autotime" { m.welcome = false; await autoTime(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "details" { m.welcome = false; await details(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "spending" { m.welcome = false; await spending(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "commands" { m.welcome = false; await commands(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "projects" { m.welcome = false; await projects(m); note("memory: \(memory()) MB"); return }
        await wait(2.6); await snap("01-welcome")
        await m.startPractice(); let r = m.practiceRoot, d = m.desk(r); note("read: \(d.items.count) files, \(d.ready.count) ready, \(d.waiting.count) to check, \(d.copies.count) copies; model: \(m.modelState)")
        for i in d.items { note("  \(i.card.name)  ->  \(i.folder)/\(i.final)  [\(i.plan.kind) \(i.plan.conf)\(i.on ? "" : ", waits")]\(i.card.problem.map { "  problem: \($0)" } ?? "")") }; for l in d.left { note("  left alone: \(l.name): \(l.why)") }
        await wait(1.5); await snap("02-ready")
        if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) { let f = w.frame; w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 600), display: true); await wait(1); await snap("02-small-window"); w.setFrame(f, display: true); await wait(0.6) }
        if let f = Dictionary(grouping: d.items.filter(\.on), by: \.folder).max(by: { $0.value.count < $1.value.count })?.key { NotificationCenter.default.post(name: .init("TidyOpenCard"), object: f); await wait(0.9); await snap("03-folder-card") }
        NotificationCenter.default.post(name: .init("TidyOpenCard"), object: "?"); await snap("04-to-check"); NotificationCenter.default.post(name: .init("TidyOpenCard"), object: nil)
        if let i = d.items.first(where: { $0.card.name == "document (3).pdf" }) { m.why = WhyState(item: i); await wait(0.6); await snap("05-why"); m.why = nil }
        await wait(0.4); let before = d.ready.count, sort = Task { await m.sort(r) }; await wait(0.55); if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) { shoot(w, "06-sorting") }; await sort.value; note("sorted: \(d.landing.count) of \(before), stayed: \(d.failures)"); await snap("07-sorted"); m.toast = nil
        await m.indexAll(); await m.measuring?.value; m.page = .search; m.query = "flight to Mumbai"; _ = await until(5) { !m.found.isEmpty }; note("search 'flight to Mumbai': \(m.found.map(\.card.name))"); await snap("08-search"); m.query = "how much did I spend at Kaveri Cafe?"; _ = await until(6) { m.answer != nil }; await wait(1); note("answer: \(m.answer?.text ?? "none")"); await snap("09-answer"); m.query = "move screenshots to Pictures"; _ = await until(5) { m.order != nil }; await snap("10-command")
        m.query = "utility cost"; await wait(1.2); note("search 'utility cost': \(m.found.map { "\($0.card.name) \($0.reasons)" })"); m.query = ""
        m.page = .all; await snap("11-all-files"); m.page = .together; await snap("12-together"); m.page = .map; await snap("13-map"); m.page = .today; await snap("14-today"); m.page = .history; await snap("15-history"); m.settings.clean = ["screenshots": 0, "old": 400, "large": 0.05]; m.page = .clean; await wait(1); _ = await until(10) { !m.cleaning }; note("clean up: \(m.clean.map { "\($0.id) \($0.items.count)" })"); await snap("16-clean-up"); m.page = .rules; await snap("17-rules")
        if let c = m.shelf.all.first(where: { $0.ext == "pdf" && $0.kind == "bill" }) ?? m.shelf.all.first { m.viewer = ViewerState(cards: [c], at: 0); await wait(1.5); await snap("18-look"); m.viewer = nil }
        await wait(0.4); m.palette = true; await snap("19-command-k"); m.palette = false; await wait(0.4)
        if let run = m.runs.first { await m.undo(run.id); note("undo: \(m.toast?.text ?? "") \(m.toast?.detail ?? ""), loose again: \(d.items.count)") }; m.toast = nil; m.page = .folder(r); await wait(2.5); await snap("20-after-undo")
        Windows.open("rename"); await m.startRename(((try? Disk().list(r)) ?? []).filter { $0.hasSuffix(".pdf") }.map { join(r, $0) }); await snap("21-rename", "rename"); NSApp.windows.first { $0.identifier?.rawValue.contains("rename") == true }?.close(); m.rename = []
        // A new file arrives while auto-sort is on.
        m.settings.sources[0].auto = true; m.setAuto(true); try? "Blue Lotus Coffee\nReceipt no 88\nDate: 14/12/2026\nFilter coffee x1 90.00\nButter toast x2 160.00\nTotal ₹250.00\nThank you, visit again".write(toFile: join(r, "print (4).txt"), atomically: true, encoding: .utf8); let came = await until(35) { m.arrived.contains { $0.was == "print (4).txt" } }; note("auto-sort: \(came ? m.arrived.first.map { "\($0.was) -> \($0.folder)/\($0.name)" } ?? "" : "nothing arrived")"); await wait(0.9); if let p = NSApp.windows.first(where: { $0 is NSPanel && $0.isVisible && $0.level == .statusBar }) { shoot(p, "22-filed") }; m.setAuto(false)
        await settings()
        for p in About.parts { note("licence: \(p.name): \(p.text.count) characters") }
        NotificationCenter.default.post(name: .init("TidyLicence"), object: "licence-leptonica"); await wait(1); if let w = NSApp.windows.first(where: { $0.attachedSheet != nil })?.attachedSheet { shoot(w, "29-licence") } else { note("the licence did not open") }; NotificationCenter.default.post(name: .init("TidyLicence"), object: nil); await wait(0.5)
        await projects(m)
        note("memory: \(memory()) MB")
        if let n = ProcessInfo.processInfo.environment["TIDYFILES_MANY"].flatMap(Int.init) { await many(m, n) }
        await updates()
    }
    static var frames: [String: CGRect] = [:]
    /// The numbers on the page at four moments, each with a copy of the saved files, so that a log of the same folder can be compared. Run it again with the same support folder for the numbers after a restart.
    private static func numbers(_ m: AppModel) async {
        let made = join(m.support, "Practice/Numbers"), again = (try? Disk().stat(made)) ?? nil != nil; try? Disk().mkdirAll(made); let r = (made as NSString).resolvingSymlinksInPath, old = Date(timeIntervalSinceNow: -86400)
        func write(_ n: String, _ t: String, _ site: String? = nil) {
            let p = join(r, n); try? t.write(toFile: p, atomically: true, encoding: .utf8); if let site, let d = try? PropertyListSerialization.data(fromPropertyList: ["https://\(site)/a"], format: .binary, options: 0) { _ = d.withUnsafeBytes { setxattr(p, "com.apple.metadata:kMDItemWhereFroms", $0.baseAddress, d.count, 0, 0) } }
            try? FileManager.default.setAttributes([.modificationDate: old, .creationDate: old], ofItemAtPath: p)
        }
        if !again {
            let talk = ["Green suits the hedge. Grey hides the dust. Tomas likes neither of them, and Ira has not looked at the colours yet. The paint shop closes early on Saturday, so someone must go before noon.", "A wide gate lets the cart through. A narrow gate looks better from the road. We could keep the old posts and only change the hinges, which are loose since the storm.", "Frogs would come. So would the neighbour's cat. Leave it for spring, when the ground is soft and there is more time for digging and for carrying stones.", "The Nook. The Hideout. Shed number two. Ira wants a vote on Sunday, but nobody agrees on who may vote and whether the children count."]
            for (i, t) in talk.enumerated() { write("talk \(i + 1).md", t, "chat.bluebark.example"); write("page \(i + 1).html", "<html><body><p>\(t)</p></body></html>", "pages.greenleaf.example"); write("loose \(i + 1).md", String(t.reversed().split(separator: " ").joined(separator: " "))) }
            for i in 1...8 { write("bill \(i).txt", "INVOICE\nLantern Hardware\nInvoice no \(100 + i)\nDate: \(i) November 2026\nTotal due ₹\(i)40.00\nPlease pay within 15 days") }
        }
        m.add(r); let d = m.desk(r); _ = await until(60) { d.phase == .ready && !d.items.isEmpty }; _ = await until(120) { !d.looking }; await wait(1.5)
        func tell(_ s: String) async {
            m.saveCards(); await m.finishSaving(); await wait(0.6); let to = join(dir, "saved-\(s)"); try? Disk().mkdirAll(to); for n in ["settings.json", "cards.json"] { try? FileManager.default.copyItem(atPath: join(m.support, n), toPath: join(to, n)) }
            try? "[]".write(toFile: join(to, "private.json"), atomically: true, encoding: .utf8); note("numbers: \(s): \(d.ready.count) ready, \(d.waiting.count) to check, \(d.openQuestions.count) question cards with \(d.openQuestions.reduce(0) { $0 + $1.files.count }) files, model \(m.modelState)")
        }
        if again { await tell("restarted"); return }
        await tell("read"); await snap("60-numbers-read")
        for (k, c) in d.found { var c = c; c.says = nil; d.found[k] = c; m.shelf.put(c) }; await m.read(r); _ = await until(120) { !d.looking }; await wait(1.5); await tell("asked-again")
        while let q = d.openQuestions.first { m.answer(d, q, Set(q.files), "Garden"); await wait(0.5) }; await wait(1); await tell("answered"); await snap("61-numbers-answered")
    }
    /// Pictures that look almost the same, and pictures that only have the same layout. All drawn here.
    private static func alike(_ m: AppModel) async {
        let made = join(m.support, "Practice/Pictures"); try? Disk().mkdirAll(made); let r = (made as NSString).resolvingSymlinksInPath, old = Date(timeIntervalSinceNow: -86400)
        func draw(_ n: String, _ w: Int, _ h: Int, _ lines: [String], _ hue: Double, dots: Int = 0) {
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep); let W = CGFloat(w), H = CGFloat(h); NSColor(hue: hue, saturation: 0.6, brightness: 0.3, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
            for k in 0..<dots { NSColor(hue: hue + 0.1, saturation: 0.5, brightness: 0.7, alpha: 1).setFill(); NSBezierPath(ovalIn: NSRect(x: W * CGFloat((k * 37) % 90) / 100, y: H * CGFloat((k * 53) % 80) / 100, width: W / 8, height: W / 8)).fill() }
            for (k, t) in lines.enumerated() { (t as NSString).draw(at: NSPoint(x: W * 0.1, y: H * (0.68 - CGFloat(k) * 0.12)), withAttributes: [.font: NSFont.boldSystemFont(ofSize: W / 24), .foregroundColor: NSColor.white]) }
            NSGraphicsContext.restoreGraphicsState(); let p = join(r, n); try? rep.representation(using: n.hasSuffix("jpg") ? .jpeg : .png, properties: [:])?.write(to: URL(fileURLWithPath: p)); try? FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: p)
        }
        let poster = ["The quiet half of every garden", "Orchid Farm opens in the spring", "Come early and bring a friend"]
        draw("Screenshot 2026-12-04 at 10.00.00.png", 1200, 630, poster, 0.6); draw("Screenshot 2026-12-04 at 10.05.00.png", 1100, 578, poster, 0.6); draw("garden poster.png", 1200, 630, poster, 0.6); draw("garden wide.png", 1400, 1048, poster, 0.6)
        draw("lake.png", 1200, 900, [], 0.5, dots: 9); draw("lake small.jpg", 800, 600, [], 0.5, dots: 9); draw("hill.png", 1200, 900, [], 0.3, dots: 4)
        for (n, a, id) in [("pay one.png", "450.00", "551020"), ("pay two.png", "1,450.00", "551077")] { draw(n, 1000, 1400, ["Payment successful", "Paid to Lake House", "Amount paid ₹\(a)", "UPI transaction ID \(id)"], 0.4) }
        m.settings.appleModel = false; m.add(r); let d = m.desk(r); _ = await until(60) { d.phase == .ready && !d.items.isEmpty }; await wait(1)
        func tell(_ s: String) { note("alike: \(s): \(d.items.map { "\($0.card.name) -> \($0.folder)\($0.waits ? " (waits)" : "")\($0.near != nil ? " (follows)" : "")" }.sorted())") }
        tell("read"); await snap("50-alike-sort"); if let i = d.items.first(where: { $0.near != nil }) { m.why = WhyState(item: i); await wait(0.6); await snap("51-alike-why"); m.why = nil }
        if let i = d.items.first(where: { $0.card.name == "garden poster.png" }) { m.setFolder(d, i.id, "Garden", remember: false); await wait(1); tell("the poster put in Garden by hand") }
        m.page = .clean; await wait(1); _ = await until(20) { !m.cleaning }; await wait(0.5); note("alike: clean up: \(m.clean.map { "\($0.id): \($0.items.map { "\($0.file.name) like \(baseOf($0.keep ?? ""))" })" })"); await snap("52-alike-clean"); if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) { w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 600), display: true); await wait(1); await snap("53-alike-clean-small") }
    }
    /// The middle of the Sort page: with and without copies, waiting files and questions. No folder may move when a sort starts. Made-up files only.
    private static func board(_ m: AppModel) async {
        let old = Date(timeIntervalSinceNow: -86400), main = NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true }
        for (name, copies, waits, ask) in [("both", true, true, false), ("copies-only", true, false, false), ("no-copies", false, true, false), ("always", true, true, true), ("always-copies-only", true, false, true), ("question", true, true, false)] {
            let made = join(m.support, "Practice/Board \(name)"); try? Disk().mkdirAll(made); let r = (made as NSString).resolvingSymlinksInPath
            func write(_ n: String, _ t: String) { let p = join(r, n); try? t.write(toFile: p, atomically: true, encoding: .utf8); try? FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: p) }
            for i in 1...9 { write("bill \(i).txt", "INVOICE\nLantern Hardware\nInvoice no \(100 + i)\nDate: \(i) November 2026\nTotal due ₹\(i)40.00\nPlease pay within 15 days") }
            for i in 1...5 { write("minutes \(i).txt", "Minutes of the meeting\nGarden club\nDate: \(i) December 2026\nAttendees: Ira, Tomas\nAgenda: fence, pond\nAction items: Ira asks for prices \(i)") }
            for (n, e) in [("app", "dmg"), ("tool", "pkg"), ("old", "zip"), ("site", "html"), ("song", "mp3"), ("clip", "mov"), ("logo", "psd"), ("main", "swift"), ("letters", "ttf"), ("shot", "png")] { for i in 1...3 { write("\(n) \(i).\(e)", "made up \(n) \(i)") } }
            if copies { for i in 1...4 { write("bill \(i) copy.txt", "INVOICE\nLantern Hardware\nInvoice no \(100 + i)\nDate: \(i) November 2026\nTotal due ₹\(i)40.00\nPlease pay within 15 days") } }
            if waits { for (n, t) in [("aa", "Green suits the hedge. Grey hides the dust. Tomas likes neither of them."), ("bb", "Frogs would come. So would the neighbour's cat.")] { write("\(n).txt", t) } }
            m.settings.appleModel = false; m.add(r); let d = m.desk(r); _ = await until(60) { d.phase == .ready && !d.items.isEmpty }; await wait(1)
            if !waits { for i in d.waiting.map(\.id) { m.leaveOut(d, i) }; await wait(1) }
            if ask { d.ask = RuleOffer(id: "k:meeting", subject: "meeting notes", folder: "Minutes", say: "5 files are ready for Minutes.") }; await wait(0.6)
            if name == "question" { d.questions = [GroupQuestion(kind: "letter", files: d.waiting.map(\.id), folders: ["Documents", "Work", "Study"])]; await wait(0.6); note("board question: \(d.openQuestions.count) on the page") }
            await snap("40-board-\(name)"); let ready = frames
            if let w = main { let f = w.frame; w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 600), display: true); await wait(1); await snap("41-board-\(name)-small"); let tight = frames; note("board \(name), small: \(cards(tight))"); w.setFrame(f, display: true); await wait(1) }
            note("board \(name): \(d.items.count) files, \(d.waiting.count) to check, \(d.copies.count) copies; \(cards(ready))")
            let sort = Task { await m.sort(r) }; await wait(0.7); let during = frames; if let w = main, name == "both" { shoot(w, "42-board-sorting") }; await sort.value; await wait(0.5)
            let moved = ready.filter { k, f in !k.isEmpty && during[k].map { abs($0.minX - f.minX) + abs($0.minY - f.minY) + abs($0.width - f.width) > 1 } != false }.keys.sorted(); note("board \(name): folders that moved when the sort started: \(moved.isEmpty ? "none" : "\(moved)"), of \(ready.count)")
            if name == "both" || name == "copies-only" { await snap("43-board-\(name)-sorted") }
        }
        func cards(_ f: [String: CGRect]) -> String { f.sorted { ($0.value.minY, $0.value.minX) < ($1.value.minY, $1.value.minX) }.map { "\($0.key.isEmpty ? "circle" : $0.key) x\(Int($0.value.minX)) y\(Int($0.value.minY)) w\(Int($0.value.width))" }.joined(separator: "; ") }
    }
    /// One question for several waiting files, always or just this time, the same question after two corrections, then a sort and its undo. Made-up files only.
    private static func cards(_ m: AppModel) async {
        let made = join(m.support, "Practice/Questions"); try? Disk().mkdirAll(made); let r = (made as NSString).resolvingSymlinksInPath, old = Date(timeIntervalSinceNow: -86400)
        func write(_ n: String, _ t: String, _ site: String? = nil) {
            let p = join(r, n), a = NSAttributedString(string: t); if let d = try? a.data(from: NSRange(location: 0, length: a.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]) { try? d.write(to: URL(fileURLWithPath: p)) }
            if let site, let d = try? PropertyListSerialization.data(fromPropertyList: ["https://\(site)/a", "https://\(site)/b"], format: .binary, options: 0) { _ = d.withUnsafeBytes { setxattr(p, "com.apple.metadata:kMDItemWhereFroms", $0.baseAddress, d.count, 0, 0) } }
            try? FileManager.default.setAttributes([.modificationDate: old, .creationDate: old], ofItemAtPath: p)
        }
        for (n, t) in [("Fence colours", "Green suits the hedge. Grey hides the dust. Tomas likes neither of them."), ("Which gate is best", "A wide gate lets the cart through. A narrow gate looks better from the road."), ("Pond or no pond", "Frogs would come. So would the neighbour's cat. Leave it for spring."), ("Names for the shed", "The Nook. The Hideout. Shed number two. Ira wants a vote on Sunday.")] { write(n + ".docx", t, "chat.bluebark.example") }
        for (n, t) in [("For Meera", "Thank you for the ladder. I will bring it back on Sunday. Come for tea soon. Love, Tomas"), ("To the neighbours", "We are sorry about the noise last night. The dog is well again. With kind wishes, Ira"), ("Hello from the lake", "We miss you all. The water is cold and the boat is slow. See you in spring. Yours, Meera")] { write(n + ".docx", t) }
        for (n, d) in [("Garden club 4 Dec", "4 December 2026"), ("Garden club 11 Dec", "11 December 2026"), ("Garden club 18 Dec", "18 December 2026")] { write(n + ".docx", "Minutes of the meeting\nGarden club\nDate: \(d)\nAttendees: Ira, Tomas, Meera\nAgenda: fence, pond\nAction items: Ira asks for prices") }
        m.add(r); let d = m.desk(r); _ = await until(60) { d.phase == .ready && !d.items.isEmpty }; _ = await until(90) { !d.looking }; await wait(1)
        func tell(_ s: String) { note("cards: \(s): \(d.ready.count) ready, \(d.waiting.count) waiting; questions \(d.openQuestions.map { "\($0.id) \($0.files.count) \($0.folders)" }); always? \(d.ask?.ask ?? m.offers.first?.ask ?? "no"); rules \(m.settings.rules.map(\.text))") }
        for i in d.items { note("cards: \(i.card.name): \(i.plan.kind) \(i.plan.conf) \(i.folder)\(i.waits ? ", waits" : "")") }
        tell("read"); await snap("80-cards-first"); if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) { let f = w.frame; w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 760), display: true); await wait(1); await snap("81-cards-small-window"); w.setFrame(f, display: true); await wait(0.6) }
        if let q = d.openQuestions.first { m.answer(d, q, Set(q.files), "Garden"); await wait(1); tell("answered with Garden"); await snap("82-cards-always"); if let o = d.ask { m.decline(o); d.ask = nil; await wait(1); tell("just this time") } }
        if let q = d.openQuestions.first { await snap("83-cards-type"); m.answer(d, q, Set(q.files), "Post"); await wait(1); tell("answered with Post"); await snap("84-cards-always-type"); if let o = d.ask { m.decline(o); d.ask = nil } }
        m.settings.memory = Memory(); m.offers = []; for i in d.items.filter({ $0.plan.kind == "meeting" && $0.plan.sure && !$0.byHand }).prefix(2).map(\.id) { m.setFolder(d, i, "Minutes") }; await wait(1); tell("two sure files corrected"); await snap("85-cards-after-two-corrections")
        if let o = m.offers.first { m.accept(o); await wait(1.5); tell("yes, always"); note("cards: sure meeting notes now go to \(d.items.filter { $0.plan.kind == "meeting" && $0.plan.sure }.map(\.folder))") }
        m.page = .rules; await snap("86-cards-rules"); m.page = .folder(r); await wait(0.5)
        func names() -> [String] { ((try? Disk().list(r)) ?? []).filter { $0.hasSuffix(".docx") }.sorted() }
        let before = names(); await m.sort(r); await wait(0.5); note("cards: sorted, \(before.count) loose files before and \(names().count) after"); await snap("87-cards-sorted")
        if let x = m.runs.first { await m.undo(x.id); _ = await until(20) { d.phase == .ready }; note("cards: undo gave every name back: \(names() == before)") }
        m.settings.rules = []; await wait(1.5); note("cards: with the rule deleted, meeting notes go to \(Set(d.items.filter { $0.plan.kind == "meeting" && $0.plan.sure }.map(\.folder)))")
    }
    /// Sentences on the Rules page: understood, not understood, a guess, and rules from an older version. Made-up files only, three of them locked.
    private static func rules(_ m: AppModel) async {
        let made = join(m.support, "Practice/Papers"); try? Disk().mkdirAll(made); let r = (made as NSString).resolvingSymlinksInPath, old = Date(timeIntervalSinceNow: -86400)
        for (n, lock) in [("KT march", true), ("KT_2026", true), ("B Traders ledger", true), ("KT open", false), ("Marktplan", true), ("KTM manual", true), ("Fence plan", false)] {
            let p = join(r, n + ".pdf"); Speed.pdf("Nimbus Broadband\nBroadband bill\nBill date: 4 December 2026\nAmount payable ₹900.00\n\(n)", p)
            if lock, let d = PDFDocument(url: URL(fileURLWithPath: p)) { d.write(toFile: p, withOptions: [.userPasswordOption: "open sesame", .ownerPasswordOption: "open sesame"]) }
            try? FileManager.default.setAttributes([.modificationDate: old, .creationDate: old], ofItemAtPath: p)
        }
        m.settings.appleModel = false; m.add(r); let d = m.desk(r); _ = await until(60) { d.phase == .ready && !d.items.isEmpty }; await wait(1); m.page = .rules; await wait(0.6)
        func list(_ s: String) { note("rules: \(s): \(d.items.map { "\($0.card.name)\($0.card.locked ? " (locked)" : "") -> \($0.waits ? "to check" : $0.folder)" }.sorted())") }
        func say(_ x: Any?) async { NotificationCenter.default.post(name: .init("TidyRule"), object: x); await wait(0.8) }
        // The box: with and without the cursor, short and long, large and small. Return must add the rule, not start a new line.
        let long = "any pdf that is locked and name has KT or B Traders or Garden Club or Fence Makers or Lake House or Old Mill or Orchid Farm goes to finance", main = NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true }
        for (k, t) in [("short", "any pdf that is locked and name has KT or B Traders goes to finance"), ("long", long)] { for small in [false, true] { for c in [RulesPage.Cursor.away, .there] {
            if small, let w = main { w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 600), display: true) }; await say(t); await say(c); await snap("37-box-\(k)-\(small ? "small" : "large")-\(c == .there ? "cursor" : "plain")"); if small, let w = main { w.setFrame(NSRect(x: 40, y: 60, width: 1240, height: 820), display: true) }; await wait(0.3)
        } } }
        if let w = main { w.makeKeyAndOrderFront(nil); for t in [NSEvent.EventType.keyDown, .keyUp] { if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) { w.sendEvent(e) } }; await wait(1) }
        note("rules: Return added the rule: \(m.settings.rules.map(\.text) == [long])\(m.page == .rules ? "" : ", BUT SOMEONE OPENED ANOTHER PAGE, this run means nothing")"); m.settings.rules = []; await say(RulesPage.Cursor.away)
        list("before"); let s = "any pdf that is locked and name has KT or B Traders goes to finance"
        await say(s); await snap("30-rule-read"); await say(true); await snap("31-rule-files"); if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) { let f = w.frame; w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 600), display: true); await wait(1); await snap("32-rule-small"); w.setFrame(f, display: true); await wait(0.6) }
        await say("photos older than 2024 go to Old"); await say(nil); note("rules: a sentence that is not understood was saved: \(!m.settings.rules.isEmpty)"); await snap("33-rule-not-understood")
        await say("Orchid bills go to Home"); await say(nil); note("rules: a guess without a file was saved: \(!m.settings.rules.isEmpty)"); await snap("34-rule-guess")
        await say("locked pdfs whose name has Maple go to Home"); await snap("35-rule-no-files"); await say(nil); note("rules: a rule without files was saved: \(m.settings.rules.map(\.text))")
        await say(s); await say(nil); await wait(1); list("with the rule")
        let older = #"[{"id":"a","text":"locked pdfs go to Finance","when":{"exts":["pdf"],"sender":"locked"},"then":{"folder":"Finance","leave":false},"on":true},{"id":"b","text":"files named KT go to Finance","when":{"nameHas":"kt"},"then":{"folder":"Finance","leave":false},"on":true},{"id":"c","text":"bank statements go to Finance","when":{"kinds":["statement"]},"then":{"folder":"Finance","leave":false},"on":true}]"#
        if let l = try? JSONDecoder().decode([Rule].self, from: Data(older.utf8)) { m.settings.rules += l } else { note("rules: THE OLDER RULES DID NOT LOAD") }; await wait(1); note("rules: notes on older rules: \(m.olderRules.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })"); await snap("36-older-rules")
    }
    /// Marks three copied practice files as downloads from made-up websites, and shows where that is seen.
    private static func sites(_ m: AppModel) async {
        await m.startPractice(); let r = m.practiceRoot
        for (n, s) in [("invoice.pdf", "https://billing.bluebark.example/i/1?key=secret"), ("download.pdf", "https://www.bluebark.example/files"), ("Inkpot-2.1.dmg", "https://inkpot.example/get")] { if let d = try? PropertyListSerialization.data(fromPropertyList: [s, s], format: .binary, options: 0) { _ = d.withUnsafeBytes { setxattr(join(r, n), "com.apple.metadata:kMDItemWhereFroms", $0.baseAddress, d.count, 0, 0) } } }
        await m.read(r); await wait(1); note("sites: \(m.cards.compactMap { c in c.site.map { "\(c.name): \($0)" } }.sorted())")
        if let x = try? parseRule("files from inkpot.example go to Drawing tools") { m.settings.rules.append(x); await wait(2); note("sites: with a rule, the installer goes to \(m.desk(r).items.first { $0.card.name == "Inkpot-2.1.dmg" }?.folder ?? "nowhere")") }
        m.page = .all; await wait(1); await snap("70-sites-all-files")
        if let c = m.cards.first(where: { $0.name == "invoice.pdf" }) { m.viewer = ViewerState(cards: [c], at: 0); await wait(1.5); await snap("71-sites-viewer"); m.viewer = nil }
        if let i = m.desk(r).items.first(where: { $0.card.name == "Inkpot-2.1.dmg" }) { m.page = .folder(r); m.why = WhyState(item: i); await wait(1); await snap("72-sites-why"); m.why = nil }
        if let c = m.cards.first(where: { $0.site == "WhatsApp" }) { m.page = .all; m.viewer = ViewerState(cards: [c], at: 0); await wait(1.5); await snap("73-sites-whatsapp"); m.viewer = nil }
        await m.look("bluebark"); note("sites: search finds \(m.found.map(\.card.name).sorted())")
    }
    /// Files that arrive while "To check" is open: with auto-sort on, and with auto-sort off. Another program puts them there, as a browser would.
    private static func arrivals(_ m: AppModel) async {
        let made = join(m.support, "Demo/Downloads"), out = join(m.support, "Demo/Outside"); for f in [made, out] { try? Disk().mkdirAll(f) }; let r = (made as NSString).resolvingSymlinksInPath, d = m.desk(r)
        func write(_ p: String, _ t: String) { try? t.write(toFile: p, atomically: true, encoding: .utf8); try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400)], ofItemAtPath: p) }
        func bring(_ n: String) { write(join(out, n), "lamp stone \(n)"); let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/cp"); p.arguments = [join(out, n), join(r, n)]; try? p.run(); p.waitUntilExit() }
        for i in 1...14 { write(join(r, "blot \(i).xyz"), "river stone lamp \(i)") }
        for (n, day) in [("print (1).txt", 4), ("print (2).txt", 5), ("print (3).txt", 6)] { write(join(r, n), "Nimbus Broadband\nTax invoice\nInvoice date: \(day) December 2026\nTotal: ₹1,\(day)78.00") }
        m.settings.appleModel = false; m.settings.meaning = false; m.add(r); _ = await until(30) { d.phase == .ready }; await wait(1); note("arrivals: \(d.waiting.count) to check, \(d.ready.count) ready")
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { note("arrivals: no window"); return }
        func all(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(all) }
        func list() -> NSScrollView? { w.contentView.map(all)?.filter { $0.frame.height <= 461 && ($0.documentView?.frame.height ?? 0) > $0.frame.height }.min { $0.frame.height < $1.frame.height } }
        func place() -> Int { Int(list()?.contentView.bounds.origin.y ?? -1) }
        func press(_ c: String, _ code: UInt16) { for t in [NSEvent.EventType.keyDown, .keyUp] { if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code) { w.sendEvent(e) } } }
        NotificationCenter.default.post(name: .init("TidyOpenCard"), object: "?"); await wait(1.2); for _ in 0..<9 { press("\u{F701}", 125); await wait(0.1) }; await wait(0.6)
        func test(_ n: String, _ what: String) async {
            let was = place(), count = d.waiting.count; bring(n); let came = await until(18) { d.phase == .ready && d.items.contains { $0.card.name == n } }; await wait(1)
            note("arrivals: \(what): \(came ? "on the list" : "NOT on the list"), to check \(count) -> \(d.waiting.count), phase \(d.phase), scrolled to \(was) -> \(place())")
        }
        await snap("80-to-check-before")
        await test("late one.xyz", "auto-sort off"); await snap("81-to-check-auto-off")
        m.settings.sources[0].auto = true; m.setAuto(true); await wait(1); press("r", 15); await wait(1.2)
        await test("late two.xyz", "auto-sort on, a name is being typed"); await snap("82-to-check-auto-on")
        if let l = list(), let v = l.documentView { v.scroll(NSPoint(x: 0, y: v.frame.height)); await wait(0.6); await snap("83-to-check-end") }
        m.setAuto(false); NotificationCenter.default.post(name: .init("TidyOpenCard"), object: nil); await wait(0.5); await snap("84-after-arrivals")
    }
    /// Auto-sort every hour and in the evening, on made-up files: what waits, what is filed, and what is said.
    private static func autoTime(_ m: AppModel) async {
        let made = join(m.support, "Demo/Papers"), off = join(m.support, "Demo/Other"), outside = join(m.support, "Demo/Outside"); for f in [made, off, outside] { try? Disk().mkdirAll(f) }; let r = (made as NSString).resolvingSymlinksInPath, o = (off as NSString).resolvingSymlinksInPath
        func write(_ dir: String, _ n: String, _ t: String, fresh: Bool = false) { let p = join(outside, n); try? t.write(toFile: p, atomically: true, encoding: .utf8); if !fresh { try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400)], ofItemAtPath: p) }; let q = Process(); q.executableURL = URL(fileURLWithPath: "/bin/cp"); q.arguments = ["-p", p, join(dir, n)]; try? q.run(); q.waitUntilExit() } // the app does not look at what it does itself
        func bill(_ i: Int) -> String { "Nimbus Broadband\nTax invoice\nInvoice number \(400 + i)\nInvoice date: \(i % 27 + 1) November 2026\nTotal: ₹1,\(100 + i).00" }
        func here(_ dir: String) -> Int { ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".txt") || $0.hasSuffix(".xyz") }.count }
        func filed() -> Int { m.runs.filter { $0.kind == "auto" }.reduce(0) { $0 + $1.done.count } }
        let d = m.desk(r); m.settings.appleModel = false; m.settings.meaning = false; m.settings.motion = false; write(r, "old one.txt", bill(90)); m.add(o, open: false); m.add(r); _ = await until(20) { d.phase == .ready }
        m.setAuto(true); m.setAutoWhen(.evening); let c = Calendar.current.dateComponents([.hour, .minute], from: Date()); note("autotime: next \(m.nextText)"); await wait(1); await snap("60-nothing-waits")
        for i in 1...3 { write(r, "print (\(i)).txt", bill(i)) }; write(r, "blot.xyz", "river stone"); write(r, "saving.txt", bill(40), fresh: true)
        note("autotime: all counted: \(await until(20) { m.heldCount == 5 }), waiting \(m.heldCount), filed \(filed()), on the open list \(d.items.count)"); await snap("61-files-wait")
        if let it = d.items.first(where: { $0.card.name == "print (3).txt" }) { m.setFolder(d, it.id, "My Own Choice", remember: false) }; if let it = d.items.first(where: { $0.card.name == "print (2).txt" }) { m.leaveOut(d, it.id) }
        await m.sortHeld(); note("autotime: Sort Now: filed \(filed()), chosen by hand kept: \(here(join(r, "My Own Choice")) == 1), left out stayed: \((try? Disk().stat(join(r, "print (2).txt"))) ?? nil != nil), old one stayed: \((try? Disk().stat(join(r, "old one.txt"))) ?? nil != nil), waiting \(m.heldCount)")
        await wait(1); if let p = NSApp.windows.first(where: { $0 is NSPanel && $0.isVisible && $0.level == .statusBar }) { shoot(p, "62-one-message") } else { note("autotime: no message") }; await snap("63-after")
        // The real clock: the evening is the next minute.
        for i in 4...6 { write(r, "print (\(i)).txt", bill(i)) }; let before = filed(), min = ((c.hour ?? 0) * 60 + (c.minute ?? 0) + 2) % 1440, at = Calendar.current.date(bySettingHour: min / 60, minute: min % 60, second: 0, of: Date())!
        if at > Date() { m.setAutoAt(at); note("autotime: next \(m.nextText)"); await wait(2); let early = filed() - before, ok = await until(at.timeIntervalSinceNow + 15) { filed() - before == 3 && !m.sortingHeld }; await wait(1); note("autotime: filed before the time \(early), at the time \(ok): \(filed() - before) of 3, next \(m.nextText)") }
        // The time passed while the app was closed.
        for i in 7...8 { write(r, "print (\(i)).txt", bill(i)) }; _ = await until(10) { m.heldCount == 2 }; m.settings.autoLast = Date(timeIntervalSinceNow: -3 * 86400).timeIntervalSince1970; let was = filed(); m.planAuto(); let caught = await until(10) { filed() - was == 2 && !m.sortingHeld }; await wait(1); note("autotime: missed for days: \(caught), next \(m.nextText)")
        write(r, "by hand.txt", bill(60)); let seen = await until(12) { m.heldCount == 1 && d.phase == .ready && d.items.contains { $0.card.name == "by hand.txt" } }; await m.sort(r); note("autotime: sorted by hand while it waited: counted \(seen), then waiting 0: \(await until(5) { m.heldCount == 0 })"); m.page = .today; await wait(0.3); m.page = .folder(r); await wait(1)
        // A folder without auto-sort, when the app starts.
        write(o, "stays.txt", bill(50)); if let i = m.settings.sources.firstIndex(where: { $0.path == o }) { m.settings.sources[i].auto = false }; m.setAutoWhen(.once); await m.sortHeld(); await wait(1); m.watch(); await wait(4); note("autotime: a folder without auto-sort is left alone: \(here(o) == 1)")
        m.setAutoWhen(.hour); note("autotime: every hour, next \(m.nextText)"); for i in 10...59 { write(r, "scan \(i).txt", bill(i)) }; note("autotime: 50 counted: \(await until(15) { m.heldCount == 50 })"); let meter = Speed.Meter(), t = Date(), f = filed(); m.setAutoWhen(.once); _ = await until(40) { filed() - f == 50 && !m.sortingHeld }; let s = Date().timeIntervalSince(t), e = meter.end(); note(String(format: "autotime: back to at once: %d of 50 filed in %.1f s, longest wait of the window %.0f ms, %d over 100 ms", filed() - f, s, e.longest, e.over))
        if let u = m.runs.first(where: { $0.kind == "auto" }) { let n = here(r); await m.undo(u.id); await wait(3); note("autotime: undo gave one back and it stays: \(here(r) == n + 1)") }
        m.setAuto(o, true); await wait(0.5); m.setAutoWhen(.evening); await wait(1); note("autotime: that folder switched on again: old files stay: \(here(o) == 1 && m.heldCount == 0)"); m.setAuto(false); await wait(0.5); note("autotime: off: waiting \(m.heldCount), next “\(m.nextText)”"); m.setAuto(true); Windows.settings?(); await wait(1.4); NotificationCenter.default.post(name: .init("TidySettingsTab"), object: "arrivals"); await wait(1); await snap("64-settings", "settings")
    }
    /// The command list with every line it can have, in a large and in a small window.
    private static func commands(_ m: AppModel) async {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { note("commands: no window"); return }
        let made = join(m.support, "Demo/Downloads"); try? Disk().mkdirAll(made); let r = (made as NSString).resolvingSymlinksInPath
        func bill(_ day: Int) { let p = join(r, "print (\(day)).txt"); try? "Nimbus Broadband\nTax invoice\nInvoice date: \(day) December 2026\nTotal: ₹1,\(day)78.00".write(toFile: p, atomically: true, encoding: .utf8); try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400)], ofItemAtPath: p) }
        for i in 1...4 { bill(i) }; m.settings.appleModel = false; m.settings.meaning = false; m.settings.motion = false; m.add(r); _ = await until(20) { m.desk(r).phase == .ready }; await m.sort(r); m.toast = nil; bill(5)
        await m.read(r); note("commands: \(m.desk(r).ready.count) ready, \(m.runs.count) runs"); await wait(1.5); m.palette = true; await wait(0.8); await snap("85-commands"); m.palette = false; await wait(0.4)
        w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 600), display: true); await wait(0.8); m.palette = true; await wait(0.8); await snap("86-commands-small")
        for _ in 0..<12 { if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: "\u{F701}", charactersIgnoringModifiers: "\u{F701}", isARepeat: false, keyCode: 125) { w.sendEvent(e) }; await wait(0.05) }
        await wait(0.6); await snap("87-commands-small-end"); m.palette = false; await wait(0.4); w.setFrame(NSRect(x: 40, y: 60, width: 1240, height: 820), display: true); await wait(0.5)
        m.palette = true; m.query = "downloads"; await wait(1.2); await snap("88-commands-downloads"); m.query = ""; m.palette = false
    }
    /// Bills and expiry dates on made-up papers. What would be said is only written in the log: a test never sends a notification.
    private static func reminders(_ m: AppModel) async {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { note("reminders: no window"); return }
        let made = join(m.support, "Demo/Papers"); try? Disk().mkdirAll(join(made, "Kept")); let r = (made as NSString).resolvingSymlinksInPath
        func day(_ n: Int) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "d MMMM yyyy"; return f.string(from: Date(timeIntervalSinceNow: Double(n) * 86400)) }
        func write(_ n: String, _ t: String) { let p = join(r, "Kept/\(n).txt"); try? t.write(toFile: p, atomically: true, encoding: .utf8); try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400)], ofItemAtPath: p) }
        write("broadband", "Orchid Telecom\nBroadband bill\nBill number 88120\nBill date \(day(-6))\nTotal payable ₹999.00\nDue date: \(day(5))"); write("power", "Harbour Electric Company\nElectricity bill\nBill number 5512\nBill date   Due date\n\(day(-16))   \(day(-2))\nNet amount payable ₹1,764.00")
        write("water", "Lakeside Water Board\nWater bill\nBill number 310\nBill date: \(day(-9))\nAmount payable ₹420.00\nDue date: \(day(4))"); write("water paid", "Lakeside Water Board\nPayment receipt\nReceipt no 7001\n\(day(-3))\nAmount paid ₹420.00\nMode: net banking")
        write("card", "River Bank\nCredit card statement\nStatement date: \(day(-8))\nTotal amount due ₹14,300.00\nMinimum amount due ₹715.00\nPayment due date: \(day(9))"); write("car insurance", "Banyan General Insurance\nMotor Insurance Policy\nPolicy schedule\nInsured: Asha Verma\nPeriod of insurance from \(day(-341)) to \(day(24))\nPremium ₹6,200.00")
        write("passport", "REPUBLIC OF EXAMPLE\nPassport\nSurname VERMA\nGiven names ASHA\nDate of issue   Date of expiry\n\(day(-3600))   \(day(51))"); write("quote", "Lotus Interiors\nQuotation 77\nTotal ₹80,000.00\nValid until \(day(12))")
        let c = m.reminders; m.settings.meaning = false; m.settings.motion = false; m.settings.appleModel = false; m.add(r, open: false); await m.indexAll(); m.page = .today; _ = await until(20) { c.all.count >= 5 }; await wait(1)
        for d in c.all { note("reminders: \(d.sort) \(d.title), \(d.amount?.text ?? "no amount"), \(d.day)") }; note("reminders: off at first: \(!c.on && c.planned.isEmpty)"); await snap("96-coming-up"); c.turnOn(true); for n in c.planned { note("reminders: would say on \(n.id): \(n.title). \(n.body)") }
        if let d = c.soon.first(where: { $0.sort == .card }) { c.finish(d); note("reminders: after Done: \(!c.planned.flatMap(\.keys).contains(d.id)), kept after a new start: \(RemindersModel(m).done.contains(d.id))") }
        if let d = c.soon.first(where: { $0.card.name == "broadband.txt" }) { m.money.say(.paid, d.card); note("reminders: after I paid this it is gone: \(await until(5) { !c.all.contains { $0.id == d.id } })") }
        await wait(0.5); await snap("97-coming-up-after"); w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 640), display: true); await wait(0.8); await snap("98-coming-up-small"); w.setFrame(NSRect(x: 40, y: 60, width: 1240, height: 820), display: true); m.page = .spending; await wait(0.8); await snap("99-spending-due"); m.page = nil
    }
    /// The table of details on made-up papers, and with 1,500 more of them.
    private static func details(_ m: AppModel) async {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { note("details: no window"); return }
        let made = join(m.support, "Demo/Papers"); try? Disk().mkdirAll(join(made, "Kept")); let r = (made as NSString).resolvingSymlinksInPath
        func write(_ n: String, _ t: String) { let p = join(r, "Kept/\(n).txt"); try? t.write(toFile: p, atomically: true, encoding: .utf8); try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400)], ofItemAtPath: p) }
        func ask(_ s: String) async { NotificationCenter.default.post(name: .init("TidyDetails"), object: s); await wait(0.7) }
        write("power bill", "Harbour Electric Company\nElectricity bill\nBill number 5512\nBill date: 4 December 2026\nNet amount payable ₹1,764.00\nDue date: 28 December 2026"); write("broadband", "Orchid Telecom\nBroadband bill\nBill number OT-88120\nBill date 6 December 2026\nTotal payable ₹999.00\nDue date: 2 January 2027")
        write("desk fan", "Tax Invoice\nPebble Electronics\nInvoice no PE-6002\n6 November 2026\nDesk fan 2,499.00\nTotal ₹2,499.00\nPaid by card"); write("groceries", "FreshCart Superstore\nReceipt no 743\nDate: 3 December 2026\nRice and oil\nTotal ₹1,860.00\nPaid by card"); write("hosting", "Receipt from Nimbus Cloud\nReceipt number 2231-90\nDate paid 8 November 2026\nHosting plan $14.00\nAmount paid $14.00")
        write("quote for painting", "Rainbow Painters\nQUOTATION RP-18\n3 November 2026\nTwo rooms 38,000.00\nTotal ₹38,000.00\nValid for 30 days"); write("car insurance", "Banyan General Insurance\nMotor Insurance Policy\nPolicy no BG/77120/26\nInsured: Asha Verma\nPeriod of insurance from 17 January 2026 to 16 January 2027\nPremium ₹6,200.00")
        write("Passport Z1234567", "REPUBLIC OF EXAMPLE\nPassport\nPassport no Z1234567\nSurname VERMA\nGiven names ASHA\nDate of issue   Date of expiry\n14 February 2017   13 February 2027"); write("river bank", "River Bank\nAccount statement\nAccount number 001122334455\nStatement period 1 November 2026 to 30 November 2026\nOpening balance 20,000.00\nClosing balance 18,400.00"); write("song", "A song about the river, the boat and the evening light on the water")
        let c = m.reminders; m.settings.meaning = false; m.settings.motion = false; m.settings.appleModel = false; m.add(r, open: false); await m.indexAll(); m.page = .details; note("details: read: \(await until(20) { c.details.count >= 9 }), \(c.details.count) papers"); await wait(1)
        for d in c.details.sorted(by: { $0.name < $1.name }) { note("details: \(d.name) | \(d.type) | \(d.who) | \(d.day) | \(d.amount?.text ?? "-") | \(d.number) | due \(d.due) | runs out \(d.expires)") }
        let out = detailsCSV(c.details); note("details: private numbers in the export: \(["Z1234567", "001122334455"].filter { out.contains($0) }.count)"); await snap("50-details"); await ask("sort:due"); await snap("51-details-by-due"); await ask("kind:bill"); await snap("52-details-bills"); await ask("kind:"); await ask("orchid"); await snap("53-details-search"); await ask("")
        w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 640), display: true); await wait(0.8); await snap("54-details-small"); w.setFrame(NSRect(x: 40, y: 60, width: 1240, height: 820), display: true); await wait(0.5)
        for i in 0..<1500 { var x = Card(FileInfo(path: join(r, "Kept/more \(i).pdf")), root: r), y = Reading(); y.text = "Shop \(i % 60) Stores\nReceipt no \(i)\nTotal ₹\(100 + i % 700).00\nPaid by card\n" + String(repeating: "a line about the garden and the river\n", count: 60); x.keep(y); x.readAt = 1; x.kind = "receipt"; x.label = "Receipt"; x.inode = UInt64(900_000 + i); x.sender = "Shop \(i % 60)"; x.date = String(format: "2026-%02d-%02d", i % 12 + 1, i % 28 + 1); x.amount = Money(sign: "₹", value: Double(100 + i % 700)); m.shelf.put(x) }
        func all(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(all) }; func list() -> NSScrollView? { w.contentView.map(all)?.max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) } }
        var most = 0.0; func timed(_ what: String, _ go: () async -> Void) async { let k = Speed.Meter(), t = Date(); await go(); let e = k.end(); most = max(most, e.longest); note(String(format: "details: %@: %.1f s, longest wait %.0f ms", what, Date().timeIntervalSince(t), e.longest)) }
        await timed("1,500 more papers") { m.noteChange(); if !(await until(30) { c.details.count >= 1500 }) { note("details: NOT all there") }; await wait(1) }
        for (what, say) in [("largest amount first", "sort:amount"), ("search", "shop 7"), ("only receipts", "kind:receipt"), ("all kinds", "kind:"), ("search cleared", ""), ("by due date", "sort:due")] { await timed(what) { await ask(say) } }
        if let l = list(), let h = l.documentView?.frame.height { await timed("scrolling through a list of \(Int(h)) points") { for k in 0..<60 { l.contentView.scroll(to: NSPoint(x: 0, y: h * Double(k) / 60)); l.reflectScrolledClipView(l.contentView); await wait(0.03) } } } else { note("details: no list found") }
        note(String(format: "details: longest wait of all: %.0f ms", most)); await snap("55-details-many")
await ask("open"); note("details: a paper opens: \(m.viewer?.card.name ?? "NO")"); await snap("56-details-open"); m.viewer = nil
    }
    /// The Spending page on made-up papers: pictures, your three answers, and how long the window is stuck with 1,500 papers more.
    private static func spending(_ m: AppModel) async {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { note("spending: no window"); return }
        let made = join(m.support, "Demo/Papers"); try? Disk().mkdirAll(join(made, "Kept")); let r = (made as NSString).resolvingSymlinksInPath, cal = Calendar.current
        func day(_ back: Int, _ d: Int) -> String { let x = cal.date(byAdding: .month, value: -back, to: Date())!, f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "MMMM yyyy"; return "\(d) \(f.string(from: x))" }
        func write(_ n: String, _ t: String) { let p = join(r, "Kept/\(n).txt"); try? t.write(toFile: p, atomically: true, encoding: .utf8); try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400)], ofItemAtPath: p) }
        for k in 0..<12 { write("rent \(k)", "RENT RECEIPT\nReceived with thanks from Ms. Asha Verma a sum of ₹\(k < 5 ? "18,000" : "16,500").00 towards rent\n\(day(k, 1))\nLandlord: K. Menon"); write("food \(k)", "FreshCart Superstore\nReceipt no \(700 + k)\nDate: \(day(k, 3))\nRice and oil\nTotal ₹\(1200 + k * 733 % 2900).00\nPaid by card") }
        write("power bill", "Harbour Electric Company\nElectricity bill\nBill number 5512\nBill date: \(day(1, 4))\nNet amount payable ₹1,764.00\nDue date: \(day(1, 19))"); write("power paid", "Harbour Electric Company\nPayment receipt\nReceipt no 9911\n\(day(1, 16))\nAmount paid ₹1,764.00\nMode: net banking")
        write("web bill", "Orchid Telecom\nBroadband bill\nBill number 88120\nBill date \(day(0, 2))\nTotal payable ₹999.00"); write("shelf", "Cedar Furniture\nInvoice CF-31\n\(day(1, 15))\nCustomer: Asha Verma\nBookshelf 20,000.00\nAdvance paid 8,000.00\nBalance due ₹12,000.00")
        write("quote", "Rainbow Painters\nQUOTATION RP-18\n\(day(1, 3))\nTwo rooms 38,000.00\nTotal ₹38,000.00\nValid for 30 days"); write("sent", "Asha Verma Design Studio\nINVOICE AV-14\n\(day(1, 5))\nBill to: Cedar Furniture\nCatalogue design\nTotal ₹27,000.00\nPlease pay within 15 days")
        write("got", "Money received\n₹700.00\nFrom Meera Shah\n\(day(1, 10)), 1:15 pm\nAdded to River Bank 0042\nUPI ref 520099887766"); write("failed", "Payment failed\n₹2,300.00\nTo: Maple Stores\n\(day(1, 17))\nYour bank did not allow this payment")
        write("fan", "Tax Invoice\nPebble Electronics\nInvoice no PE-6002\n\(day(1, 6))\nDesk fan 2,499.00\nTotal ₹2,499.00\nPaid by card"); write("fan back", "Pebble Electronics\nRefund for invoice no PE-6002\n₹2,499.00 returned to card ending 0042\n\(day(1, 12))")
        write("gift card", "Gift card\nMaple Stores\nWorth ₹1,000.00\nUse before 1 May 2028"); write("toll", "NORTH GATE TOLL\nLane 3\n\(day(1, 20))\nClass car\nToll 145.00\nTag balance after 355.00"); write("cloud", "Receipt from Nimbus Cloud\nReceipt number 2231-90\nDate paid \(day(1, 8))\nHosting plan $14.00\nAmount paid $14.00"); write("no date", "Kaveri Cafe\nReceipt no 43\nTotal ₹410.00\nPaid by card")
        let c = m.money; m.settings.meaning = false; m.settings.motion = false; c.setName("Asha Verma"); m.add(r, open: false); await m.indexAll(); m.page = .spending; _ = await until(20) { c.counted && !c.book.lines.isEmpty }; await wait(0.6); await snap("90-spending-reading"); let t = Date(), n = c.unread.count; _ = await until(45) { c.unread.isEmpty }; await wait(1.2)
        func say(_ what: String) { note("spending: \(what): spent \(spentSums(c.lines(.spent)).map(\.text).joined(separator: " + ")), to pay \(c.lines(.toPay).count), check \(c.asks.count), not counted \(c.lines(.notCounted).count), came back \(c.lines(.cameBack).count)") }
        note("spending: \(n) papers asked in \(String(format: "%.1f", Date().timeIntervalSince(t))) s, \(c.unread.count) left, model \(m.modelState)"); say("all"); for l in c.asks { note("spending: check \(l.card.name): \(l.why)") }
        func scroll(_ y: CGFloat?) { func all(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(all) }; if let s = w.contentView.map(all)?.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) { guard let y else { note("spending: the page stands at \(Int(s.contentView.bounds.origin.y))"); return }; s.contentView.scroll(to: NSPoint(x: 0, y: y)); s.reflectScrolledClipView(s.contentView) } }
        scroll(nil); await snap("91-spending"); scroll(620); await snap("92-spending-below")
        if let b = c.lines(.toPay).first(where: { $0.card.name == "web bill.txt" }) { c.say(.paid, b.card); _ = await until(5) { c.lines(.spent).contains { $0.id == b.id } }; say("after I paid this"); c.say(nil, b.card); _ = await until(5) { c.lines(.toPay).contains { $0.id == b.id } }; say("after Take back") }
        if let b = c.asks.first { c.say(.skip, b.card); _ = await until(5) { !c.asks.contains { $0.id == b.id } }; say("after Don’t count this"); let again = MoneyModel(m); note("spending: your answer is kept after a new start: \(again.fix(b.card) == .skip)") }
        for q in ["how much did I spend this month", "how much did I spend last month", "how much did I pay to Orchid Telecom"] { m.query = q; m.page = .search; _ = await until(8) { m.answer != nil }; note("spending: \(q): \(m.answer?.text ?? "no answer") \(m.answer?.note ?? "")"); if q.contains("last") { await snap("95-spending-answer") } }
        if let b = c.lines(.toPay).first(where: { $0.card.name == "web bill.txt" }) { c.say(.paid, b.card); _ = await until(5) { m.answer?.text.contains("999") == true }; note("spending: the same question after I paid this: \(m.answer?.text ?? "")"); c.say(nil, b.card); await wait(0.6) }; m.query = ""; m.page = .spending; await wait(0.5)
        note("spending: months in Together: \(receiptMonths(m.cards, book: c.book).prefix(3).map { "\($0.title) \($0.totals.map(\.text).joined(separator: " + "))" }.joined(separator: "; "))"); scroll(0); w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 640), display: true); await wait(0.8); await snap("93-spending-small"); w.setFrame(NSRect(x: 40, y: 60, width: 1240, height: 820), display: true)
        NotificationCenter.default.post(name: .init("TidyTab"), object: Pile.Sort.receipts); m.page = .together; await wait(0.5); NotificationCenter.default.post(name: .init("TidyTab"), object: Pile.Sort.receipts); await snap("94-together"); m.page = .spending; await wait(0.5)
        m.settings.appleModel = false; let was = c.book.lines.count; for i in 0..<1500 { var x = Card(FileInfo(path: join(r, "Kept/more \(i).pdf")), root: r), y = Reading(); y.text = "Shop \(i % 60) Stores\nReceipt no \(i)\nTotal ₹\(100 + i % 700).00\nPaid by card\n" + String(repeating: "a line about the garden and the river\n", count: 60); x.keep(y); x.readAt = 1; x.kind = "receipt"; x.label = "Receipt"; x.inode = UInt64(9_000_000 + i); x.sender = "Shop \(i % 60) Stores"; x.amount = Money(sign: "₹", value: Double(100 + i % 700)); x.date = String(format: "2026-%02d-%02d", 1 + i % 12, 1 + i % 28); m.shelf.put(x) }
        let meter = Speed.Meter(), t2 = Date(); m.noteChange(); _ = await until(30) { c.book.lines.count >= was + 1400 }; let s = Date().timeIntervalSince(t2); await wait(1); scroll(500); await wait(1); let e = meter.end(); note(String(format: "spending: %d papers counted in %.1f s (0.7 s of it waiting), longest wait of the window %.0f ms, %d over 100 ms", c.book.lines.count, s, e.longest, e.over))
    }
    /// Stops in the middle of reading, as when you quit, and then takes the folder away while it is read. Made-up files only.
    private static func saving(_ m: AppModel) async {
        let made = join(m.support, "Practice/Reading"); try? Disk().mkdirAll(join(made, "Kept")); let r = (made as NSString).resolvingSymlinksInPath; for i in 0..<600 { try? "Note \(i) about the garden club and its plan for next week".write(toFile: join(r, "Kept/note \(i).txt"), atomically: true, encoding: .utf8) }
        func saved() -> Int { (FileManager.default.contents(atPath: join(m.support, "cards.json")).flatMap { try? JSONDecoder().decode([Card].self, from: $0) } ?? []).filter { $0.root == r && $0.readAt > 0 }.count }
        func read() -> Int { m.shelf.all.filter { $0.root == r && $0.readAt > 0 }.count }
        m.settings.meaning = false; m.add(r, open: false); let job = Task { await m.indexAll() }; _ = await until(30) { read() >= 48 }; let n = read(); await m.finishSaving(); note("saving: \(n) read when the app was told to stop, \(saved()) written down")
        if let s = m.settings.sources.first(where: { $0.path == r }) { note("saving: folder taken away with \(read()) of 600 read"); m.remove(s) }; await job.value; await m.finishSaving(); note("saving: after the reading ended \(read()) of its files are remembered, \(saved()) written down")
    }
    /// Reads a made-up folder, makes it private, and looks for what is left of it anywhere. "zebrawort" is only in the private files.
    private static func privates(_ m: AppModel) async {
        let made = join(m.support, "Demo/Downloads"), word = "zebrawort", fm = FileManager.default; try? Disk().mkdirAll(join(made, "Diary/2025")); try? Disk().mkdirAll(join(made, "Recipes")); let r = (made as NSString).resolvingSymlinksInPath, secret = join(r, "Diary")
        func put(_ n: String, _ t: String) { let p = join(r, n); if fm.fileExists(atPath: p) { return }; try? t.write(toFile: p, atomically: true, encoding: .utf8); try? fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -900)], ofItemAtPath: p) }
        put("Diary/Monday.txt", "The \(word) grew again near the old gate."); put("Diary/2025/Summer.txt", "A long walk to find \(word) by the river."); put("Recipes/Lemon soup.txt", "Lemon soup with rice and herbs for four people."); put("Packing list.txt", "Packing list for the garden trip: gloves, seeds, rope."); put("Nimbus bill.txt", "Nimbus Broadband\nTax invoice\nInvoice date: 4 December 2026\nTotal: ₹1,178.00")
        func left() -> [String] { ((try? fm.contentsOfDirectory(atPath: m.support)) ?? []).filter { $0 != "Demo" }.flatMap { n in [n] + (fm.enumerator(atPath: join(m.support, n))?.compactMap { ($0 as? String).map { join(n, $0) } } ?? []) }.filter { (fm.contents(atPath: join(m.support, $0)).map { d in [word, "Monday", "Summer"].contains { d.range(of: Data($0.utf8)) != nil } } ?? false) } }
        func state(_ t: String) async { await m.look(word); await m.finishSaving(); note("private: \(t): \(m.cards.count) files known, \(m.cards.filter { $0.path.hasPrefix(secret + "/") }.count) of them private, search finds \(m.found.filter { $0.card.path.contains("Diary") }.count), kept in \(left())") }
        m.settings.meaning = false; m.settings.appleModel = false; m.add(r); _ = await until(20) { m.desk(r).phase == .ready }; await m.indexAll(); _ = await until(20) { m.indexing == nil }; let before = !m.privates.isEmpty; await state(before ? "started with a private folder" : "before")
        await m.findClean(); m.projects.add(r); _ = await until(20) { !m.projects.reading }; note("private: code projects and clean up have looked"); m.projects.drop(r)
        if before { // a sort, its undo and auto-sort, with somebody watching the private folder from outside
            await wait(0.5); m.page = .all; await wait(1.5); m.page = .folder(r); _ = await until(20) { m.desk(r).phase == .ready }; let d = m.desk(r); note("private: waiting \(d.waiting.map(\.card.name)), ready \(d.ready.map(\.card.name))"); await m.sort(r); note("private: sorted \(m.runs.first?.done.map { baseOf($0.to) } ?? [])"); if let u = m.runs.first { await m.undo(u.id); note("private: \(m.toast?.text ?? "")") }
            m.setAuto(true); put("Water bill.txt", "Harbour Water\nTax invoice\nInvoice date: 6 December 2026\nTotal: ₹642.00"); put("Garden plan.txt", "Packing list for the second garden trip: a spade, a hat, some string."); await m.arrive(r); note("private: auto-sort: \(m.arrived.map { "\($0.was) \($0.waits ? "waits" : "went to \($0.folder)")" })"); m.setAuto(false); await m.finishSaving(); note("private: watched part ended"); return
        }
        m.page = .all; await wait(1); await snap("60-all-before"); m.page = .folder(r); m.query = ""
        // A small message right after a wide one: the line under it must fit the small one, and be shorter later.
        m.toast = Toast(text: "Sorted 2 files into 2 folders", detail: "A much longer line, so that this message is as wide as a message can be here", run: "none", root: r); await wait(1.5); await snap("66-toast-wide"); m.toast = Toast(text: "Put 2 files back"); await wait(0.6); await snap("66-toast-small"); await wait(3); await snap("66-toast-later"); await wait(4); note("private: the message left by itself: \(m.toast == nil)")
        m.privatesOpen = true; await wait(1); await snap("64-private-none"); m.privatesOpen = false; m.palette = true; await wait(0.8); await snap("65-palette"); m.palette = false
        note("private: a wrong path says: \(m.addPrivate(join(r, "Diry")) ?? "nothing")"); note("private: pasted with quotes: \(m.addPrivate("'\(secret)/'") ?? "done"); \(m.toast?.text ?? "") \(m.toast?.detail ?? "")"); await wait(0.6); await snap("61-toast"); _ = await until(20) { m.desk(r).phase == .ready }; await m.indexAll(); await state("after")
        note("private: left alone says: \(m.desk(r).left.filter { $0.kind == "private" }.map { "\($0.name): \($0.why)" })"); m.query = ""; m.toast = nil; m.privatesOpen = true; await wait(1); await snap("64-private-one"); m.privatesOpen = false; m.page = .all; await wait(1); await snap("62-all-after"); m.page = .folder(r); await settings()
        note("private: adding it as a folder to tidy: \(m.add(secret)); \(m.toast?.text ?? "")"); m.viewer = ViewerState(cards: [Card(FileInfo(path: join(secret, "Monday.txt")), root: r)], at: 0); note("private: the viewer opened: \(m.viewer != nil)"); await m.startRename([join(secret, "Monday.txt")]); note("private: files to rename: \(m.rename.count)")
        // The folder where a file would go is private: the file waits. Then a sort and its undo around it.
        let d = m.desk(r); if let i = d.ready.first { let f = i.top; try? Disk().mkdirAll(join(r, f)); note("private: \(f) too: \(m.addPrivate(join(r, f)) ?? "done")"); _ = await until(20) { d.phase == .ready }; note("private: \(i.card.name) waits: \(d.items.first { $0.id == i.id }?.barred ?? false), ready \(d.ready.count)"); m.toast = nil; await wait(0.8); await snap("63-waits"); if let p = m.privates.last { m.removePrivate(p) }; _ = await until(20) { d.phase == .ready && !d.ready.isEmpty } }
        await m.sort(r); note("private: sorted \(m.runs.first?.done.count ?? 0)"); if let u = m.runs.first { await m.undo(u.id); note("private: \(m.toast?.text ?? "")") }
        // A new name in Finder, seen when the app comes to the front.
        try? fm.moveItem(atPath: secret, toPath: join(r, "Old notes")); await m.read(r); await m.indexAll(); m.followPrivates(); await wait(1.5); await m.look(word); note("private: after a new name: \(m.privates.map { baseOf($0.path) }), search finds \(m.found.filter { $0.card.path.contains("Old notes") }.count), files known there \(m.cards.filter { $0.path.contains("Old notes") }.count)")
        if let p = m.privates.first { m.removePrivate(p) }; await wait(1); _ = await until(20) { m.indexing == nil && m.desk(r).phase == .ready }; await m.indexAll(); await m.look(word); note("private: open again: search finds \(m.found.filter { $0.card.path.contains("Old notes") }.count)")
        // A file that was sorted, and taught the app its words, before its folder became private.
        put("Gate.txt", "Zebrawort Power\nTax invoice\nInvoice date: 9 December 2026\nTotal: ₹905.00\nElectricity for the \(word) house"); await m.read(r); await m.sort(r); await m.finishSaving(); let o = m.runs.first?.done.first { $0.from.hasSuffix("Gate.txt") }, f = o.map { dirOf($0.to) } ?? ""; note("private: sorted into \(baseOf(f)); papers learned from: \(m.settings.memory.papers.count)"); func has(_ n: String) -> Bool { String(decoding: fm.contents(atPath: join(m.support, n)) ?? Data(), as: UTF8.self).lowercased().contains(word) }
        note("private: before, the word is in cards \(has("cards.json")), settings \(has("settings.json"))"); try? fm.createDirectory(atPath: join(r, "Kept"), withIntermediateDirectories: true); note("private: \(m.addPrivate(f) ?? "done")"); await wait(1); await m.finishSaving(); note("private: after, the word is in cards \(has("cards.json")), settings \(has("settings.json")), names for Finder \(has("marks.json")), widget \(has("widget.json")), record for Undo \(m.runs.first.map { has("runs/\($0.id).jsonl") } ?? false); papers learned from: \(m.settings.memory.papers.count)")
        if let u = m.runs.first { await m.undo(u.id); note("private: undo says: \(m.toast?.text ?? ""), \(m.toast?.detail ?? "")") }; m.settings.textScale = 1.4; await settings()
    }
    /// Presses the real menu item, as a person would, and takes a picture of the whole screen with the browser on it.
    private static func updates() async {
        NSApp.activate(ignoringOtherApps: true); let name = String(localized: "Check for Updates…"), menu = NSApp.mainMenu?.items.first?.submenu; menu?.update()
        guard let menu, let i = menu.items.firstIndex(where: { $0.title == name }) else { note("updates: no menu item, only \(menu?.items.map(\.title) ?? [])"); return }
        note("app menu: \(menu.items.map(\.title).filter { !$0.isEmpty })"); About.opened = nil; menu.performActionForItem(at: i); await wait(8)
        note("updates: opened \(About.opened.map(String.init) ?? "nothing"), \(About.downloads.absoluteString), in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none")")
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", join(dir, "29-update-page.png")]; try? p.run(); await wait(2)
    }
    /// Makes sample code projects with real Git, then looks, ticks, moves and undoes. Every file is compared before and after.
    private static func projects(_ m: AppModel) async {
        let q = m.projects; guard let git = q.git else { note("projects: no Git here"); return }; note("projects: git is \(git.path)")
        let root = join(realPath(m.support) ?? m.support, "Code samples"); try? Disk().mkdirAll(root)
        func sh(_ dir: String, _ a: String...) { let p = Process(); p.executableURL = URL(fileURLWithPath: git.path); p.arguments = ["-C", join(root, dir), "-c", "user.name=Sample", "-c", "user.email=sample@example.com", "-c", "init.defaultBranch=main"] + a; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try? p.run(); p.waitUntilExit() }
        func put(_ f: String, _ size: Int = 200, _ text: String = "x") { let p = join(root, f); try? Disk().mkdirAll(dirOf(p)); FileManager.default.createFile(atPath: p, contents: Data(String(repeating: text, count: max(1, size / text.count)).utf8)) }
        func repo(_ n: String, _ ignore: String, _ files: [String: Int], remote: Bool = true) { put("\(n)/.gitignore", 1, ignore); for (f, s) in files { put("\(n)/\(f)", s) }; sh(n, "init", "-q"); sh(n, "add", "-A"); sh(n, "commit", "-qm", "First version"); if remote { sh("", "clone", "-q", "--bare", n, "../Code remotes/\(n).git"); sh(n, "remote", "add", "origin", join(root, "../Code remotes/\(n).git")); sh(n, "fetch", "-q", "origin") } }
        repo("weather-dashboard", "node_modules\n.next\n.env*\n.trees\n", ["package.json": 900, "package-lock.json": 90_000, "next.config.mjs": 200, "app/page.tsx": 42_000, "app/styles.css": 18_000]); for i in 0..<260 { put("weather-dashboard/node_modules/pkg-\(i)/index.js", 46_000) }; put("weather-dashboard/.next/cache/webpack/0.pack", 5_800_000); put("weather-dashboard/.next/server/page.js", 640_000)
        repo("invoice-engine", "target\n", ["Cargo.toml": 600, "Cargo.lock": 30_000, "src/main.rs": 88_000, "src/pdf.rs": 41_000]); put("invoice-engine/target/CACHEDIR.TAG"); for i in 0..<40 { put("invoice-engine/target/debug/deps/lib\(i).rlib", 420_000) }
        repo("notes-bot", ".venv\n__pycache__\n", ["bot.py": 23_000, "requirements.txt": 300]); put("notes-bot/.venv/pyvenv.cfg"); for i in 0..<90 { put("notes-bot/.venv/lib/python3.13/site-packages/p\(i)/core.py", 38_000) }
        repo("landing-page", "node_modules\n", ["package.json": 500, "src/index.ts": 9_000, "vite.config.ts": 200, "dist/index.html": 4_000]); for i in 0..<60 { put("landing-page/node_modules/p\(i)/index.js", 40_000) }
        repo("wallet-program", "target\n", ["Cargo.toml": 400, "Cargo.lock": 9_000, "lib.rs": 20_000]); put("wallet-program/target/CACHEDIR.TAG"); put("wallet-program/target/deploy/wallet-keypair.json", 230); put("wallet-program/target/debug/wallet", 2_400_000)
        repo("shop-android", "build\n.gradle\n", ["build.gradle.kts": 900, "gradlew": 5_000, "app/Main.kt": 30_000]); put("shop-android/build/outputs/apk/release/shop.apk", 3_100_000); put("shop-android/.gradle/8.9/cache.bin", 1_200_000)
        put("old-homework/package.json", 300); put("old-homework/package-lock.json", 4_000); put("old-homework/index.js", 3_000); for i in 0..<30 { put("old-homework/node_modules/p\(i)/index.js", 40_000) }
        for (n, go) in [("fix-login", { sh("weather-dashboard", "merge", "-q", "fix-login") }), ("dark-mode", { put("weather-dashboard/.trees/dark-mode/app/theme.css", 3_000); sh("weather-dashboard/.trees/dark-mode", "add", "-A"); sh("weather-dashboard/.trees/dark-mode", "commit", "-qm", "Dark colours") }), ("try-charts", { put("weather-dashboard/.trees/try-charts/app/chart.tsx", 5_000) }), ("payments", { put("weather-dashboard/.trees/payments/.env.local", 90) })] as [(String, () -> Void)] { sh("weather-dashboard", "worktree", "add", "-q", ".trees/\(n)", "-b", n); go() }
        func marks() -> [String: Int] { var o: [String: Int] = [:]; let e = FileManager.default.enumerator(atPath: root); while let f = e?.nextObject() as? String { if f.contains("/.git/") || f.hasPrefix(".git/") { continue }; o[f] = FileManager.default.contents(atPath: join(root, f))?.hashValue ?? 0 }; return o }
        m.page = .projects; await wait(1.2); await snap("40-code-start"); let before = marks(), t = Date(); q.add(root); _ = await until(60) { !q.reading && !q.list.isEmpty }; note("projects: read \(q.list.count) in \(String(format: "%.1f", Date().timeIntervalSince(t))) s, \(sizeText(q.total)), \(sizeText(q.rebuildable)) can be made again; \(ProjectsModel.programs().count) programs with a folder; the Trash can be read: \(m.disk.trashReadable)")
        for p in q.list { note("  \(p.name) \(p.languages.prefix(2)): \(p.folders.map { "\($0.name) \($0.state) \($0.reasons.map(\.code))" })") }; for x in q.trees { note("  worktree \(x.name): \(x.state) \(x.reasons.map(\.code)) merged \(x.merged.map(String.init) ?? "?")") }
        await wait(0.6); await snap("41-code-projects"); q.tickReady(); for p in q.shown.prefix(1) { q.open.insert(p.id) }; if let p = q.list.first(where: { $0.name == "wallet-program" }) { q.open.insert(p.id) }; NotificationCenter.default.post(name: .init("TidyScroll"), object: nil); await wait(0.8); await snap("42-code-folders"); if let p = q.list.first(where: { $0.name == "wallet-program" }) { NotificationCenter.default.post(name: .init("TidyScroll"), object: p.id); await wait(0.6); await snap("42-code-keep") }; NotificationCenter.default.post(name: .init("TidyScroll"), object: "tabs")
        q.tab = .trees; for x in q.trees where x.state != .keep { q.tick(x.id, true) }; await wait(0.6); await snap("43-code-worktrees"); q.preview = true; await wait(0.7); await snap("44-code-preview")
        let n = q.pickedCount, t2 = Date(); await q.move(); note("projects: moved \(m.runs.first?.done.count ?? 0) of \(n) in \(String(format: "%.1f", Date().timeIntervalSince(t2))) s: \(m.toast?.text ?? "") \(m.toast?.detail ?? "")"); for o in m.runs.first?.ops ?? [] where o.state != .done { note("  stayed: \(o.from): \(o.why ?? "")") }
        _ = await until(40) { !q.reading }; let kept = before.filter { k, _ in !(m.runs.first?.done ?? []).contains { (join(root, k) + "/").hasPrefix($0.from + "/") } }; let now = marks(); note("projects: everything else is as it was: \(kept.allSatisfy { now[$0.key] == $0.value } && now.count == kept.count)"); await snap("45-code-after"); m.toast = nil; m.page = .history; await wait(0.6); await snap("46-code-history")
        if let r = m.runs.first { await m.undo(r.id); note("projects: \(m.toast?.text ?? "") \(m.toast?.detail ?? "")") }; let after = marks(); note("projects: every file is back as it was: \(after == before)"); let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: git.path); p.arguments = ["-C", join(root, "weather-dashboard/.trees/dark-mode"), "status", "-sb"]; p.standardOutput = o; try? p.run(); p.waitUntilExit(); note("projects: the worktree works again: \(String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))")
        _ = await until(40) { !q.reading }; m.toast = nil; m.page = .projects
        for n in ["old-login", "old-footer"] { sh("landing-page", "checkout", "-qb", n); put("landing-page/\(n).ts", 900); sh("landing-page", "add", "-A"); sh("landing-page", "commit", "-qm", n); sh("landing-page", "checkout", "-q", "main") }; sh("landing-page", "merge", "-q", "--no-ff", "-m", "Login", "old-login"); sh("landing-page", "merge", "-q", "--squash", "old-footer"); sh("landing-page", "commit", "-qm", "Footer (#4)"); sh("landing-page", "push", "-q", "origin", "main"); put("notes-bot/ideas.txt", 90); put("invoice-engine/src/main.rs", 91_000); sh("invoice-engine", "stash", "-q")
        q.read(); _ = await until(60) { !q.reading }; q.tab = .work; note("unfinished: \(q.works.map { "\($0.name) changed \($0.changed) commits \($0.commits) \($0.branches) stashes \($0.stashes) remote \($0.remote)" })"); await wait(0.6); await snap("47-code-unfinished")
        q.tab = .branches; note("branches: \(q.branches.map { "\($0.name) \($0.state)" }), others \(q.openBranches)"); await wait(0.5); await snap("48-code-branches"); q.pickedBranches = Set(q.branches.map(\.id)); await q.putAway(); note("branches: \(m.toast?.text ?? "") \(m.toast?.detail ?? ""), put away: \(q.away.map(\.name))"); await wait(0.5); await snap("49-code-branches-away"); for b in q.away { await q.putBack(b) }; note("branches: back: \(q.branches.map(\.name)), put away: \(q.away.count)"); m.toast = nil
        let home = join(root, "../Sample home"); for (f, s) in [("Library/Developer/Xcode/DerivedData/App/x.o", 9_000_000), (".npm/_cacache/content/a", 4_200_000), (".npm/_logs/a.log", 400), (".cargo/registry/cache/a.crate", 2_100_000), (".cargo/registry/src/a/lib.rs", 3_000_000), (".cargo/credentials.toml", 80), (".cache/uv/wheels/a", 1_500_000), (".m2/repository/a.jar", 1_100_000), ("Library/Caches/Homebrew/a.bottle", 2_600_000)] { put("../Sample home/\(f)", s) }
        setenv("TIDYFILES_HOME", realPath(home) ?? home, 1); q.tab = .caches; await wait(0.5); await snap("50-code-caches-start"); await q.look(); note("caches: \((q.caches ?? []).map { "\($0.id) \($0.state) \(sizeText($0.own)) \($0.reasons.map(\.code))" })"); await wait(0.5); await snap("51-code-caches"); for c in q.caches ?? [] where c.state != .keep { q.tick(c.id, true) }; let k = q.pickedCount; await q.move(); note("caches: moved \(m.runs.first?.done.count ?? 0) of \(k): \(m.toast?.text ?? "") \(m.toast?.detail ?? ""); the sign-in stayed: \(FileManager.default.fileExists(atPath: join(home, ".cargo/credentials.toml")))"); if let r = m.runs.first { await m.undo(r.id); note("caches: \(m.toast?.text ?? "") \(m.toast?.detail ?? "")") }; unsetenv("TIDYFILES_HOME")
        q.tab = .projects; q.caches = nil; note("reminder: \(ProjectsModel.sentence(5, 12 << 30))"); m.toast = nil; m.settings.devRoots = []; m.page = nil
    }
    /// A folder with hundreds of files: how long it takes, what it needs, and that Undo gives back the same names with the same content.
    private static func many(_ m: AppModel, _ n: Int) async {
        let r = join(m.support, "Practice/Many files"), from = join(Bundle.main.resourceURL!.path, "Practice"); try? Disk().mkdirAll(r)
        let src = ((try? Disk().list(from)) ?? []).filter { $0.contains(".") && !$0.hasSuffix(".crdownload") && !$0.hasSuffix(".wav") }
        for i in 0..<n { let f = src[i % src.count]; if var d = FileManager.default.contents(atPath: join(from, f)) { if ["pdf", "txt", "md", "py", "csv", "jpg", "jpeg", "png"].contains(extOf(f)) { d.append(Data("\n%% \(i)\n".utf8)) }; let to = join(r, "\(i) \(f)"); try? d.write(to: URL(fileURLWithPath: to)); try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -86400)], ofItemAtPath: to) } }
        func marks() -> [String: Int] { Dictionary(uniqueKeysWithValues: ((try? Disk().list(r)) ?? []).compactMap { f in FileManager.default.contents(atPath: join(r, f)).map { (f, $0.hashValue) } }) }
        let before = marks(); var t = Date(); m.page = nil; m.add(r); let d = m.desk(r); _ = await until(200) { d.phase == .ready && !d.looking }; note("many: read \(d.items.count) files in \(String(format: "%.1f", Date().timeIntervalSince(t))) s, \(d.ready.count) ready, \(d.copies.count) copies, memory \(memory()) MB"); await wait(1.5); await snap("30-many")
        t = Date(); await m.sort(r); note("many: sorted \(d.landing.count) in \(String(format: "%.1f", Date().timeIntervalSince(t))) s, stayed \(d.failures.count)"); await snap("31-many-sorted"); if let run = m.runs.first { t = Date(); await m.undo(run.id); note("many: undone in \(String(format: "%.1f", Date().timeIntervalSince(t))) s, same names and content: \(marks() == before), memory \(memory()) MB") }
    }
    private static func memory() -> Int { var i = task_vm_info_data_t(); var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size); let k = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }; return k == KERN_SUCCESS ? Int(i.phys_footprint / 1_048_576) : 0 }
}
