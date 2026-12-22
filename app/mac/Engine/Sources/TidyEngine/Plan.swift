import Foundation

// From suggestions to an exact list of moves, with no two files landing on the same name.

/// macOS disks treat "A.pdf" and "a.pdf" as one name, and both ways of writing é as one.
public func nameKey(_ s: String) -> String { s.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping }

/// A folder path inside the root, cleaned. "" means "stay here".
public func cleanFolder(_ raw: String) -> String {
    raw.split(separator: "/").map { cleanStem(String($0), max: 60) }.filter { !$0.isEmpty && $0 != "." && $0 != ".." }.prefix(5).joined(separator: "/")
}
/// Use the folder that is already there ("finance") rather than making "Finance" beside it.
public func matchFolder(_ folder: String, _ existing: [String]) -> String {
    let parts = folder.split(separator: "/").map(String.init)
    guard let f = parts.first, let top = existing.first(where: { nameKey($0) == nameKey(f) }) else { return folder }
    return ([top] + parts.dropFirst()).joined(separator: "/")
}

public struct Settled: Hashable, Sendable { public var name: String; public var bumped: Bool; public var still: Bool }
public struct NameWish { public var file: String; public var folder: String; public var stem: String; public init(file: String, folder: String, stem: String) { self.file = file; self.folder = folder; self.stem = stem } }

/// Give every item its final name. `taken` maps a folder to the names already in it.
/// When two items want one name, a file that is not called a copy ("scan (1)", "scan copy") gets it first. The answer keeps the order of `items`.
public func settleNames(_ items: [NameWish], taken: [String: [String]]) -> [Settled] {
    var used: [String: Set<String>] = [:]
    for (f, l) in taken { used[nameKey(f), default: []].formUnion(l.map(nameKey)) }
    var out = [Settled?](repeating: nil, count: items.count)
    let marked = items.map { rxCopyName.test(stemOf($0.file)) }
    for i in items.indices.filter({ !marked[$0] }) + items.indices.filter({ marked[$0] }) {
        let it = items[i]
        let ext = String(it.file.dropFirst(stemOf(it.file).count)) // keeps ".PDF" as it was
        let here = it.folder.isEmpty && nameKey(it.stem + ext) == nameKey(it.file)
        var n = 1, name = it.stem + ext
        while !here, used[nameKey(it.folder)]?.contains(nameKey(name)) == true {
            n += 1; var stem = it.stem
            while "\(stem) \(n)\(ext)".utf8.count > 255 { stem.removeLast() }
            name = "\(stem.trimmingCharacters(in: .whitespaces)) \(n)\(ext)"
        }
        used[nameKey(it.folder), default: []].insert(nameKey(name))
        out[i] = Settled(name: name, bumped: n > 1, still: here && name == it.file)
    }
    return out.compactMap { $0 }
}
