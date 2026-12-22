import XCTest
@testable import TidyEngine

final class ReadersTests: XCTestCase {
    private actor Tally {
        var right = 0, wrong = 0, problems: [String] = []
        func add(_ f: FileInfo, _ r: Reading) { if let p = r.problem { problems.append(p) } else if r.text.hasPrefix(f.name + " ") { right += 1 } else { wrong += 1 } }
    }
    /// A stand-in for the reader: it answers with the name of the file, in two parts, as long answers come.
    private func pool(_ before: String = "", limit: Double = 20) throws -> ReaderPool {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("readers-\(UUID().uuidString)"); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); addTeardownBlock { try? FileManager.default.removeItem(at: d) }
        var r = Reading(); r.text = "NAME and what it says"; let json = String(decoding: try JSONEncoder().encode(r), as: UTF8.self), cut = json.range(of: "NAME")!
        try "cd '\(d.path)'\nwhile IFS= read -r p; do\nn=\"${p##*/}\"\n\(before)\nprintf '%s' '\(json[..<cut.lowerBound])'\nprintf '%s%s\\n' \"$n\" '\(json[cut.upperBound...])'\ndone\n".write(to: d.appendingPathComponent("reader.sh"), atomically: true, encoding: .utf8)
        return ReaderPool(URL(fileURLWithPath: "/bin/sh"), [d.appendingPathComponent("reader.sh").path], limit: { _ in limit })
    }
    private func files(_ n: Int) -> [FileInfo] { (0..<n).map { FileInfo(path: "/made up/note \($0).txt") } }

    func testJobsThatReadAtTheSameTimeGetTheirOwnAnswers() async throws {
        let p = try pool(), t = Tally(), l = files(120)
        await withTaskGroup(of: Void.self) { g in for _ in 0..<3 { g.addTask { await p.read(l) { await t.add($0, $1) }; await p.rest() } } }
        let right = await t.right, wrong = await t.wrong, problems = await t.problems
        XCTAssertEqual(right, 360); XCTAssertEqual(wrong, 0); XCTAssertEqual(problems, [])
    }
    func testAReaderThatStoppedOnceGetsAnotherTry() async throws {
        let p = try pool("if [ \"$n\" = 'note 3.txt' ] && [ ! -e once ]; then : > once; exit 1; fi"), t = Tally()
        await p.read(files(8)) { await t.add($0, $1) }; await p.rest()
        let right = await t.right, problems = await t.problems; XCTAssertEqual(right, 8); XCTAssertEqual(problems, [])
    }
    func testOneBadFileDoesNotSpoilTheOthers() async throws {
        let p = try pool("[ \"$n\" = 'note 3.txt' ] && exit 1\n[ \"$n\" = 'note 5.txt' ] && exec sleep 30", limit: 1), t = Tally()
        await p.read(files(8)) { await t.add($0, $1) }; await p.rest()
        let right = await t.right, problems = await t.problems
        XCTAssertEqual(right, 6); XCTAssertEqual(problems.sorted(), ["it took too long to read", "the reader stopped, so it may be damaged"])
    }
}
