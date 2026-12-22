import Foundation

// Clean-up suggestions. Nothing here moves a file: it only makes lists to choose from.

public struct CopySet: Identifiable, Hashable, Sendable { public var keep: FileInfo; public var extra: [FileInfo]; public var id: String { keep.path }; public var wasted: Int64 { extra.reduce(0) { $0 + $1.size } } }

let rxCopyName = Rx(any: #"\(\d+\)|\bcopy\b| \d$|\bkopie\b|\bcopia\b|のコピー"#)
/// Keep the copy with the best name and the best place: filed beats loose, no "(1)" beats "(1)", older beats newer.
private func keepFirst(_ set: [FileInfo]) -> CopySet {
    func rank(_ f: FileInfo) -> Double { (rxCopyName.test(stemOf(f.name)) ? 0 : 4) + (f.folder.isEmpty ? 0 : 2) + (isUnclear(f.name) ? 0 : 1) + (1 - min(1, f.birth / 4e12)) }
    let s = set.sorted { let a = rank($0), b = rank($1); return a != b ? a > b : $0.path < $1.path }
    return CopySet(keep: s[0], extra: Array(s.dropFirst()))
}
/// Exact copies: same size first, then every byte is compared.
public func copies(_ files: [FileInfo], disk: Disk = Disk(), stop: () -> Bool = { false }) -> [CopySet] {
    var out: [CopySet] = []
    for (_, g) in Dictionary(grouping: files.filter { $0.size > 0 && !disk.walls.covers($0.path) }, by: \.size) where g.count > 1 {
        var sets: [[FileInfo]] = []
        // The start of each file splits the group first, so that only likely copies are compared byte by byte.
        for (_, h) in Dictionary(grouping: g, by: { headOf($0.path) }) where h.count > 1 {
            for f in h.sorted(by: { $0.path < $1.path }) {
                if stop() { return out }
                if let k = sets.firstIndex(where: { $0[0].size == f.size && $0[0].inode != f.inode && (try? disk.sameBytes($0[0].path, f.path)) == true }) { sets[k].append(f) } else { sets.append([f]) }
            }
        }
        out += sets.filter { $0.count > 1 }.map(keepFirst)
    }
    return out.sorted { $0.wasted != $1.wasted ? $0.wasted > $1.wasted : $0.id < $1.id }
}
private func headOf(_ p: String) -> Data { guard let h = FileHandle(forReadingAtPath: p) else { return Data(p.utf8) }; defer { try? h.close() }; return (try? h.read(upToCount: 4096)) ?? Data() }

public func distance(_ a: UInt64, _ b: UInt64) -> Int { (a ^ b).nonzeroBitCount }
/// Look-alike pictures. Suggests keeping the sharpest.
public func lookAlikes(_ pics: [Card]) -> [CopySet] {
    let left = pics.filter { ($0.look?.mark ?? 0) != 0 }; var used = Set<String>(), out: [CopySet] = []
    for a in left where !used.contains(a.path) {
        let la = a.look!, ra = Double(la.w) / Double(max(1, la.h))
        let g = left.filter { b in b.path != a.path && !used.contains(b.path) && distance(la.mark, b.look!.mark) <= 5 && abs(ra - Double(b.look!.w) / Double(max(1, b.look!.h))) < 0.02 }
        if g.isEmpty { continue }
        let all = ([a] + g).sorted { x, y in let p = x.look!, q = y.look!; return p.pixels != q.pixels ? p.pixels > q.pixels : p.sharp != q.sharp ? p.sharp > q.sharp : x.size > y.size }
        all.forEach { used.insert($0.path) }
        out.append(CopySet(keep: all[0].info, extra: all.dropFirst().map(\.info)))
    }
    return out
}

/// 64 bits that stay the same when a picture is resized or saved again, and a number for how sharp it is.
/// `gray` is a 9 by 8 grid of brightness for the mark; `detail` is a larger square one for the sharpness.
public func pictureMark(gray g: [UInt8]) -> UInt64 {
    guard g.count >= 72 else { return 0 }; var m: UInt64 = 0
    for y in 0..<8 { for x in 0..<8 { m = m << 1 | (g[y * 9 + x] > g[y * 9 + x + 1] ? 1 : 0) } }
    return m
}
public func sharpness(gray g: [UInt8], side n: Int) -> Double {
    guard n > 2, g.count >= n * n else { return 0 }; var sum = 0.0, sq = 0.0, c = 0.0
    for y in 1..<(n - 1) { for x in 1..<(n - 1) { let i = y * n + x, v = Double(4 * Int(g[i]) - Int(g[i - 1]) - Int(g[i + 1]) - Int(g[i - n]) - Int(g[i + n])); sum += v; sq += v * v; c += 1 } }
    return sq / c - (sum / c) * (sum / c)
}

private let rxCamel = Rx(#"([a-z])([A-Z])"#), rxNoise = Rx(#"^(v?\d+|mac|macos|osx|arm64|x64|x86|64|universal|installer|setup|darwin|aarch64|intel|apple|silicon|latest|stable|release|final|beta|dmg)$"#)
/// Installers for apps that are already in Applications.
public func usedInstallers(_ files: [FileInfo], apps: [String]) -> [(file: FileInfo, app: String)] {
    func key(_ s: String) -> String { words(s).joined() }
    let names = apps.map { a -> (String, String) in let n = a.hasSuffix(".app") ? String(a.dropLast(4)) : a; return (n, key(n)) }.filter { $0.1.count > 2 }
    return files.filter { ["dmg", "pkg", "xip"].contains($0.ext) }.compactMap { f in
        let k = words(rxCamel.sub(stemOf(f.name), "$1 $2").replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")).filter { !rxNoise.test($0) }.joined()
        guard !k.isEmpty, let a = names.first(where: { $0.1 == k || (k.count > 3 && ($0.1.hasPrefix(k) || k.hasPrefix($0.1))) }) else { return nil }
        return (f, a.0)
    }
}

public struct CleanItem: Identifiable, Hashable, Sendable { public var file: FileInfo; public var reason: String; public var keep: String? = nil; public var id: String { file.path } 
    public init(file: FileInfo, reason: String, keep: String? = nil) { self.file = file; self.reason = reason; self.keep = keep }
}
public struct CleanGroup: Identifiable, Hashable, Sendable { public var id: String; public var items: [CleanItem]; public var bytes: Int64 { items.reduce(0) { $0 + $1.file.size } } }
public struct CleanOptions: Sendable { public var screenshotDays = 60.0; public var oldDays = 180.0; public var bigMB = 200.0; public var ignore: Set<String> = []; public init() {} }

/// Every list on the Clean up page. A file appears once, under its strongest reason. `opened` is when a file was last opened, in ms.
public func cleanUp(_ cards: [Card], apps: [String], copies sets: [CopySet], opened: (FileInfo) -> Double? = { _ in nil }, options o: CleanOptions = .init(), now: Double = Date().timeIntervalSince1970 * 1000) -> [CleanGroup] {
    let day = 86_400_000.0; var used = o.ignore, out: [CleanGroup] = []
    func add(_ id: String, _ l: [CleanItem]) { let x = l.filter { used.insert($0.file.path).inserted }; if !x.isEmpty { out.append(CleanGroup(id: id, items: x)) } }
    let files = cards.map(\.info)
    func last(_ f: FileInfo) -> Double { max(opened(f) ?? 0, f.mtime, f.birth) }
    func ago(_ ms: Double) -> String { let d = Int((now - ms) / day); return d >= 700 ? "\(d / 365) years" : d >= 60 ? "\(d / 30) months" : d == 1 ? "1 day" : "\(d) days" }
    func place(_ f: FileInfo) -> String { f.folder.isEmpty ? "" : " · in \(f.folder)" }
    add("installers", usedInstallers(files, apps: apps).map { CleanItem(file: $0.file, reason: "\($0.app) is already installed · \(sizeText($0.file.size))\(place($0.file))") })
    add("copies", sets.flatMap { s in s.extra.map { CleanItem(file: $0, reason: "The same file as \(s.keep.name)\(s.keep.folder.isEmpty ? "" : " in \(s.keep.folder)") · \(sizeText($0.size))", keep: s.keep.path) } })
    add("alike", lookAlikes(cards.filter { $0.group == "image" && $0.kind == "photo" }).flatMap { s in s.extra.map { CleanItem(file: $0, reason: "Nearly the same as \(s.keep.name), which is sharper or larger · \(sizeText($0.size))", keep: s.keep.path) } })
    add("screenshots", cards.filter { $0.kind == "screenshot" && now - last($0.info) > o.screenshotDays * day }.map { CleanItem(file: $0.info, reason: "Taken \(ago($0.birth)) ago and not opened since · \(sizeText($0.size))") })
    add("large", files.filter { Double($0.size) > o.bigMB * 1e6 }.sorted { $0.size > $1.size }.map { CleanItem(file: $0, reason: "Takes up \(sizeText($0.size))\(place($0))") })
    let keepAlways = Set(["identity", "contract", "certificate", "tax", "insurance", "medical", "payslip", "statement", "photo", "resume"])
    add("old", cards.filter { !keepAlways.contains($0.kind) && now - last($0.info) > o.oldDays * day }.sorted { $0.size > $1.size }.prefix(60).map { CleanItem(file: $0.info, reason: "Not opened for \(ago(last($0.info))) · \(sizeText($0.size))\(place($0.info))") })
    return out
}
