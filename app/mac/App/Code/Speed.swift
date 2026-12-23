import AppKit
import CoreText
import Synchronization
import TidyEngine

/// Measures how long the window is stuck while the app works on hundreds of made-up files: used for testing, never in normal use.
/// `TIDYFILES_ONLY=speed TIDYFILES_SUPPORT=<empty folder> TidyFiles --shots <folder>`
@MainActor enum Speed {
    nonisolated static let on = CommandLine.arguments.contains("--shots") && ProcessInfo.processInfo.environment["TIDYFILES_ONLY"] == "speed"
    /// The answer of Apple's model in this test: always the same, so every run is alike and also works on a Mac without the model.
    nonisolated static func answer(_ name: String) async -> ModelSays? {
        try? await Task.sleep(for: .milliseconds(100)); asked.withLock { $0[name, default: 0] += 1 }
        return refusals.withLock { $0 > 0 } || (busyTest && name == mute) ? nil : ModelSays(kind: "invoice")
    }
    /// TIDYFILES_BUSY=<n>: the made-up model refuses n times, as it does when memory is short, and never answers about one file.
    nonisolated static let busyTest = ProcessInfo.processInfo.environment["TIDYFILES_BUSY"] != nil, mute = "scan1005.pdf"
    private nonisolated static let refusals = Mutex(Int(ProcessInfo.processInfo.environment["TIDYFILES_BUSY"] ?? "") ?? 0), asked = Mutex([String: Int]())
    nonisolated static func refuses() -> Bool { refusals.withLock { n in defer { n = max(0, n - 1) }; return n > 0 } }
    private static func busy(_ m: AppModel, _ d: Desk, _ note: (String) -> Void) async {
        func says() -> [ModelSays] { d.found.values.compactMap(\.says) }
        func settled(_ s: Double) async { let end = Date().addingTimeInterval(s); while Date() < end, d.phase != .ready || d.looking { try? await Task.sleep(for: .milliseconds(20)) } }
        await settled(200); note("busy: after the first refusal: \(says().count) answers kept, still looking: \(d.looking)")
        let end = Date().addingTimeInterval(90); while Date() < end, says().isEmpty || d.looking { try? await Task.sleep(for: .milliseconds(20)) }
        func tell(_ s: String) { note("busy: \(s): \(says().filter { $0.kind != nil }.count) answered, without an answer \(says().filter { $0.kind == nil }.map { $0.tries ?? 0 }), \(mute) was asked about \(asked.withLock { $0[mute] ?? 0 }) times, still looking: \(d.looking)") }
        tell("later, by itself"); for i in 1...3 { await m.read(d.root); await settled(60); tell("reading \(i) more") }
    }

    /// Asks the main thread for an answer every 5 ms and keeps how long it had to wait.
    final class Meter: @unchecked Sendable {
        private let lock = NSLock(); private var waits: [Double] = []; private var stop = false
        init() { Thread.detachNewThread { [self] in while !lock.withLock({ stop }) { let a = DispatchTime.now().uptimeNanoseconds, s = DispatchSemaphore(value: 0); DispatchQueue.main.async { s.signal() }; s.wait(); let ms = Double(DispatchTime.now().uptimeNanoseconds - a) / 1e6; lock.withLock { waits.append(ms) }; usleep(5000) } } }
        func end() -> (longest: Double, over: Int, stuck: Double) { lock.withLock { stop = true; return (waits.max() ?? 0, waits.filter { $0 > 100 }.count, waits.filter { $0 > 100 }.reduce(0, +) / 1000) } }
    }
    private static func cpu() -> Double { var u = rusage(); getrusage(RUSAGE_SELF, &u); return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 }
    private static func measure(_ name: String, _ note: (String) -> Void, _ work: () async -> Void) async {
        let t = Date(), c = cpu(), m = Meter(); await work(); let r = m.end()
        note(String(format: "speed: %@: longest wait %.0f ms, %d waits over 100 ms (%.1f s in all), took %.1f s, %.1f s of computing", name, r.longest, r.over, r.stuck, Date().timeIntervalSince(t), cpu() - c))
    }

    static func run(_ m: AppModel, note: @escaping (String) -> Void, memory: @escaping () -> Int) async {
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        func until(_ limit: Double, _ ok: () -> Bool) async { let end = Date().addingTimeInterval(limit); while Date() < end, !ok() { await wait(0.02) } }
        func open(_ f: String?) { NotificationCenter.default.post(name: .init("TidyOpenCard"), object: f) }
        if ProcessInfo.processInfo.environment["TIDYFILES_FLOOD"] != nil { await flood(m, note: note, memory: memory); return }
        let made = join(m.support, "Practice/Speed"); make(made); let root = (made as NSString).resolvingSymlinksInPath; let start = names(root)
        for i in 0..<5000 { var c = Card(FileInfo(path: "/nowhere/Archive/old \(i).pdf"), root: "/nowhere/Archive"), r = Reading(); r.text = page(i, 1500); c.keep(r); c.readAt = 2; m.shelf.put(c) }
        m.welcome = false; m.settings.camera = false; m.settings.motion = false; await wait(1); note("speed: \(start.count) files, 5,000 more remembered, memory \(memory()) MB")
        let d = m.desk(root); if busyTest { m.add(root); await busy(m, d, note); return }
        await measure("reading", note) { m.add(root); if m.sources.last?.path != root { note("speed: WRONG FOLDER, these numbers mean nothing") }; Task { await m.indexAll() }; await until(200) { d.phase == .ready } }
        note("speed: \(d.ready.count) ready, \(d.waiting.count) to check, memory \(memory()) MB")
        note("speed: files that could not be read while the search index was made too: \(d.items.filter { $0.card.problem != nil }.count)")
        await measure("opening the list during the second look", note) { open("?"); await wait(1.5) }
        await measure("scrolling the list during the second look", note) { await scroll() }
        open(nil); await wait(0.5)
        if ProcessInfo.processInfo.environment["TIDYFILES_QUIT"] != nil { note("speed: waiting to be quit, answers \(d.items.filter { $0.card.says != nil }.count)"); while true { await wait(0.2); note("speed: answers \(d.items.filter { $0.card.says != nil }.count) of \(d.looked.1)") } }
        let sender = d.ready.first { $0.plan.kind == "bill" && $0.plan.sender != nil }?.plan.sender, bills = d.ready.filter { $0.plan.kind == "bill" && $0.plan.sender == sender }.prefix(3).map(\.id) // a habit belongs to a sender
        await measure("a changed name", note) { if let i = d.ready.first?.id { m.setName(d, i, "A name of my own") }; await wait(0.3) }
        await measure("a folder chosen for three bills", note) { for i in bills { m.setFolder(d, i, "Household"); await wait(0.4) }; await wait(0.5) }
        if let o = m.offers.first { note("speed: asked: \(o.ask)"); m.accept(o); await until(15) { d.items.filter { $0.folder == "Household" && !$0.byHand }.count > 10 } }
        note("speed: other bills that followed: \(d.items.filter { $0.folder == "Household" && !$0.byHand }.count)")
        let looking = d.looking, want = Dictionary(uniqueKeysWithValues: d.ready.map { ($0.card.inode, join($0.folder, $0.final)) })
        await measure("a sort during the second look", note) { await m.sort(root); await wait(1.5) }
        let got = Dictionary(uniqueKeysWithValues: walk(root).map { ($0.inode, String($0.path.dropFirst(root.count + 1))) })
        note("speed: second look was running: \(looking); \(want.count) files on the list, all where the list said: \(want.allSatisfy { got[$0.key] == $0.value }), nothing else moved: \(got.filter { $0.value.contains("/") }.count == want.count)")
        await measure("undo and reading again", note) { if let r = m.runs.first { Task { await m.undo(r.id) } }; await until(5) { d.phase != .sorted }; await until(120) { d.phase == .ready } }
        note("speed: undo gave every name back: \(names(root) == start)")
        if let r = try? parseRule("leave .psd files alone") { m.settings.rules.append(r) } else { note("speed: the rule was not understood") }
        await measure("a new rule and a sort at once", note) { await m.sort(root); await wait(1) }
        note("speed: files the rule protects that stayed: \(names(root).filter { $0.hasSuffix(".psd") }.count) of \(start.filter { $0.hasSuffix(".psd") }.count)")
        await measure("undo and up to a minute of the second look", note) { if let r = m.runs.first { Task { await m.undo(r.id) } }; await until(5) { d.phase != .sorted }; await until(30) { d.phase == .ready }; await wait(0.5); await until(60) { d.phase == .ready && !d.looking } }
        note("speed: undo gave every name back: \(names(root) == start); \(d.ready.count) ready, \(d.waiting.count) to check, answers \(d.items.filter { $0.card.says != nil }.count), cleared but left out: \(d.items.filter { !$0.on && !$0.waits }.count), memory \(memory()) MB")
        if let q = d.openQuestions.first {
            await measure("one answer for \(q.files.count) waiting files", note) { m.answer(d, q, Set(q.files), "Household"); await until(5) { d.ask != nil }; await wait(0.5) }
            if let o = d.ask { await measure("a yes that makes a rule", note) { m.accept(o); d.ask = nil; await until(10) { d.madeFrom == m.number }; await wait(0.5) } }
        } else { note("speed: NO QUESTION, its speed was not measured") }
        m.page = .rules; await wait(0.8)
        await measure("typing a rule, letter by letter", note) { let t = "any pdf that is locked and name has scan1005 or document goes to finance"; for n in 5...t.count { NotificationCenter.default.post(name: .init("TidyRule"), object: String(t.prefix(n))); await wait(0.05) }; await wait(1); NotificationCenter.default.post(name: .init("TidyRule"), object: "pdfs go to Finance"); await wait(1); NotificationCenter.default.post(name: .init("TidyRule"), object: true); await wait(1) }
        m.page = .folder(root); await wait(0.5)
        m.settings.meaning = false; await until(15) { m.measuring == nil }; let off = m.measuring == nil; m.settings.meaning = true; await until(5) { m.prepared != nil }; note("speed: search by meaning stops when switched off: \(off), starts again when switched on: \(m.prepared != nil)")
    }
    /// Another program adds 50 files one after another to a folder with 800, while "To check" is open.
    /// `TIDYFILES_ONLY=speed TIDYFILES_FLOOD=off` (or `on`, for auto-sort; `model` for auto-sort off with the second look running)
    private static func flood(_ m: AppModel, note: @escaping (String) -> Void, memory: @escaping () -> Int) async {
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        func until(_ limit: Double, _ ok: () -> Bool) async { let end = Date().addingTimeInterval(limit); while Date() < end, !ok() { await wait(0.1) } }
        let way = ProcessInfo.processInfo.environment["TIDYFILES_FLOOD"] ?? "off", made = join(m.support, "Practice/Flood"), out = join(m.support, "Practice/Outside"); make(made, 800); make(out, 50, from: 5000)
        let root = (made as NSString).resolvingSymlinksInPath, new = Set(names(out)), d = m.desk(root); m.welcome = false; m.settings.camera = false; m.settings.motion = false; m.settings.meaning = false; m.settings.appleModel = way == "model"
        m.add(root); await until(100) { d.phase == .ready }; if way != "model" { await until(20) { !d.looking } }; if way == "on" { m.settings.sources[0].auto = true; m.setAuto(true) }
        NotificationCenter.default.post(name: .init("TidyOpenCard"), object: "?"); await wait(2); let was = d.waiting.count, start = memory(); note("flood \(way): \(d.items.count) files, \(was) to check, second look runs: \(d.looking), in front: \(NSApp.isActive), memory \(start) MB")
        func there() -> Int { d.items.filter { new.contains($0.card.name) }.count + m.runs.filter { $0.kind == "auto" }.reduce(0) { $0 + $1.done.count } }
        var most = start, busy = 0, all = 0; let watch = Task { while !Task.isCancelled { most = max(most, memory()); all += 1; if d.phase != .ready { busy += 1 }; await wait(0.1) } }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", "for f in \"$1\"/*.p*; do cp \"$f\" \"$2\"/; sleep 0.4; done", "sh", out, root]; let t = Date(); var fed = 0.0, last = 0.0
        await measure("flood \(way)", note) { try? p.run(); await until(40) { !p.isRunning }; fed = Date().timeIntervalSince(t); await until(30) { there() >= new.count }; last = Date().timeIntervalSince(t); await until(5) { d.phase == .ready } }
        watch.cancel(); note(String(format: "flood %@: %d of %d arrived; all copied after %.1f s, last one seen after %.1f s; page not ready %d%% of the time; to check %d -> %d; memory %d -> most %d, now %d MB; in front: %@", way, there(), new.count, fed, last, busy * 100 / max(all, 1), was, d.waiting.count, start, most, memory(), "\(NSApp.isActive)"))
    }
    private static func names(_ root: String) -> [String] { ((try? Disk().list(root)) ?? []).filter { !$0.hasPrefix(".") && $0.contains(".") }.sorted() }
    /// Scrolls the open list up and down for five seconds, as fingers would.
    private static func scroll() async {
        func all(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(all) }
        let end = Date().addingTimeInterval(5); var y: CGFloat = 0, step: CGFloat = 24
        while Date() < end {
            if let s = NSApp.windows.compactMap(\.contentView).flatMap(all).filter({ $0.frame.height > 200 && $0.frame.height <= 470 && ($0.documentView?.frame.height ?? 0) > $0.frame.height }).max(by: { $0.documentView!.frame.height < $1.documentView!.frame.height }) {
                let most = s.documentView!.frame.height - s.contentView.bounds.height; y += step; if y > min(most, 5000) || y < 0 { step = -step; y += step }; s.contentView.scroll(to: NSPoint(x: 0, y: y)); s.reflectScrolledClipView(s.contentView)
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
        if y == 0 { FileHandle.standardError.write(Data("speed: found no list to scroll\n".utf8)) }
    }

    // MARK: Made-up files

    private static func make(_ root: String, _ count: Int = 440, from: Int = 0) {
        let d = Disk(); try? d.mkdirAll(root); let old = Date(timeIntervalSinceNow: -86400)
        for i in from..<from + count {
            let unclear = i % 5 < 2, p = join(root, i % 88 == 3 ? "poster \(i).psd" : unclear ? "scan\(1000 + i).pdf" : "document (\(i)).pdf")
            if p.hasSuffix(".psd") { try? Data("layers \(i)".utf8).write(to: URL(fileURLWithPath: p)) } else { pdf(page(i, [300, 1200, 4000, 15000][i / 5 % 4], unclear: unclear), p) }
            try? FileManager.default.setAttributes([.modificationDate: old.addingTimeInterval(Double(-i))], ofItemAtPath: p)
        }
    }
    private static func page(_ i: Int, _ length: Int, unclear: Bool = false) -> String {
        let who = ["Nimbus Broadband Pvt Ltd", "Harbour Electric Company", "Maple Water Works", "Orchid Telecom"][i % 4], day = "\(1 + i % 28) \(["January", "March", "June", "October"][i % 4]) 2026"
        let top = unclear ? "Page \(i)\nSome lines about nothing special" : [0, 1].contains(i % 3) ? "\(who)\nElectricity bill\nBill number \(i)\nBill date: \(day)\nAmount payable ₹\(100 + i).00" : "Kaveri Cafe\nReceipt no \(i)\nDate: \(day)\nTotal ₹\(50 + i).00\nThank you, visit again"
        let more = ["the garden behind the house was quiet", "a long road went over the hills", "birds came back in the morning", "they walked beside the river and talked", "nobody had seen the old boat again"]; var s = top, k = i
        while s.utf8.count < length { s += "\n" + more[k % 5] + (k % 11 == 0 ? " on \(1 + k % 27) March 2026" : ""); k = (k &* 7 &+ 3) % 1009 }
        return s
    }
    static func pdf(_ text: String, _ path: String) {
        var box = CGRect(x: 0, y: 0, width: 595, height: 842); guard let c = CGContext(URL(fileURLWithPath: path) as CFURL, mediaBox: &box, nil) else { return }
        let l = text.split(separator: "\n"), f = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        for a in stride(from: 0, to: l.count, by: 50) { c.beginPDFPage(nil); for (k, s) in l[a..<min(l.count, a + 50)].enumerated() { c.textPosition = CGPoint(x: 60, y: 780 - Double(k) * 14.5); CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: String(s), attributes: [.font: f])), c) }; c.endPDFPage() }
        c.closePDF()
    }
}
