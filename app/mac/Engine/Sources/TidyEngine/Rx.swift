import Foundation

/// A thin wrapper on NSRegularExpression, so patterns read the same on Mac and Linux.
public final class Rx: @unchecked Sendable {
    public struct Hit {
        public let at: Int
        public let end: Int
        public let groups: [String?]
        public subscript(_ i: Int) -> String { i < groups.count ? (groups[i] ?? "") : "" }
        public func has(_ i: Int) -> Bool { i < groups.count && groups[i] != nil }
    }
    let re: NSRegularExpression
    public init(_ pattern: String, i: Bool = false) {
        re = try! NSRegularExpression(pattern: pattern, options: i ? [.caseInsensitive, .anchorsMatchLines] : [])
    }
    /// Case-insensitive, but `^` and `$` mean the whole text.
    public init(any pattern: String) { re = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) }

    private func hit(_ r: NSTextCheckingResult, _ ns: NSString) -> Hit {
        var g: [String?] = []
        for k in 0..<r.numberOfRanges { let x = r.range(at: k); g.append(x.location == NSNotFound ? nil : ns.substring(with: x)) }
        return Hit(at: r.range.location, end: r.range.location + r.range.length, groups: g)
    }
    public func first(_ s: String) -> Hit? {
        let ns = s as NSString
        return re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)).map { hit($0, ns) }
    }
    public func all(_ s: String) -> [Hit] {
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { hit($0, ns) }
    }
    public func test(_ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil }
    /// `with` is plain text with $1 for groups.
    public func sub(_ s: String, _ with: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: with)
    }
    public func sub(_ s: String, _ fn: (Hit) -> String) -> String {
        let ns = s as NSString; var out = "", from = 0
        for r in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: from, length: r.range.location - from)) + fn(hit(r, ns))
            from = r.range.location + r.range.length
        }
        return out + ns.substring(from: from)
    }
    public static func esc(_ s: String) -> String { NSRegularExpression.escapedPattern(for: s) }
}

public extension String {
    /// First n characters, never cutting one in half.
    func head(_ n: Int) -> String { String(prefix(n)) }
    /// A slice by UTF-16 position, as regular expressions count.
    func cut(_ a: Int, _ b: Int) -> String { let ns = self as NSString; let x = max(0, min(a, ns.length)), y = max(x, min(b, ns.length)); return ns.substring(with: NSRange(location: x, length: y - x)) }
    var utf16Length: Int { utf16.count }
}
