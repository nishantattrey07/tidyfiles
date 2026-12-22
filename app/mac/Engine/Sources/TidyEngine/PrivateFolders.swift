import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// Folders the app never opens. One list for the whole app: every `Disk` asks it before it touches a path, and so does everything that reads without a `Disk`.

public struct PrivateFolder: Codable, Hashable, Identifiable, Sendable {
    public var path: String
    /// The folder's number and birth on the disk, so it stays private under a new name.
    public var inode: UInt64 = 0, birth = 0.0
    public var id: String { path }
    public init(path: String, inode: UInt64 = 0, birth: Double = 0) { self.path = path; self.inode = inode; self.birth = birth }
}

public final class PrivateFolders: @unchecked Sendable {
    public static let shared = PrivateFolders()
    public static let reason = "It is in a private folder, so TidyFiles does not touch it"
    public static let inside = "There is a private folder in it, so I left it where it is"
    static let error = DiskError(EPERM, reason), insideError = DiskError(EPERM, inside)

    private let lock = NSLock(); private var items: [PrivateFolder] = [], keys: [[UInt8]] = [], file: String?, support: [UInt8] = []; private var lost = false
    public init() {}
    public var all: [PrivateFolder] { lock.withLock { items } }
    /// The saved list is there but can't be read. Until you start a new one, nothing outside the app's own folder is opened.
    public var unreadable: Bool { lock.withLock { lost } }
    public var isEmpty: Bool { lock.withLock { items.isEmpty && !lost } }

    // MARK: Keeping the list

    public func load(support dir: String) {
        let p = join(dir, "private.json"); var s = emptyStat(); let there = lstat(p, &s) == 0 || errno != ENOENT
        let l = there ? FileManager.default.contents(atPath: p).flatMap { try? JSONDecoder().decode([PrivateFolder].self, from: $0) } : []
        lock.withLock { file = p; support = Self.key(dir); lost = l == nil; set(l ?? []) }; refresh()
    }
    /// Throws when the list could not be saved: then nothing changed.
    public func add(_ path: String) throws { let s = Self.look(path); try change { l in if !l.contains(where: { Self.key($0.path) == Self.key(path) }) { l.append(PrivateFolder(path: path, inode: s?.inode ?? 0, birth: s?.birth ?? 0)) } } }
    public func remove(_ path: String) throws { try change { $0.removeAll { $0.path == path } } }
    /// After the saved list was lost: begin again with an empty one. The old file stays beside it.
    public func startAgain() throws { if let f = lock.withLock({ file }) { try? FileManager.default.moveItem(atPath: f, toPath: f + ".unreadable-\(Int(Date().timeIntervalSince1970))") }; lock.withLock { lost = false }; do { try change { $0 = [] } } catch { lock.withLock { lost = true }; throw error } }
    private func change(_ fn: (inout [PrivateFolder]) -> Void) throws {
        try lock.withLock {
            if lost { throw DiskError(EIO, "The list of private folders could not be read") }
            var l = items; fn(&l); guard l != items || file.map({ !FileManager.default.fileExists(atPath: $0) }) == true else { return }
            if let file { let e = JSONEncoder(); e.outputFormatting = [.withoutEscapingSlashes, .prettyPrinted]; try e.encode(l).write(to: URL(fileURLWithPath: file), options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file) }
            set(l)
        }
    }
    private func set(_ l: [PrivateFolder]) { items = l; keys = l.map { Self.key($0.path) } }
    /// Follows folders that got a new name or place. True when something changed. The old path stays private too when another folder has it now.
    @discardableResult public func refresh() -> Bool {
        var new: [PrivateFolder] = []; let old = all
        for var f in old {
            let s = Self.look(f.path); if let s, s.inode == f.inode, s.birth == f.birth { new.append(f); continue }
            if f.inode != 0, let p = Self.path(of: f), !p.split(separator: "/").contains(where: { $0 == ".Trash" || $0 == ".Trashes" }) { new.append(PrivateFolder(path: p, inode: f.inode, birth: f.birth)); if s != nil { new.append(PrivateFolder(path: f.path, inode: s!.inode, birth: s!.birth)) }; continue }
            if let s { f.inode = s.inode; f.birth = s.birth }; new.append(f) // back from a copy, or not there now: the path stays private
        }
        if new == old { return false }; do { try change { if $0 == old { $0 = new } } } catch { return false }; return true
    }

    // MARK: The questions

    /// This path is a private folder or is in one, by its spelling. Quick enough for every file of a long walk.
    public func covers(_ path: String) -> Bool {
        lock.lock(); let k = keys, l = lost, s = support; lock.unlock(); if l { return !Self.under(path, [s]) }
        return !k.isEmpty && Self.under(path, k)
    }
    /// The same, but also sees through links and new names. For anything that opens or moves something.
    public func coversReally(_ path: String) -> Bool {
        if isEmpty { return false }; if covers(path) { return true }
        var up = path, rest = 0; while up.count > 1, realPath(up) == nil { up = dirOf(up); rest += 1 } // a new name is not there yet: its folder is
        guard let real = realPath(up.isEmpty ? "." : up) else { return false }; if covers(real) { return true }
        let nodes = Dictionary(all.filter { $0.inode != 0 }.map { ($0.inode, $0.birth) }, uniquingKeysWith: { a, _ in a }); if nodes.isEmpty { return false }
        var p = real; while p.count > 1 { if let s = Self.look(p), nodes[s.inode] == s.birth { return true }; p = dirOf(p) }; return false
    }
    /// A folder that was just looked at is a private one under a new name.
    func isOne(_ s: Stat) -> Bool { lock.lock(); defer { lock.unlock() }; return !items.isEmpty && s.isDir && items.contains { $0.inode == s.inode && $0.birth == s.birth } }
    /// A private folder is somewhere below this one, so the folder must not move as a whole.
    public func holds(_ path: String) -> Bool {
        if isEmpty { return false }; let l = all, tops = [path, realPath(path)].compactMap { $0 }.map(Self.key)
        return l.contains { Self.under($0.path, tops) && !tops.contains(Self.key($0.path)) }
    }
    /// Git reads the whole repository around a folder, whatever folder it is asked about.
    func bars(git dir: String) -> Bool {
        if isEmpty { return false }; if coversReally(dir) || holds(dir) { return true }
        var d = realPath(dir) ?? dir
        while d.count > 1 { if let s = Self.look(join(d, ".git")) { if s.isFile, let t = FileManager.default.contents(atPath: join(d, ".git")).map({ String(decoding: $0.prefix(4096), as: UTF8.self) }), t.hasPrefix("gitdir: ") { let g = t.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines); if coversReally(g.hasPrefix("/") ? g : join(d, g)) { return true } }; return holds(d) }; d = dirOf(d) }
        return false
    }

    // MARK: What you paste

    public enum Problem: Error, Equatable { case empty, missing, file, tooBig, own, already(String) }
    /// The folder that was meant, from a path as people paste it: with quotes, a ~, file:// or the backslashes of Terminal.
    public func folder(from raw: String, home: String, support: String) throws -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines); for q in ["\"", "'", "“”", "‘’"] where t.count > 1 && t.first == q.first && t.last == q.last { t = String(t.dropFirst().dropLast()); break }
        if t.isEmpty { throw Problem.empty }; if t.lowercased().hasPrefix("file://"), let u = URL(string: t), u.isFileURL { t = u.path }
        if t == "~" || t.hasPrefix("~/") { t = home + t.dropFirst() }; while t.count > 1, t.hasSuffix("/") { t.removeLast() }
        if realPath(t) == nil, t.contains("\\") { t = Rx(#"\\(.)"#).sub(t, "$1") }
        guard t.hasPrefix("/"), let real = realPath(t) else { throw Problem.missing }; guard Self.look(real)?.isDir == true else { throw Problem.file }
        let k = Self.key(real); if k.count < 2 || Self.under(home, [k]) { throw Problem.tooBig }
        if Self.under(support, [k]) || Self.under(real, [Self.key(join(support, "runs"))]) { throw Problem.own }
        if let o = all.first(where: { Self.under(real, [Self.key($0.path)]) }) { throw Problem.already(o.path) }
        return real
    }

    // MARK: Comparing

    /// Capitals, the two ways to write é, and macOS's second names for the same place make no difference.
    static func key(_ p: String) -> [UInt8] { var s = nameKey(p); for x in ["/system/volumes/data/", "/private/"] where s.hasPrefix(x) { s = String(s.dropFirst(x.count - 1)) }; while s.count > 1, s.hasSuffix("/") { s.removeLast() }; return Array(s.utf8) }
    private static func under(_ path: String, _ tops: [[UInt8]]) -> Bool {
        func test(_ b: UnsafeBufferPointer<UInt8>) -> Bool { tops.contains { t in
            guard b.count >= t.count, b.count == t.count || b[t.count] == 47 || t == [47] else { return false }
            for i in stride(from: t.count - 1, through: 0, by: -1) { let c = b[i]; if (c >= 65 && c <= 90 ? c | 32 : c) != t[i] { return false } }; return true } }
        // Plain letters are compared as they are; making a new text for each file would take most of the time of a walk.
        if let r = path.utf8.withContiguousStorageIfAvailable({ b -> Bool? in if b.contains(where: { $0 > 127 }) { return nil }; if b.count > 8, b[1] | 32 == 112 || b[1] | 32 == 115 { return nil }; return test(b) }), let r { return r }
        return key(path).withUnsafeBufferPointer(test)
    }
    private static func look(_ p: String) -> Stat? { var s = emptyStat(); return lstat(p, &s) == 0 ? Stat(s) : nil }
    /// Where the folder with this number is now. Asks the disk's own index, without opening a folder.
    private static func path(of f: PrivateFolder) -> String? {
        #if canImport(Darwin)
        var up = dirOf(f.path), v = statfs(); while statfs(up, &v) != 0 { if up.count < 2 { return nil }; up = dirOf(up) }
        var b = [CChar](repeating: 0, count: 4096); guard fsgetpath(&b, b.count, &v.f_fsid, f.inode) > 0 else { return nil }
        let p = String(cString: b); guard let s = look(p), s.isDir, s.inode == f.inode, s.birth == f.birth else { return nil }; return p
        #else
        return nil
        #endif
    }
}
private func emptyStat() -> RawStat { RawStat() }
