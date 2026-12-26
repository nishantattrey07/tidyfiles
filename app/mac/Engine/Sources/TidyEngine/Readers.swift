import Foundation

// The processes that read files for the app. A file that brings its reader down never takes the app with it.

/// One helper process. It gets one path on a line and gives one line of JSON back.
/// Several jobs may ask at the same time: each waits for its turn, or they would take each other's answers.
actor Helper {
    private let program: URL, arguments: [String], limit: @Sendable (FileInfo) -> Double
    private var p: Process?; private var input: PipeEnd?; private var output: PipeEnd?; private var served = 0
    private var busy = false, line: [CheckedContinuation<Void, Never>] = []
    init(_ program: URL, _ arguments: [String], limit: @escaping @Sendable (FileInfo) -> Double) { self.program = program; self.arguments = arguments; self.limit = limit }

    private func enter() async { if busy { await withCheckedContinuation { line.append($0) } } else { busy = true } }
    private func leave() { if line.isEmpty { busy = false } else { line.removeFirst().resume() } }

    private func start() throws {
        end(); let q = Process(); q.executableURL = program; q.arguments = arguments; q.qualityOfService = .utility
        (input, output) = try startPiped(q, input: true); p = q; served = 0
    }
    /// Only called when no answer is being read: `ask` comes back after its thread has let go of the pipe.
    private func end() { input?.shut(); output?.shut(); if p?.isRunning == true { p?.terminate() }; p = nil; input = nil; output = nil }
    func stop() async { await enter(); end(); leave() }

    func read(_ f: FileInfo) async -> Reading {
        await enter(); defer { leave() }; var bad = Reading()
        for _ in 0..<2 { // a reader that stopped early gets one more try, a slow file does not
            if p?.isRunning != true || served >= 150 { do { try start() } catch { end(); bad.problem = Reading.noReader; continue } } // a fresh start now and then gives memory back
            let began = ContinuousClock.now, most = limit(f)
            if let r = await ask(f, until: began + .seconds(most)) { return r }
            end(); if ContinuousClock.now - began >= .seconds(most) { bad.problem = "it took too long to read"; return bad }
            bad.problem = "the reader stopped, so it may be damaged"
        }
        return bad
    }
    private func ask(_ f: FileInfo, until last: ContinuousClock.Instant) async -> Reading? {
        guard let input, let out = output, input.write(Data((f.path + "\n").utf8)) else { return nil }; served += 1
        let answer: Data? = await withCheckedContinuation { c in DispatchQueue.global(qos: .utility).async { var b = Data(); while let d = out.next(until: last), !d.isEmpty { b.append(d); if b.last == 10 { c.resume(returning: b); return } }; c.resume(returning: nil) } }
        return answer.flatMap { try? JSONDecoder().decode(Reading.self, from: $0) }
    }
}
extension Reading {
    public static let noReader = "the reader did not start"
    /// True when the reader did not start. That says nothing about the file, so it is read again later.
    public var unread: Bool { problem == Reading.noReader }
}

/// Two helpers side by side: one for each kind of core on a small Mac. Every job in the app shares them.
public final class ReaderPool: Sendable {
    private let helpers: [Helper], users = Users(), walls: PrivateFolders
    public init(_ program: URL, _ arguments: [String], walls: PrivateFolders = .shared, limit: @escaping @Sendable (FileInfo) -> Double = { $0.group == "pdf" || $0.group == "image" ? 40 : 20 }) { self.walls = walls; helpers = (0..<2).map { _ in Helper(program, arguments, limit: limit) } }
    /// A file in a private folder is passed over without a word, also when its folder became private while it was read.
    public func read(_ files: [FileInfo], each: @escaping @Sendable (FileInfo, Reading) async -> Void) async {
        await users.add(1); let q = Queue(files), walls = walls
        await withTaskGroup(of: Void.self) { g in for h in helpers { g.addTask { while !Task.isCancelled, let f = await q.next() { if walls.coversReally(f.path) { continue }; let r = await h.read(f); if !walls.coversReally(f.path) { await each(f, r) } } } } }
        await users.add(-1)
    }
    /// Gives the memory of the helpers back, unless another job still reads. That job calls this when it is done.
    public func rest() async { if await users.count == 0 { for h in helpers { await h.stop() } } }
    private actor Users { var count = 0; func add(_ n: Int) { count += n } }
    private actor Queue { var l: ArraySlice<FileInfo>; init(_ x: [FileInfo]) { l = x[...] }; func next() -> FileInfo? { l.popFirst() } }
}
