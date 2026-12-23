import Foundation
#if canImport(Darwin)
import Darwin
#endif

// The website a download came from. macOS writes it beside the file; nothing goes online to find it.
// Only the name of the site is kept: a full address can hold private codes.

private let rxHost = Rx(#"^(?:blob:)?https?://(?:[^/?#@]*@)?([a-z0-9.-]+\.[a-z][a-z0-9-]+)(?::\d+)?(?:[/?#]|$)"#)
private let rxFinder = Rx(#"^(?:google\.[a-z.]+|bing\.com|duckduckgo\.com|search\.yahoo\.com|ecosia\.org)$"#)

/// "https://docs.example.com/a?key=1" → "docs.example.com". Nil for anything that is not a web address.
public func siteName(_ address: String) -> String? {
    guard let m = rxHost.first(String(address.prefix(2000)).lowercased()) else { return nil }
    return m[1].hasPrefix("www.") ? String(m[1].dropFirst(4)) : m[1]
}
/// macOS notes the address of the file and then the page you were on. The page says more: files often lie on a server with a name nobody knows.
public func siteOf(_ addresses: [String]) -> String? {
    let l = addresses.prefix(4).map(siteName)
    if l.count > 1, let page = l[1], !rxFinder.test(page) { return page }
    return l.first { $0 != nil } ?? nil
}
/// True when "from github.com", "from github" or "from docs.example.com" means this site.
public func isFrom(_ site: String?, _ asked: String) -> Bool {
    guard let site else { return false }; let x = fold(asked).trimmingCharacters(in: .whitespaces)
    let a = x.hasPrefix("www.") ? String(x.dropFirst(4)) : x; guard !a.isEmpty else { return false }
    if a.contains(".") { return site == a || site.hasSuffix("." + a) }
    return site.split(separator: ".").dropLast().contains { $0 == a }
}

public extension Disk {
    /// Nil when macOS knows no website for this file.
    func site(_ path: String) -> String? {
        #if canImport(Darwin)
        if walls.covers(path) { return nil }
        let key = "com.apple.metadata:kMDItemWhereFroms"; var buf = [UInt8](repeating: 0, count: 4096)
        var n = getxattr(path, key, &buf, buf.count, 0, XATTR_NOFOLLOW)
        if n < 0, errno == ERANGE { buf = [UInt8](repeating: 0, count: 65536); n = getxattr(path, key, &buf, buf.count, 0, XATTR_NOFOLLOW) }
        guard n > 0, let l = try? PropertyListSerialization.propertyList(from: Data(buf[0..<n]), format: nil) as? [String] else { return nil }
        return siteOf(l)
        #else
        return nil
        #endif
    }
}
