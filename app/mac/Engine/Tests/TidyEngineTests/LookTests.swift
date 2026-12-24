import XCTest
import Foundation
@testable import TidyEngine

/// Which files the viewer shows itself, and what it reads from them.
final class LookTests: XCTestCase {
    private var top = "", walls = PrivateFolders()
    override func setUp() { top = realPath(NSTemporaryDirectory())! + "/tidy look \(UUID().uuidString.prefix(8))"; try! FileManager.default.createDirectory(atPath: top, withIntermediateDirectories: true); walls = PrivateFolders() }
    override func tearDown() { try? FileManager.default.removeItem(atPath: top) }
    private func put(_ n: String, _ d: Data) -> String { let p = join(top, n); try! d.write(to: URL(fileURLWithPath: p)); return p }
    private func put(_ n: String, _ t: String) -> String { put(n, Data(t.utf8)) }
    private func text(_ p: LookPage) -> String? { if p.problem == nil, case .plain(let t) = p.body { return t }; return nil }

    func testWhichFilesAreShownAsText() {
        for e in ["txt", "text", "md", "markdown", "rtf", "rtfd", "odt", "tsv", "json", "log", "xml", "plist", "swift", "py", "js", "c", "h", "java", "sh", "sql", "patch"] { XCTAssertTrue(looksAsText("/nowhere/a." + e, walls: walls), e) }
        XCTAssertTrue(looksAsText("/nowhere/NOTES.TXT", walls: walls))
        for e in ["html", "htm", "xhtml", "svg", "dae", "obj", "usda", "csv", "ics", "vcf", "pdf", "png", "jpg", "docx", "doc", "xlsx", "mp3", "mov", "zip", "webloc", "ts", "madeupending"] { XCTAssertFalse(looksAsText("/nowhere/a." + e, walls: walls), e) }
        XCTAssertTrue(looksAsText(put("README", "Hello"), walls: walls)); XCTAssertFalse(looksAsText(put("things", Data([1, 2, 0, 3])), walls: walls)); XCTAssertFalse(looksAsText(join(top, "gone"), walls: walls))
    }
    func testTheAlphabets() {
        let t = "Café, 12 ₹, बगीचा\nsecond line\n"
        XCTAssertEqual(text(readLook(put("a.txt", t), walls: walls)), t); XCTAssertEqual(text(readLook(put("b.txt", Data([0xEF, 0xBB, 0xBF]) + Data(t.utf8)), walls: walls)), t, "with a mark at the start")
        XCTAssertEqual(text(readLook(put("c.txt", Data([0xFF, 0xFE]) + t.data(using: .utf16LittleEndian)!), walls: walls)), t); XCTAssertEqual(text(readLook(put("d.txt", Data([0xFE, 0xFF]) + t.data(using: .utf16BigEndian)!), walls: walls)), t)
        XCTAssertEqual(text(readLook(put("e.txt", Data([0x43, 0x61, 0x66, 0xE9, 0x20, 0x80])), walls: walls)), "Café €"); XCTAssertEqual(text(readLook(put("f.txt", Data([0x41, 0x81, 0xE9])), walls: walls)), "A\u{81}é")
    }
    func testACutNeverSplitsALetter() {
        let t = "aé₹😀बx"; let p = put("a.txt", String(repeating: t, count: 40)), all = String(repeating: t, count: 40)
        for cap in 64...100 { let r = readLook(p, walls: walls, cap: cap); XCTAssertTrue(r.cut); let s = text(r) ?? ""; XCTAssertTrue(all.hasPrefix(s) || all.unicodeScalars.starts(with: s.unicodeScalars), "\(cap): \(s)"); XCTAssertGreaterThan(s.utf8.count, cap - 4) }
        for (mark, e) in [([0xFF, 0xFE], String.Encoding.utf16LittleEndian), ([0xFE, 0xFF], .utf16BigEndian)] as [([UInt8], String.Encoding)] {
            let q = put("b.txt", Data(mark) + all.data(using: e)!); for cap in 64...90 { let s = text(readLook(q, walls: walls, cap: cap)) ?? "?"; XCTAssertTrue(all.unicodeScalars.starts(with: s.unicodeScalars), "\(cap): \(s)") }
        }
        let old = put("c.txt", Data(repeating: 0xE9, count: 300)); XCTAssertEqual(text(readLook(old, walls: walls, cap: 100)), String(repeating: "é", count: 100), "an older alphabet that ends like half a letter")
        XCTAssertFalse(readLook(put("d.txt", String(repeating: "a", count: 100)), walls: walls, cap: 100).cut)
    }
    func testALineThatNeverEnds() {
        let r = readLook(put("a.json", "one\n" + String(repeating: "₹", count: 5000) + "\nlast"), walls: walls, line: 1000), l = (text(r) ?? "").components(separatedBy: "\n")
        XCTAssertTrue(r.cut); XCTAssertEqual(l.count, 3); XCTAssertEqual(l.first, "one"); XCTAssertEqual(l.last, "last"); XCTAssertTrue(l[1].hasSuffix("₹ …")); XCTAssertLessThan(l[1].utf8.count, 1010)
        XCTAssertFalse(readLook(put("b.txt", String(repeating: String(repeating: "a", count: 1000) + "\r\n", count: 5)), walls: walls, line: 1000).cut)
    }
    func testWhatIsNotAPage() throws {
        func problem(_ p: String) -> LookPage.Problem? { readLook(p, walls: walls).problem }
        XCTAssertEqual(problem(put("a.txt", "")), .empty); XCTAssertEqual(problem(put("b.txt", Data([0xEF, 0xBB, 0xBF]))), .empty); XCTAssertEqual(problem(put("c.txt", Data((0..<2000).map { UInt8($0 % 256) }))), .notText); XCTAssertEqual(problem(join(top, "gone.txt")), .missing)
        let d = join(top, "folder.txt"); try FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true); XCTAssertEqual(problem(d), .notText); XCTAssertEqual(mkfifo(join(top, "pipe.txt"), 0o600), 0); XCTAssertEqual(problem(join(top, "pipe.txt")), .notText, "a pipe would never answer")
        let shut = put("shut.txt", "closed"); chmod(shut, 0); if geteuid() != 0 { XCTAssertEqual(problem(shut), .closed) }; chmod(shut, 0o600)
    }
    func testFilesWithTheirOwnFonts() throws {
        let rtf = Data(#"{\rtf1\ansi Hello}"#.utf8); XCTAssertEqual(readLook(put("a.rtf", rtf), walls: walls).body, .rtf(rtf)); XCTAssertEqual(text(readLook(put("b.rtf", "Only a name"), walls: walls)), "Only a name")
        let l = try PropertyListSerialization.data(fromPropertyList: ["garden": "kettle"], format: .binary, options: 0); XCTAssertTrue(text(readLook(put("a.plist", l), walls: walls))?.contains("<string>kettle</string>") == true); XCTAssertEqual(readLook(put("b.plist", l.prefix(20)), walls: walls).problem, .notText)
    }
    func testAPrivateFolderIsNeverOpened() throws {
        let d = join(top, "Secret"); try FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true); let p = put("Secret/plan.txt", "zebrawort"); _ = put("Secret/README", "zebrawort")
        XCTAssertNil(readLook(p, walls: walls).problem); try walls.add(d); try FileManager.default.createSymbolicLink(atPath: join(top, "way.txt"), withDestinationPath: p)
        for q in [p, join(d, "README"), join(d, "gone.txt"), join(top, "way.txt")] { XCTAssertEqual(readLook(q, walls: walls), LookPage(problem: .hidden), q); XCTAssertTrue(looksAsText(q, walls: walls), q) }
    }
}
