import Foundation

// Typed commands: "move screenshots older than 2 months to Set aside", "put receipts from Swiggy in Food".
// A command only makes a list. The list is shown first, and nothing happens before a yes.

public enum Command: Hashable, Sendable {
    case move(to: String), trash, rename
    public var verb: String { switch self { case .move(let f): f == HOLDING ? "Set aside" : "Move to \(f)"; case .trash: "Move to the Trash"; case .rename: "Give clear names to" } }
}
public struct Order: Hashable, Sendable { public var command: Command; public var what: String; public var cards: [Card] }

private let rxMoveTo = Rx(any: #"^(?:please\s+)?(?:move|put|send|file|sort)\s+(.+?)\s+(?:to|in|into)\s+(?!(?:the|its|their)\s+(?:(?:file\s?)?(?:names?|titles?)|text|contents?)\s+\S|(?:file\s?)?(?:names?|titles?)\s+(?:to|in|into)\s)(?:the\s+|my\s+)?(.+?)(?:\s+folder)?$"#), rxAside = Rx(any: #"^(?:please\s+)?(?:set aside|put away|archive|clear(?: out)?|clean up)\s+(.+)$"#), rxTrashIt = Rx(any: #"^(?:please\s+)?(?:trash|bin|delete|remove|throw away)\s+(.+)$"#), rxRename = Rx(any: #"^(?:please\s+)?(?:rename|name|give (?:clear|better|new) names? to)\s+(.+)$"#)
private let rxOlder = Rx(any: #"\s*\b(?:that are |which are )?(?:older than|not opened (?:for|in)|from more than|over)\s+(\d+|an?|one|two|three|six)\s+(day|week|month|year)s?(?:\s+(?:old|ago))?\b"#), rxBigger = Rx(any: #"\s*\b(?:larger|bigger|over|above|more) than (\d+(?:\.\d+)?)\s*(kb|mb|gb)\b|\s*\bover (\d+(?:\.\d+)?)\s*(kb|mb|gb)\b"#), rxIn = Rx(any: #"\s+in\s+(?:the\s+)?(.+?)(?:\s+folder)?$"#)

public func parseOrder(_ sentence: String, _ cards: [Card], now: Date = Date()) -> Order? {
    let s = Rx(#"[.!]$"#).sub(squash(sentence), "")
    var command: Command, what: String
    if let m = rxTrashIt.first(s) { command = .trash; what = m[1] } else if let m = rxRename.first(s) { command = .rename; what = m[1] } else if let m = rxAside.first(s) { command = .move(to: HOLDING); what = m[1] }
    else if let m = rxMoveTo.first(s) {
        let f = m[2]; what = m[1]
        if ["trash", "bin"].contains(f.lowercased()) { command = .trash } else {
            let c = cleanFolder(f); if c.isEmpty || f.contains("..") { return nil }
            command = .move(to: f.lowercased() == "set aside" ? HOLDING : FOLDERS.first { $0.lowercased() == c.lowercased() } ?? c)
        }
    } else { return nil }
    var before: Double?, bigger: Double?, folder: String?, rest = what
    if let m = rxOlder.first(rest) {
        let small: [String: Double] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "six": 6], span: [String: Double] = ["day": 1, "week": 7, "month": 30.4, "year": 365]
        let n = Double(m[1]) ?? small[m[1].lowercased()] ?? 1, d = span[m[2].lowercased()]!
        before = now.timeIntervalSince1970 * 1000 - n * d * 86_400_000; rest = rest.replacingOccurrences(of: m[0], with: " ")
    }
    if let m = rxBigger.first(rest) { let n = Double(m.has(1) ? m[1] : m[3]) ?? 0; let unit: [String: Double] = ["kb": 1e3, "mb": 1e6, "gb": 1e9]; bigger = n * (unit[(m.has(2) ? m[2] : m[4]).lowercased()] ?? 1e6); rest = rest.replacingOccurrences(of: m[0], with: " ") }
    if let m = rxIn.first(rest), let f = Set(cards.map(\.folder)).first(where: { nameKey($0) == nameKey(m[1]) }) { folder = f; rest = rest.replacingOccurrences(of: m[0], with: " ") }
    let q = readQuery(rest, now: now), dates = q.from != nil ? q : nil
    let subject = dates != nil ? q.clean : rest, w: Rule.When
    do { w = try readSubject(subject) } catch { return nil } // a part that is not understood must not be left out of a command
    if w.isEmpty, before == nil, bigger == nil, folder == nil, dates == nil { return nil }
    let hits = cards.filter { c in
        if !w.isEmpty, !matches(w, kind: c.kind, ext: c.ext, name: c.name, text: c.text, sender: c.sender ?? "", site: c.site, locked: c.locked) { return false }
        if let b = before, max(c.mtime, c.birth) > b { return false }
        if let b = bigger, Double(c.size) < b { return false }
        if let f = folder, c.folder != f { return false }
        if let d = dates, c.day < d.from! || c.day > d.to! { return false }
        if case .move(let f) = command, nameKey(c.folder) == nameKey(f) { return false }
        return c.folder.split(separator: "/").first.map(String.init) != HOLDING || command == .trash
    }
    return Order(command: command, what: squash(what), cards: hits)
}

// MARK: Photos from a camera card

public struct CameraPlan: Sendable { public var volume: String; public var steps: [Step]; public var already: Int; public var bytes: Int64 }
private let CAMERA_EXT = Set("jpg jpeg heic heif png tif tiff dng cr2 cr3 nef arw raf rw2 orf mov mp4 m4v avi".split(separator: " ").map(String.init))
/// What a camera card holds that is not on this Mac yet. The card itself is only read.
public func cameraPlan(volume: String, to root: String, folder: String = "Photos/From camera", disk: Disk = Disk()) -> CameraPlan? {
    guard let dcim = (try? disk.list(volume))?.first(where: { $0.uppercased() == "DCIM" }) else { return nil }
    let there = walk(join(root, folder), disk: disk, maxDepth: 2); var have: [String: Int] = [:] // two shots can share a second and a size, so count them
    for f in there { have["\(f.size)-\(Int(f.mtime / 1000))", default: 0] += 1 }
    var used: [String: Set<String>] = [:]; for f in there { used[f.folder, default: []].insert(nameKey(f.name)) }
    var steps: [Step] = [], already = 0, bytes: Int64 = 0
    for f in walk(join(volume, dcim), disk: disk, maxDepth: 4) where CAMERA_EXT.contains(f.ext) {
        let key = "\(f.size)-\(Int(f.mtime / 1000))"; if let n = have[key], n > 0 { have[key] = n - 1; already += 1; continue }
        let day = isoLocal(ms: f.mtime); var name = f.name, k = 2
        while !used[day, default: []].insert(nameKey(name)).inserted { name = "\(stemOf(f.name)) \(k).\(f.name.dropFirst(stemOf(f.name).count + 1))"; k += 1 }
        steps.append(Step(.copy, from: f.path, to: join(join(join(root, folder), day), name), size: f.size, mtime: f.mtime, inode: 0, note: Note(kind: "photo", folder: "\(folder)/\(day)"))); bytes += f.size
    }
    return CameraPlan(volume: volume, steps: steps, already: already, bytes: bytes)
}
