import AppKit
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
        w.displayIfNeeded(); let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-o", "-l\(w.windowNumber)", join(dir, "\(name).png")]; try? p.run(); let end = Date().addingTimeInterval(5); while p.isRunning, Date() < end { usleep(20_000) }; if p.isRunning { p.terminate(); note("\(name): the screen tool did not answer") }
        if (try? Disk().stat(join(dir, "\(name).png"))) ?? nil == nil, let v = w.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: join(dir, "\(name)-c.png"))); note("\(name): drawn without the screen tool") } else { note("\(name): ok") }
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
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "sites" { m.welcome = false; await sites(m); return }
        if ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "arrivals" { m.welcome = false; await arrivals(m); return }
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
