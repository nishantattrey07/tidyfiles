import AppKit
import SwiftUI
import TidyEngine

/// Walks through every page on the practice files and saves a picture of each: used by the test machine, never in normal use.
/// `TidyFiles --shots <folder> [--dark]`
@MainActor enum Shots {
    static let on = CommandLine.arguments.contains("--shots")
    private static var dir = ""; private static var log = ""
    static func startIfAsked(_ m: AppModel) { let a = CommandLine.arguments; guard let i = a.firstIndex(of: "--shots"), i + 1 < a.count else { return }; dir = a[i + 1]; try? Disk().mkdirAll(dir); if a.contains("--dark") { m.settings.look = "dark" } else { m.settings.look = "light" }; m.settings.icon = "marble"; m.applyLook(); note("started"); Task { await run(m); note("done"); NSApp.terminate(nil); exit(0) } }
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
    private static func run(_ m: AppModel) async {
        NSApp.activate(ignoringOtherApps: true); await wait(1.2); if let w = NSApp.windows.first(where: { $0.styleMask.contains(.titled) && $0.isVisible }) { w.setFrame(NSRect(x: 40, y: 60, width: 1240, height: 820), display: true) } else { note("the window did not open") }
        await wait(2.6); await snap("01-welcome")
        await m.startPractice(); let r = m.practiceRoot, d = m.desk(r); note("read: \(d.items.count) files, \(d.ready.count) ready, \(d.waiting.count) to check, \(d.copies.count) copies; model: \(m.modelState)")
        for i in d.items { note("  \(i.card.name)  ->  \(i.folder)/\(i.final)  [\(i.plan.kind) \(i.plan.conf)\(i.on ? "" : ", waits")]\(i.card.problem.map { "  problem: \($0)" } ?? "")") }; for l in d.left { note("  left alone: \(l.name): \(l.why)") }
        await wait(1.5); await snap("02-ready")
        if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) { let f = w.frame; w.setFrame(NSRect(x: 40, y: 60, width: 880, height: 600), display: true); await wait(1); await snap("02-small-window"); w.setFrame(f, display: true); await wait(0.6) }
        if let f = Dictionary(grouping: d.items.filter(\.on), by: \.folder).max(by: { $0.value.count < $1.value.count })?.key { NotificationCenter.default.post(name: .init("TidyOpenCard"), object: f); await wait(0.9); await snap("03-folder-card") }
        NotificationCenter.default.post(name: .init("TidyOpenCard"), object: "?"); await snap("04-to-check"); NotificationCenter.default.post(name: .init("TidyOpenCard"), object: nil)
        if let i = d.items.first(where: { $0.card.name == "document (3).pdf" }) { m.why = WhyState(item: i); await wait(0.6); await snap("05-why"); m.why = nil }
        await wait(0.4); let before = d.ready.count, sort = Task { await m.sort(r) }; await wait(0.55); if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) { shoot(w, "06-sorting") }; await sort.value; note("sorted: \(d.landing.count) of \(before), stayed: \(d.failures)"); await snap("07-sorted"); m.toast = nil
        await m.indexAll(); m.page = .search; m.query = "flight to Mumbai"; _ = await until(5) { !m.found.isEmpty }; note("search 'flight to Mumbai': \(m.found.map(\.card.name))"); await snap("08-search"); m.query = "how much did I spend at Kaveri Cafe?"; _ = await until(6) { m.answer != nil }; await wait(1); note("answer: \(m.answer?.text ?? "none")"); await snap("09-answer"); m.query = "move screenshots to Pictures"; _ = await until(5) { m.order != nil }; await snap("10-command")
        m.query = "utility cost"; await wait(1.2); note("search 'utility cost': \(m.found.map { "\($0.card.name) \($0.reasons)" })"); m.query = ""
        m.page = .all; await snap("11-all-files"); m.page = .together; await snap("12-together"); m.page = .map; await snap("13-map"); m.page = .today; await snap("14-today"); m.page = .history; await snap("15-history"); m.settings.clean = ["screenshots": 0, "old": 400, "large": 0.05]; m.page = .clean; await wait(1); _ = await until(10) { !m.cleaning }; note("clean up: \(m.clean.map { "\($0.id) \($0.items.count)" })"); await snap("16-clean-up"); m.page = .rules; await snap("17-rules")
        if let c = m.shelf.all.first(where: { $0.ext == "pdf" && $0.kind == "bill" }) ?? m.shelf.all.first { m.viewer = ViewerState(cards: [c], at: 0); await wait(1.5); await snap("18-look"); m.viewer = nil }
        await wait(0.4); m.palette = true; await snap("19-command-k"); m.palette = false; await wait(0.4)
        if let run = m.runs.first { await m.undo(run.id); note("undo: \(m.toast?.text ?? "") \(m.toast?.detail ?? ""), loose again: \(d.items.count)") }; m.toast = nil; m.page = .folder(r); await wait(2.5); await snap("20-after-undo")
        Windows.open("rename"); await m.startRename(((try? Disk().list(r)) ?? []).filter { $0.hasSuffix(".pdf") }.map { join(r, $0) }); await snap("21-rename", "rename"); NSApp.windows.first { $0.identifier?.rawValue.contains("rename") == true }?.close(); m.rename = []
        // A new file arrives while auto-sort is on.
        m.settings.sources[0].auto = true; m.setAuto(true); try? "Blue Lotus Coffee\nReceipt no 88\nDate: 14/12/2026\nFilter coffee x1 90.00\nButter toast x2 160.00\nTotal ₹250.00\nThank you, visit again".write(toFile: join(r, "print (4).txt"), atomically: true, encoding: .utf8); let came = await until(35) { m.arrived.contains { $0.was == "print (4).txt" } }; note("auto-sort: \(came ? m.arrived.first.map { "\($0.was) -> \($0.folder)/\($0.name)" } ?? "" : "nothing arrived")"); await wait(0.9); if let p = NSApp.windows.first(where: { $0 is NSPanel && $0.isVisible && $0.level == .statusBar }) { shoot(p, "22-filed") }; m.setAuto(false)
        Windows.settings?(); await wait(1.4)
        for (k, tab) in SettingsView.tabs.enumerated() { NotificationCenter.default.post(name: .init("TidySettingsTab"), object: tab); await wait(0.7); if let w = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) && $0.identifier?.rawValue.contains("main") != true && $0.identifier?.rawValue.contains("rename") != true }) { shoot(w, "2\(3 + k)-settings-\(tab)") } else { note("settings did not open"); break } }
        for p in About.parts { note("licence: \(p.name): \(p.text.count) characters") }
        NotificationCenter.default.post(name: .init("TidyLicence"), object: "licence-leptonica"); await wait(1); if let w = NSApp.windows.first(where: { $0.attachedSheet != nil })?.attachedSheet { shoot(w, "29-licence") } else { note("the licence did not open") }; NotificationCenter.default.post(name: .init("TidyLicence"), object: nil); await wait(0.5)
        note("memory: \(memory()) MB")
        if let n = ProcessInfo.processInfo.environment["TIDYFILES_MANY"].flatMap(Int.init) { await many(m, n) }
        await updates()
    }
    /// Presses the real menu item, as a person would, and takes a picture of the whole screen with the browser on it.
    private static func updates() async {
        NSApp.activate(ignoringOtherApps: true); let name = String(localized: "Check for Updates…"), menu = NSApp.mainMenu?.items.first?.submenu; menu?.update()
        guard let menu, let i = menu.items.firstIndex(where: { $0.title == name }) else { note("updates: no menu item, only \(menu?.items.map(\.title) ?? [])"); return }
        note("app menu: \(menu.items.map(\.title).filter { !$0.isEmpty })"); About.opened = nil; menu.performActionForItem(at: i); await wait(8)
        note("updates: opened \(About.opened.map(String.init) ?? "nothing"), \(About.downloads.absoluteString), in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none")")
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", join(dir, "29-update-page.png")]; try? p.run(); await wait(2)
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
