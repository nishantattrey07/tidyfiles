import Foundation

// Finding facts in text: dates, amounts, who sent it. English and Hindi first, then the common European ones and Japanese.

public func asciiDigits(_ s: String) -> String {
    guard s.utf8.contains(where: { $0 >= 0xE0 }) else { return s }
    var out = String.UnicodeScalarView()
    for u in s.unicodeScalars {
        switch u.value {
        case 0x0966...0x096F: out.append(Unicode.Scalar(u.value - 0x0966 + 48)!)
        case 0xFF10...0xFF19: out.append(Unicode.Scalar(u.value - 0xFF10 + 48)!)
        default: out.append(u)
        }
    }
    return String(out)
}
public func fold(_ s: String) -> String { asciiDigits(s.precomposedStringWithCanonicalMapping).lowercased() }
public func squash(_ s: String) -> String {
    s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}
@inline(__always) func isWordScalar(_ u: Unicode.Scalar) -> Bool {
    if u.value < 128 { return (u.value >= 97 && u.value <= 122) || (u.value >= 65 && u.value <= 90) || (u.value >= 48 && u.value <= 57) }
    switch u.properties.generalCategory {
    case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .nonspacingMark, .spacingMark, .enclosingMark, .decimalNumber, .letterNumber, .otherNumber: return true
    default: return false
    }
}
@inline(__always) func isCJK(_ u: Unicode.Scalar) -> Bool { (0x3040...0x30FF).contains(u.value) || (0x3400...0x9FFF).contains(u.value) }

/// Letters, marks and digits of any script. Marks matter: Hindi vowels are marks.
public func words(_ s: String) -> [String] {
    var out: [String] = [], cur = String.UnicodeScalarView()
    for u in fold(s).unicodeScalars {
        if isWordScalar(u) { cur.append(u) } else if !cur.isEmpty { out.append(String(cur)); cur = .init() }
    }
    if !cur.isEmpty { out.append(String(cur)) }
    return out
}
public func hasNonASCII(_ s: String) -> Bool { s.utf8.contains { $0 >= 128 } }

// MARK: Dates

let MONTHS: [String: Int] = {
    var m: [String: Int] = [:]
    let lists: [[String]] = [
        ["jan", "january", "जनवरी", "जानेवारी", "enero", "januar", "janvier", "ene"], ["feb", "february", "फरवरी", "फ़रवरी", "फेब्रुवारी", "febrero", "februar", "février"],
        ["mar", "march", "मार्च", "marzo", "märz", "mars"], ["apr", "april", "अप्रैल", "एप्रिल", "abril", "avril", "abr"], ["may", "मई", "मे", "mayo", "mai"], ["jun", "june", "जून", "junio", "juni", "juin"],
        ["jul", "july", "जुलाई", "जुलै", "julio", "juli", "juillet"], ["aug", "august", "अगस्त", "ऑगस्ट", "agosto", "août", "ago"], ["sep", "sept", "september", "सितंबर", "सितम्बर", "सप्टेंबर", "septiembre", "septembre"],
        ["oct", "october", "अक्टूबर", "अक्तूबर", "ऑक्टोबर", "octubre", "oktober", "octobre", "okt"], ["nov", "november", "नवंबर", "नवम्बर", "नोव्हेंबर", "noviembre", "novembre"], ["dec", "december", "दिसंबर", "दिसम्बर", "डिसेंबर", "diciembre", "dezember", "décembre", "dez", "dic"],
    ]
    for (i, l) in lists.enumerated() { for w in l { m[w.precomposedStringWithCanonicalMapping] = i + 1 } }
    return m
}()
let MON = MONTHS.keys.sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }.map(Rx.esc).joined(separator: "|")
public func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

public let localCal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }()
public func isoLocal(_ d: Date) -> String { let c = localCal.dateComponents([.year, .month, .day], from: d); return "\(c.year!)-\(pad(c.month!))-\(pad(c.day!))" }
public func isoLocal(ms: Double) -> String { isoLocal(Date(timeIntervalSince1970: ms / 1000)) }
public func daysIn(_ y: Int, _ m: Int) -> Int { [31, (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1] }
public func dateOf(iso: String) -> Date? {
    let p = iso.split(separator: "-").compactMap { Int($0) }; guard p.count == 3 else { return nil }
    return localCal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
}

func ymd(_ y0: String, _ m0: Int, _ d0: String) -> String? {
    guard var y = Int(y0), let d = Int(d0) else { return nil }
    if y < 100 { y += y < 70 ? 2000 : 1900 }
    guard y >= 1950, y <= 2100, m0 >= 1, m0 <= 12, d >= 1, d <= daysIn(y, m0) else { return nil }
    return "\(y)-\(pad(m0))-\(pad(d))"
}

public struct DateHit { public let iso: String, at: Int, raw: String, before: String }

private let rxYMD = Rx(#"(?<!\d)(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d)"#)
private let rxDMY = Rx(#"(?<![\d/.-])(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})(?![\d/-])"#)
private let rxDMonY = Rx("(?<!\\d)(\\d{1,2})(?:st|nd|rd|th|\\.)?[\\s\\-,.]*(?:de )?(\(MON))(?![\\p{L}\\p{M}])[\\s\\-,.']*(?:de )?(\\d{4}|\\d{2})(?!\\d)")
private let rxMonDY = Rx("(?<![\\p{L}\\p{M}])(\(MON))\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?,?\\s+(\\d{4})(?!\\d)")
private let rxJP = Rx(#"(\d{4})\s*年\s*(\d{1,2})\s*月\s*(\d{1,2})\s*日"#)

/// Every date in the text, in order, with the words just before it.
public func findDates(_ text: String) -> [DateHit] {
    let s = fold(text); var out: [DateHit] = []
    func add(_ iso: String?, _ h: Rx.Hit) { if let iso { out.append(DateHit(iso: iso, at: h.at, raw: h[0], before: s.cut(h.at - 36, h.at))) } }
    for h in rxYMD.all(s) { add(ymd(h[1], Int(h[2])!, h[3]), h) }
    // Day first, as written in India and most of the world. Month first only when the day can't be a month.
    for h in rxDMY.all(s) { add(Int(h[2])! > 12 ? ymd(h[3], Int(h[1])!, h[2]) : ymd(h[3], Int(h[2])!, h[1]), h) }
    for h in rxDMonY.all(s) { add(ymd(h[3], MONTHS[h[2]] ?? 0, h[1]), h) }
    for h in rxMonDY.all(s) { add(ymd(h[3], MONTHS[h[1]] ?? 0, h[2]), h) }
    for h in rxJP.all(s) { add(ymd(h[1], Int(h[2])!, h[3]), h) }
    return out.sorted { $0.at < $1.at }
}

private let BEST_DATE = Rx(#"((invoice|bill|receipt|order|statement|payment|transaction|txn|journey|departure|travel|report) (date|on)|\bdate of (journey|issue|travel)|\bdated?|दिनांक|तारीख|यात्रा तिथि|fecha|datum|rechnungsdatum|発行日|date de facturation)[\s:.\-–]{0,4}$"#)
private let GOOD_DATE = Rx(#"(invoice|bill|receipt|order|issue|statement|payment|paid|transaction|txn|journey|departure|travel|boarding|check-?in|dated?|दिनांक|तारीख|तिथि|fecha|datum|日付)[^\n]{0,18}$"#)
private let BAD_DATE = Rx(#"(birth|dob|d\.o\.b|due|period|expir|valid (till|until|upto)|valid|जन्म|अंतिम|देय|vencimiento|fällig|geburt|nacimiento|naissance|échéance|生年月日|期限)[^\n]{0,18}$"#)

/// The one date that names the file, or nil.
public func bestDate(_ text: String, today: String = isoLocal(Date())) -> DateHit? {
    let limit = "\(Int(today.head(4))! + 1)\(today.dropFirst(4))"
    let all = findDates(text).filter { $0.iso <= limit && !BAD_DATE.test($0.before) }
    return all.first { BEST_DATE.test($0.before) } ?? all.first { GOOD_DATE.test($0.before) } ?? all.first
}

// MARK: Money

public struct Money: Codable, Hashable, Sendable {
    public var sign: String; public var value: Double; public var text: String
    public init(sign: String, value: Double, text: String? = nil) { self.sign = sign; self.value = value; self.text = text ?? formatMoney(sign, value) }
}
public struct AmountHit { public var money: Money; public var at: Int; public var score: Int }

private let SIGN: [String: String] = ["rs": "₹", "inr": "₹", "₹": "₹", "रु": "₹", "रू": "₹", "रुपये": "₹", "$": "$", "usd": "$", "us$": "$", "€": "€", "eur": "€", "£": "£", "gbp": "£", "¥": "¥", "jpy": "¥", "円": "¥", "aed": "AED ", "sgd": "S$", "s$": "S$", "aud": "A$", "a$": "A$", "cad": "C$", "c$": "C$", "chf": "CHF ", "krw": "₩", "₩": "₩", "thb": "฿", "฿": "฿", "vnd": "₫", "₫": "₫", "sek": "SEK ", "nok": "NOK ", "dkk": "DKK ", "pln": "PLN ", "brl": "R$", "r$": "R$", "mxn": "MX$", "zar": "R ", "myr": "RM ", "idr": "Rp ", "php": "₱", "₱": "₱", "npr": "NPR ", "lkr": "LKR ", "bdt": "৳", "৳": "৳", "try": "₺", "₺": "₺", "ils": "₪", "₪": "₪", "cny": "CN¥", "hkd": "HK$", "nzd": "NZ$", "sar": "SAR ", "qar": "QAR "]
private let NUM = #"(\d{1,3}(?:,\d{2,3})+(?:\.\d{1,2})?|\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?(?!\d)|\d+(?:[.,]\d{1,2})?(?!\d))"#
private let BEFORE_SIGN: String = {
    let letters = SIGN.keys.filter { $0.allSatisfy { $0.isASCII && $0.isLetter } }.sorted { $0.count > $1.count }.joined(separator: "|")
    return "(us\\$|s\\$|a\\$|c\\$|r\\$|₹|\\$|€|£|¥|₩|฿|₫|₱|৳|₺|₪|(?<![\\p{L}])(?:\(letters))(?![\\p{L}])|रु|रू)"
}()
private let rxSignNum = Rx("\(BEFORE_SIGN)\\.?\\s*\(NUM)")
private let rxNumSign = Rx("(?<![\\d.,])\(NUM)\\s*(€|円|₫|(?:inr|usd|eur|gbp|jpy|chf|aed|रुपये)(?![\\p{L}\\p{M}]))")
private let rxTotalNum = Rx("(grand total|total amount|amount payable|net pay|total|कुल राशि|कुल|एकूण|gesamtbetrag|summe|importe total|montant total|合計)\\s*[:=-]?\\s*\(NUM)(?![\\d%])")
private let L_BEST = Rx(#"(grand total|total amount|amount payable|total payable|net payable|net pay|net salary|amount due|total due|total paid|amount paid|कुल राशि|कुल देय|देय राशि|कुल योग|एकूण रक्कम|gesamtbetrag|zu zahlen|importe total|total a pagar|montant total|net à payer|合計|ご請求金額|総額)[^\d\n]{0,24}$"#)
private let L_GOOD = Rx(#"(^|[^\p{L}\p{M}-])(total|paid|amount|कुल|राशि|भुगतान|एकूण|summe|importe|montant)[^\d\n]{0,18}$"#)
private let L_BAD = Rx(#"(sub ?-?total|tax|gst|cgst|sgst|igst|discount|balance|limit|saved|savings|मूल्य|mwst|iva|tva|rabatt|小計|消費税)[^\d\n]{0,18}$"#)

func number(_ raw: String) -> Double? {
    var n = raw
    if Rx.european.test(n) { n = n.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
    else { n = n.replacingOccurrences(of: ",", with: "") }
    return Double(n)
}
extension Rx { static let european = Rx(#"^\d{1,3}(\.\d{3})+(,\d{1,2})?$|^\d+,\d{1,2}$"#) }

private let rxCyrillic = Rx(#"\p{Cyrillic}"#)
/// Apple's picture reader often takes ₹ for ₴. Text without one Cyrillic letter is not from Ukraine.
public func rupeeSign(_ text: String) -> String { text.contains("₴") && !rxCyrillic.test(text) ? text.replacingOccurrences(of: "₴", with: "₹") : text }

/// Every amount of money, with a score for how likely it is the total.
public func findAmounts(_ text: String) -> [AmountHit] {
    let s = fold(rupeeSign(text)); var out: [AmountHit] = []
    func push(_ sign: String, _ n: String, _ at: Int) {
        guard let value = number(n), value > 0, value <= 1e9 else { return }
        let before = s.cut(at - 40, at)
        var score = 0
        if L_BEST.test(before) { score = 5 } else if L_GOOD.test(before) { score = 3 } else if L_BAD.test(before) { score = -3 }
        if L_BAD.test(before) { score -= 3 }
        out.append(AmountHit(money: Money(sign: sign, value: value), at: at, score: score))
    }
    for h in rxSignNum.all(s) { push(SIGN[h[1]] ?? "", h[2], h.at) }
    for h in rxNumSign.all(s) where !out.contains(where: { $0.at <= h.at && h.at - $0.at < 5 }) { push(SIGN[h[2]] ?? "", h[1], h.at) }
    // "Total 1,240.00" with no currency sign
    for h in rxTotalNum.all(s) where h[2].contains(".") || h[2].contains(",") || (Double(h[2]) ?? 0) > 9 {
        let at = h.end - h[2].utf16Length
        if !out.contains(where: { abs($0.at - at) < 6 }) { push("", h[2], at) }
    }
    return out
}
public func formatMoney(_ sign: String, _ value: Double) -> String {
    let whole = value.rounded() == value
    let s = whole ? String(Int(value)) : String(format: "%.2f", value)
    let parts = s.split(separator: ".")
    let indian = sign == "₹" || sign.isEmpty
    var d = Array(parts[0]), out = ""
    if d.count > 3 {
        out = String(d.suffix(3)); d.removeLast(3)
        let step = indian ? 2 : 3
        while !d.isEmpty { let n = min(step, d.count); out = String(d.suffix(n)) + "," + out; d.removeLast(n) }
    } else { out = String(d) }
    return sign + out + (parts.count > 1 ? ".\(parts[1])" : "")
}
public func bestAmount(_ text: String) -> Money? {
    let all = findAmounts(text)
    guard let top = all.sorted(by: { $0.score != $1.score ? $0.score > $1.score : $0.money.value > $1.money.value }).first, top.score > 0 || top.score == 0 && Set(all.filter { $0.score >= 0 }.map(\.money.value)).count == 1 else { return nil } // no label: only when there is nothing to choose
    // One currency can hide in a bill with no sign on the total line: borrow the sign seen elsewhere.
    if top.money.sign.isEmpty {
        if let sign = all.first(where: { !$0.money.sign.isEmpty })?.money.sign { return Money(sign: sign, value: top.money.value) }
        return top.score >= 3 ? top.money : nil
    }
    return top.money
}

/// Financial year for a date. In India it starts in April: Apr 2025 to Mar 2026 is "FY 2025-26".
public func financialYear(_ iso: String, startMonth: Int = 4) -> String {
    let y = Int(iso.head(4)) ?? 0, m = Int(iso.dropFirst(5).prefix(2)) ?? 1
    if startMonth == 1 { return "FY \(y)" }
    let a = m >= startMonth ? y : y - 1
    return "FY \(a)-\(pad((a + 1) % 100))"
}

// MARK: Who sent it

// Names people see on Indian and common international papers. First: how to write it. Then: how it appears.
private let SENDERS: [[String]] = """
Airtel,airtel;Jio,jio,reliance jio;Vi,vodafone idea,myvi;BSNL,bsnl;ACT Fibernet,act fibernet,atria convergence;Amazon,amazon;Flipkart,flipkart;Myntra,myntra;Swiggy,swiggy;Zomato,zomato;Blinkit,blinkit;Zepto,zepto;BigBasket,bigbasket;HDFC Bank,hdfc bank;SBI,state bank of india,भारतीय स्टेट बैंक;ICICI Bank,icici bank;Axis Bank,axis bank;Kotak,kotak mahindra;PNB,punjab national bank;IDFC First,idfc first;Yes Bank,yes bank;Bank of Baroda,bank of baroda;Canara Bank,canara bank;IRCTC,irctc,indian railways,भारतीय रेल;IndiGo,indigo,interglobe aviation;Air India,air india;Akasa Air,akasa;SpiceJet,spicejet;Vistara,vistara;Emirates,emirates;Lufthansa,lufthansa;Ryanair,ryanair;MakeMyTrip,makemytrip;Goibibo,goibibo;Booking.com,booking.com;Airbnb,airbnb;OYO,oyo rooms;Uber,uber;Ola,ola cabs,ani technologies;Rapido,rapido;Lyft,lyft;Delhi Metro,dmrc,delhi metro;BSES,bses;Tata Power,tata power;Indane,indane;LIC,life insurance corporation,भारतीय जीवन बीमा;Star Health,star health;Policybazaar,policybazaar;PhonePe,phonepe;Google Pay,google pay,gpay;Paytm,paytm;CRED,cred.club;Zerodha,zerodha;Groww,groww;Apple,apple india,apple.com,apple distribution;Google,google india,google cloud,google llc;GitHub,github;Netflix,netflix;Spotify,spotify;Microsoft,microsoft;Adobe,adobe;Notion,notion labs;OpenAI,openai;Anthropic,anthropic;Vercel,vercel;DigitalOcean,digitalocean;AWS,amazon web services;Hetzner,hetzner;Croma,croma;Decathlon,decathlon;IKEA,ikea;Apollo Pharmacy,apollo pharmacy;DMart,dmart,avenue supermarts;PayPal,paypal;Stripe,stripe;Deutsche Bahn,deutsche bahn;Telekom,telekom;Rakuten,rakuten
""".split(separator: ";").map { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }

func byteFind(_ hay: [UInt8], _ needle: [UInt8], from: Int = 0) -> Int {
    guard !needle.isEmpty, hay.count - from >= needle.count else { return -1 }
    return hay.withUnsafeBytes { h in needle.withUnsafeBytes { n in
        guard let p = memmem(h.baseAddress! + from, h.count - from, n.baseAddress!, n.count) else { return -1 }
        return UnsafeRawPointer(p) - h.baseAddress!
    } }
}
@inline(__always) func edgeByte(_ b: UInt8) -> Bool { // true when this byte belongs to a letter or a digit
    (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 0x80 && b != 0xE2 && b != 0xC2)
}
/// Where `needle` stands as whole words, or -1. Hindi and Japanese words take endings, so an edge check there would miss real matches.
func wordFind(_ hay: [UInt8], _ needle: [UInt8]) -> Int {
    let free = needle.contains { $0 >= 128 }
    var from = 0
    while true {
        let at = byteFind(hay, needle, from: from)
        if at < 0 || free { return at }
        let before: UInt8 = at > 0 ? hay[at - 1] : 32, end = at + needle.count
        // The byte before may be the last byte of a sign like ₹: look at its first byte.
        var b = before; if b >= 0x80 { var k = at - 1; while k > 0 && hay[k] & 0xC0 == 0x80 { k -= 1 }; b = hay[k] }
        if !edgeByte(b), !edgeByte(end < hay.count ? hay[end] : 32) { return at }
        from = at + 1
    }
}

private let NOT_SENDER = Rx(any: #"invoice|receipt|bill|statement|tax|date|page|total|order|ticket|number|gst|original|copy|customer|account|summary|details|payslip|salary|confirm|thank|welcome|dear|https?:|www\.|@|रसीद|बिल|चालान|दिनांक|rechnung|factura|facture|領収書|請求書"#)
private let rxLabel = Rx(any: #"(?:sold by|merchant|paid to|billed by|issued by|received from|seller|verkäufer|vendedor|vendeur|विक्रेता)[ \t]*[:\-]?[ \t]*\n?[ \t]*([^\n]{2,48})"#)
private let rxLetterhead = Rx(any: #"(pvt|private|ltd|limited|llp|inc|gmbh|store|stores|traders|enterprises|restaurant|cafe|hotel|hospital|clinic|pharmacy|medicos|school|college|university|institute|bank|services|labs?|solutions|technologies|studio|bakery|stationers|coffee|foods?|mart|bazaar|supermarket|sweets|dairy|electronics|electricals|motors|travels|airlines|airways|opticals|jewellers|textiles|fashions?|kitchen|kirana|garage|petroleum|industries|agency|agencies|associates|company|telecom|mobiles|broadband)\b|(स्टोर|भंडार|मेडिकल|अस्पताल|विद्यालय|株式会社)"#)
private let SENDER_KEYS: [(String, [[UInt8]])] = SENDERS.map { ($0[0], $0.dropFirst().map { Array($0.precomposedStringWithCanonicalMapping.utf8) }) }

public struct Sender { public let name: String, how: String }
public func findSender(_ text: String) -> Sender? {
    let bytes = Array(fold(String(text.prefix(6000))).utf8)
    // A labelled seller beats a brand that is only mentioned (the bank that paid, the app that sent it).
    var brands: [(String, Int)] = []
    // "Bank Name: …" says where to pay, not who wrote. Only on a statement is that bank the sender.
    func payHere(_ at: Int) -> Bool { rxPayHere.test(String(decoding: bytes[max(0, at - 70)..<at], as: UTF8.self)) }
    let ofBank = rxStatement.test(String(decoding: bytes.prefix(1500), as: UTF8.self))
    for (name, keys) in SENDER_KEYS { let at = keys.map { wordFind(bytes, $0) }.filter { $0 >= 0 }.min(); if let at, ofBank || !payHere(at) { brands.append((name, at)) } }
    brands.sort { $0.1 < $1.1 }
    if let lab = rxLabel.first(asciiDigits(text)) {
        if let b = brands.first(where: { fold(lab[1]).contains($0.0.lowercased()) }) { return Sender(name: b.0, how: "label") }
        let n = cleanOrg(lab[1])
        if !n.isEmpty, !NOT_SENDER.test(n) { return Sender(name: n, how: "label") }
    }
    if let b = brands.first, b.1 < 1200 { return Sender(name: b.0, how: "brand") }
    // Letterhead: one of the first lines, short, starts with a capital, not a title word.
    let lines = text.split(separator: "\n").map { squash(String(squash(String($0)).split(separator: ",").first ?? "")) }.filter { !$0.isEmpty }.prefix(4)
    // A firm that is registered for GST may have any name, so there two to four words in capitals are enough. What follows "To" is the customer.
    let firm = rxGST.test(String(text.prefix(1500)))
    for l in lines.prefix(while: { !rxTo.test($0) }) where l.count <= 44 && l.count >= 3 && !NOT_SENDER.test(l) && !Rx.threeDigits.test(l) && (rxLetterhead.test(l) || firm && rxCapsLine.test(l) && rxShopName.test(l) && !rxPaperName.test(l)) { return Sender(name: cleanOrg(l), how: "letterhead") }
    // A slip from a shop starts with its name, whatever the shop sells: two to four words with capitals, and a receipt or a total below.
    if let l = lines.first, rxShopName.test(l), !NOT_SENDER.test(l), !rxPaperName.test(l), rxSlip.test(asciiDigits(String(text.prefix(1500)))) { return Sender(name: cleanOrg(l), how: "letterhead") }
    return nil
}
private let rxGST = Rx(any: #"\bgst(in)?\b"#), rxTo = Rx(any: #"^to\b"#)
private let rxPayHere = Rx(#"\b(bank name|name of (the )?bank|bank details|bank a/?c|beneficiary bank|our bank|drawn on)\b[^\n]*\n?[^\n]*$"#), rxStatement = Rx(#"\b(statement|passbook)\b"#)
private let rxShopName = Rx(#"^[A-Z][\p{L}'&.]*( (&|and|of|[A-Z][\p{L}'&.]*)){1,3}$"#), rxPaperName = Rx(any: #"\b(pass|agreement|certificate|card|slip|form|policy|report|notes?|plan|payment|paid|delivery|services?|sales?|cash|credit|debit|memo|successful|transaction|transfer|booking|reservation|letter|application|list|budget|government|department|republic|quotation|estimate|purchase)\b"#)
private let rxSlip = Rx(any: #"\b(receipt no|receipt number|bill no|bill number|cash memo|invoice no|gstin)\b[\s\S]*\btotal\b"#)
extension Rx { static let threeDigits = Rx(#"\d{3}"#) }
private let rxOrgCut = Rx(#"[,|(].*$"#), rxOrgLtd = Rx(any: #"\b(private limited|pvt\.? ?ltd\.?|limited|ltd\.?|llp|inc\.?|gmbh)\s*$"#), rxOrgBad = Rx(#"[^\p{L}\p{M}\p{N}&.' -]"#), rxCapsLine = Rx(#"^[A-Z&.' -]+$"#), rxCapsWord = Rx(#"[A-Z]{4,}"#)
func cleanOrg(_ raw: String) -> String {
    var s = rxOrgBad.sub(rxOrgLtd.sub(rxOrgCut.sub(squash(raw), ""), ""), "").trimmingCharacters(in: .whitespaces)
    s = s.head(40).trimmingCharacters(in: .whitespaces)
    if rxCapsLine.test(s), s.contains(" ") { // KAVERI CAFE -> Kaveri Cafe, HDFC stays
        s = rxCapsWord.sub(s) { h in h[0].contains(where: { "AEIOU".contains($0) }) ? h[0].prefix(1) + h[0].dropFirst().lowercased() : h[0] }
    }
    return s
}
