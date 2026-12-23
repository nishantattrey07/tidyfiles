import Foundation

// Is this picture an ID card? A card says that somebody confirms who a person is. Letters and forms about a person use the same words,
// so words alone never make a picture an ID: it must also look like a card. Papers of a bank, an exam or a journey speak against it.

/// Whose number it is, followed by a word for a number: "employee" and "code", "enrolment" and "no".
private let OWNERS = Phrases("enrolment|enrollment|enroll|enrol|student|scholar|admission|matriculation|matric|learner|pupil|university|college|campus|prn|usn|employee|emp|staff|personnel|badge|service|worker|associate|faculty|teacher|contractor|officer|crew|guard|intern|trainee|member|membership|library card|library|patron|borrower|volunteer|press card|accreditation|resident|delegate|aadhaar|aadhar|passport|epic|voter|voter id|driving licence|driving license|driver licence|driver license|dl|national id|national identity|national identification|identity card|id card|personal|personal identification|citizen|citizenship|social security|national insurance|emirates|residence permit|ration card|abha|health id|disability|udid|pension|ppo"), NUMBER = Phrases("no|nos|number|num|nr|id|code|card no|id no|id number|identification no|identification number|identity no")
private let NUMBERS = Phrases("permanent account number|nric|cnic|dni|nie|curp|cpf|personnummer|pesel|matrikelnummer|personalausweisnummer|ausweisnummer|número de documento|numéro national|नामांकन संख्या|नामांकन क्रमांक|कर्मचारी संख्या|कर्मचारी कोड|पहचान संख्या|पहचान पत्र संख्या|आधार संख्या|मतदाता पहचान")
/// Other papers have these too, so they count for less.
private let SHARED = Phrases("licence no|license no|permit no|document no|roll no|roll number|registration no|registration number|regn no|reg no|reg number|registration id|card no|card number|id no|id number|index no|index number|uid")
private let PERSON = Phrases("name|full name|surname|given name|given names|first name|last name|father|fathers name|father s name|mother s name|guardian|husband s name|s o|d o|w o|c o|date of birth|dob|d o b|birth date|born|year of birth|place of birth|sex|gender|nationality|blood group|blood grp|blood type|bg|designation|department|dept|programme|program|course|branch|class|नाम|पिता का नाम|जन्म तिथि|जन्म दिनांक|रक्त समूह|पदनाम|name vorname|geburtsdatum|nombre|apellidos|fecha de nacimiento|nom|prénom|date de naissance")
private let ISSUER = Phrases("university|college|school|institute|institution|academy|vidyalaya|polytechnic|hospital|pvt ltd|private limited|limited|ltd|llp|inc|gmbh|corporation|company|industries|technologies|government|govt|ministry|republic|authority|commission|municipal|police|department of|railway|railways|library|association|society|council|foundation|भारत सरकार|सरकार|विश्वविद्यालय|महाविद्यालय|विद्यालय|निर्वाचन आयोग")
private let LASTS = Phrases("valid upto|valid up to|valid till|valid until|valid thru|valid through|valid from|vaild upto|validity|valid for|expiry|expiry date|date of expiry|expires|expires on|exp date|date of issue|issue date|issued on|issued by|issuing authority|वैध|वैधता|gültig bis|válido hasta|valable jusqu")
private let CARD = Phrases("press card|senior citizen card|learner card|identity card|id card|identification card|student card|staff card|employee card|membership card|library card|student id|employee id card|staff id card|this card|this id card|card holder|cardholder|card is the property|property of|if found|must be worn|must be carried|must be displayed|wear this card|not transferable|non transferable|loss of card|lost card|duplicate card|surrender|authorised signatory|authorized signatory|auth signatory|authorised signature|authorized signature|issuing officer|holder s signature|signature of holder|signature of the holder|emergency contact|in case of emergency|hosteller|day scholar|पहचान पत्र|परिचय पत्र|प्राधिकृत हस्ताक्षर|studentenausweis|dienstausweis|carte d étudiant|carnet")
/// The card says itself that it is an ID.
private let NAMED = Phrases("identity card|id card|identification card|student card|staff card|employee card|press card|senior citizen card|learner card|employee id card|staff id card|student id|पहचान पत्र|परिचय पत्र|studentenausweis|dienstausweis"), OFFICIAL = Phrases("aadhaar|unique identification authority|election commission|driving licence|driving license|driver license|driver licence|permanent account number card|income tax department|republic of india|passport|national identity card|national identification card|residence permit|personalausweis|reisepass|documento nacional de identidad|carte nationale d identité|भारतीय विशिष्ट पहचान|मेरा आधार|भारत निर्वाचन आयोग")
private let AGAINST: [(String, Phrases)] = [
    ("bank", "account no|account number|a c no|a c type|ifsc|micr|cif|iban|swift|passbook|cheque|closing balance|debit card|credit card|cvv|nominee|nom reg|खाता संख्या"),
    ("exam", "hall ticket|admit card|exam|examination|exam date|exam centre|exam center|test centre|test center|reporting time|gate closure|gate closing|gate closes|invigilator|question paper|seating number|centre code|center code|application no|shift|प्रवेश पत्र|परीक्षा केंद्र|परीक्षा"),
    ("marks", "marksheet|statement of marks|grade card|marks obtained|result|cgpa|sgpa|this is to certify|certificate of|has successfully completed"),
    ("travel", "boarding pass|boarding|flight|gate|pnr|coach|berth|platform|departure|departs|arrival|seat no|train no"),
    ("event", "admit one|venue|event|conference|summit|concert|festival|doors open|day pass|visitor pass|entry pass|guest pass|ticket"),
    ("money", "invoice|invoice no|receipt|receipt no|amount|total|subtotal|amount due|due date|gst|gstin|net pay|gross|deductions|payslip|salary|fee statement|tuition fee|paid|balance|upi|transaction id|bill no|consumer no|₹|rs|भुगतान|राशि"),
    ("policy", "policy no|policy number|sum insured|premium|insured|tpa|prescription|dosage|diagnosis|test report|reference range|patient id|uhid"),
    ("deal", "agreement|hereinafter|lessor|tenant|terms and conditions|dear sir|yours faithfully|curriculum vitae|work experience|skills"),
    ("shop", "reward points|loyalty|points|discount|redeem|gift card|store|offer"),
    ("thing", "vehicle no|engine no|chassis no|registration certificate|model no|serial no|warranty|mrp|batch no|license key|licence key|vehicle|name of business|recharge"),
].map { ($0.0, Phrases($0.1)) }

/// Phrases of whole words. At each word the longest one that fits counts.
private struct Phrases: Sendable {
    let all: Set<String>, longest: Int
    init(_ list: String) { all = Set(list.split(separator: "|").map { String($0).precomposedStringWithCanonicalMapping }); longest = all.map { $0.split(separator: " ").count }.max() ?? 1 }
    /// How many words the phrase that starts here has, or 0.
    func fits(_ w: [String], _ i: Int) -> Int { for n in stride(from: min(longest, w.count - i), to: 0, by: -1) where all.contains(w[i..<i + n].joined(separator: " ")) { return n }; return 0 }
    func found(_ w: [String]) -> [String] { var out: [String] = [], i = 0; while i < w.count { let n = fits(w, i); if n > 0 { let s = w[i..<i + n].joined(separator: " "); if !out.contains(s) { out.append(s) } }; i += max(1, n) }; return out }
}
private let rxGaps = Rx(#"[\s.:;,/()\-_*|#'’]+"#)

struct IDSigns { var words = false; var against: [String] = []; var signs: [String] = [] }

/// The signs of an ID card in a text. `card` is true when the picture has the shape of one.
func idSigns(_ text: String, card: Bool) -> IDSigns {
    var out = IDSigns(); guard text.count >= 25 else { return out }
    let w = rxGaps.sub(fold(String(text.prefix(4000))), " ").split(separator: " ").map(String.init)
    // A label counts only when a value with a digit follows: "student ID" in a lesson is nobody's number.
    var number: [String] = [], rest: [String] = [], i = 0
    while i < w.count {
        let o = OWNERS.fits(w, i), n = o > 0 ? NUMBER.fits(w, i + o) : 0, len = n > 0 ? o + n : NUMBERS.fits(w, i)
        guard len > 0 else { rest.append(w[i]); i += 1; continue }
        if w[(i + len)..<min(w.count, i + len + 7)].contains(where: { $0.contains(where: \.isNumber) }) { number.append(w[i..<i + len].joined(separator: " ")) }
        rest.append("~"); i += len
    }
    out.against = AGAINST.filter { !$0.1.found(rest).isEmpty }.map(\.0)
    let shared = SHARED.found(w), person = PERSON.found(w), issuer = ISSUER.found(w), lasts = LASTS.found(w), all = CARD.found(w), official = OFFICIAL.found(w), named = !NAMED.found(w).isEmpty
    // The same words prove one thing only: "student ID 2201" is a number, not also the name of a card.
    let cards = all.filter { c in !number.contains { $0.contains(c) } }
    guard !number.isEmpty || !shared.isEmpty || !official.isEmpty || !cards.isEmpty, !number.isEmpty || !person.isEmpty || !official.isEmpty || named else { return out } // an ID is about a person
    let proofs = [!number.isEmpty || !shared.isEmpty, !person.isEmpty, !issuer.isEmpty, !lasts.isEmpty, !cards.isEmpty].filter { $0 }.count
    out.words = proofs + (card && (named || !official.isEmpty) ? 2 : official.isEmpty ? 0 : 1) >= 3
    out.signs = [official.first ?? all.first, number.first ?? shared.first, person.first, issuer.first, lasts.first].compactMap { $0 }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    return out
}

/// A card is small, so it has the shape of a bank card and its letters are big next to it. A page has another shape and small letters.
/// `long` and `short` are the sides of the paper in the picture, `letter` is the usual height of its lines, all in the same unit.
public func looksLikeCard(long: Double, short: Double, letter: Double, lines: Int) -> Bool {
    guard short > 0, lines > 0, lines <= 30 else { return false }
    return (1.42...1.8).contains(long / short) && letter / short >= 0.03
}
