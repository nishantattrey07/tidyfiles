import Foundation

// What is in the folder, and what must be left alone.

private let rxBundle = Rx(any: #"\.(app|bundle|framework|plugin|kext|photoslibrary|musiclibrary|tvlibrary|imovielibrary|fcpbundle|logicx|band|pages|numbers|key|rtfd|xcodeproj|xcworkspace|playground|download|sparsebundle|workflow|savedsearch|prefpane|component|vst|vst3|scptd|pkg|mpkg|lproj|sketch|graffle|oo3|dSYM|xcarchive|appex)$"#)
private let PROJECT_MARKS = [".git", ".hg", ".svn", "package.json", "Cargo.toml", "pyproject.toml", "setup.py", "go.mod", "pom.xml", "build.gradle", "Gemfile", "composer.json", "Package.swift", "CMakeLists.txt", "Makefile", "requirements.txt", "deno.json", "pubspec.yaml", "node_modules"]
private let PROJECT_ENDS = [".xcodeproj", ".xcworkspace", ".sln"]
private let rxSecret = Rx(any: #"\.(pem|p12|pfx|ppk|kdbx|ovpn|mobileprovision|provisionprofile|cer|crt|jks|keystore|asc|gpg|1pux|wallet)$"#)
private let rxControl = Rx(#"[\u0000-\u001f]"#)
public func isBundle(_ name: String) -> Bool { rxBundle.test(name) }
public func projectMark(_ names: [String]) -> String? {
    let s = Set(names)
    return PROJECT_MARKS.first { s.contains($0) } ?? PROJECT_ENDS.first { e in names.contains { $0.hasSuffix(e) } }
}
func isPartial(_ n: String) -> Bool { PARTIAL.contains(String(n.split(separator: ".").last ?? "").lowercased()) && n.contains(".") }

/// Folders nobody should sort. A reason, or nil when the folder is fine.
public func badRoot(_ path: String, home: String) -> String? {
    var p = path; while p.count > 1, p.hasSuffix("/") { p.removeLast() }
    let lib = "\(home)/Library", drive = "\(lib)/Mobile Documents/com~apple~CloudDocs"
    if p == "/" || p == home { return "Pick a folder inside your home folder, like Downloads. This one is too big and holds other apps’ files." }
    if p == drive || p.hasPrefix(drive + "/") { return nil } // iCloud Drive: normal files, and the ones that are only in the cloud are left alone
    if p.hasPrefix("\(lib)/Mobile Documents") || p.hasPrefix("\(lib)/CloudStorage") { return "Another app keeps this folder in step with the cloud. TidyFiles leaves it alone, because that app can copy or drop files while they move." }
    if p == lib || p.hasPrefix(lib + "/") && !p.hasPrefix("\(lib)/Application Support/TidyFiles/") { return "macOS and your apps keep their own files in Library. Sorting it would break them." }
    if Rx.systemPlace.test(p), !Rx.tempPlace.test(p) { return "macOS needs this folder as it is." }
    if rxBundle.test(p) { return "This is a package that an app uses, not a normal folder." }
    if p.split(separator: "/").contains(where: { $0 == HOLDING }) { return "This is the Set aside folder. Pick the folder above it." }
    return nil
}
extension Rx {
    static let systemPlace = Rx(#"^/(System|Applications|Library|bin|sbin|usr|etc|var|private|opt|dev|cores)(/|$)"#)
    static let tempPlace = Rx(#"^/(private/)?(var/folders|tmp)"#)
}

public struct LeftAlone: Hashable, Codable, Sendable { public var name: String; public var why: String; public var kind: String }
public struct ScanResult: Sendable { public var refused: String? = nil; public var files: [FileInfo] = []; public var left: [LeftAlone] = []; public var folders: [String] = [] }

/// Fill in what the disk knows. Nil when the file is gone or is not a plain file.
public func withStat(_ f: FileInfo, _ s: Stat) -> FileInfo { var f = f; f.size = s.size; f.mtime = s.mtime; f.birth = s.birth; f.inode = s.inode; return f }

/// List the loose files in `root` and say why everything else is left alone.
public func scan(_ root: String, disk: Disk = Disk(), settle: Double = 5000, now: Double = Date().timeIntervalSince1970 * 1000) throws -> ScanResult {
    let names = try disk.list(root)
    var out = ScanResult()
    if let m = projectMark(names) { out.refused = "This folder is a code project (it has \(m)). Moving its files would break it."; return out }
    func skip(_ n: String, _ why: String, _ kind: String) { out.left.append(LeftAlone(name: n, why: why, kind: kind)) }
    // A finished file beside its own half-download is not finished.
    let halves = Set(names.filter(isPartial).map { nameKey(String($0.prefix(upTo: $0.lastIndex(of: ".")!))) })
    for n in names {
        if n.hasPrefix(".") { if n != ".DS_Store" && n != ".localized" { skip(n, "Hidden file", "hidden") }; continue }
        let p = join(root, n)
        if disk.walls.covers(p) { skip(n, "A private folder: I never open it", "private"); continue }
        let s: Stat
        do { guard let x = try disk.stat(p) else { skip(n, "It went away while I was looking", "other"); continue }; s = x } catch { skip(n, "macOS did not let me look at it", "other"); continue }
        if s.isLink { skip(n, "A link to something else", "link"); continue }
        if disk.walls.isOne(s) { skip(n, "A private folder: I never open it", "private"); continue }
        if s.isDir {
            if isBundle(n) { let l = n.lowercased(); skip(n, l.hasSuffix(".download") ? "Still downloading" : l.hasSuffix(".app") ? "An app" : "A package that an app uses", l.hasSuffix(".app") ? "app" : "bundle"); continue }
            out.folders.append(n)
            let m = projectMark((try? disk.list(p)) ?? [])
            skip(n, m.map { "A code project (it has \($0))" } ?? "A folder: I only sort loose files", m != nil ? "project" : "folder"); continue
        }
        if !s.isFile { skip(n, "Not a normal file", "other"); continue }
        if rxControl.test(n) { skip(n, "The name has hidden characters in it", "other"); continue }
        if isPartial(n) { skip(n, "Still downloading, or a leftover of a download", "partial"); continue }
        if halves.contains(nameKey(n)) { skip(n, "Still downloading", "partial"); continue }
        if rxSecret.test(n) || (extOf(n) == "key" && s.size < 65536) { skip(n, "May be a key or password file", "secret"); continue } // real Keynote files are bigger
        if s.cloudOnly { skip(n, "Only in the cloud, not on this Mac", "cloud"); continue }
        if now - s.mtime < settle, now >= s.mtime { skip(n, "It changed a moment ago, so it may still be saving", "partial"); continue }
        var f = withStat(FileInfo(path: p), s); f.site = disk.site(p) ?? madeBy(f); out.files.append(f)
    }
    return out
}

/// Walk a folder and everything below it, for search and clean-up. Skips projects and packages, and the Set aside folder unless asked.
public func walk(_ root: String, disk: Disk = Disk(), maxDepth: Int = 6, maxFiles: Int = 40000, holding: Bool = false, stop: () -> Bool = { false }) -> [FileInfo] {
    var out: [FileInfo] = [], queue = [("", 0)]
    while !queue.isEmpty, out.count < maxFiles, !stop() {
        let (rel, depth) = queue.removeFirst()
        guard let names = try? disk.list(join(root, rel)) else { continue }
        if !rel.isEmpty, projectMark(names) != nil { continue }
        for n in names where !n.hasPrefix(".") && !rxControl.test(n) {
            let p = join(join(root, rel), n)
            guard let s = try? disk.stat(p), !s.isLink else { continue }
            if s.isDir { if !isBundle(n), holding || n != HOLDING, n != "node_modules", depth < maxDepth { queue.append((join(rel, n), depth + 1)) } }
            else if s.isFile, !rxSecret.test(n), !isPartial(n) { var f = withStat(FileInfo(path: p, folder: rel), s); f.site = disk.site(p) ?? madeBy(f); out.append(f) }
        }
    }
    return out
}
