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

    // MARK: Open files

    /// How many pipes this process has open.
    private static func pipes() -> Int { (Int32(0)..<4096).filter { var s = stat(); return fstat($0, &s) == 0 && s.st_mode & S_IFMT == S_IFIFO }.count }
    /// Runs the jobs and says how many pipes are open more than before. A program that has just ended gets a moment.
    private func left(after jobs: () async throws -> Void) async rethrows -> Int {
        let before = Self.pipes(); try await jobs()
        for _ in 0..<40 { if Self.pipes() <= before { break }; try? await Task.sleep(for: .milliseconds(50)) }
        return Self.pipes() - before
    }
    func testPipesAreClosedAfterEveryWayOut() async throws {
        let many = try pool(), l = files(320), t = Tally()
        let jobs = await left { for _ in 0..<30 { await many.read(files(2)) { _, _ in }; await many.rest() } }
        let restarts = await left { await many.read(l) { await t.add($0, $1) }; await many.rest() }; let right = await t.right
        let dying = try pool("exit 1"), dead = await left { for _ in 0..<5 { await dying.read(files(4)) { _, _ in }; await dying.rest() } }
        let slow = try pool("exec sleep 30", limit: 0.2), late = await left { for _ in 0..<3 { await slow.read(files(2)) { _, _ in }; await slow.rest() } }
        let none = ReaderPool(URL(fileURLWithPath: "/made up/reader"), []), failed = await left { for _ in 0..<20 { await none.read(files(2)) { _, _ in }; await none.rest() } }
        let stopped = await left { for _ in 0..<10 { let job = Task { await many.read(l) { _, _ in } }; try? await Task.sleep(for: .milliseconds(20)); job.cancel(); await job.value; await many.rest() } }
        let dropped = try await left { for _ in 0..<10 { let p = try pool(); await p.read(files(2)) { _, _ in } } }
        XCTAssertEqual(jobs, 0, "many jobs"); XCTAssertEqual(restarts, 0, "a fresh start after 150 files"); XCTAssertEqual(right, 320); XCTAssertEqual(dead, 0, "a reader that dies"); XCTAssertEqual(late, 0, "too slow"); XCTAssertEqual(failed, 0, "a start that fails"); XCTAssertEqual(stopped, 0, "cancelled"); XCTAssertEqual(dropped, 0, "never told to rest")
    }
    /// With no room for another open file, a reader can't start. The app goes on, says so, and reads the file when there is room.
    func testNoRoomForMoreOpenFilesIsNotTheEnd() async throws {
        let p = try pool(); await p.read(files(1)) { _, _ in }; await p.rest(); _ = Pipe() // the first pipe of Foundation raises the limit: that comes before it is lowered
        var old = rlimit(); getrlimit(RLIMIT_NOFILE, &old); var low = old; low.rlim_cur = 128; var held: [Int32] = []
        func fill() { while true { let f = open("/dev/null", O_RDONLY); if f < 0 { break }; held.append(f) } }
        var said: [Int: [String]] = [:], after: [Int: Int] = [:], kept = true
        do {
            setrlimit(RLIMIT_NOFILE, &low); defer { held.forEach { close($0) }; setrlimit(RLIMIT_NOFILE, &old) }
            for room in 0..<9 {
                fill(); for _ in 0..<room { if let f = held.popLast() { close(f) } }
                let t = Tally(); await p.read(files(1)) { await t.add($0, $1) }; await p.rest(); let wrong = await t.wrong; said[room] = await t.problems + (wrong > 0 ? ["wrong"] : [])
                held.forEach { close($0) }; held = []; let u = Tally(); await p.read(files(2)) { await u.add($0, $1) }; await p.rest(); after[room] = await u.right
                var now = rlimit(); getrlimit(RLIMIT_NOFILE, &now); if now.rlim_cur != 128 { kept = false }
            }
        }
        XCTAssertTrue(kept, "the limit was not low"); for room in 0..<9 { XCTAssertTrue([[], ["the reader did not start"]].contains(said[room]), "\(room) free: \(said[room] ?? [])"); XCTAssertEqual(after[room], 2, "\(room) free") }
        XCTAssertEqual(said[0], ["the reader did not start"]); XCTAssertEqual(said[8], [])
    }
    func testAFileIsUnreadOnlyWhenTheReaderDidNotStart() async throws {
        actor Bag { var all: [Reading] = []; func add(_ r: Reading) { all.append(r) } }; let b = Bag()
        await ReaderPool(URL(fileURLWithPath: "/made up/reader"), []).read(files(1)) { _, r in await b.add(r) }; try await pool("exit 1").read(files(1)) { _, r in await b.add(r) }
        let l = await b.all.map { r in var c = Card(FileInfo(path: "/made up/note.txt"), root: "/made up"); c.keep(r); return [r.unread, c.unread] }; XCTAssertEqual(l, [[true, true], [false, false]])
    }
    func testGitWithNoRoomForMoreOpenFilesHasNoAnswer() async {
        let g = GitReader(path: "/bin/cat")!; _ = Pipe(); var old = rlimit(); getrlimit(RLIMIT_NOFILE, &old); var low = old; low.rlim_cur = 128; var held: [Int32] = [], answers: [Bool] = []
        do {
            setrlimit(RLIMIT_NOFILE, &low); defer { held.forEach { close($0) }; setrlimit(RLIMIT_NOFILE, &old) }
            for room in 0..<9 { while true { let f = open("/dev/null", O_RDONLY); if f < 0 { break }; held.append(f) }; for _ in 0..<room { if let f = held.popLast() { close(f) } }; answers.append(await Task.detached { g.run("/", [], input: Data("lamp".utf8), ok: [0, 1]) != nil }.value) }
        }
        XCTAssertEqual(answers.first, false); XCTAssertEqual(answers.last, true)
    }
    func testGitLeavesNoPipesOpen() async throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("git-\(UUID().uuidString)"); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); addTeardownBlock { try? FileManager.default.removeItem(at: d) }
        func program(_ n: String, _ s: String) throws -> GitReader { let p = d.appendingPathComponent(n).path; try "#!/bin/sh\n\(s)\n".write(toFile: p, atomically: true, encoding: .utf8); try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: p); return GitReader(path: p)! }
        let good = try program("good", "cat"), slow = try program("slow", "exec sleep 30"), loud = try program("loud", "exec yes"), none = GitReader(path: "/made up/git")!; slow.limit = 0.2; loud.most = 1 << 17
        let long = Data(repeating: 97, count: 300_000)
        func ask(_ g: GitReader, _ n: Int, _ input: Data?) async -> (left: Int, answers: Int) { var a = 0; let l = await left { for _ in 0..<n { a += await Task.detached { g.run("/", [], input: input).map { $0.out == input ?? Data() } == true ? 1 : 0 }.value } }; return (l, a) }
        let a = await ask(good, 20, long), b = await ask(good, 20, nil), c = await ask(slow, 4, nil), e = await ask(slow, 4, long), f = await ask(loud, 4, nil), g = await ask(none, 20, long)
        XCTAssertEqual([a, b].map(\.answers), [20, 20]); XCTAssertEqual([c, e, f, g].map(\.answers), [0, 0, 0, 0]); XCTAssertEqual([a, b, c, e, f, g].map(\.left), [0, 0, 0, 0, 0, 0])
    }
}
