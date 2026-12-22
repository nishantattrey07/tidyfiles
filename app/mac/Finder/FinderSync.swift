import Cocoa
import FinderSync

/// Puts a small green star on files that TidyFiles filed. It only reads the app's own list; it never touches a file.
class FinderSync: FIFinderSync {
    private var marks = Set<String>(); private var read = Date.distantPast
    private var home: String { getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory() }
    override init() {
        super.init(); let c = FIFinderSyncController.default(); c.directoryURLs = [URL(fileURLWithPath: home)]
        let i = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { r in let p = NSBezierPath(); let R = 25.0; for k in 0..<16 { let a = Double(k) * .pi / 8, q = k % 2 == 0 ? R : R * 0.7654, t = NSPoint(x: r.midX + cos(a) * q, y: r.midY + sin(a) * q); if k == 0 { p.move(to: t) } else { p.line(to: t) } }; p.close(); NSColor.white.setStroke(); p.lineWidth = 6; p.stroke(); NSColor(srgbRed: 0.05, green: 0.48, blue: 0.36, alpha: 1).setFill(); p.fill(); return true }
        c.setBadgeImage(i, label: NSLocalizedString("Filed by TidyFiles", comment: ""), forBadgeIdentifier: "filed")
    }
    private func load() { guard Date().timeIntervalSince(read) > 5 else { return }; read = Date(); marks = Set(FileManager.default.contents(atPath: home + "/Library/Application Support/TidyFiles/marks.json").flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []) }
    override func requestBadgeIdentifier(for url: URL) { load(); if marks.contains(url.path) { FIFinderSyncController.default().setBadgeIdentifier("filed", for: url) } }
}
