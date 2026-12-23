import Foundation

// What a paper must show to be what it seems. A cost report talks about money, but nobody pays anything in it.
// A missing proof does not hold a paper back by itself: simple bills often have no number and no name. It keeps a guess from deciding alone.

private let NUM = #"(?:no|nos|number|num|id|code|#|संख्या|क्रमांक)"#
private let rxSum = Rx(any: #"(?:₹|\brs\.?|\binr|\busd|\$|€|£|रु\.?|रुपये)\s?\d|\b\d{1,3}(?:,\d{2,3})+(?:\.\d\d)?\b|\b\d+\.\d\d\b"#)
private let rxPaid = Rx(any: #"(?:\b(?:amount|total|balance|net|grand|fees?)\s+(?:due|payable|payble|paid|amount|received|to pay)|\b(?:amount|total|payable|you paid|paid|received|net pay|to pay|closing balance|debited|credited)|कुल|देय|भुगतान|प्राप्त)[^\n\d]{0,40}(?:\d|₹)"#)
private let rxWho = Rx(any: #"\b(?:bill(?:ed)? to|sold (?:to|by)|ship to|received (?:with thanks )?from|paid (?:to|by)|customer(?: name)?|consumer(?: name)?|account holder|student(?: name)?|candidate(?: name)?|name(?: of \w+)?|patient(?: name)?|guest(?: name)?|member|tenant|supplier|buyer|seller|vendor|merchant|m/s)\s*[:\-.]?\s*\p{L}|(?:नाम|ग्राहक|उपभोक्ता)\s*[:\-]"#)
private let rxLabel = Rx(any: #"(?:\b(?:invoice|bill|receipt|rcpt|order|transaction|txn|payment|doc|document|voucher|challan|consumer|customer|account|a/c|registration|enrol\w*|roll|admission|student|policy|folio|booking|reference|ref|quotation|estimate|employee)\s*\#(NUM)|\b(?:gstin|utr|pnr)|(?:बिल|रसीद|चालान|उपभोक्ता|खाता)\s*\#(NUM))\.?\s*[:#\-]*\s*[^\s\d]{0,8}\d"#)
/// Papers that say at their top that somebody has paid or has to pay.
private let NAMES: [(Rx, String)] = [
    (Rx(any: #"\bfees? (?:statement|receipt|challan|bill|invoice|slip|voucher|payment (?:receipt|slip))\b|\breceipt (?:of|for) (?:\w+ )?fees?\b|शुल्क रसीद|फीस रसीद"#), "receipt"),
    (Rx(any: #"\btax invoice\b|\binvoice\b|\bproforma\b|बीजक"#), "invoice"), (Rx(any: #"\b(?:payment |cash |money |rent |donation )?receipt\b|\bcash memo\b|रसीद"#), "receipt"),
    (Rx(any: #"\b(?:electricity|water|gas|phone|mobile|broadband|internet|maintenance|repair|medicine|hospital|telephone) bill\b|\bbill of supply\b|\bcash bill\b|\bdemand notice\b|बिल"#), "bill"),
]
private let rxRide = Rx(any: #"\b(?:pnr|flight|train|coach|berth|bus)\s*(?:no|number)?\.?\s*[:\-]?\s*[A-Z]{0,3}[\- ]?\d|\bboarding pass\b|ट्रेन"#)
private let rxRoute = Rx(#"\b[Ff](?:rom|ROM)\s*:?\s*\p{Lu}[^\n]{0,40}\s(?:to|To|TO)\s*:?\s*\p{Lu}|(?i:\b(?:departure|departs?|dep|boarding|origin)\b[\s\S]{1,300}\b(?:arrival|arrives?|arr|destination)\b)|\b\p{Lu}{3}\s*(?:-|–|→|>|to)\s*\p{Lu}{3}\b|यात्रा|प्रस्थान"#)
private let rxExamTicket = Rx(any: #"\b(?:hall ticket|admit card|admission ticket|exam(?:ination)? (?:entry )?(?:ticket|pass|permit))\b|प्रवेश पत्र"#)
private let rxExam = Rx(any: #"\b(?:exam|examination|candidate|roll no|seat(?:ing)? number|reporting time|shift|centre|center|invigilator|test)\b|परीक्षा|अनुक्रमांक"#)

struct MoneySigns: Equatable {
    var sum = false, paid = false, who = false, number = false, names: String?
    /// Somebody pays somebody: a sum to pay or paid, and a sign of whom it is for.
    var real: Bool { sum && paid && (who || number) }
    var all: Bool { sum && paid && who && number }
}
func moneySigns(_ text: String) -> MoneySigns {
    let t = String(text.prefix(6000)), top = String(text.prefix(300)); var m = MoneySigns()
    m.sum = rxSum.test(t); guard m.sum else { return m }
    m.paid = rxPaid.test(t); m.who = rxWho.test(t); m.number = rxLabel.test(t); m.names = NAMES.first { $0.0.test(top) }?.1
    return m
}
/// A journey: from one place to another, or the number of a train, a flight or a bus.
func hasTrip(_ text: String) -> Bool { let t = String(text.prefix(6000)); return rxRide.test(t) || rxRoute.test(t) }
/// The ticket to an exam. It has the name, the birth date and often an ID number of the candidate, a gate and a seat.
func isExamTicket(_ text: String) -> Bool { rxExamTicket.test(String(text.prefix(600))) && rxExam.test(String(text.prefix(3000))) && !rxRide.test(String(text.prefix(3000))) }
