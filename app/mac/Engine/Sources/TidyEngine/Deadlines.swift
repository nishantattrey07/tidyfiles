import Foundation

// Dates that need you: a bill to pay, or a paper that runs out. Only a date printed beside such words counts. When it is not clear which date is meant, there is none.

public enum DeadlineSort: String, Codable, Sendable { case pay, card, expires }
public struct Deadline: Identifiable, Hashable, Sendable {
    public var card: Card; public var sort: DeadlineSort; public var day: String; public var title: String; public var amount: Money?
    /// The same file after a move. A new date on it is a new deadline.
    public var id: String { "\(card.inode)-\(Int(card.birth))-\(day)" }
}
/// What one paper says about its dates.
public struct PaperDates: Hashable, Sendable { public var due: String? = nil; public var expires: String? = nil; public var thing = ""; public var cardBill: Money? = nil; public var isCardBill = false; public init() {} }

private let rxLabel = Rx(#"(?<!after )(?<!after the )(?<!before )(?<!before the )\b((?:payment )?due (?:date|by|on)|pay(?:ment)? (?:by|before|on or before)|last date(?: of| for)?(?: payment)?|to be paid by|fällig am|zahlbar bis)\b|(देय तिथि|अंतिम तिथि)|\b((?:date of )?expir(?:y|ation)(?: date| on)?|expires?(?: on)?|valid (?:until|till|upto|up to|thru|through)|validity (?:until|till|upto|up to)|valid(?:ity)? (?:date|end)|(?:policy|cover|warranty|lease|agreement) (?:end date|ends(?: on)?)|(?:warranty|guarantee) (?:until|till|upto|up to)|gültig bis)\b|\b(valid from|(?:period of|policy|insurance|cover|lease|warranty) (?:period|insurance|cover|term)(?: from)?)\b|\b((?:[a-z]+ )?date(?: of [a-z]+)?|dated|issued(?: on)?|from)\b"#)
private let rxThing = Rx(#"\b(passport|visa|driving licen[cs]e|pollution|puc|warranty|guarantee|vehicle registration|registration certificate|health insurance|motor insurance|car insurance|travel insurance|life insurance|insurance|(?:rental|rent|lease|leave and license) agreement|agreement|membership|identity card|residence permit|permit|licen[cs]e|certificate)\b"#)
private let THINGS = ["puc": "Pollution certificate", "pollution": "Pollution certificate", "guarantee": "Warranty", "driving license": "Driving licence", "license": "Licence", "rent agreement": "Rental agreement", "leave and license agreement": "Rental agreement", "vehicle registration": "Vehicle registration"]
private let rxWarranty = Rx(#"\b(warranty|guarantee)\b"#)
private let rxNoExpiry = Rx(#"\b(gift ?card|voucher|coupon|quotation|quote|estimate|pro-?\s?forma|offer|otp|boarding|reward points|cashback)\b"#), rxCardBill = Rx(#"\b(total|minimum|min\.?) (payment |amount )?due\b"#), rxTotalDue = Rx(#"\btotal (payment |amount )?due\b"#)

/// Each name above has one of these in it. Looking for them first saves nearly all the time on long papers.
private let rxStem = Rx(#"dat|due|pa[iy]|expir|valid|until|(?:cover|lease|warranty|guarantee|agreement|insurance|policy) |issued|from|fällig|zahlbar|gültig|तिथि"#)
private func labels(_ t: String) -> [(hit: Rx.Hit, at: Int)] {
    var out: [(Rx.Hit, Int)] = [], at = 0
    for l in t.components(separatedBy: "\n") { if rxStem.test(l) { out += rxLabel.all(l).map { ($0, at + $0.at) } }; at += l.utf16.count + 1 }
    return out
}
private struct Mark { var at: Int; var end: Int; var what: Int; var day: String } // what: 0 a date, 1 due, 2 runs out, 3 a period, 4 any other date's name
private func marks(_ t: String, _ names: [(hit: Rx.Hit, at: Int)]) -> [Mark] {
    let l = names.map { h, at in Mark(at: at, end: at + h[0].utf16.count, what: h.has(1) || h.has(2) ? 1 : h.has(3) ? 2 : h.has(4) ? 3 : 4, day: "") }
    let d = findDates(t).map { Mark(at: $0.at, end: $0.at + $0.raw.utf16.count, what: 0, day: $0.iso) }
    return (l + d).sorted { $0.at < $1.at }
}
/// The date that belongs to a name. Names in a row ("Bill date  Due date") take the dates after them in the same order, and only when there are as many.
private func day(_ want: Int, _ m: [Mark], ok: (String) -> Bool) -> String? {
    var i = 0
    while i < m.count {
        guard m[i].what != 0 else { i += 1; continue }
        var names = i; while names < m.count, m[names].what != 0 { names += 1 }
        var dates = names; while dates < m.count, m[dates].what == 0, m[dates].at - m[dates - 1].end <= 60 { dates += 1 }
        let run = Array(m[i..<names]), days = Array(m[names..<dates])
        if let k = run.firstIndex(where: { $0.what == want || want == 2 && $0.what == 3 }), !days.isEmpty {
            let last = run.count - 1, near = days[0].at - run[last].end <= 40
            var hit: String?
            if near, run[k].what == 3 || run[last].what == 3 || (run.count == 2 && run[0].what == 3) { hit = days.count >= 2 ? days[1].day : nil } // from one day to another
            else if near, days.count == run.count { hit = days[k].day }
            else if near, k == last, days.count == 1, run.count == 1 || run[last].at - run[last - 1].end > 25 { hit = days[0].day } // the name before it stands alone
            if let h = hit, ok(h) { return h }
        }
        i = max(dates, names)
    }
    return nil
}
private func dayNo(_ iso: String?) -> Int? { iso.flatMap(dateOf(iso:)).map { Int(($0.timeIntervalSince1970 / 86400).rounded()) } }

public func paperDates(_ c: Card) -> PaperDates {
    var out = PaperDates(); if c.text.count < 12 || ["ticket", "hotel", "study", "book", "paper", "presentation", "spreadsheet", "resume"].contains(c.kind) { return out }
    let t = fold(rupeeSign(String(c.text.prefix(12000)))); let names = labels(t); guard !names.isEmpty else { return out }; let m = marks(t, names), from = dayNo(c.date)
    out.due = day(1, m) { d in guard let a = from, let b = dayNo(d) else { return true }; return b >= a && b - a <= 120 }
    if out.due != nil, rxCardBill.test(t), c.kind == "statement" || t.contains("statement") { out.isCardBill = true; out.cardBill = t.split(separator: "\n").lazy.map(String.init).filter(rxTotalDue.test).compactMap { findAmounts($0).last { !$0.money.sign.isEmpty }?.money }.first }
    let top = t.split(separator: "\n").prefix(12).joined(separator: "\n"), thing = rxThing.all(top).map { $0[1] }.max { $0.count < $1.count }, buy = PAID_KINDS.contains(c.kind)
    if buy ? rxWarranty.test(t) : ["identity", "insurance", "contract", "certificate"].contains(c.kind) || thing != nil, buy || !rxNoExpiry.test(top) {
        let use = buy ? String(t[(t.range(of: "warranty") ?? t.range(of: "guarantee"))!.lowerBound...]) : t // on a receipt, only what is said about the warranty
        if let d = day(2, buy ? marks(use, labels(use)) : m, ok: { d in guard let a = from, let b = dayNo(d) else { return true }; return b >= a }) { out.expires = d; let k = buy ? "warranty" : thing ?? ""; out.thing = k.isEmpty ? c.label : THINGS[k] ?? k.prefix(1).uppercased() + k.dropFirst() }
    }
    return out
}
/// Bills without a payment, card bills and papers that run out, the nearest first. Copies of one paper are one deadline.
public func deadlines(_ book: MoneyBook, _ cards: [Card], _ dates: [String: PaperDates]) -> [Deadline] {
    var out: [Deadline] = []
    for l in book.lines where l.place == .toPay { if let d = ([l.card] + l.with).lazy.compactMap({ dates[$0.path]?.due }).first { out.append(Deadline(card: l.card, sort: .pay, day: d, title: l.who ?? l.card.name, amount: l.amount)) } }
    for c in cards { guard let x = dates[c.path] else { continue }
        if x.isCardBill, let d = x.due, book.line(c.path)?.place == .notCounted { out.append(Deadline(card: c, sort: .card, day: d, title: c.sender ?? c.name, amount: x.cardBill)) }
        if let d = x.expires { out.append(Deadline(card: c, sort: .expires, day: d, title: [x.thing, c.sender ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))) } }
    var seen = Set<String>(); return out.sorted { ($0.day, $0.id) < ($1.day, $1.id) }.filter { seen.insert("\($0.sort) \($0.day) \($0.title) \($0.amount?.text ?? "") \($0.sort == .expires && $0.card.sender == nil ? "\($0.card.text.hashValue)" : "")").inserted }
}
/// What the Today page shows: what comes soon, and what passed less than a month ago.
public func comingUp(_ l: [Deadline], today: String) -> [Deadline] { guard let t = dayNo(today) else { return [] }; return l.filter { d in dayNo(d.day).map { $0 - t >= -30 && $0 - t <= (d.sort == .expires ? 60 : 30) } ?? false } }

// MARK: Messages

public struct Notice: Hashable, Sendable { public var id: String; public var at: Date; public var title: String; public var body: String; public var keys: [String] }
public let NOTICE_ID = "date-"
/// Days before. A bill: three days before, and on the day. A paper that runs out: a month and a week before.
public func leads(_ s: DeadlineSort) -> [Int] { s == .expires ? [30, 7] : [3, 0] }
/// The messages to come, all at 10 in the morning, one for each day. Nothing is ever said about a day that has passed.
/// A date found too late for its usual days gets one message. `late` remembers when, so that it is not said again.
public func notices(_ l: [Deadline], now: Date, late: inout [String: Date], cal: Calendar = .current) -> [Notice] {
    func ten(_ iso: String, _ back: Int) -> Date? { let p = iso.split(separator: "-").compactMap { Int($0) }; guard p.count == 3 else { return nil }; return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2] - back, hour: 10)) }
    var by: [Date: [Deadline]] = [:]
    for d in l {
        guard let end = ten(d.day, 0) else { continue }; let next = leads(d.sort).compactMap { ten(d.day, $0) }.filter { $0 > now }
        for t in next { by[t, default: []].append(d) }
        if next.isEmpty, end > now { if let t = late[d.id] { if t > now { by[t, default: []].append(d) } } else if let t = cal.nextDate(after: now, matching: DateComponents(hour: 10, minute: 0), matchingPolicy: .nextTime), t <= end { late[d.id] = t; by[t, default: []].append(d) } }
    }
    let ids = Set(l.map(\.id)); late = late.filter { ids.contains($0.key) }
    return by.sorted { $0.key < $1.key }.prefix(40).map { t, x in
        let x = x.sorted { ($0.day, $0.id) < ($1.day, $1.id) }, c = cal.dateComponents([.year, .month, .day], from: t), id = NOTICE_ID + String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!), keys = x.map(\.id)
        func line(_ d: Deadline) -> String { let on = cal.isDate(ten(d.day, 0)!, inSameDayAs: t) ? "today" : "on \(niceDate(d.day))"; return d.sort == .expires ? "\(d.title) runs out \(on)" : "\(d.title)\(d.amount.map { ", \($0.text)" } ?? "") is due \(on)" }
        if x.count == 1 { return Notice(id: id, at: t, title: line(x[0]), body: x[0].sort == .expires ? "Open TidyFiles to look at the paper." : x[0].sort == .pay ? "I found no payment for it in your folders." : "I can’t see if it is paid.", keys: keys) }
        return Notice(id: id, at: t, title: "\(x.count) dates are coming up", body: x.prefix(3).map(line).joined(separator: ". ") + (x.count > 3 ? ", and \(x.count - 3) more." : "."), keys: keys)
    }
}
