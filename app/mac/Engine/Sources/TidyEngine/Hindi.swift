import Foundation

// Text in pictures, joined from two readers. macOS reads digits and Latin letters very well and no Hindi at all;
// Tesseract reads Hindi well and mixes up digits. So each one gives the part it is good at.

/// One word on a page, with its place: 0 to 1, from the top left corner.
public struct SeenWord: Equatable, Sendable {
    public var text: String
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var sure: Double
    public init(_ text: String, x: Double, y: Double, w: Double, h: Double, sure: Double = 1) { self.text = text; self.x = x; self.y = y; self.w = w; self.h = h; self.sure = sure }
    var midY: Double { y + h / 2 }
}
private func isHindi(_ u: Unicode.Scalar) -> Bool { (0x0900...0x097F).contains(u.value) }
private func isHindiMark(_ u: Unicode.Scalar) -> Bool { (0x093A...0x094F).contains(u.value) && u.value != 0x093D || (0x0900...0x0903).contains(u.value) }
public func hindiLetters(_ s: String) -> Int { s.unicodeScalars.filter { (0x0904...0x0939).contains($0.value) }.count }

/// Some PDFs keep Hindi letters in the order they are drawn, not the order they are read. Then vowel signs stand alone or in the wrong place.
public func brokenHindi(_ t: String) -> Bool {
    var letters = 0, bad = 0; var last: Unicode.Scalar = " "
    for u in t.unicodeScalars.prefix(6000) {
        if (0x0904...0x0939).contains(u.value) { letters += 1 }
        if u.value == 0xFFFD || (0xE000...0xF8FF).contains(u.value) || u.value == 0x25CC { bad += 1 }
        if isHindiMark(u), !isHindi(last) { bad += 1 } // a sign with no letter before it
        else if (0x093E...0x094C).contains(u.value), (0x093E...0x094D).contains(last.value) { bad += 1 } // two signs on one letter
        last = u
    }
    return letters >= 6 && Double(bad) / Double(letters) > 0.03
}

/// Tesseract's table: level, page, block, par, line, word, left, top, width, height, conf, text.
public func wordsFromTSV(_ s: String, width: Int, height: Int) -> [SeenWord] {
    let W = Double(max(1, width)), H = Double(max(1, height))
    return s.split(separator: "\n").compactMap { l in
        let c = l.split(separator: "\t", omittingEmptySubsequences: false); guard c.count >= 12, c[0] == "5", let x = Double(c[6]), let y = Double(c[7]), let w = Double(c[8]), let h = Double(c[9]) else { return nil }
        let t = c[11].trimmingCharacters(in: .whitespaces); return t.isEmpty ? nil : SeenWord(t, x: x / W, y: y / H, w: w / W, h: h / H, sure: (Double(c[10]) ?? 0) / 100)
    }
}
private let rxNumber = Rx(#"^[₹$€£(+\-]*\d[\d,.:/\-–%)xX]*$"#)
private func isNumber(_ s: String) -> Bool { rxNumber.test(s) }

/// Hindi words from one reader and numbers from the other. Nil when there is not enough Hindi on the page to be worth it.
public func joinReadings(mac: [SeenWord], hindi: [SeenWord]) -> String? {
    let good = hindi.filter { $0.sure >= 0.45 && hindiLetters($0.text) > 0 }
    guard good.reduce(0, { $0 + hindiLetters($1.text) }) >= 12 else { return nil }
    // On an English page this reader sees Hindi letters here and there. On a Hindi page most of its words are sure ones.
    guard Double(good.count) >= 0.15 * Double(hindi.count) else { return nil }
    func over(_ a: SeenWord, _ b: SeenWord) -> Bool { min(a.x + a.w, b.x + b.w) - max(a.x, b.x) > 0.3 * min(a.w, b.w) && min(a.y + a.h, b.y + b.h) - max(a.y, b.y) > 0.3 * min(a.h, b.h) }
    // From macOS: numbers, and Latin words that do not lie on a Hindi word.
    let numbers = mac.filter { isNumber($0.text) }, latin = mac.filter { w in !isNumber(w.text) && w.sure > 0.5 && w.text.count > 2 && w.text.unicodeScalars.allSatisfy { $0.isASCII } && !good.contains { over($0, w) } }
    var all = numbers.filter { n in !good.contains { hindiLetters($0.text) > 1 && over($0, n) } } + latin
    for w in hindi where w.sure >= 0.45 || hindiLetters(w.text) > 0 {
        if ["र", "₹", "¥", "र.", "रै", "रे"].contains(w.text) { if let i = all.indices.filter({ all[$0].text.first?.isNumber == true && abs(all[$0].midY - w.midY) < max(w.h, all[$0].h) * 0.8 && all[$0].x > w.x && all[$0].x - (w.x + w.w) < 0.06 }).min(by: { all[$0].x < all[$1].x }) { all[i].text = "₹" + all[i].text }; continue }
        if hindiLetters(w.text) > 0 ? w.sure >= 0.3 : !all.contains(where: { over($0, w) }) { all.append(w) }
    }
    return linesOf(all)
}
/// Words on one level make one line, so "Total" and its amount stay together.
public func linesOf(_ words: [SeenWord]) -> String {
    var lines: [(y: Double, h: Double, parts: [SeenWord])] = []
    for w in words.sorted(by: { $0.midY < $1.midY }) { if let k = lines.indices.last, abs(lines[k].y - w.midY) < max(min(lines[k].h, w.h), 0.012) * 0.75 { let n = Double(lines[k].parts.count); lines[k].y = (lines[k].y * n + w.midY) / (n + 1); lines[k].h = max(lines[k].h, w.h); lines[k].parts.append(w) } else { lines.append((w.midY, w.h, [w])) } }
    return lines.map { l in let p = l.parts.sorted { $0.x < $1.x }; var s = ""; for (i, w) in p.enumerated() { if i > 0 { s += w.x - (p[i - 1].x + p[i - 1].w) > 0.05 ? "  " : " " }; s += w.text }; return s }.joined(separator: "\n")
}
