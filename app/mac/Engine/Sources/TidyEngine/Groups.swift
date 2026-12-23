import Foundation

// Files that belong together: trips, tax years, receipts by month, study topics and days in photos.

public struct Pile: Identifiable, Hashable, Sendable {
    public enum Sort: String, Sendable, CaseIterable { case trip, tax, receipts, study, day }
    public var id: String; public var sort: Sort; public var title: String; public var detail: String; public var from: String; public var to: String; public var cards: [Card]; public var totals: [Money]
}
private let MONTH_NAMES = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
public func monthName(_ ym: String) -> String { let m = Int(ym.dropFirst(5).prefix(2)) ?? 1; return "\(MONTH_NAMES[max(0, min(11, m - 1))]) \(ym.head(4))" }
private func span(_ a: String, _ b: String) -> String { a == b ? niceDate(a) : "\(niceDate(a)) to \(niceDate(b))" }
private func dayNo(_ iso: String) -> Int { Int((dateOf(iso: iso)?.timeIntervalSince1970 ?? 0) / 86400) }
public let PAID_KINDS: Set<String> = ["receipt", "invoice", "upi", "bill"]
public let TAX_KINDS: Set<String> = ["tax", "payslip", "statement", "invoice", "receipt", "bill", "insurance"]

private let rxCheckIn = Rx(#"(?:check-?in|arrival)[^\n]{0,24}$"#), rxTopic = Rx(any: #"\b(lecture|notes?|chapter|unit|week|assignment|homework|exercise|part|module|slides?|quiz|exam|paper|question|semester|sem|class|\d+)\b"#)

/// Tickets and hotel bookings that touch each other make a trip.
public func trips(_ cards: [Card], book: MoneyBook? = nil) -> [Pile] {
    let book = book ?? MoneyBook(papers: cards)
    let l = cards.filter { ["ticket", "hotel"].contains($0.kind) && $0.date != nil }.sorted { $0.date! < $1.date! }
    var groups: [[Card]] = []
    for c in l { if let last = groups.last?.last, dayNo(c.date!) - dayNo(last.date!) <= 9 { groups[groups.count - 1].append(c) } else { groups.append([c]) } }
    return groups.map { g in
        let a = g.first!.date!, b = g.last!.date!, r = g.lazy.compactMap { route($0.text) ?? route($0.name) }.first
        let paid = cards.filter { PAID_KINDS.contains($0.kind) && $0.date != nil && $0.date! >= a && $0.date! <= b && ["Uber", "Ola", "Rapido", "Airbnb", "Booking.com", "OYO", "MakeMyTrip", "Goibibo"].contains($0.sender ?? "") }
        return Pile(id: "trip-\(a)", sort: .trip, title: r.map { "Trip to \($0.to)" } ?? (g.first { $0.kind == "hotel" }?.sender.map { "Stay at \($0)" } ?? "Trip in \(monthName(a))"), detail: span(a, b), from: a, to: b, cards: g + paid, totals: book.total(g + paid))
    }.reversed()
}
public func taxYears(_ cards: [Card], startMonth: Int = 4, book: MoneyBook? = nil) -> [Pile] {
    let book = book ?? MoneyBook(papers: cards)
    return Dictionary(grouping: book.dated(cards, TAX_KINDS)) { financialYear($0.day, startMonth: startMonth) }.map { fy, x in
        let x = x.sorted { $0.day < $1.day }, s = x.map(\.card), c = s; let own = c.filter { $0.kind == "tax" }.count
        return Pile(id: "tax-\(fy)", sort: .tax, title: fy, detail: "\(c.count) papers\(own > 0 ? ", \(own) of them tax forms" : "")", from: x.first!.day, to: x.last!.day, cards: s, totals: book.paid(c))
    }.sorted { $0.id > $1.id }
}
public func receiptMonths(_ cards: [Card], book: MoneyBook? = nil) -> [Pile] {
    let book = book ?? MoneyBook(papers: cards)
    return Dictionary(grouping: book.dated(cards, PAID_KINDS)) { $0.day.head(7) }.map { ym, x in
        let x = x.sorted { $0.day < $1.day }, c = x.map(\.card)
        return Pile(id: "month-\(ym)", sort: .receipts, title: monthName(ym), detail: "\(c.count) \(c.count == 1 ? "paper" : "papers")", from: x.first!.day, to: x.last!.day, cards: c, totals: book.paid(c))
    }.sorted { $0.id > $1.id }
}
/// Notes, papers and slides that share a topic word in their titles.
public func studies(_ cards: [Card]) -> [Pile] {
    let l = cards.filter { ["study", "paper", "presentation", "book"].contains($0.kind) }
    func topic(_ c: Card) -> [String] { words(rxTopic.sub(c.title ?? stemOf(c.name), " ")).filter { $0.count > 3 && !["with", "from", "that", "this", "their", "about", "into", "introduction", "advanced", "basic"].contains($0) } }
    var by: [String: [Card]] = [:]; for c in l { for w in Set(topic(c)) { by[w, default: []].append(c) } }
    var used = Set<String>(), out: [Pile] = []
    for (w, c) in by.sorted(by: { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.key < $1.key }) {
        let fresh = c.filter { !used.contains($0.path) }; guard fresh.count >= 2 else { continue }
        fresh.forEach { used.insert($0.path) }; let s = fresh.sorted { $0.day < $1.day }
        out.append(Pile(id: "study-\(w)", sort: .study, title: cap1(w), detail: "\(fresh.count) files", from: s.first!.day, to: s.last!.day, cards: s, totals: []))
    }
    let rest = l.filter { !used.contains($0.path) }.sorted { $0.day > $1.day }
    if !rest.isEmpty { out.append(Pile(id: "study-rest", sort: .study, title: out.isEmpty ? "Study" : "Everything else you study", detail: "\(rest.count) \(rest.count == 1 ? "file" : "files")", from: rest.last!.day, to: rest.first!.day, cards: rest, totals: [])) }
    return out
}
public func photoDays(_ cards: [Card]) -> [Pile] {
    Dictionary(grouping: cards.filter { $0.kind == "photo" && ($0.takenDate ?? dateInName($0.name)) != nil }) { $0.takenDate ?? dateInName($0.name)! }.filter { $0.value.count > 1 }.map { d, c in
        let e = c.lazy.compactMap(\.event).first
        return Pile(id: "day-\(d)", sort: .day, title: e ?? niceDate(d), detail: "\(e != nil ? niceDate(d) + ", " : "")\(c.count) photos", from: d, to: d, cards: c.sorted { $0.name < $1.name }, totals: [])
    }.sorted { $0.id > $1.id }
}

// MARK: Packs to hand over: a zip of the papers with a table on top.

public func csvField(_ s: String) -> String { let t = "=+-@\t".contains(s.first ?? " ") ? "'\(s)" : s; return t.contains(where: { ",\"\n".contains($0) }) ? "\"\(t.replacingOccurrences(of: "\"", with: "\"\""))\"" : t }
/// The table: one line for each paper, then a total for each currency.
public func csv(_ cards: [Card], startMonth: Int = 4, book: MoneyBook? = nil) -> String {
    var l = ["Date,Year,Kind,From,Amount,Currency,File"]
    for c in cards.sorted(by: { $0.day < $1.day }) { l.append([c.day, financialYear(c.day, startMonth: startMonth), c.label, c.sender ?? "", c.amount.map { String(format: "%.2f", $0.value) } ?? "", c.amount?.sign.trimmingCharacters(in: .whitespaces) ?? "", c.name].map(csvField).joined(separator: ",")) }
    let t = (book ?? MoneyBook(papers: cards)).paid(cards); if !t.isEmpty { l.append("") }
    for m in t { l.append("Total,,,,\(String(format: "%.2f", m.value)),\(m.sign.trimmingCharacters(in: .whitespaces)),Paid: each payment counted once") }
    return "\u{FEFF}" + l.joined(separator: "\r\n") + "\r\n"
}
public enum PackBy: String, CaseIterable, Sendable { case month, year }
/// Makes the zip. The files themselves stay where they are. Says how many went in, and which could not be read.
public func makePack(_ cards: [Card], to path: String, by: PackBy, startMonth: Int = 4, book: MoneyBook? = nil, disk: Disk = Disk()) throws -> (count: Int, missed: [String]) {
    let z = try ZipWriter(new: path, disk: disk); var used = Set<String>(), missed: [String] = [], n = 0
    try z.add("Summary.csv", Data(csv(cards, startMonth: startMonth, book: book).utf8))
    for c in cards.sorted(by: { $0.day < $1.day }) {
        guard c.size < 400_000_000, !disk.walls.coversReally(c.path), let d = FileManager.default.contents(atPath: c.path) else { missed.append(c.name); continue }
        let f = by == .month ? c.day.head(7) : financialYear(c.day, startMonth: startMonth) + "/" + (KINDS[c.kind]?.plural.capitalized ?? "Papers"); var name = "\(f)/\(c.name)", k = 2
        while !used.insert(nameKey(name)).inserted { name = "\(f)/\(stemOf(c.name)) \(k).\(c.ext)"; k += 1 }
        try z.add(name, d, date: Date(timeIntervalSince1970: c.mtime / 1000)); n += 1
    }
    try z.finish(); return (n, missed)
}
