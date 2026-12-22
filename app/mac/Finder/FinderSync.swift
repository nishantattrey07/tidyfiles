import Cocoa
import FinderSync

/// Puts a small red letter on files that TidyFiles filed. It only reads the app's own list; it never touches a file.
class FinderSync: FIFinderSync {
    private var marks = Set<String>(); private var read = Date.distantPast
    private var home: String { getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory() }
    override init() {
        super.init(); let c = FIFinderSyncController.default(); c.directoryURLs = [URL(fileURLWithPath: home)]
        let i = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { r in
            let b = NSRect(x: 9, y: 14, width: 46, height: 34), sheet = NSBezierPath(roundedRect: b, xRadius: 4, yRadius: 4), fold = NSBezierPath(); fold.move(to: NSPoint(x: b.minX + 4, y: b.maxY - 4)); fold.line(to: NSPoint(x: b.midX, y: b.minY + b.height * 0.42)); fold.line(to: NSPoint(x: b.maxX - 4, y: b.maxY - 4))
            NSColor.white.setStroke(); sheet.lineWidth = 7; sheet.stroke(); NSColor(srgbRed: 0.72, green: 0.25, blue: 0.18, alpha: 1).setFill(); sheet.fill(); fold.lineWidth = 4.5; fold.lineJoinStyle = .round; fold.lineCapStyle = .round; fold.stroke(); return true
        }
        c.setBadgeImage(i, label: NSLocalizedString("Filed by TidyFiles", comment: ""), forBadgeIdentifier: "filed")
    }
    private func load() { guard Date().timeIntervalSince(read) > 5 else { return }; read = Date(); marks = Set(FileManager.default.contents(atPath: home + "/Library/Application Support/TidyFiles/marks.json").flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []) }
    override func requestBadgeIdentifier(for url: URL) { load(); if marks.contains(url.path) { FIFinderSyncController.default().setBadgeIdentifier("filed", for: url) } }
}
