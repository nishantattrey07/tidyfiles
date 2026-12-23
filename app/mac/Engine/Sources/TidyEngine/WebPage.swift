import Foundation

// What a person sees on a saved web page: its title, what it says about itself, its headings and its text.
// The design and the program inside the page are passed over. Nothing in the page is run or loaded.

public struct WebPage: Sendable {
    public var title: String?, about: String?, heads: [String] = [], text = ""
    /// The title, the description and the headings first: they say what the page is, wherever they stand in the file.
    public var told: String { ([title, about].compactMap { $0 } + heads.prefix(20)).joined(separator: "\n") + "\n\n" + text }
}
/// Pages that hold their pictures inside can be large. Their text is near the start or between the pictures.
public let WEB_CAP = 6_000_000
public let WEB_ENDINGS: Set<String> = ["html", "htm"]

private let UNSEEN: Set<String> = ["script", "style", "svg", "noscript", "template", "nav", "footer"]
private let LINES: Set<String> = ["p", "div", "li", "tr", "td", "th", "br", "h1", "h2", "h3", "h4", "h5", "h6", "section", "article", "header", "main", "button", "option", "label", "pre", "blockquote", "dt", "dd", "figcaption"]

/// Is this text really a web page, whatever its ending says?
public func isWebPage(_ text: String) -> Bool {
    let s = text.prefix(400).drop { $0.isWhitespace || $0 == "\u{FEFF}" }.lowercased(); return s.hasPrefix("<!doctype html") || s.hasPrefix("<html")
}
public func webPage(_ html: String) -> WebPage {
    let b = Array(html.utf8), n = b.count; var page = WebPage(), out: [UInt8] = [], part: [UInt8] = [], inside: String?, i = 0
    func low(_ c: UInt8) -> UInt8 { c >= 65 && c <= 90 ? c + 32 : c }
    func at(_ i: Int, _ w: [UInt8]) -> Bool { i + w.count <= n && w.indices.allSatisfy { low(b[i + $0]) == w[$0] } }
    func find(_ w: [UInt8], from: Int) -> Int? { var j = from; while j + w.count <= n { if low(b[j]) == w[0], at(j, w) { return j }; j += 1 }; return nil }
    /// The place after the ">" of a tag. A ">" inside quotes does not end it.
    func end(_ from: Int) -> Int { var j = from, q: UInt8 = 0; while j < n { let c = b[j]; if q != 0 { if c == q { q = 0 } } else if (c == 34 || c == 39), j > from, b[j - 1] == 61 || b[j - 1] == 32 { q = c } else if c == 62 { return j + 1 }; j += 1 }; return n }
    func said(_ x: [UInt8]) -> String { squash(entities(String(decoding: x, as: UTF8.self))) }
    while i < n, out.count < 400_000 {
        guard b[i] == 60, i + 1 < n else { inside != nil ? part.append(b[i]) : (); if inside != "title" { out.append(b[i]) }; i += 1; continue }
        if at(i, Array("<!--".utf8)) { i = find(Array("-->".utf8), from: i + 4).map { $0 + 3 } ?? n; continue }
        let closing = b[i + 1] == 47; var j = i + (closing ? 2 : 1), name: [UInt8] = []
        while j < n, case let c = low(b[j]), (c >= 97 && c <= 122) || (c >= 48 && c <= 57 && !name.isEmpty) { name.append(c); j += 1 }
        if name.isEmpty { if b[i + 1] == 33 || b[i + 1] == 63 || closing { i = end(i + 1) } else { out.append(b[i]); if inside != nil { part.append(b[i]) }; i += 1 }; continue } // "a < b" is text
        let tag = String(decoding: name, as: UTF8.self), next = end(j)
        if !closing, UNSEEN.contains(tag), b[max(i, next - 2)] != 47 { // an unclosed menu hides nothing, an unclosed program hides the rest
            if let c = find(Array("</\(tag)".utf8), from: next) { i = end(c); out.append(32); continue }
            if tag == "script" || tag == "style" { break }
        }
        if tag == "meta", page.about == nil, next - j < 4000 {
            let a = String(decoding: b[j..<next], as: UTF8.self); if rxAbout.test(a), let h = rxContent.first(a) { let t = squash(entities(h[1].isEmpty ? h[2] : h[1])); if !t.isEmpty { page.about = String(t.prefix(400)) } }
        }
        if ["title", "h1", "h2", "h3"].contains(tag) {
            if !closing { inside = tag; part = [] } else if inside == tag {
                let t = said(part); inside = nil; if !t.isEmpty, t.count < 200 { if tag == "title" { page.title = page.title ?? t } else if !page.heads.contains(t) { page.heads.append(t) } }
            }
        }
        if LINES.contains(tag) { out.append(10); if inside != nil { part.append(32) } }
        i = next
    }
    page.text = entities(String(decoding: out, as: UTF8.self)).split(whereSeparator: \.isNewline).map { squash(String($0)) }.filter { !$0.isEmpty }.joined(separator: "\n")
    return page
}
private let rxAbout = Rx(any: #"(name|property)\s*=\s*["']?(og:)?description["'\s/>]"#), rxContent = Rx(any: #"content\s*=\s*(?:"([^"]*)"|'([^']*)')"#)
