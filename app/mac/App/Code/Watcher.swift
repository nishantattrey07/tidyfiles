import CoreServices
import Foundation
import TidyEngine

/// Tells which chosen folders changed. macOS keeps the list of changes, so this costs next to nothing while it waits.
final class Watcher: @unchecked Sendable {
    private var stream: FSEventStreamRef?; private var roots: [String]; private var tell: @Sendable (Set<String>) -> Void
    init(_ roots: [String], tell: @escaping @Sendable (Set<String>) -> Void) {
        self.roots = roots.map { ($0 as NSString).resolvingSymlinksInPath }; self.tell = tell
        var c = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let call: FSEventStreamCallback = { _, info, n, paths, _, _ in
            let me = Unmanaged<Watcher>.fromOpaque(info!).takeUnretainedValue(), l = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as! [String]
            var hit = Set<String>(); for p in l.prefix(n) { let q = p.hasSuffix("/") ? String(p.dropLast()) : p; if PrivateFolders.shared.covers(q) { continue }; if let r = me.roots.first(where: { q == $0 || q.hasPrefix($0 + "/") }) { hit.insert(r) } }
            if !hit.isEmpty { me.tell(hit) }
        }
        stream = FSEventStreamCreate(nil, call, &c, self.roots as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 2.0, FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagIgnoreSelf | kFSEventStreamCreateFlagWatchRoot))
        if let s = stream { FSEventStreamSetDispatchQueue(s, .global(qos: .utility)); FSEventStreamStart(s) }
    }
    func stop() { if let s = stream { FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s); stream = nil } }
    deinit { stop() }
}
