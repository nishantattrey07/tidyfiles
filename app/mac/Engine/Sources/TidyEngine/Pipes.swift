import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// Talking to another program. Foundation's own Pipe hides that no more files can be opened, and the app stops at the first use. These ends say so instead.

/// One end of a pipe. It is closed once: when its owner says so, or when nobody holds it any more. Never close it while another thread still reads it: the number may belong to another file a moment later.
public final class PipeEnd: @unchecked Sendable {
    private var fd: Int32
    fileprivate init(_ fd: Int32) { self.fd = fd }
    deinit { shut() }
    public func shut() { if fd >= 0 { close(fd); fd = -1 } }
    fileprivate var handle: FileHandle { FileHandle(fileDescriptor: fd, closeOnDealloc: false) }

    static func pair() throws -> (from: PipeEnd, to: PipeEnd) {
        var f: [Int32] = [-1, -1]; guard pipe(&f) == 0 else { throw DiskError(errno) }
        for x in f { _ = fcntl(x, F_SETFD, FD_CLOEXEC) }
        #if canImport(Darwin)
        _ = fcntl(f[1], F_SETNOSIGPIPE, 1) // writing to a program that has stopped is an error, not the end of the app
        #else
        signal(SIGPIPE, SIG_IGN)
        #endif
        return (PipeEnd(f[0]), PipeEnd(f[1]))
    }
    /// False when the other side is gone.
    public func write(_ d: Data) -> Bool {
        d.withUnsafeBytes { b in var at = 0; while at < b.count { let n = sysWrite(fd, b.baseAddress! + at, b.count - at); if n < 0 { if errno == EINTR { continue }; return false }; at += n }; return true }
    }
    /// What comes next: empty at the end, nil when nothing came in time.
    public func next(until end: ContinuousClock.Instant) -> Data? {
        while true {
            let left = (end - .now) / .milliseconds(1); if left <= 0 { return nil }
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0); let n = poll(&p, 1, Int32(min(left.rounded(.up), 1e6))); if n == 0 || (n < 0 && errno == EINTR) { continue }; if n < 0 { return Data() }
            var b = [UInt8](repeating: 0, count: 1 << 16); let k = read(fd, &b, b.count); if k < 0 { if errno == EINTR { continue }; return Data() }; return Data(b[..<k])
        }
    }
}

/// Starts a program that writes to a pipe, and reads from one if asked. The ends that belong to the program are closed here on every way out.
public func startPiped(_ p: Process, input: Bool) throws -> (input: PipeEnd?, output: PipeEnd) {
    let i = input ? try PipeEnd.pair() : nil, o = try PipeEnd.pair(); defer { i?.from.shut(); o.to.shut() }
    p.standardInput = i?.from.handle ?? FileHandle.nullDevice; p.standardOutput = o.to.handle; p.standardError = FileHandle.nullDevice
    // Without this, Foundation tells the end of the program to the run loop of this thread. Most threads have none, so it would keep the Process and all it holds for ever.
    if p.terminationHandler == nil { p.terminationHandler = { _ in } }
    try p.run(); return (i?.to, o.from)
}
