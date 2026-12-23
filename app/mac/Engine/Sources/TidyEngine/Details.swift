import Foundation

// The facts on your papers, side by side. What is not printed, or not clear, stays empty: an empty box is better than a wrong one.

public struct DetailRow: Identifiable, Hashable, Sendable {
    public var card: Card; public var name: String; public var type: String; public var kind: String; public var who = ""; public var day = ""; public var amount: Money? = nil; public var number = ""; public var due = ""; public var expires = ""
    public var id: String { card.path }
}
public enum DetailColumn: String, CaseIterable, Sendable { case name, type, who, day, amount, number, due, expires }

// MARK: The number of a bill, an invoice or a policy

private let NO = #"\.? ?(?:number|num\b\.?|no\b\.?|nr\b\.?|id\b|#)"#
private let NUMBER_NAMES: [String: String] = [
    "invoice": "(?:(?:tax|gst|proforma|pro-forma|sales) )?inv(?:oice)?\(NO)|(?:rechnungs|re)(?:nummer|-?nr\\.?)|número de factura|numéro de facture|(?:चालान|बीजक) (?:संख्या|नंबर|क्रमांक)",
    "bill": "(?:bill|cash memo|memo)\(NO)|बिल (?:संख्या|नंबर|क्रमांक)", "receipt": "receipt\(NO)|रसीद (?:संख्या|नंबर|क्रमांक)", "policy": "(?:policy|polizze[n]?|police[n]?)\(NO)|पॉलिसी (?:संख्या|नंबर|क्रमांक)", "order": "order\(NO)",
    "booking": "pnr(?:\(NO))?|(?:booking|reservation|confirmation|ticket)\(NO)", "agreement": "agreement\(NO)", "quote": "(?:quotation|quote|estimate)\(NO)", "credit": "credit note\(NO)"]
/// Which numbers a kind of paper has, the best first. Kinds that are not here never show one: identity papers, bank statements, tax papers, payments.
private let NUMBERS_OF: [String: [String]] = ["invoice": ["invoice", "bill"], "receipt": ["receipt", "bill", "invoice", "order"], "bill": ["bill", "invoice"], "insurance": ["policy"], "ticket": ["booking"], "hotel": ["booking"], "contract": ["agreement"]]
private let VALUE = #"((?:(?!date|dated|no|of|and|page)[a-z]{2,5} (?=\d))?(?=[a-z/._-]*\d)[a-z0-9](?:[a-z0-9/_-]|\.(?=[a-z0-9]))*)"#
/// "For invoice no 77" and "previous bill no 12" are the numbers of another paper.
private let OTHER = #"(?:\b(?:for|against|per|vide|ref(?:erence)?\.?|previous|prev\.?|original|old|last|earlier|see|customer|vendor|purchase|with|of|to|and)\.?\s*:?\s*(?:your |our |the |tax )?)$"#
private let rxOther = Rx(any: OTHER), rxNames = NUMBER_NAMES.mapValues { Rx(any: "(?<![\\p{L}\\d])(?:\($0))") }, rxAfter = Rx(any: "^\\s*[:#.–=-]*\\s*\(VALUE)(?=$|[\\s,;)])"), rxAlone = Rx(any: "^#?\(VALUE)$")
private let rxHeading = ["invoice": Rx(any: "^(?:tax )?invoice\\s*[:#-]?\\s*\(VALUE)$"), "bill": Rx(any: "^bill\\s*[:#-]?\\s*\(VALUE)$"), "receipt": Rx(any: "^receipt\\s*[:#-]?\\s*\(VALUE)$"), "quote": Rx(any: "^(?:quotation|quote|estimate)\\s*[:#-]?\\s*\(VALUE)$")]
private let rxCells = Rx(#"\t+| {2,}|\s*\|\s*"#), rxNoNumber = Rx(any: #"^(?:\d{1,4}[-/.]\d{1,2}[-/.]\d{1,4}|\d{1,2}[-/ ][a-z]{3,9}[-/ ,]\d{2,4}|\d+\.\d{2}|(?:19|20)\d\d|\d{1,2}(?:st|nd|rd|th)|[a-z]{5}\d{4}[a-z]|\d{2}[a-z]{5}\d{4}[a-z]\w{3})$"#), rxQuote = Rx(any: #"\b(?:quotation|estimate|quote)\b"#), rxCredit = Rx(any: #"\bcredit note\b"#)
private let rxBare = Rx(any: "^(?:sl\\.? ?|serial )?(?:no|nr)\\b\\.?\\s*[:#-]?\\s*(?:\(VALUE))?(?=$|\\s)"), rxDateName = Rx(any: #"\b(?:date|dated|dt|datum|तारीख|दिनांक)\b|तारीख|दिनांक"#)
private let rxMore = Rx(any: #"^\s?\d[\w/-]*"#), rxDateAhead = Rx(any: #"^\s?(?:\d{1,4}[-/.]\d{1,2}[-/.]\d{1,4}|\d{1,2}(?:st|nd|rd|th)?[ -][a-z]{3,9}|\d{1,2}:\d{2})"#)

public func paperNumber(_ c: Card) -> String? {
    guard var want = NUMBERS_OF[c.kind], c.text.count > 11 else { return nil }
    let lines = asciiDigits(c.text.head(8000).precomposedStringWithCanonicalMapping).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, top = lines.prefix(8).joined(separator: "\n")
    if rxCredit.test(top) { want = ["credit"] } else if c.kind == "invoice", rxQuote.test(lines.prefix(4).joined(separator: "\n")), !rxNames["invoice"]!.test(top) { want = ["quote"] }
    func cells(_ l: String) -> [String] { rxCells.sub(l, "\u{1}").split(separator: "\u{1}").map(String.init) }
    func good(_ v: String) -> Bool { v.count <= 30 && !rxNoNumber.test(v) }
    let table = lines.map(cells)
    for w in want {
        var got: [String: String] = [:], unclear = false; let rx = rxNames[w]!
        for (i, row) in table.enumerated() { for (k, cell) in row.enumerated() {
            if row.count == 1, i < 12, let h = rxHeading[w]?.first(cell), good(h[1]) { got[h[1].uppercased()] = h[1]; continue }
            for h in rx.all(cell) {
                let ns = cell as NSString; if rxOther.test(ns.substring(to: h.at)) { continue }; let rest = ns.substring(from: h.end)
                if let v = rxAfter.first(rest) { let tail = (rest as NSString).substring(from: v.end); if good(v[1]), !rxMore.test(tail) || rxDateAhead.test(tail) { got[v[1].uppercased()] = v[1] } else if !good(v[1]) { continue } else { unclear = true } }
                else if rest.trimmingCharacters(in: CharacterSet(charactersIn: " :#.-")).isEmpty { // the number stands beside the name, or below it
                    var v: String?; if k + 1 < row.count, let x = rxAlone.first(row[k + 1]) { v = x[1] } else if i + 1 < table.count, table[i + 1].count == row.count, let x = rxAlone.first(table[i + 1][k]) { v = x[1] }
                    if let v, good(v) { got[v.uppercased()] = v }
                }
            }
        } }
        if unclear || got.count > 1 { return nil }; if let v = got.first?.value { return v }
    }
    // Only "No. 418", with the date beside it or below it, near the top.
    guard ["invoice", "receipt", "bill"].contains(c.kind), want != ["credit"] else { return nil }; var bare = Set<String>()
    for (i, row) in table.prefix(14).enumerated() where rxDateName.test(row.joined(separator: " ")) || i + 1 < table.count && table[i + 1].first.map({ rxDateName.first($0)?.at == 0 }) == true {
        for (k, cell) in row.enumerated() { if let h = rxBare.first(cell) { let v = h.has(1) ? h[1] : k + 1 < row.count ? rxAlone.first(row[k + 1])?[1] ?? "" : "", tail = (cell as NSString).substring(from: h.end); if !v.isEmpty, good(v), !rxMore.test(tail) || rxDateAhead.test(tail) { bare.insert(v) } } }
    }
    return bare.count == 1 ? bare.first : nil
}

// MARK: The table

private let rxCardNo = Rx(#"(?<!\d)\d{4}([ _-]?)\d{4}\1\d{4}(?!\d)"#), rxPan = Rx(any: #"(?<![a-z0-9])[a-z]{5}\d{4}[a-z](?![a-z0-9])"#), rxLongNo = Rx(any: #"(?<![a-z0-9])[a-z]{0,3}\d(?:[ _-]?\d){6,}(?![a-z0-9])"#)
/// A file name without the number of an identity paper or an account in it.
public func nameWithoutNumbers(_ c: Card) -> String {
    let stem = stemOf(c.name), end = String(c.name.dropFirst(stem.count)); var s = rxPan.sub(stem, "••••"); if s.contains(" ") || s.contains("-") || s.contains("_") { s = rxCardNo.sub(s) { h in h[1].isEmpty ? h[0] : "••••" } }
    if ["identity", "statement"].contains(c.kind) { s = rxLongNo.sub(s) { h in dateInName(h[0]) == nil ? "••••" : h[0] } }
    return s + end
}
private let NOT_PAPERS: Set<String> = ["book", "study", "paper", "presentation", "spreadsheet"]
public func detailRows(_ cards: [Card], book: MoneyBook, dates: [String: PaperDates], numbers: [String: String]) -> [DetailRow] {
    cards.compactMap { c in
        let x = dates[c.path], line = book.line(c.path), counted = line.map { [.spent, .toPay, .cameBack].contains($0.place) } ?? false
        guard c.kind == "note" ? counted || x?.due != nil || x?.expires != nil : KINDS[c.kind]?.isPaper == true && !NOT_PAPERS.contains(c.kind) else { return nil }
        var r = DetailRow(card: c, name: nameWithoutNumbers(c), type: c.label, kind: c.kind)
        r.who = c.sender ?? (line?.card.path == c.path ? line?.who : nil) ?? ""; r.day = c.date ?? (counted && line?.card.path == c.path ? line?.day : nil) ?? ""
        r.amount = x?.isCardBill == true ? x?.cardBill : counted && line?.card.path == c.path ? line?.amount : PAID_KINDS.contains(c.kind) || c.kind == "payslip" ? c.amount : nil
        r.number = numbers[c.path] ?? ""; r.due = x?.due ?? ""; r.expires = x?.expires ?? ""; if r.day == r.expires { r.day = "" }; return r // the only date on it is the one it runs out
    }
}
/// The rows of one type with all the words, in the order of one column. Empty boxes come last, whichever way it is sorted.
public func pickDetails(_ l: [DetailRow], kind: String?, words: String, by: DetailColumn, up: Bool) -> [DetailRow] {
    let w = fold(words).split(separator: " ").map(String.init)
    var out = l.filter { r in
        guard kind == nil || r.kind == kind else { return false }; if w.isEmpty { return true }
        let hay = fold([r.name, r.type, r.who, r.number, r.amount.map { "\($0.text) \($0.text.replacingOccurrences(of: ",", with: ""))" } ?? "", r.day, r.day.isEmpty ? "" : niceDate(r.day), r.due.isEmpty ? "" : niceDate(r.due), r.expires.isEmpty ? "" : niceDate(r.expires)].joined(separator: " ")); return w.allSatisfy(hay.contains)
    }
    if by == .amount { // amounts of different currencies are not compared: the most used currency comes first
        let n = Dictionary(grouping: out.compactMap { $0.amount?.sign }) { $0 }.mapValues(\.count); func rank(_ r: DetailRow) -> (Int, String) { r.amount.map { (-(n[$0.sign] ?? 0), $0.sign) } ?? (1, "") }
        out.sort { a, b in let x = rank(a), y = rank(b); if x != y { return x < y }; let p = a.amount?.value ?? 0, q = b.amount?.value ?? 0; return p == q ? a.id < b.id : up ? p < q : p > q }; return out
    }
    func key(_ r: DetailRow) -> String { switch by { case .name: r.name; case .type: r.type; case .who: r.who; case .day: r.day; case .number: r.number; case .due: r.due; case .expires: r.expires; case .amount: "" } }
    let k = out.map { ($0, key($0)) }; return k.sorted { a, b in if a.1.isEmpty != b.1.isEmpty { return b.1.isEmpty }; let o = a.1.compare(b.1, options: [.caseInsensitive, .numeric]); return o == .orderedSame ? a.0.id < b.0.id : (o == .orderedAscending) == up }.map(\.0)
}
public func detailsCSV(_ l: [DetailRow]) -> String {
    "\u{FEFF}" + (["File,Type,From,Date,Amount,Currency,Number,Due date,Runs out"] + l.map { r in [r.name, r.type, r.who, r.day, r.amount.map { String(format: "%.2f", $0.value) } ?? "", r.amount?.sign.trimmingCharacters(in: .whitespaces) ?? "", r.number, r.due, r.expires].map(csvField).joined(separator: ",") }).joined(separator: "\r\n") + "\r\n"
}
