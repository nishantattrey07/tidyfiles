import CoreGraphics
import Foundation
import ImageIO
import Vision

// Pictures that look almost the same: kept together on the Sort page and shown on the Clean up page. They are never called copies, and nothing here moves a file.
// How the limits were measured is in docs/testing/similar-pictures.md. One sign alone is never enough: two payments have the same layout, and two QR codes look the same to a machine.

/// How a picture looks to Apple's picture comparison, and its colours in a small grid.
public struct PicturePrint: Hashable, Sendable {
    public var seen: [Float], fine: [Float]
    /// The picture in grey, 48 by 48, to compare it place by place.
    var grey: [UInt8]
    /// How much there is of each light and of each colour, without where it is: it stays the same in another shape.
    var light: [Float], tones: [Float]
    public init(seen: [Float], fine: [Float], grey: [UInt8] = []) {
        self.seen = seen; self.fine = fine; self.grey = grey; let n = fine.count / 3, size = max(1e-6, (fine.reduce(0) { $0 + $1 * $1 } / Float(max(1, fine.count))).squareRoot())
        func mix(_ f: (Int) -> Float) -> [Float] { let v = (0..<n).map(f).sorted(); return stride(from: 4, to: n, by: 9).map { v[$0] / size } }
        light = (0..<3).flatMap { k in mix { fine[$0 * 3 + k] } }; tones = (0..<2).flatMap { k in mix { fine[$0 * 3 + k] - fine[$0 * 3 + k + 1] } }
    }
    /// 0 is the same, above 1 has nothing in common.
    func away(_ o: PicturePrint) -> Float { guard seen.count == o.seen.count, !seen.isEmpty else { return .infinity }; return zip(seen, o.seen).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }.squareRoot() }
    /// About as much of each light and colour in both.
    func sameMix(_ o: PicturePrint) -> Bool {
        func off(_ a: [Float], _ b: [Float]) -> Float { a.count == b.count && !a.isEmpty ? zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Float(a.count) : a.count == b.count ? 0 : .infinity }
        return off(tones, o.tones) <= 0.05 && off(light, o.light) <= 0.2
    }
    /// How much the place that differs most is off, after an even change of light. A number that was not read, or a word that one of them lacks, shows here.
    func worstPlace(_ o: PicturePrint) -> Float {
        guard grey.count == 2304, o.grey.count == 2304 else { return 0 }
        func flat(_ g: [UInt8]) -> [Float] { let v = g.map(Float.init), m = v.reduce(0, +) / 2304; return v.map { $0 - m } }
        let x = flat(grey), y = flat(o.grey), xx = max(1, x.reduce(0) { $0 + $1 * $1 }), yy = max(1, y.reduce(0) { $0 + $1 * $1 }), xy = zip(x, y).reduce(0) { $0 + $1.0 * $1.1 }, dx = (xx / 2304).squareRoot(), dy = (yy / 2304).squareRoot(); var worst: Float = 0
        for r in stride(from: 0, to: 48, by: 4) { for c in stride(from: 0, to: 48, by: 4) { var s: Float = 0
            for i in r..<(r + 4) { for j in c..<(c + 4) { let k = i * 48 + j, e = min(abs(x[k] * xy / xx - y[k]) / dy, abs(y[k] * xy / yy - x[k]) / dx); s += e * e } }; worst = max(worst, s / 16) } }
        return worst.squareRoot()
    }
    /// 1 when the colours are spread in the same way.
    func colours(_ o: PicturePrint) -> Float { guard fine.count == o.fine.count else { return 0 }; return zip(fine, o.fine).reduce(0) { $0 + $1.0 * $1.1 } }
}
/// Prints that were made already. Many small jobs may ask at the same time.
public final class PrintShelf: @unchecked Sendable {
    private var kept: [String: (size: Int64, mtime: Double, print: PicturePrint?)] = [:]; private let lock = NSLock()
    public init() {}
    public func print(_ c: Card, disk: Disk = Disk()) -> PicturePrint? {
        if let k = lock.withLock({ kept[c.path] }), k.size == c.size, k.mtime == c.mtime { return disk.walls.covers(c.path) ? nil : k.print }
        let p = picturePrint(c.path, disk: disk); lock.withLock { if kept.count > 1500 { kept = [:] }; kept[c.path] = (c.size, c.mtime, p) }; return p
    }
    public func forget() { lock.withLock { kept = [:] } }
}
/// Reads a small version of the picture. Nil for a private or damaged file.
public func picturePrint(_ path: String, disk: Disk = Disk()) -> PicturePrint? {
    guard !disk.walls.covers(path) else { return nil }
    return autoreleasepool {
        guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil), let img = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 512, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let q = VNGenerateImageFeaturePrintRequest(); q.revision = VNGenerateImageFeaturePrintRequestRevision2; q.imageCropAndScaleOption = .scaleFill // the limits hold for this version only
        guard (try? VNImageRequestHandler(cgImage: img).perform([q])) != nil, let o = q.results?.first, o.elementType == .float else { return nil }
        let seen = o.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }, n = 24; var d = [UInt8](repeating: 0, count: n * n * 4)
        guard d.withUnsafeMutableBytes({ p -> Bool in guard let c = CGContext(data: p.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }; c.interpolationQuality = .high; c.draw(img, in: CGRect(x: 0, y: 0, width: n, height: n)); return true }) else { return nil }
        var g = [UInt8](repeating: 0, count: 2304); g.withUnsafeMutableBytes { p in let c = CGContext(data: p.baseAddress, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 48, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue); c?.interpolationQuality = .high; c?.draw(img, in: CGRect(x: 0, y: 0, width: 48, height: 48)) }
        var v: [Float] = []; for i in 0..<(n * n) { for k in 0..<3 { v.append(Float(d[i * 4 + k])) } }
        let mean = v.reduce(0, +) / Float(v.count); v = v.map { $0 - mean }; let size = max(1e-6, v.reduce(0) { $0 + $1 * $1 }.squareRoot()); return PicturePrint(seen: seen, fine: v.map { $0 / size }, grey: g)
    }
}

/// A picture with what is needed to compare it.
private struct Seen {
    var card: Card, look: Look, words: Set<String>, numbers: Set<String>
    /// A round icon is read as a 0 or an O on a line of its own. It is left out of the words.
    var signs = false, zero = false
    init?(_ c: Card) {
        guard c.group == "image", let l = c.look, l.mark != 0 else { return nil }; card = c; look = l
        var sign = false, nought = false
        let lines = fold(String(c.text.prefix(6000))).split(separator: "\n").filter { l in let k = l.filter { $0.isLetter || $0.isNumber }; guard k == "0" || k == "o" else { return true }; sign = true; if k == "0" { nought = true }; return false }
        let w = lines.joined(separator: "\n").split { !$0.isLetter && !$0.isNumber }.map(String.init)
        numbers = Set(w.filter { $0.contains(where: \.isNumber) }); words = Set(w.filter { !$0.contains(where: \.isNumber) }); signs = sign; zero = nought
    }
    var speaks: Bool { words.filter { $0.count > 1 }.count + numbers.count >= 5 }
    var shape: Double { Double(look.w) / Double(max(1, look.h)) }
}
/// The larger and sharper picture first. The path decides last, so the order is the same every time.
private func better(_ a: Card, _ b: Card) -> Bool {
    guard let p = a.look, let q = b.look else { return a.path < b.path }
    return p.pixels != q.pixels ? p.pixels > q.pixels : p.sharp != q.sharp ? p.sharp > q.sharp : a.size != b.size ? a.size > b.size : a.path < b.path
}
/// At most `most` letters are different.
private func nearWord(_ a: String, _ b: String, _ most: Int) -> Bool {
    let a = Array(a), b = Array(b); guard abs(a.count - b.count) <= most else { return false }; var row = Array(0...b.count)
    for i in a.indices { var last = row[0]; row[0] = i + 1; for j in b.indices { let was = row[j + 1]; row[j + 1] = min(was + 1, row[j] + 1, last + (a[i] == b[j] ? 0 : 1)); last = was } }
    return row[b.count] <= most
}
/// The same words, apart from words that only one picture has room for. One name in the place of another is a different picture.
/// The same picture in another shape has other sizes of letters, so small words are read a little differently there. In one shape, a word that differs by one letter may be another name.
func sameWords(_ a: Set<String>, _ b: Set<String>, sameShape: Bool) -> Bool {
    let both = a.intersection(b).count, all = a.union(b).count; guard all > 0, Double(both) / Double(all) >= 0.7 else { return false }
    var x = a.subtracting(b).sorted(), y = b.subtracting(a).sorted()
    if !sameShape { x.removeAll { $0.count < 3 }; y.removeAll { $0.count < 3 }; x.removeAll { w in if let k = y.firstIndex(where: { nearWord(w, $0, max(w.count, $0.count) > 4 ? 2 : 1) }) { y.remove(at: k); return true }; return false } }
    return x.isEmpty || y.isEmpty
}
/// Sets of pictures that look almost the same, as paths. In a set, every picture is like every other one. `print` is asked only for pictures that may have a partner.
/// With `anyShape`, one design saved in two shapes counts too. That made mistakes in the measurements, so it is good enough for sharing a folder and not for the Clean up page.
public func alikeSets(_ cards: [Card], anyShape: Bool = false, stop: () -> Bool = { false }, print: (Card) -> PicturePrint?) -> [[String]] {
    let l = cards.compactMap(Seen.init).sorted { $0.card.path < $1.card.path }; var made: [String: PicturePrint?] = [:], out: [[String]] = []
    func look(_ s: Seen) -> PicturePrint? { if let p = made[s.card.path] { return p }; let p = print(s.card); made[s.card.path] = p; return p }
    func alike(_ a: Seen, _ b: Seen) -> Bool {
        let same = abs(a.shape - b.shape) < 0.02; if !same, !anyShape { return false }; if a.speaks ? !sameWords(a.words, b.words, sameShape: same) : !same { return false }
        if same, distance(a.look.mark, b.look.mark) > 8 { return false }
        if !same, a.zero && !b.signs || b.zero && !a.signs { return false } // the 0 may be a number that was not read in the other one
        guard let p = look(a), let q = look(b) else { return false }
        return same ? p.away(q) <= (a.speaks ? 0.5 : 0.35) && p.colours(q) >= 0.98 && (!a.speaks || p.worstPlace(q) <= 1.5) : p.away(q) <= 0.8 && p.colours(q) >= 0.65 && p.sameMix(q)
    }
    // Other numbers are another payment, another date or another ticket. So only pictures with the same numbers are compared.
    struct Key: Hashable { var speaks: Bool, numbers: Set<String> }
    for (_, g) in Dictionary(grouping: l, by: { Key(speaks: $0.speaks, numbers: $0.numbers) }) where g.count > 1 {
        var used = Set<Int>()
        for i in g.indices where !used.contains(i) {
            if stop() { return [] }; var set = [i]
            for j in g.indices where j > i && !used.contains(j) && set.allSatisfy({ alike(g[$0], g[j]) }) { set.append(j) }
            if set.count > 1 { used.formUnion(set); out.append(set.map { g[$0].card.path }) }
        }
    }
    return out.sorted { $0[0] < $1[0] }
}

/// An ordinary picture. An ID, a payment or another paper never follows a picture that looks like it.
func plainPicture(_ kind: String, _ alt: String?, _ c: Card) -> Bool {
    guard c.group == "image", kind == "photo" || kind == "screenshot", alt == nil || alt == "photo" || alt == "screenshot" else { return false }
    let m = moneySigns(c.text); return !(m.sum && m.paid) && m.names == nil && !idSigns(c.text, card: c.look?.card ?? false).words
}
/// Sets for the Clean up page, with the largest and sharpest picture as the one to keep.
public func lookAlikes(_ cards: [Card], _ sets: [[String]]) -> [CopySet] {
    let by = Dictionary(cards.filter { plainPicture($0.kind, nil, $0) }.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
    return sets.compactMap { s in let l = s.compactMap { by[$0] }.sorted(by: better); return l.count > 1 ? CopySet(keep: l[0].info, extra: l.dropFirst().map(\.info)) : nil }
}
/// Gives pictures that look almost the same one folder: the one of your rule or your own choice, or else the one that most of them have. Only the folder changes. A file that waits still waits.
func keepTogether(_ items: inout [TrayItem], _ sets: [[String]], _ ctx: Context) {
    guard !sets.isEmpty else { return }; let at = Dictionary(items.indices.map { (items[$0].id, $0) }, uniquingKeysWith: { a, _ in a }), ruled = Set(ctx.rules.filter { $0.then.folder != nil }.map(\.id))
    for s in sets {
        let l = s.compactMap { at[$0] }.filter { items[$0].copyOf == nil && (items[$0].byHand || plainPicture(items[$0].plan.kind, items[$0].plan.alt, items[$0].card)) }.sorted { better(items[$0].card, items[$1].card) }; guard l.count > 1 else { continue }
        let fixed = l.filter { items[$0].byHand || items[$0].plan.rule.map(ruled.contains) == true }, ready = l.filter { items[$0].plan.sure || items[$0].byHand }
        let votes = Set(fixed.map { items[$0].folder }).count == 1 ? fixed : ready.isEmpty ? l : ready, n = Dictionary(grouping: votes) { items[$0].folder }.mapValues(\.count), most = n.values.max() ?? 0
        guard let lead = votes.first(where: { n[items[$0].folder] == most }) else { continue }; let to = items[lead].folder, name = items[lead].card.name
        for i in l where !fixed.contains(i) && items[i].folder != to { items[i].folder = to; items[i].near = name; items[i].plan.why.append("It looks almost the same as \(name), so they stay together") }
    }
}
