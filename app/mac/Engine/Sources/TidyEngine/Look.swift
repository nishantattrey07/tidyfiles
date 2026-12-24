import Foundation
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

// What the viewer shows for a file that is text. macOS's own preview of text can lay itself out again and again inside our window until the app is closed,
// so the app shows text itself. This part chooses the files and reads them; it does not go through a `Disk`, so it asks the private folders itself.

public struct LookPage: Equatable, Sendable {
    /// Plain letters, or a file with its own fonts and colours that the app opens with macOS's reader.
    public enum Body: Equatable, Sendable { case plain(String), rtf(Data), odt(Data), rtfd }
    public enum Problem: Equatable, Sendable { case hidden, missing, cloud, closed, empty, notText, tooBig }
    public var body = Body.plain(""); public var cut = false; public var problem: Problem?
}
/// Enough for hundreds of pages. A line is laid out as a whole, so one that never ends would stop the window.
public let LOOK_CAP = 1_000_000, LOOK_LINE = 10_000, LOOK_RICH = 20_000_000

#if canImport(UniformTypeIdentifiers)
/// True for the files the app shows itself: text of every kind. Not the kinds that macOS shows as more than text: web pages, drawings, models, tables, dates and contacts.
/// Markdown too, as a page of our own (`Markdown.swift`), because macOS shows it with its text preview too: on some versions always, on others when it is long. It is named here, as not every Mac may know its ending.
public func looksAsText(_ path: String, walls: PrivateFolders = .shared) -> Bool {
    let e = extOf(path); if ["md", "markdown", "rtfd", "odt", "plist"].contains(e) { return true }
    if e.isEmpty, walls.coversReally(path) { return true } // its type is only known from the file: the page then says that it is private
    guard let t = e.isEmpty ? (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.contentTypeKey]))?.contentType : UTType(filenameExtension: e) else { return false }
    return t.conforms(to: .text) && t.identifier != "public.xhtml" && ![.html, .image, .threeDContent, .commaSeparatedText, .calendarEvent, .vCard].contains(where: t.conforms(to:))
}
#endif

/// Reads the page. It may take a while on a slow disk, so never on the main thread.
public func readLook(_ path: String, walls: PrivateFolders = .shared, cap: Int = LOOK_CAP, line: Int = LOOK_LINE) -> LookPage {
    func no(_ p: LookPage.Problem) -> LookPage { LookPage(problem: p) }
    if walls.coversReally(path) { return no(.hidden) }
    var s = RawStat(); guard stat(path, &s) == 0 else { return no(errno == EACCES || errno == EPERM ? .closed : .missing) }; let f = Stat(s), e = extOf(path)
    if f.flags & 0x4000_0000 != 0 { return no(.cloud) } // only its name is on this Mac: reading would wait for the download
    if e == "rtfd", f.isDir { return LookPage(body: .rtfd) }
    guard f.isFile else { return no(.notText) }; if f.size == 0 { return no(.empty) }
    func read(_ most: Int) -> Data? { guard let h = FileHandle(forReadingAtPath: path) else { return nil }; defer { try? h.close() }; return try? h.read(upToCount: most) ?? Data() }
    guard let start = read(min(cap, 64)) else { return no(.closed) }
    if e == "odt" || e == "rtf" && start.starts(with: Data(#"{\rtf"#.utf8)) || start.starts(with: Data("bplist00".utf8)) { // these can only be read whole
        if f.size > Int64(LOOK_RICH) { return no(.tooBig) }; guard let d = read(LOOK_RICH) else { return no(.closed) }
        if e == "odt" { return LookPage(body: .odt(d)) }; if e == "rtf" { return LookPage(body: .rtf(d)) }
        guard let l = try? PropertyListSerialization.propertyList(from: d, format: nil), let x = try? PropertyListSerialization.data(fromPropertyList: l, format: .xml, options: 0) else { return no(.notText) }
        return page(x.prefix(cap), more: x.count > cap, line)
    }
    guard let d = read(cap) else { return no(.closed) }; return page(d, more: f.size > Int64(d.count), line)
}
private func page(_ d: Data, more: Bool, _ line: Int) -> LookPage {
    guard let t = letters(d, more: more) else { return LookPage(problem: .notText) }; if t.isEmpty { return LookPage(problem: .empty) }
    let (s, cut) = cutLines(t, line); return LookPage(body: .plain(s), cut: more || cut)
}
/// The letters of a text file, as `readText` finds them. When there is more in the file, half a letter at the end is left out: it must not make the whole text look like another alphabet.
func letters(_ data: Data, more: Bool) -> String? {
    var b = [UInt8](data)
    if b.starts(with: [0xFF, 0xFE]) || b.starts(with: [0xFE, 0xFF]) {
        if b.count % 2 == 1 { b.removeLast() }; if more, b.count > 3, b[b.count - (b[0] == 0xFF ? 1 : 2)] & 0xFC == 0xD8 { b.removeLast(2) }
        return String(data: Data(b), encoding: .utf16)
    }
    if b.prefix(4000).contains(0) { return nil }; if b.starts(with: [0xEF, 0xBB, 0xBF]) { b.removeFirst(3) }
    if more, let i = b.indices.suffix(3).last(where: { b[$0] & 0xC0 == 0xC0 }), b.count - i < (b[i] >= 0xF0 ? 4 : b[i] >= 0xE0 ? 3 : 2) { let whole = String(bytes: b[..<i], encoding: .utf8); if let whole { return whole } }
    return String(bytes: b, encoding: .utf8) ?? String(bytes: b, encoding: .windowsCP1252) ?? String(bytes: b, encoding: .isoLatin1)
}
/// Leaves out the rest of every line that is longer than this, and says whether there was one.
public func cutLines(_ t: String, _ most: Int) -> (String, Bool) {
    var out: [UInt8] = [], n = 0, cut = false, over = false; out.reserveCapacity(t.utf8.count)
    for b in t.utf8 {
        if b == 10 || b == 13 { n = 0; over = false } else { n += 1; if !over, n > most, b & 0xC0 != 0x80 { over = true; cut = true; out += Array(" …".utf8) }; if over { continue } }
        out.append(b)
    }
    return cut ? (String(decoding: out, as: UTF8.self), true) : (t, false)
}
