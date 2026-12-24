import AppKit
import TidyEngine

/// Turns the blocks of a Markdown file into a formatted page for the viewer, away from the main thread. It looks much like the page that macOS makes, but is only text:
/// nothing is loaded, a link is only a colour, and the page never asks for a size.
struct MarkdownPage {
    private static func tint(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { a in let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light; return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
    }
    static let paper = tint(0xFFFFFF, 0x18191D), ink = tint(0x202328, 0xE7EDF2), soft = tint(0x59636E, 0x9198A1), line = tint(0xD2D9DF, 0x3E444C), fill = tint(0xEEEEF2, 0x25262A), blue = tint(0x0969DA, 0x4493F8)
    /// The narrowest page in the smallest window, and the most cells of a table that can still be laid out at once.
    private static let narrow: CGFloat = 470, mostCells = 6000
    /// Long tables, code and quotes are made of short boxes that touch. macOS lays out a box as a whole, so one box of thousands of lines would stop the window.
    private static let together = 30, inQuote = 8

    /// A page with more letters is laid out only where it is seen. macOS's older text layout gets confused by that in Arabic or Hebrew ("invalid glyph index"), so long files with such letters are shown as they are written.
    static let whole = 5000
    private static func rightToLeft(_ u: Unicode.Scalar) -> Bool { switch u.value { case 0x590...0x8FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF: true; default: false } }

    private let out = NSMutableAttributedString(); private var quotes: [Int: (NSTextBlock, Int)] = [:]

    static func make(_ blocks: [MarkBlock]) -> NSAttributedString? {
        var p = MarkdownPage(); for (i, b) in blocks.enumerated() { if !p.add(b, next: i + 1 < blocks.count ? blocks[i + 1] : nil) { return nil } }; if p.out.length > whole, p.out.string.unicodeScalars.contains(where: rightToLeft) { return nil }
        p.out.fixAttributes(in: NSRange(location: 0, length: p.out.length)); return p.out // finds the fonts of other alphabets here and not on the main thread
    }

    // MARK: Blocks

    private mutating func add(_ b: MarkBlock, next: MarkBlock?) -> Bool {
        let s = NSMutableParagraphStyle(); s.lineSpacing = 4; s.paragraphSpacing = 12; var boxes: [NSTextBlock] = [], marks = "", points = 0
        for f in b.frames {
            switch f {
            case .quote(let id): if boxes.count < 5 { let q = quotes[id].flatMap { $0.1 < Self.inQuote ? $0 : nil } ?? (quote(), 0); quotes[id] = (q.0, q.1 + 1); boxes.append(q.0) }
            case .point(_, let mark): points += 1; if let mark { marks += "\t" + mark }
            }
        }
        let depth = CGFloat(min(points, 10)) * 26; s.textBlocks = boxes; s.headIndent = depth; s.firstLineHeadIndent = depth
        if points > 0, let n = next, n.frames.count >= 1, case .point? = n.frames.last { s.paragraphSpacing = 4 } // the points of a list stand close together
        if !marks.isEmpty { // the marks hang to the left of the text
            let n = marks.filter { $0 == "\t" }.count, first = max(0, depth - CGFloat(n) * 26); s.firstLineHeadIndent = first; s.tabStops = (1...n).flatMap { [NSTextTab(textAlignment: .right, location: first + CGFloat($0) * 26 - 8), NSTextTab(textAlignment: .left, location: first + CGFloat($0) * 26)] }
            marks = marks.replacingOccurrences(of: "\t", with: "\u{1}").split(separator: "\u{1}").map { "\t\($0)\t" }.joined()
        }
        func put(_ t: NSAttributedString, _ s: NSParagraphStyle) { let a = out.length; out.append(t); out.append(NSAttributedString(string: "\n", attributes: [.font: Self.font(14)])); out.addAttribute(.paragraphStyle, value: s, range: NSRange(location: a, length: out.length - a)) }
        let mark = NSAttributedString(string: marks, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: marks.contains("•") ? .black : .regular), .foregroundColor: Self.ink])
        switch b.kind {
        case .text: let t = NSMutableAttributedString(attributedString: mark); t.append(Self.letters(b.pieces, 14)); put(t, s)
        case .heading(let n):
            let size: CGFloat = [28, 21, 17.5, 14, 12.5, 12][min(max(n, 1), 6) - 1], t = NSMutableAttributedString(attributedString: mark); t.append(Self.letters(b.pieces, size, .bold, n == 6 ? Self.soft : Self.ink)); s.lineSpacing = 2; s.paragraphSpacing = n < 3 ? 0 : 10
            if n < 3 { let u = Self.box(); u.setBorderColor(Self.line); u.setWidth(1, type: .absoluteValueType, for: .border, edge: .maxY); u.setWidth(7, type: .absoluteValueType, for: .padding, edge: .maxY); u.setWidth(14, type: .absoluteValueType, for: .margin, edge: .maxY); if out.length > 0 { u.setWidth(8, type: .absoluteValueType, for: .margin, edge: .minY) }; s.textBlocks = boxes + [u] } else if out.length > 0 { s.paragraphSpacingBefore = 8 }
            put(t, s)
        case .rule: let u = Self.box(); u.setBorderColor(Self.line); u.setWidth(2, type: .absoluteValueType, for: .border, edge: .maxY); u.setWidth(18, type: .absoluteValueType, for: .margin, edge: .maxY); s.textBlocks = boxes + [u]; s.paragraphSpacing = 0; s.lineSpacing = 0; s.maximumLineHeight = 6; put(NSAttributedString(), s)
        case .code:
            if !marks.isEmpty { let m = s.mutableCopy() as! NSMutableParagraphStyle; m.paragraphSpacing = 2; put(mark, m) }
            s.headIndent = 0; s.firstLineHeadIndent = 0; s.lineSpacing = 3; s.paragraphSpacing = 0; let lines = b.text.components(separatedBy: "\n")
            for n in stride(from: 0, to: lines.count, by: Self.together) { // long code is made of short boxes that touch, like a table
                let u = Self.box(), end = n + Self.together >= lines.count; u.backgroundColor = Self.fill; for e in [NSRectEdge.minX, .maxX] + (n == 0 ? [.minY] : []) + (end ? [.maxY] : []) { u.setWidth(12, type: .absoluteValueType, for: .padding, edge: e) }
                if end { u.setWidth(14, type: .absoluteValueType, for: .margin, edge: .maxY) }; if depth > 0 { u.setWidth(depth, type: .absoluteValueType, for: .margin, edge: .minX) }
                s.textBlocks = boxes + [u]; put(NSAttributedString(string: lines[n..<min(lines.count, n + Self.together)].joined(separator: "\n"), attributes: [.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular), .foregroundColor: Self.ink]), s.copy() as! NSParagraphStyle)
            }
        case .table(let sides): if !marks.isEmpty { put(mark, s) }; return table(b.rows, sides, boxes, depth)
        }
        return true
    }
    /// A table with one cell: macOS skips the ones that are not on the screen, which it does not do with a plain `NSTextBlock` (measured: 60 ms and not 10 s to go through long code).
    private static func box() -> NSTextBlock { let t = NSTextTable(); t.numberOfColumns = 1; t.layoutAlgorithm = .fixedLayoutAlgorithm; t.setContentWidth(100, type: .percentageValueType); return NSTextTableBlock(table: t, startingRow: 0, rowSpan: 1, startingColumn: 0, columnSpan: 1) }
    private func quote() -> NSTextBlock { let q = Self.box(); q.setBorderColor(Self.line); q.setWidth(3, type: .absoluteValueType, for: .border, edge: .minX); q.setWidth(14, type: .absoluteValueType, for: .padding, edge: .minX); return q }

    // MARK: Tables

    private func table(_ rows: [[[MarkPiece]]], _ sides: [MarkTable.Side], _ boxes: [NSTextBlock], _ depth: CGFloat) -> Bool {
        if rows.count * sides.count > Self.mostCells { return false }
        var wide = [CGFloat](repeating: 0, count: sides.count), least = wide // how wide a column would like to be, and its longest word
        for (n, r) in rows.enumerated() { for (c, cell) in r.enumerated() { let t = cell.map(\.text).joined(), k: CGFloat = n == 0 ? 1.08 : 1; wide[c] = max(wide[c], Self.width(t) * k, 14); least[c] = max(least[c], min(110, (t.split(separator: " ").map { Self.width(String($0)) }.max() ?? 0) * k), 14) } }
        let room = Self.narrow - depth - CGFloat(boxes.count) * 17; var size: CGFloat = 14, side: CGFloat = 12
        func floor() -> [CGFloat] { least.map { $0 * size / 14 + side * 2 + 2 } }
        if floor().reduce(0, +) > room { size = 12; side = 6 }; if floor().reduce(0, +) > room { return list(rows, boxes, depth) } // smaller letters first
        let low = floor(), wish = wide.map { $0 * size / 14 + side * 2 + 2 }, fits = wish.reduce(0, +) <= room, more = zip(wish, low).map { min($0, 440) - min($1, 440) }, spare = room - low.reduce(0, +), all = max(1, more.reduce(0, +)), shares = fits ? wish : zip(low, more).map { $0 + spare * $1 / all }, sum = shares.reduce(0, +)
        var t = NSTextTable(), outer = boxes
        for (n, r) in rows.enumerated() {
            if n % Self.together == 0 {
                t = NSTextTable(); t.numberOfColumns = sides.count; t.layoutAlgorithm = .fixedLayoutAlgorithm; t.collapsesBorders = true; t.hidesEmptyCells = false; t.setContentWidth(fits ? sum : 100, type: fits ? .absoluteValueType : .percentageValueType)
                if depth > 0 { let i = Self.box(); i.setWidth(depth, type: .absoluteValueType, for: .padding, edge: .minX); outer = boxes + [i] }
            }
            for (c, cell) in r.enumerated() {
                let b = NSTextTableBlock(table: t, startingRow: n % Self.together, rowSpan: 1, startingColumn: c, columnSpan: 1); b.setBorderColor(Self.line); b.setWidth(1, type: .absoluteValueType, for: .border)
                for e in [NSRectEdge.minY, .maxY] { b.setWidth(6, type: .absoluteValueType, for: .padding, edge: e) }; for e in [NSRectEdge.minX, .maxX] { b.setWidth(side, type: .absoluteValueType, for: .padding, edge: e) }
                if n > 0, n % Self.together == 0 { b.setWidth(0, type: .absoluteValueType, for: .border, edge: .minY) }
                b.setContentWidth(shares[c] / sum * 100, type: .percentageValueType)
                let s = NSMutableParagraphStyle(); s.lineSpacing = 3; s.textBlocks = outer + [b]; s.alignment = sides[c] == .right ? .right : sides[c] == .middle ? .center : .natural
                let x = NSMutableAttributedString(attributedString: Self.letters(cell, size, n == 0 ? .semibold : .regular)); x.append(NSAttributedString(string: "\n", attributes: [.font: Self.font(size)])); x.addAttribute(.paragraphStyle, value: s, range: NSRange(location: 0, length: x.length)); out.append(x)
            }
        }
        let s = NSMutableParagraphStyle(); s.maximumLineHeight = 14; s.textBlocks = boxes; out.append(NSAttributedString(string: "\n", attributes: [.font: Self.font(10), .paragraphStyle: s])); return true // the space under it
    }
    /// A table with too many columns for a narrow window: each row is a box, with the name of the column before each value.
    private func list(_ rows: [[[MarkPiece]]], _ boxes: [NSTextBlock], _ depth: CGFloat) -> Bool {
        let head = rows.first ?? [], body = rows.count > 1 ? Array(rows.dropFirst()) : [Array(repeating: [], count: head.count)]
        for (n, r) in body.enumerated() {
            let b = Self.box(); b.setBorderColor(Self.line); b.setWidth(1, type: .absoluteValueType, for: .border); b.setWidth(10, type: .absoluteValueType, for: .padding); b.setWidth(n == body.count - 1 ? 16 : 6, type: .absoluteValueType, for: .margin, edge: .maxY); if depth > 0 { b.setWidth(depth, type: .absoluteValueType, for: .margin, edge: .minX) }
            let s = NSMutableParagraphStyle(); s.lineSpacing = 2; s.paragraphSpacing = 3; s.headIndent = 14; s.textBlocks = boxes + [b]
            for (c, cell) in r.enumerated() { let x = NSMutableAttributedString(attributedString: Self.letters(head[c], 13, .semibold)); x.append(NSAttributedString(string: x.length > 0 ? ":  " : "", attributes: [.font: Self.font(13), .foregroundColor: Self.soft])); x.append(Self.letters(cell, 13)); x.append(NSAttributedString(string: "\n", attributes: [.font: Self.font(13)])); x.addAttribute(.paragraphStyle, value: s, range: NSRange(location: 0, length: x.length)); out.append(x) }
        }
        return true
    }
    /// About how wide a text is, without laying it out.
    private static func width(_ t: String) -> CGFloat { t.unicodeScalars.reduce(0) { $0 + ($1.value > 0x2E80 ? 15 : $1.properties.isUppercase ? 10 : 7.9) } }

    // MARK: Letters

    private static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont { .systemFont(ofSize: size, weight: weight) }
    private static func letters(_ pieces: [MarkPiece], _ size: CGFloat, _ weight: NSFont.Weight = .regular, _ colour: NSColor = ink) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for p in pieces {
            var f = p.style.contains(.code) ? NSFont.monospacedSystemFont(ofSize: size * 0.86, weight: p.style.contains(.bold) ? .bold : weight) : font(size, p.style.contains(.bold) ? .bold : weight), text = p.text
            if p.style.contains(.italic) || p.style.contains(.picture) { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }; if p.style.contains(.picture) { text = String(localized: "Picture: \(text)") }
            var a: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: p.style.contains(.link) ? blue : p.style.contains(.picture) ? soft : colour]
            if p.style.contains(.code) { a[.backgroundColor] = fill }; if p.style.contains(.strike) { a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            out.append(NSAttributedString(string: text, attributes: a))
        }
        return out
    }
}
