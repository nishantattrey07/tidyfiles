import Foundation

// Reads a Markdown file into the blocks of a page: headings, paragraphs, lists, tables and code. The reading itself is done by macOS (`AttributedString(markdown:)`).
// Nothing of the text may get lost on the way, so the letters are counted: when some are missing, there is no page and the file is shown as it is written.

public struct MarkStyle: OptionSet, Hashable, Sendable {
    public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
    public static let bold = MarkStyle(rawValue: 1), italic = MarkStyle(rawValue: 2), strike = MarkStyle(rawValue: 4), code = MarkStyle(rawValue: 8), link = MarkStyle(rawValue: 16), picture = MarkStyle(rawValue: 32)
}
public struct MarkPiece: Equatable, Sendable { public var text: String; public var style: MarkStyle = [] }
public struct MarkBlock: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case text, heading(Int), code, rule, table([MarkTable.Side]) }
    /// What the block stands in, from the outside to the inside: a quote, or a point of a list. The mark of a point is only on its first block.
    public enum Frame: Equatable, Sendable { case quote(Int), point(Int, mark: String?) }
    public var kind: Kind; public var frames: [Frame] = []; public var pieces: [MarkPiece] = []
    /// The rows of a table with their cells. The first one is the head.
    public var rows: [[[MarkPiece]]] = []
    public var text: String { pieces.map(\.text).joined() }
}
public enum MarkTable { public enum Side: Sendable { case left, middle, right } }

/// A longer file is shown as it is written: reading it as a page would keep you waiting.
public let MARK_CAP = 200_000
public func isMarkdown(_ path: String) -> Bool { ["md", "markdown"].contains(extOf(path)) }

/// The page, or nil when the text is better shown as it is written: too long, nested too deep, or something would be missing.
public func readMarkdown(_ source: String, cap: Int = MARK_CAP) -> [MarkBlock]? {
    if source.utf8.count > cap { return nil }
    let (front, body) = frontMatter(lines(source))
    guard let page = try? AttributedString(markdown: body, options: .init(allowsExtendedAttributes: false, interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)) else { return nil }
    var blocks: [MarkBlock] = [], open: Int?, row = -1, cell = -1, marked: Set<Int> = [], steps = 0, shown = [Int](repeating: 0, count: 1024)
    if let front { blocks.append(MarkBlock(kind: .code, pieces: [MarkPiece(text: front)])) }
    for r in page.runs {
        var text = String(page[r.range].characters); let parts = r.presentationIntent?.components ?? [], own = parts.first?.identity ?? -1; steps += parts.count; if steps > 400_000 || parts.count > 200 || Task.isCancelled { return nil }
        var s: MarkStyle = []; let i = r.inlinePresentationIntent ?? []
        if i.contains(.stronglyEmphasized) { s.insert(.bold) }; if i.contains(.emphasized) { s.insert(.italic) }; if i.contains(.strikethrough) { s.insert(.strike) }; if i.contains(.code) { s.insert(.code) }; if r.link != nil { s.insert(.link) }
        if let p = r.imageURL { s.insert(.picture); if text == "\u{FFFC}" { text = baseOf(p.path) } } // a picture is never loaded: its description is shown, or its name
        count(text, &shown); if i.contains(.lineBreak) { text = "\u{2028}" }
        let table = parts.first { if case .table = $0.kind { return true }; return false }, id = table?.identity ?? own
        if open != id || blocks.isEmpty { // a new block
            var b = MarkBlock(kind: .text); open = id; row = -1; cell = -1
            for p in parts.reversed() {
                switch p.kind {
                case .blockQuote: b.frames.append(.quote(p.identity))
                case .listItem(let n): let ordered = parts.firstIndex(of: p).map { $0 + 1 < parts.count && parts[$0 + 1].kind == .orderedList } ?? false; b.frames.append(.point(p.identity, mark: marked.insert(p.identity).inserted ? ordered ? "\(n)." : "•" : nil))
                case .header(let n): b.kind = .heading(n)
                case .codeBlock: b.kind = .code
                case .thematicBreak: b.kind = .rule
                case .table(let c): b.kind = .table(c.map { $0.alignment == .right ? .right : $0.alignment == .center ? .middle : .left })
                default: break
                }
            }
            if parts.isEmpty { b.kind = .code } // HTML is shown as it is written, never run
            blocks.append(b)
        }
        let n = blocks.count - 1
        if case .table(let sides) = blocks[n].kind {
            for p in parts.reversed() { switch p.kind { case .tableHeaderRow, .tableRow: if p.identity != row { row = p.identity; cell = -1; blocks[n].rows.append(Array(repeating: [], count: sides.count)) }; case .tableCell(let c): cell = c; default: break } }
            if row >= 0, sides.indices.contains(cell) { blocks[n].rows[blocks[n].rows.count - 1][cell].append(MarkPiece(text: text, style: s)) } else { return nil }
        } else if blocks[n].kind != .rule { blocks[n].pieces.append(MarkPiece(text: text, style: s)) }
    }
    if !keeps(body, shown) || blocks.isEmpty { return nil }
    if blocks.contains(where: { b in b.kind != .code && ([b.pieces] + b.rows.flatMap { $0 }).contains { $0.reduce(0) { $0 + $1.text.utf8.count } > LOOK_LINE + 100 } }) { return nil } // many lines that make one endless paragraph
    for n in blocks.indices { task(&blocks[n]); if blocks[n].kind == .code { while blocks[n].pieces.last?.text.hasSuffix("\n") == true { blocks[n].pieces[blocks[n].pieces.count - 1].text.removeLast() } } }
    return blocks
}
/// "[ ]" and "[x]" at the start of a point become a box.
private func task(_ b: inout MarkBlock) {
    guard b.kind == .text, case .point(let id, let mark?)? = b.frames.last, let t = b.pieces.first?.text, b.pieces[0].style.isEmpty, t.hasPrefix("[ ] ") || t.lowercased().hasPrefix("[x] ") else { return }
    b.frames[b.frames.count - 1] = .point(id, mark: (mark == "•" ? "" : mark + " ") + (t.hasPrefix("[ ]") ? "☐" : "☑")); b.pieces[0].text = String(t.dropFirst(4))
}
/// The facts that some programs keep at the top of the file between two lines of dashes. Read as Markdown they would turn into a heading.
private func frontMatter(_ t: String) -> (String?, String) {
    guard t.hasPrefix("---\n") else { return (nil, t) }; let lines = t.prefix(20_000).split(separator: "\n", omittingEmptySubsequences: false)
    guard lines.count > 2, lines[1].contains(":"), let end = lines.dropFirst().firstIndex(where: { $0 == "---" || $0 == "..." }) else { return (nil, t) }
    let l = lines[1..<end], size = l.reduce(8) { $0 + $1.utf8.count + 1 }; return (l.joined(separator: "\n"), String(t.utf8.dropFirst(size)) ?? t)
}

// MARK: Nothing gets lost

private func count(_ t: String, _ into: inout [Int]) { for u in t.unicodeScalars where u.value < 128 ? (u.value | 32 >= 97 && u.value | 32 <= 122 || u.value >= 48 && u.value <= 57) : u.properties.isAlphabetic || u.properties.numericType != nil { into[Int(u.value % 1024)] += 1 } }
/// Left out on purpose: the addresses of links and pictures with their hidden titles, the name of the language of code, the names of signs ("&amp;"), and at the start of a point its number and its "[x]", because both are drawn anew.
private let rxPoint = Rx(#"(?m)^(?:[ \t]*(?:>|[-*+](?=[ \t]|$)|\d{1,9}[.)](?=[ \t]|$)))+"#), rxFence = Rx("(?m)^\u{1}?[ \\t]*(?:```+|~~~+)[^`\\n]*$"), rxDone = Rx("\u{1}[ \\t]*\\[[xX]\\](?=[ \\t])"), rxAddress = Rx(#"\]\((?:[^()\n]|\([^()\n]*\))*\)|\]\[[^\]\n]*\]|&#?\w+;"#)
/// "[name]: address". A single word after the colon could be a note, so it has to look like an address.
private let rxReference = Rx(any: #"(?m)^[ >]*\[[^\]\n]+\]:[ \t]*(?=[^\n]*(?:[/:#]|\.\w))[^\n]*(?:\n[ \t]*(?:"[^"\n]*"|'[^'\n]*')[ \t]*$)?"#)
/// Whether every letter and digit of a Markdown text is in what is shown of it.
public func keepsLetters(_ source: String, in shown: String) -> Bool {
    var n = [Int](repeating: 0, count: 1024), front = n; count(shown, &n); let (facts, body) = frontMatter(lines(source)); count(facts ?? "", &front); return keeps(body, zip(n, front).map { $0 - $1 })
}
/// Every letter of the file is on the page. The page may have more: what is left out of the count here can also be a part of the text.
private func keeps(_ source: String, _ shown: [Int]) -> Bool {
    var had = [Int](repeating: 0, count: 1024), t = rxReference.sub(source, " "); t = rxPoint.sub(t, "\u{1}"); t = rxFence.sub(t, " "); t = rxDone.sub(t, " "); t = rxAddress.sub(t, " "); count(t, &had); return zip(had, shown).allSatisfy { $0 <= $1 }
}
private func lines(_ t: String) -> String { t.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n") }
