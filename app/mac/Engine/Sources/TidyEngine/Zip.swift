import Foundation

// Office files and e-books are zip files. Reading them needs only this: no outside library.

public struct ZipReader {
    public struct Entry { public let name: String; let method: Int, packed: Int, size: Int, at: Int }
    let data: [UInt8]
    public private(set) var entries: [Entry] = []
    public init?(_ d: Data) {
        data = [UInt8](d); let n = data.count; guard n > 22 else { return nil }
        var e = n - 22; while e >= 0, !(data[e] == 0x50 && data[e + 1] == 0x4B && data[e + 2] == 5 && data[e + 3] == 6) { e -= 1; if n - e > 66000 { return nil } }
        guard e >= 0 else { return nil }
        let count = u16(e + 10); var p = u32(e + 16)
        for _ in 0..<count {
            guard p + 46 <= n, u32(p) == 0x02014b50 else { break }
            let nl = u16(p + 28), xl = u16(p + 30), cl = u16(p + 32); guard p + 46 + nl <= n else { break }
            entries.append(Entry(name: String(decoding: data[(p + 46)..<(p + 46 + nl)], as: UTF8.self), method: u16(p + 10), packed: u32(p + 20), size: u32(p + 24), at: u32(p + 42)))
            p += 46 + nl + xl + cl
        }
    }
    private func u16(_ i: Int) -> Int { i + 1 < data.count ? Int(data[i]) | Int(data[i + 1]) << 8 : 0 }
    private func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
    /// The contents of one entry, up to `limit` bytes, so a trick file cannot fill the memory.
    public func read(_ name: String, limit: Int = 24_000_000) -> [UInt8]? { entries.first { $0.name == name }.flatMap { read($0, limit: limit) } }
    public func read(_ e: Entry, limit: Int = 24_000_000) -> [UInt8]? {
        guard u32(e.at) == 0x04034b50 else { return nil }
        let a = e.at + 30 + u16(e.at + 26) + u16(e.at + 28), b = a + e.packed; guard a <= b, b <= data.count else { return nil }
        if e.method == 0 { return Array(data[a..<min(b, a + limit)]) }
        return e.method == 8 ? inflate(data, a, b, limit: limit) : nil
    }
    public func text(_ name: String) -> String? { read(name).map { String(decoding: $0, as: UTF8.self) } }
}

/// Unpacks deflate data (RFC 1951).
func inflate(_ d: [UInt8], _ start: Int, _ end: Int, limit: Int) -> [UInt8]? {
    var pos = start, bit = 0, buf = 0, out: [UInt8] = []; out.reserveCapacity(min(limit, (end - start) * 4))
    func need(_ n: Int) -> Bool { while bit < n { guard pos < end else { return false }; buf |= Int(d[pos]) << bit; pos += 1; bit += 8 }; return true }
    func bits(_ n: Int) -> Int? { if n == 0 { return 0 }; guard need(n) else { return nil }; let v = buf & ((1 << n) - 1); buf >>= n; bit -= n; return v }
    struct Tree { var count = [Int](repeating: 0, count: 16), sym: [Int] = []
        init(_ len: [Int]) { for l in len { count[l] += 1 }; count[0] = 0; var off = [Int](repeating: 0, count: 16); for i in 1..<16 { off[i] = off[i - 1] + count[i - 1] }; sym = [Int](repeating: 0, count: len.count); for (s, l) in len.enumerated() where l != 0 { sym[off[l]] = s; off[l] += 1 } } }
    func decode(_ t: Tree) -> Int? { var code = 0, first = 0, index = 0; for l in 1..<16 { guard let b = bits(1) else { return nil }; code |= b; let c = t.count[l]; if code - c < first { return t.sym[index + (code - first)] }; index += c; first = (first + c) << 1; code <<= 1 }; return nil }
    let lb = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258], le = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    let db = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577], de = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    while true {
        guard let last = bits(1), let type = bits(2) else { return nil }
        if type == 0 {
            buf = 0; bit = 0; guard pos + 4 <= end else { return nil }
            let n = Int(d[pos]) | Int(d[pos + 1]) << 8; pos += 4; guard pos + n <= end else { return nil }
            out += d[pos..<(pos + n)]; pos += n
        } else if type == 3 { return nil } else {
            var lt: Tree, dt: Tree
            if type == 1 { lt = Tree((0..<288).map { $0 < 144 ? 8 : $0 < 256 ? 9 : $0 < 280 ? 7 : 8 }); dt = Tree([Int](repeating: 5, count: 30)) } else {
                guard let a = bits(5), let b = bits(5), let c = bits(4) else { return nil }
                var l = [Int](repeating: 0, count: 19); let order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
                for i in 0..<(c + 4) { guard let v = bits(3) else { return nil }; l[order[i]] = v }
                let t = Tree(l); var all: [Int] = []
                while all.count < a + 257 + b + 1 {
                    guard let s = decode(t) else { return nil }
                    if s < 16 { all.append(s) } else { guard let r = bits(s == 16 ? 2 : s == 17 ? 3 : 7), s != 16 || !all.isEmpty else { return nil }; all += [Int](repeating: s == 16 ? all.last! : 0, count: r + (s == 18 ? 11 : 3)) }
                }
                guard all.count == a + b + 258 else { return nil }
                lt = Tree(Array(all[0..<(a + 257)])); dt = Tree(Array(all[(a + 257)...]))
            }
            while true {
                guard let s = decode(lt) else { return nil }
                if s < 256 { out.append(UInt8(s)) } else if s == 256 { break } else {
                    guard s - 257 < 29, let x = bits(le[s - 257]), let ds = decode(dt), ds < 30, let y = bits(de[ds]) else { return nil }
                    let n = lb[s - 257] + x, back = db[ds] + y; guard back <= out.count else { return nil }
                    for _ in 0..<n { out.append(out[out.count - back]) }
                }
                if out.count > limit { return out }
            }
        }
        if last == 1 { return out }
    }
}

let CRC: [UInt32] = (0..<256).map { var c = UInt32($0); for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }; return c }
/// Writes a zip one file at a time, so a large pack does not fill the memory. Files go in as they are: papers and photos are packed already.
public final class ZipWriter {
    private let out: FileHandle, disk: Disk; private var central = Data(), count = 0, at = 0
    public init(new path: String, disk: Disk = Disk()) throws { try disk.writeNew(path, Data()); guard let h = FileHandle(forWritingAtPath: path) else { throw DiskError(EACCES) }; out = h; self.disk = disk }
    private func le(_ v: Int, _ n: Int) -> Data { Data((0..<n).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) }) }
    private func all(_ l: [(Int, Int)]) -> Data { l.reduce(into: Data()) { $0.append(le($1.0, $1.1)) } }
    public func add(_ name: String, _ body: Data, date: Date = Date()) throws {
        var c: UInt32 = 0xFFFFFFFF; body.withUnsafeBytes { for b in $0 { c = CRC[Int((c ^ UInt32(b)) & 255)] ^ (c >> 8) } }; c ^= 0xFFFFFFFF
        let d = localCal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date), nm = Data(name.precomposedStringWithCanonicalMapping.utf8)
        let time = d.hour! << 11 | d.minute! << 5 | d.second! / 2, day = max(0, d.year! - 1980) << 9 | d.month! << 5 | d.day!
        let mid = all([(20, 2), (0x800, 2), (0, 2), (time, 2), (day, 2), (Int(c), 4), (body.count, 4), (body.count, 4), (nm.count, 2), (0, 2)])
        try out.write(contentsOf: le(0x04034b50, 4) + mid + nm); try out.write(contentsOf: body)
        central.append(all([(0x02014b50, 4), (20, 2)])); central.append(mid); central.append(all([(0, 2), (0, 2), (0, 2), (0, 4), (at, 4)])); central.append(nm)
        at += 30 + nm.count + body.count; count += 1
    }
    public func finish() throws { try out.write(contentsOf: central); try out.write(contentsOf: all([(0x06054b50, 4), (0, 4), (count, 2), (count, 2), (central.count, 4), (at, 4), (0, 2)])); try out.synchronize(); try out.close() }
}
