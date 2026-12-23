import Foundation

// Text out of Word, Excel, PowerPoint, OpenDocument and e-book files, and out of plain text.

private let rxTag = Rx(#"<[^>]*>"#), rxPara = Rx(#"</w:p>|<w:br[^>]*>|</a:p>|</text:p>|</text:h>|</p>|</h\d>|<br\s*/?>|</li>|</div>|</tr>"#), rxTab = Rx(#"<w:tab/>|</w:tc>|</table:table-cell>|</td>"#), rxScript = Rx(any: #"(?s)<(script|style|head)\b.*?</\1>"#), rxManyLines = Rx(#"[ \t]*\n\s*\n+"#), rxEntity = Rx(#"&#(x?)([0-9a-fA-F]+);"#)
public func plain(xml: String) -> String {
    var s = rxTag.sub(rxTab.sub(rxPara.sub(rxScript.sub(xml, " "), "\n"), "\t"), "")
    s = entities(s)
    return rxManyLines.sub(s, "\n").trimmingCharacters(in: .whitespacesAndNewlines)
}
/// "&amp;" and its like, as the letters they stand for.
func entities(_ x: String) -> String {
    guard x.contains("&") else { return x }; var s = x
    for (a, b) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&nbsp;", " "), ("&middot;", "·"), ("&mdash;", "—"), ("&ndash;", "–"), ("&rsquo;", "’"), ("&lsquo;", "‘"), ("&ldquo;", "“"), ("&rdquo;", "”"), ("&hellip;", "…")] { s = s.replacingOccurrences(of: a, with: b) }
    return rxEntity.sub(s) { h in UInt32(h[2], radix: h[1].isEmpty ? 10 : 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? "" }.replacingOccurrences(of: "&amp;", with: "&")
}
private let rxCoreTitle = Rx(#"<(?:dc|cp):title[^>]*>([^<]+)</"#), rxHeading = Rx(#"(?s)<w:p\b(?:(?!</w:p>).)*?<w:pStyle w:val="(?:Title|Heading1)"/>.*?</w:p>"#), rxSI = Rx(#"(?s)<si\b[^>]*>(.*?)</si>"#), rxCell = Rx(#"(?s)<c\b([^>]*?)(?:/>|>(.*?)</c>)"#), rxRow = Rx(#"(?s)<row\b[^>]*>(.*?)</row>"#), rxV = Rx(#"(?s)<v>(.*?)</v>"#), rxT = Rx(#"(?s)<t[^>]*>(.*?)</t>"#), rxPh = Rx(#"(?s)<p:sp>(?:(?!</p:sp>).)*?type="(?:ctrTitle|title)".*?</p:sp>"#), rxNum = Rx(#"(\d+)\.xml$"#)

public func readOffice(_ data: Data, ext: String) -> Reading {
    var r = Reading()
    guard let z = ZipReader(data) else { r.problem = "it is damaged, or locked with a password"; return r }
    if z.entries.contains(where: { $0.name == "EncryptedPackage" || $0.name == "META-INF/encryption.xml" }) && ext != "epub" { r.locked = true; return r }
    r.title = z.text("docProps/core.xml").flatMap { rxCoreTitle.first($0) }.map { plain(xml: $0[1]) }
    let CAP = 200_000
    func order(_ prefix: String) -> [String] { z.entries.map(\.name).filter { $0.hasPrefix(prefix) && $0.hasSuffix(".xml") }.sorted { (Int(rxNum.first($0)?[1] ?? "0") ?? 0) < (Int(rxNum.first($1)?[1] ?? "0") ?? 0) } }
    switch ext {
    case "docx":
        guard let x = z.text("word/document.xml") else { r.problem = "it has no text part"; return r }
        r.text = String(plain(xml: x).prefix(CAP))
        if let h = rxHeading.first(String(x.prefix(400_000))) { let t = plain(xml: h[0]); if !t.isEmpty { r.title = t } }
        if goodTitle(r.title) == nil { r.title = headline(r.text) } // many people make a heading by hand, without the heading style
    case "xlsx":
        let shared = z.text("xl/sharedStrings.xml").map { rxSI.all($0).map { rxT.all($0[1]).map { plain(xml: $0[1]) }.joined() } } ?? []
        var lines: [String] = []
        for s in order("xl/worksheets/sheet").prefix(4) { guard let x = z.text(s) else { continue }
            for row in rxRow.all(String(x.prefix(3_000_000))).prefix(400) {
                let cells = rxCell.all(row[1]).map { c -> String in if c[1].contains(#"t="s""#), let i = Int(rxV.first(c[2])?[1] ?? ""), i < shared.count { return shared[i] }; return plain(xml: (rxV.first(c[2]) ?? rxT.first(c[2]))?[1] ?? "") }
                let l = cells.joined(separator: "\t"); if !squash(l).isEmpty { lines.append(l) }
            } }
        r.text = String(lines.joined(separator: "\n").prefix(CAP))
        if r.title == nil { r.title = lines.first.flatMap { goodTitle($0.split(separator: "\t").count == 1 ? $0 : nil) } }
    case "pptx":
        let slides = order("ppt/slides/slide"); r.pages = slides.count
        var parts: [String] = []
        for (i, s) in slides.prefix(80).enumerated() { guard let x = z.text(s) else { continue }; if i == 0, let t = rxPh.first(x) { let p = squash(plain(xml: t[0])); if !p.isEmpty { r.title = p } }; parts.append(plain(xml: x)) }
        r.text = String(parts.joined(separator: "\n\n").prefix(CAP))
        if r.title == nil { r.title = parts.first.flatMap { $0.split(separator: "\n").first.map(String.init) } }
    case "epub":
        let opf = z.entries.first { $0.name.hasSuffix(".opf") }.flatMap { z.read($0) }.map { String(decoding: $0, as: UTF8.self) } ?? ""
        r.title = rxCoreTitle.first(opf).map { plain(xml: $0[1]) }
        var t = ""; for e in z.entries where [".xhtml", ".html", ".htm"].contains(where: e.name.hasSuffix) { if let b = z.read(e) { t += plain(xml: String(decoding: b, as: UTF8.self)) + "\n" }; if t.count > CAP { break } }
        r.text = String(t.prefix(CAP))
    default: // odt, ods, odp
        if let x = z.text("content.xml") { r.text = String(plain(xml: x).prefix(CAP)) }
        if r.title == nil { r.title = z.text("meta.xml").flatMap { rxCoreTitle.first($0) }.map { plain(xml: $0[1]) } }
    }
    return r
}

/// Plain text files, whatever way their letters are stored.
public func readText(_ data: Data, ext: String) -> Reading {
    var r = Reading(); let web = WEB_ENDINGS.contains(ext), d = data.prefix(web ? WEB_CAP : 400_000)
    if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]) { r.text = String(data: d, encoding: .utf16) ?? "" } else {
        if d.prefix(4000).contains(0) { r.problem = "it is not plain text"; return r }
        r.text = String(data: d, encoding: .utf8) ?? String(decoding: d, as: UTF8.self)
        if r.text.contains("\u{FFFD}"), let l = String(data: d, encoding: .windowsCP1252) ?? String(data: d, encoding: .isoLatin1) { r.text = l }
    }
    if web || ["txt", "md", "markdown"].contains(ext) && isWebPage(r.text) { let p = webPage(r.text); r.title = goodTitle(p.title) ?? goodTitle(p.heads.first); r.text = p.text.isEmpty ? "" : String(p.told.prefix(200_000)); return r }
    r.text = r.text.replacingOccurrences(of: "\r\n", with: "\n")
    let lines = r.text.split(separator: "\n").prefix(40).map(String.init)
    if ["md", "markdown", "org"].contains(ext) { r.title = lines.first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)) } }
    if r.title == nil, ["md", "markdown", "txt"].contains(ext) { r.title = lines.first.flatMap { $0.count < 90 ? $0 : nil } }
    return r
}

/// The most frequent use of a table: what a CSV holds, said by its column names.
public func csvTitle(_ text: String) -> String? {
    guard let head = text.split(separator: "\n").first, head.contains(",") || head.contains("\t") else { return nil }
    let cols = head.split(whereSeparator: { ",;\t".contains($0) }).map { squash($0.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))) }.filter { $0.count > 1 && $0.count < 24 }
    return cols.count >= 2 ? cap1(cols.prefix(3).joined(separator: ", ")) + " table" : nil
}
