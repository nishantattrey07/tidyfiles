import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// The one door to the file system for anything that changes it. Tests put hooks here to stop the app at every possible moment.

public func join(_ a: String, _ b: String) -> String { b.isEmpty ? a : a.isEmpty ? b : a.hasSuffix("/") ? a + b : "\(a)/\(b)" }
public func baseOf(_ p: String) -> String { String(p[(p.lastIndex(of: "/").map { p.index(after: $0) } ?? p.startIndex)...]) }
public func dirOf(_ p: String) -> String { guard let i = p.lastIndex(of: "/") else { return "" }; return i == p.startIndex ? "/" : String(p[..<i]) }

public struct DiskError: Error, CustomStringConvertible, Equatable {
    public var code: Int32; public var say: String? = nil
    public init(_ code: Int32, _ say: String? = nil) { self.code = code; self.say = say }
    public var description: String { say ?? plain }
    /// The reason, in words a person can use.
    public var plain: String {
        if let say { return say }
        switch code {
        case EEXIST, ENOTEMPTY: return "A file with the new name is already there"
        case ENOENT: return "The file is no longer there"
        case EPERM: return "macOS did not allow it (the file may be locked)"
        case EACCES: return "You don’t have permission to move it"
        case ENOSPC: return "The disk is full"
        case ENOTSUP, EMLINK, ENOSYS, EINVAL: return "This disk can’t do the safe kind of move"
        case EROFS: return "This disk is read-only"
        default: return String(cString: strerror(code))
        }
    }
    var stopsAll: Bool { [ENOSPC, EROFS, ENOTSUP, ENOSYS].contains(code) }
}
public func plainError(_ e: Error) -> String { (e as? DiskError)?.plain ?? (e as NSError).localizedDescription }

public struct Stat: Equatable, Sendable {
    public var inode: UInt64; public var dev: UInt64; public var size: Int64; public var mtime: Double; public var birth: Double; public var mode: UInt32; public var blocks: Int64; public var flags: UInt32; public var links: UInt64
    public var isFile: Bool { mode & UInt32(S_IFMT) == UInt32(S_IFREG) }
    public var isDir: Bool { mode & UInt32(S_IFMT) == UInt32(S_IFDIR) }
    public var isLink: Bool { mode & UInt32(S_IFMT) == UInt32(S_IFLNK) }
    /// Kept in the cloud, with no bytes on this Mac.
    public var cloudOnly: Bool {
        #if canImport(Darwin)
        return flags & 0x4000_0000 != 0
        #else
        return size > 0 && blocks == 0
        #endif
    }
}

open class Disk: @unchecked Sendable {
    /// The folders this disk never opens. An error, never "nothing is there": a file in a private folder is not a lost file.
    public let walls: PrivateFolders
    public init(walls: PrivateFolders = .shared) { self.walls = walls }
    private func ask(_ paths: String...) throws { if !walls.isEmpty, paths.contains(where: walls.coversReally) { throw PrivateFolders.error } }

    /// Nil when nothing has that name. Never follows a link.
    public func stat(_ path: String) throws -> Stat? {
        if walls.covers(path) { throw PrivateFolders.error }
        #if canImport(Darwin)
        var s = Darwin.stat()
        #else
        var s = Glibc.stat()
        #endif
        if lstat(path, &s) != 0 { if errno == ENOENT || errno == ENOTDIR { return nil }; throw DiskError(errno) }
        return Stat(s)
    }
    public func list(_ dir: String) throws -> [String] {
        try ask(dir); guard let d = opendir(dir) else { throw DiskError(errno) }
        defer { closedir(d) }
        var out: [String] = []
        while let e = readdir(d) {
            let n = withUnsafePointer(to: &e.pointee.d_name) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
            if n != "." && n != ".." { out.append(n) }
        }
        return out.sorted()
    }

    /// Give a file a new name in one step. The system refuses if the name is taken, so nothing is ever overwritten.
    open func renameExclusive(_ from: String, _ to: String) throws {
        try ask(from, to)
        #if canImport(Darwin)
        if renamex_np(from, to, UInt32(RENAME_EXCL)) != 0 { throw DiskError(errno) }
        #else
        if renameNoReplace(AT_FDCWD, from, AT_FDCWD, to, 1) != 0 { throw DiskError(errno) }
        #endif
    }
    /// Only for a change of capitals in the same file's name, where both names are one file.
    open func renameSame(_ from: String, _ to: String) throws { try ask(from, to); if rename(from, to) != 0 { throw DiskError(errno) } }
    open func link(_ from: String, _ to: String) throws {
        try ask(from, to)
        #if canImport(Darwin)
        let r = Darwin.link(from, to)
        #else
        let r = Glibc.link(from, to)
        #endif
        if r != 0 { throw DiskError(errno) }
    }
    /// Drops one of two names of the same file. Callers check that the other name exists first.
    open func dropName(_ path: String) throws { try ask(path); if unlink(path) != 0 { throw DiskError(errno) } }
    open func mkdir(_ path: String) throws {
        try ask(path)
        #if canImport(Darwin)
        let r = Darwin.mkdir(path, 0o755)
        #else
        let r = Glibc.mkdir(path, 0o755)
        #endif
        if r != 0 { throw DiskError(errno) }
    }
    public func mkdirAll(_ path: String) throws {
        if path.isEmpty || path == "/" { return }
        if let s = try stat(path) { if s.isLink || s.isDir { return }; throw DiskError(EEXIST, "“\(baseOf(path))” is a file, not a folder") }
        try mkdirAll(dirOf(path))
        do { try mkdir(path) } catch let e as DiskError where e.code == EEXIST {}
    }
    /// Takes away a folder only when it is empty. Finder's own .DS_Store does not count.
    open func rmdirIfEmpty(_ path: String) {
        guard let inside = try? list(path) else { return }
        if inside == [".DS_Store"] { _ = unlink(join(path, ".DS_Store")) } else if !inside.isEmpty { return }
        _ = rmdir(path)
    }
    /// Adds a line and does not come back before it is on the disk.
    open func append(_ path: String, _ data: Data) throws { try write(path, data, flags: O_WRONLY | O_APPEND) }
    open func writeNew(_ path: String, _ data: Data) throws { try write(path, data, flags: O_WRONLY | O_CREAT | O_EXCL); try flush(path) }
    private func write(_ path: String, _ data: Data, flags: Int32) throws {
        try ask(path); let fd = open(path, flags, 0o600); if fd < 0 { throw DiskError(errno) }
        defer { close(fd) }
        try data.withUnsafeBytes { raw in
            var at = 0
            while at < raw.count { let n = sysWrite(fd, raw.baseAddress! + at, raw.count - at); if n < 0 { if errno == EINTR { continue }; throw DiskError(errno) }; at += n }
        }
        if fsync(fd) != 0 { throw DiskError(errno) }
    }
    /// Asks the drive itself to finish, not only the system.
    func flush(_ path: String) throws {
        #if canImport(Darwin)
        let fd = open(path, O_RDONLY); if fd < 0 { throw DiskError(errno) }; defer { close(fd) }
        if fcntl(fd, F_FULLFSYNC) != 0 { _ = fsync(fd) }
        #endif
    }
    /// Copies to a name that must be free. Keeps the dates.
    open func copyNew(_ from: String, _ to: String) throws {
        try ask(from, to); let a = open(from, O_RDONLY); if a < 0 { throw DiskError(errno) }; defer { close(a) }
        let b = open(to, O_WRONLY | O_CREAT | O_EXCL, 0o644); if b < 0 { throw DiskError(errno) }; defer { close(b) }
        #if canImport(Darwin)
        if fcopyfile(a, b, nil, copyfile_flags_t(COPYFILE_ALL)) == 0 { _ = fsync(b); return }
        lseek(a, 0, SEEK_SET); ftruncate(b, 0); lseek(b, 0, SEEK_SET)
        #endif
        var buf = [UInt8](repeating: 0, count: 1 << 20)
        while true {
            let n = read(a, &buf, buf.count); if n < 0 { throw DiskError(errno) }; if n == 0 { break }
            var at = 0; while at < n { let w = buf.withUnsafeBytes { sysWrite(b, $0.baseAddress! + at, n - at) }; if w < 0 { throw DiskError(errno) }; at += w }
        }
        if fsync(b) != 0 { throw DiskError(errno) }
        if let s = try stat(from) { try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: s.mtime / 1000)], ofItemAtPath: to) }
    }
    public func sameBytes(_ x: String, _ y: String) throws -> Bool {
        try ask(x, y); let a = open(x, O_RDONLY); if a < 0 { throw DiskError(errno) }; defer { close(a) }
        let b = open(y, O_RDONLY); if b < 0 { throw DiskError(errno) }; defer { close(b) }
        var p = [UInt8](repeating: 0, count: 1 << 18), q = p
        func fill(_ fd: Int32, _ buf: inout [UInt8]) throws -> Int { var at = 0; while at < buf.count { let n = buf.withUnsafeMutableBytes { read(fd, $0.baseAddress! + at, $0.count - at) }; if n < 0 { throw DiskError(errno) }; if n == 0 { break }; at += n }; return at }
        while true { let n = try fill(a, &p), m = try fill(b, &q); if n != m { return false }; if n == 0 { return true }; if memcmp(p, q, n) != 0 { return false } }
    }
    public func sameFile(_ a: String, _ b: String) throws -> Bool { guard let x = try stat(a), let y = try stat(b) else { return false }; return x.inode == y.inode && x.dev == y.dev }
    /// Moves to the Trash and says where it went. The app never empties the Trash.
    open func trash(_ path: String) throws -> String {
        try ask(path); if walls.holds(path) { throw PrivateFolders.insideError }
        #if canImport(Darwin)
        var out: NSURL?
        try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: &out)
        return (out as URL?)?.path ?? ""
        #else
        let t = join(NSHomeDirectory(), ".Trash-test"); try mkdirAll(t); var to = join(t, baseOf(path)), n = 1
        while try stat(to) != nil { n += 1; to = join(t, "\(n) \(baseOf(path))") }
        try renameExclusive(path, to); return to
        #endif
    }
    open var trashFolder: String {
        #if canImport(Darwin)
        return join(NSHomeDirectory(), ".Trash")
        #else
        return join(NSHomeDirectory(), ".Trash-test")
        #endif
    }
    /// macOS can keep apps out of the Trash, even from what they put there.
    open var trashReadable: Bool { (try? list(trashFolder)) != nil }
    /// Where a file went, by its number on the disk.
    public func find(inode: UInt64, under root: String, depth: Int = 6, limit: Int = 60000) -> String? {
        var queue = [(root, 0)], seen = 0
        while !queue.isEmpty {
            let (dir, d) = queue.removeFirst()
            for n in (try? list(dir)) ?? [] where !n.hasPrefix(".") {
                seen += 1; if seen > limit { return nil }
                let p = join(dir, n); guard let s = try? stat(p) else { continue }
                if s.inode == inode { return p }
                if s.isDir, d < depth { queue.append((p, d + 1)) }
            }
        }
        return nil
    }
}
#if canImport(Darwin)
typealias RawStat = Darwin.stat
#else
typealias RawStat = Glibc.stat
#endif
extension Stat {
    init(_ s: RawStat) {
        #if canImport(Darwin)
        let m = Double(s.st_mtimespec.tv_sec) * 1000 + Double(s.st_mtimespec.tv_nsec) / 1e6, b = Double(s.st_birthtimespec.tv_sec) * 1000 + Double(s.st_birthtimespec.tv_nsec) / 1e6
        self.init(inode: UInt64(s.st_ino), dev: UInt64(bitPattern: Int64(s.st_dev)), size: Int64(s.st_size), mtime: m, birth: b > 0 ? b : m, mode: UInt32(s.st_mode), blocks: Int64(s.st_blocks), flags: s.st_flags, links: UInt64(s.st_nlink))
        #else
        let m = Double(s.st_mtim.tv_sec) * 1000 + Double(s.st_mtim.tv_nsec) / 1e6
        self.init(inode: UInt64(s.st_ino), dev: UInt64(s.st_dev), size: Int64(s.st_size), mtime: m, birth: m, mode: UInt32(s.st_mode), blocks: Int64(s.st_blocks), flags: 0, links: UInt64(s.st_nlink))
        #endif
    }
}
/// The path without links in it, as Git gives it. Nil when nothing is there.
public func realPath(_ p: String) -> String? { guard let r = realpath(p, nil) else { return nil }; defer { free(r) }; return String(cString: r) }
#if !canImport(Darwin)
@_silgen_name("renameat2") private func renameNoReplace(_ a: Int32, _ from: UnsafePointer<CChar>, _ b: Int32, _ to: UnsafePointer<CChar>, _ flags: UInt32) -> Int32
#endif
@inline(__always) private func sysWrite(_ fd: Int32, _ p: UnsafeRawPointer, _ n: Int) -> Int { write(fd, p, n) }
