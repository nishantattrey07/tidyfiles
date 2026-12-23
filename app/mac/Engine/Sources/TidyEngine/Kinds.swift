// Made once from the first version's tables, then kept by hand.
// What a file can be. `look` words are evidence, with a weight. Hindi words sit beside the English ones; Spanish, German, French, Marathi and Japanese follow.
import Foundation

public struct Kind: Sendable {
    public let id: String, label: String, plural: String, folder: String
    public let money: Bool, title: Bool
    let look: [(String, Double)]
    public var isPaper: Bool { !look.isEmpty }
}
private func k(_ id: String, _ label: String, _ plural: String, _ folder: String, money: Bool = false, title: Bool = false, _ look: [(Double, String)] = []) -> Kind {
    Kind(id: id, label: label, plural: plural, folder: folder, money: money, title: title, look: look.flatMap { w, l in l.split(separator: "|").map { (String($0).precomposedStringWithCanonicalMapping, w) } })
}

public let KIND_LIST: [Kind] = [
    k("invoice", "Invoice", "invoices", "Finance", money: true, [
        (3, "tax invoice|invoice no|invoice number|invoice date|proforma invoice|quotation no|quotation|कोटेशन|दर पत्रक|कर चालान|चालान संख्या|factura n|número de factura|rechnungsnummer|numéro de facture|請求書"),
        (2, "invoice|gstin|hsn|bill to|billed to|cgst|sgst|igst|place of supply|चालान|बीजक|जीएसटी|factura|rechnung|facture|umsatzsteuer|請求書番号|बिल क्रमांक"),
        (1, "qty|unit price|subtotal|sub total|amount due|taxable value"),
    ]),
    k("receipt", "Receipt", "receipts", "Finance", money: true, [
        (3, "receipt no|payment receipt|cash memo|order summary|thank you for your order|thank you for shopping|रसीद संख्या|भुगतान रसीद|領収書|領収証|ticket de caisse|recibo de compra|kassenbon"),
        (2, "receipt|you paid|paid via|order total|amount paid|item total|delivery fee|रसीद|धन्यवाद|recibo|quittung|reçu|レシート|पावती"),
        (1, "order id|cashier|change due|card ending|mrp|total"),
    ]),
    k("upi", "UPI payment", "UPI payments", "Finance", money: true, [
        (3, "upi transaction id|upi ref|utr|upi id|google transaction id|यूपीआई"),
        (2, "payment successful|transaction successful|paid to|debited from|banking name|भुगतान सफल"),
        (1, "phonepe|google pay|paytm|bhim|upi"),
    ]),
    k("statement", "Bank statement", "bank statements", "Finance", [
        (3, "account statement|statement of account|bank statement|statement period|credit card statement|opening balance|closing balance|खाता विवरण|kontoauszug|extracto bancario|estado de cuenta|relevé de compte|取引明細|खाते विवरण"),
        (2, "minimum amount due|withdrawal|available credit limit|deposits|नामे|जमा|口座|kontostand|saldo final"),
        (1, "ifsc|branch|account no|balance|narration"),
    ]),
    k("payslip", "Payslip", "payslips", "Finance", money: true, [
        (3, "payslip|pay slip|salary slip|net pay|वेतन पर्ची|gehaltsabrechnung|lohnabrechnung|nómina|bulletin de paie|給与明細|पगार पत्रक"),
        (2, "gross earnings|provident fund|professional tax|basic salary|house rent allowance|वेतन|nettolohn|salario neto|源泉徴収"),
        (1, "employee id|deductions|hra|uan|lop"),
    ]),
    k("tax", "Tax document", "tax papers", "Finance", [
        (3, "form no. 16|form 16|form 26as|income tax return|itr-1|itr-v|assessment year|acknowledgement number|आयकर|निर्धारण वर्ष|annual information statement|steuerbescheid|declaración de la renta|avis d'imposition|確定申告|源泉徴収票"),
        (2, "income tax department|tax deducted at source|tds|gross total income|section 80c|कर विभाग|finanzamt|agencia tributaria|税務署"),
        (1, "pan|tan|deductor|chapter vi-a"),
    ]),
    k("bill", "Bill", "bills", "Finance", money: true, [
        (3, "electricity bill|broadband bill|postpaid bill|gas bill|water bill|bill number|bill period|units consumed|बिजली बिल|बिल संख्या|पानी का बिल|factura de luz|stromrechnung|facture d'électricité|電気料金|ご利用料金|वीज बिल"),
        (2, "due date|consumer number|consumer no|meter|current charges|monthly charges|sanctioned load|उपभोक्ता|देय तिथि|बिल|zählerstand|consumo|ガス料金"),
        (1, "tariff|kwh|arrears|pay before"),
    ]),
    k("insurance", "Insurance policy", "insurance papers", "Documents", [
        (3, "policy number|sum insured|sum assured|certificate of insurance|policy schedule|बीमा पॉलिसी|बीमित राशि|versicherungsschein|póliza de seguro|contrat d'assurance|保険証券|विमा"),
        (2, "premium|policyholder|nominee|insurer|insured|बीमा|versicherung|seguro|assurance|保険"),
        (1, "coverage|claim|third party"),
    ]),
    k("ticket", "Ticket", "tickets", "Travel", [
        (3, "pnr|e-ticket|eticket|electronic reservation slip|boarding pass|boarding time|itinerary|coach|यात्रा टिकट|आरक्षण|bordkarte|tarjeta de embarque|carte d'embarquement|搭乗券|乗車券"),
        (2, "departure|arrival|flight|train no|passenger|seat|gate|berth|journey date|यात्री|ट्रेन|प्रस्थान|fahrkarte|abflug|billete|vuelo|vol n|便名|座席|तिकीट"),
        (1, "terminal|baggage|class|irctc|airlines|economy|टिकट"),
    ]),
    k("hotel", "Hotel booking", "hotel bookings", "Travel", [
        (3, "check-in|check-out|booking confirmation|reservation confirmed|your stay|hotel voucher|buchungsbestätigung|confirmación de reserva|confirmation de réservation|予約確認"),
        (2, "guests|nights|room type|property|booking id|hotel|zimmer|habitación|chambre|ホテル|宿泊"),
        (1, "breakfast|cancellation policy|host"),
    ]),
    k("identity", "ID document", "ID documents", "IDs", [
        (4, "aadhaar|unique identification authority|permanent account number card|republic of india passport|election commission of india|driving licence|union of india driving|आधार|मेरा आधार|भारतीय विशिष्ट पहचान|मतदाता|निर्वाचन आयोग|पासपोर्ट|personalausweis|reisepass|documento nacional de identidad|carte nationale d'identité|運転免許証|パスポート|旅券|在留カード"),
        (2, "date of birth|year of birth|permanent account number|father's name|passport no|place of birth|enrolment no|जन्म तिथि|पिता का नाम|स्थायी लेखा|geburtsdatum|fecha de nacimiento|date de naissance|生年月日"),
        (1, "government of india|surname|given name|भारत सरकार|male|female|पुरुष|महिला"),
    ]),
    k("contract", "Agreement", "contracts", "Documents", [
        (3, "letter of appointment|offer of appointment|appointment letter|नियुक्ति पत्र|this agreement|rent agreement|rental agreement|lease agreement|non-disclosure agreement|offer letter|employment agreement|किराया अनुबंध|किरायानामा|समझौता|mietvertrag|arbeitsvertrag|contrato de arrendamiento|contrat de location|賃貸借契約|契約書|भाडे करार"),
        (2, "hereinafter|party of the first part|terms and conditions of|lessor|lessee|landlord|tenant|witnesseth|governing law|confidential information|मकान मालिक|किरायेदार|vermieter|mieter|arrendador|bailleur|甲|乙|करार"),
        (1, "termination|parties|signed|notice period|whereas"),
    ]),
    k("certificate", "Certificate", "certificates", "Documents", [
        (3, "this is to certify|certificate of completion|certificate of|marksheet|statement of marks|grade card|प्रमाण पत्र|अंक पत्र|अंकसूची|zertifikat|certificado de|attestation de|証明書|प्रमाणपत्र"),
        (2, "has successfully completed|roll no|awarded|registrar|controller of examinations|अनुक्रमांक|zeugnis|修了"),
        (1, "marks obtained|grade|cgpa|semester"),
    ]),
    k("resume", "Resume", "resumes", "Documents", [
        (3, "जीवन परिचय|बायोडाटा|curriculum vitae|professional experience|work experience|career objective|resume|lebenslauf|currículum|履歴書|職務経歴書"),
        (2, "education|skills|projects|linkedin.com/in|achievements|internship"),
        (1, "github.com|references|languages|bachelor|berufserfahrung|experiencia laboral|学歴"),
    ]),
    k("medical", "Medical paper", "medical papers", "Documents", [
        (3, "जाँच रिपोर्ट|चिकित्सालय|prescription|lab report|test report|discharge summary|diagnostic|reference range|जांच रिपोर्ट|पर्चा|arztbrief|receta médica|ordonnance|処方箋|診断書|वैद्यकीय अहवाल"),
        (2, "patient name|dr.|hospital|clinic|dosage|sample collected|haemoglobin|जाँच|मरीज़|मरीज|चिकित्सक|रोगी|अस्पताल|डॉक्टर|patient|paciente|患者|病院|रुग्ण"),
        (1, "tablet|mg|blood|specimen"),
    ]),
    k("letter", "Letter", "letters", "Documents", [
        (2, "dear sir|dear madam|yours sincerely|yours faithfully|to whom it may concern|subject:|सेवा में|भवदीय|महोदय|विषय|sehr geehrte|estimado|estimada|madame, monsieur|拝啓|敬具|महोदय"),
        (1, "regards|respected|kindly|sincerely|धन्यवाद"),
    ]),
    k("study", "Study notes", "study notes", "Study", [
        (3, "lecture notes|lecture|syllabus|question paper|assignment|problem set|practice questions|chapter summary|handout|परीक्षा|पूर्णांक|पाठ्यक्रम|प्रश्न पत्र|vorlesung|apuntes|cours magistral|講義|シラバス|試験問題"),
        (2, "exercise|theorem|definition|semester|quiz|homework|module|unit 1|tutorial|अध्याय|प्रश्न|übung|ejercicio|exercice|宿題|第1章|धडा"),
        (1, "example|solution|marks|notes|exam"),
    ]),
    k("paper", "Research paper", "research papers", "Study", title: true, [
        (3, "abstract|arxiv|doi.org|et al|शोध पत्र|शोध आलेख"),
        (2, "references|introduction|related work|we propose|conference on|proceedings|our results|keywords|विश्वविद्यालय|संदर्भ सूची|अध्ययन"),
        (1, "figure 1|table 1|dataset|baseline|theorem"),
    ]),
    k("book", "Book", "books", "Books", title: true, [
        (3, "all rights reserved|isbn|table of contents|first published|no part of this publication"),
        (2, "preface|foreword|copyright ©|publisher|edition|acknowledgements|प्रकाशक|प्रस्तावना|alle rechte vorbehalten|todos los derechos reservados|tous droits réservés|無断転載"),
        (1, "chapter 1|chapter one|contents"),
    ]),
    k("meeting", "Meeting notes", "meeting notes", "Work", title: true, [
        (4, "minutes of meeting|minutes of the meeting|meeting minutes|meeting notes|बैठक का कार्यवृत्त|बैठक की कार्यवाही|besprechungsprotokoll|acta de reunión|compte rendu de réunion|議事録"),
        (3, "present:|in attendance|apologies:|action items|attendees|members present|standup|stand-up|कार्यवृत्त|उपस्थित सदस्य|teilnehmer|asistentes|出席者"),
        (2, "agenda|minutes|discussion points|action owner|next meeting|apologies|chaired by|meeting|बैठक|कार्यसूची|उपस्थित|tagesordnung|orden del día|ordre du jour|議題"),
        (1, "discussed|decided|participants|follow up|निर्णय|चर्चा"),
    ]),
    k("plan", "Work document", "work documents", "Work", title: true, [
        (4, "scope of work|statement of work|functional requirements|technical specification|product requirements|project plan|implementation plan|implementation guide|project proposal|business proposal|परियोजना योजना|परियोजना प्रस्ताव|कार्य योजना|projektplan|lastenheft|plan de proyecto|cahier des charges|企画書|仕様書"),
        (3, "action plan|execution plan|work plan|business plan|acceptance criteria|user stories|out of scope|system architecture|proposal|specification|handoff|handover|roadmap|प्रस्ताव|कार्य का दायरा"),
        (2, "plan|योजना|milestones|deliverables|requirements|sprint|backlog|go-live|rollout|budget estimate|project|परियोजना|समय सीमा|meilenstein|entregables"),
        (1, "timeline|phase 1|phase 2|objective|workflow|stakeholders|risks|लक्ष्य|चरण"),
    ]),
    k("report", "Report", "reports", "Work", title: true, [
        (4, "executive summary|key findings|audit report|annual report|progress report|research report|project report|survey report|inspection report|incident report|कार्यकारी सारांश|वार्षिक रिपोर्ट|प्रगति रिपोर्ट|abschlussbericht|informe anual|rapport annuel|報告書"),
        (3, "a review of|market outlook|findings|recommendations|this report|निष्कर्ष|सिफारिश|सुझाव एवं निष्कर्ष|empfehlungen|recomendaciones"),
        (2, "report|key metrics|year on year|quarter|observations|respondents|रिपोर्ट|bericht|informe|rapport"),
        (1, "survey|analysis|overview|summary|trend|compared to|विश्लेषण|सारांश"),
    ]),
    k("presentation", "Presentation", "presentations", "Documents", title: true),
    k("spreadsheet", "Spreadsheet", "spreadsheets", "Documents"),
    k("note", "Document", "documents", "Documents", title: true),
    k("screenshot", "Screenshot", "screenshots", "Screenshots"),
    k("photo", "Photo", "photos", "Photos"),
    k("audio", "Recording", "recordings", "Audio"),
    k("video", "Video", "videos", "Video"),
    k("screenrec", "Screen recording", "screen recordings", "Screen recordings"),
    k("installer", "Installer", "installers", "Installers"),
    k("archive", "Archive", "archives", "Archives"),
    k("log", "Log file", "log files", "Code"),
    k("subtitle", "Subtitles", "subtitles", "Video"),
    k("code", "Code file", "code files", "Code"),
    k("duplicate", "Copy", "copies", "Duplicates"),
    k("font", "Font", "fonts", "Design"),
    k("design", "Design file", "design files", "Design"),
]
public let KINDS: [String: Kind] = Dictionary(uniqueKeysWithValues: KIND_LIST.map { ($0.id, $0) })
public let PAPER_KINDS: [String] = KIND_LIST.filter(\.isPaper).map(\.id)

// Short made-up texts that teach the small classifier what each kind of paper sounds like.
let SEEDS: [String: [String]] = [
    "invoice": [
        "invoice to client for design services rendered amount payable within thirty days bank details gstin taxable value",
        "supplier buyer hsn code quantity rate cgst sgst total in words rupees only authorised signatory",
        "consulting services month hours rate subtotal tax due upon receipt please remit payment",
        "बीजक ग्राहक मात्रा दर कर योग कुल राशि जीएसटी हस्ताक्षर",
    ],
    "receipt": [
        "order delivered items paneer butter naan delivery fee taxes you paid thank you for ordering restaurant",
        "store cash memo items milk bread mrp discount total cash change visit again",
        "ride fare trip distance base fare tolls you paid driver pickup drop",
        "रसीद दुकान सामान मूल्य कुल नकद धन्यवाद फिर आइए",
    ],
    "upi": [
        "payment successful to merchant upi transaction id bank account debited completed",
        "sent money paid to from bank utr reference number share screenshot",
        "भुगतान सफल यूपीआई बैंक खाता लेनदेन संख्या",
    ],
    "statement": [
        "transactions date narration withdrawal deposit closing balance account holder branch ifsc period",
        "credit card statement payment due minimum due reward points purchases emi credit limit",
        "खाता विवरण जमा निकासी शेष राशि शाखा",
    ],
    "payslip": [
        "earnings basic hra special allowance deductions provident fund professional tax net pay employee designation",
        "salary for the month days worked gross pay net salary credited bank account",
    ],
    "tax": [
        "income tax return acknowledgement assessment year total income refund verification",
        "certificate under section tds deductor employee gross salary deductions chapter",
        "आयकर विवरणी निर्धारण वर्ष कुल आय कर",
    ],
    "bill": [
        "electricity consumer number units consumed meter reading due date current charges arrears pay online",
        "broadband plan monthly rental bill period amount due late fee account number",
        "बिजली उपभोक्ता मीटर यूनिट देय तिथि भुगतान",
    ],
    "insurance": [
        "policy schedule insured vehicle premium cover period nominee claim exclusions",
        "health insurance sum insured members covered waiting period cashless hospitals",
    ],
    "ticket": [
        "boarding pass gate seat flight departs terminal passenger bag drop",
        "train coach berth passenger reservation quota class boarding from station chart",
        "यात्रा ट्रेन कोच सीट यात्री प्रस्थान आगमन",
    ],
    "hotel": [
        "your reservation is confirmed check in check out guests room nights property address cancellation",
        "hotel voucher booking breakfast included deluxe room twin bed guest name",
    ],
    "identity": [
        "government identity card name date of birth address holder number photograph signature",
        "passport surname given names nationality place of issue date of expiry",
        "पहचान पत्र नाम जन्म तिथि पता पिता",
    ],
    "contract": [
        "agreement between parties obligations term termination confidentiality liability governing law signatures witness",
        "landlord tenant monthly rent security deposit premises lock in notice period",
        "किरायानामा मकान मालिक किरायेदार मासिक किराया अवधि",
    ],
    "certificate": [
        "certify that student has completed course awarded with distinction date signature principal",
        "marks obtained maximum subject theory practical result pass division",
        "प्रमाणित किया जाता है छात्र परीक्षा उत्तीर्ण अंक",
    ],
    "resume": [
        "software engineer experience built led team skills python rust education degree projects email phone",
        "objective seeking role internship responsibilities achievements certifications hobbies",
    ],
    "medical": [
        "patient age sex referred by doctor test result unit reference range pathology",
        "rx tablet twice daily after food review after seven days diagnosis",
        "रोगी आयु डॉक्टर दवा जांच परिणाम",
    ],
    "letter": [
        "dear team i am writing to request approval kindly consider regards",
        "respected sir subject application for leave i request you thanking you yours",
        "सेवा में महोदय विषय निवेदन है भवदीय",
    ],
    "study": [
        "chapter questions answer the following explain with examples marks section attempt any five",
        "lecture topics definitions key points summary slide week reading list",
        "अध्याय प्रश्न उत्तर लिखिए अभ्यास पाठ",
    ],
    "paper": [
        "we present a method experiments show improvement over baselines dataset evaluation related work conclusion",
        "abstract keywords introduction methodology results discussion references university department",
    ],
    "meeting": [
        "minutes of the meeting held on present absent agenda points discussed decisions action owner due next meeting date",
        "standup yesterday today blockers team update will follow up assigned to",
        "बैठक दिनांक उपस्थित सदस्य चर्चा निर्णय जिम्मेदारी अगली बैठक",
    ],
    "plan": [
        "project scope objectives deliverables milestones timeline budget risks assumptions stakeholders approval",
        "the system shall allow users to requirements architecture components interface acceptance criteria version",
        "we propose to deliver phase one phase two resources cost team proposal for client",
        "परियोजना उद्देश्य चरण समय सीमा बजट टीम प्रस्ताव",
    ],
    "report": [
        "report executive summary background findings recommendations conclusion figures compared with last year",
        "survey respondents percent observations market growth quarter performance risks next steps",
        "रिपोर्ट सारांश निष्कर्ष सुझाव आंकड़े वर्ष तुलना",
    ],
    "book": [
        "copyright publisher printed edition contents part one chapter preface about the author",
        "novel story she said he looked at the window that morning chapter",
    ],
]

private func set(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
public let EXT: [(String, Set<String>)] = [
    ("pdf", set("pdf")),
    ("image", set("jpg jpeg png heic heif webp gif bmp tiff tif avif")),
    ("audio", set("mp3 m4a wav aac flac ogg opus aiff aif caf amr")),
    ("video", set("mp4 mov m4v mkv avi webm 3gp")),
    ("office", set("docx xlsx pptx epub odt ods odp")),
    ("oldoffice", set("doc xls ppt rtf pages numbers key")),
    ("text", set("txt md mdx markdown html htm csv tsv log org tex srt vtt")),
    ("installer", set("dmg pkg mpkg xip iso apk exe msi deb")),
    ("archive", set("zip gz tgz tar bz2 xz 7z rar zst")),
    ("code", set("js mjs cjs ts tsx jsx py rs go java kt swift c h cc cpp hpp cs rb php sh zsh bash sql json jsonl yaml yml toml xml css scss har ipynb lua r dart vue svelte ttl owl rdf sparql wasm lock env ini conf cfg diff patch")),
    ("font", set("ttf otf woff woff2")),
    ("design", set("svg psd ai fig sketch xd eps blend stl obj mmd excalidraw drawio")),
    ("book", set("epub mobi azw3")),
]
public let PARTIAL = set("crdownload download part partial opdownload aria2 !ut tmp")

/// The drawers, in the order the window shows them.
public let FOLDERS = ["Finance", "Travel", "IDs", "Documents", "Work", "Study", "Books", "Screenshots", "Photos", "Audio", "Video", "Screen recordings", "Design", "Installers", "Archives", "Code", "Duplicates"]
/// Pictures get one more level, so a camera roll does not become one long drawer.
public let PHOTO_GROUPS = ["Food and drink", "Places", "People", "Animals and plants", "Work and desk", "Text and notes", "Things"]
public let HOLDING = "Set aside"

/// Words that say what a file is when they stand in its name. A person typed most of them.
let NAME_CUES: [(kind: String, words: [String])] = [
    ("meeting", "minutes of meeting|meeting|minutes|mom|standup|stand up|action items|बैठक"), ("plan", "spec|specs|specification|proposal|roadmap|handoff|handover|project plan|implementation plan|implementation guide|requirements|prd|sow|scope|प्रस्ताव"),
    ("report", "report|analysis|audit|findings|रिपोर्ट"), ("resume", "resume|cv|curriculum vitae|biodata"), ("invoice", "invoice|quotation|quote"), ("receipt", "receipt|रसीद"), ("statement", "bank statement|account statement|passbook"),
    ("payslip", "payslip|pay slip|salary slip"), ("tax", "form 16|itr|tax return"), ("bill", "bill|बिल"), ("insurance", "insurance|policy"), ("ticket", "ticket|boarding pass|itinerary|टिकट"), ("hotel", "hotel"),
    ("identity", "aadhaar|aadhar|passport|pan card|voter id|आधार"), ("contract", "agreement|contract|nda|offer letter"), ("certificate", "certificate|marksheet|grade sheet|प्रमाण पत्र"), ("medical", "prescription|lab report|discharge summary"),
    ("letter", "letter"), ("study", "lecture|assignment|quiz|syllabus|question paper|homework|class notes"),
].map { k, l in (k, l.split(separator: "|").map { String($0).precomposedStringWithCanonicalMapping }) }

private let rxExt = Rx(#"^.+\.([\p{L}\p{N}!_-]{1,12})$"#)
public func extOf(_ name: String) -> String { rxExt.first(name).map { $0[1].lowercased() } ?? "" }
public func stemOf(_ name: String) -> String { let e = extOf(name); return e.isEmpty ? name : String(name.dropLast(e.count + 1)) }
public func groupOf(_ name: String) -> String { let e = extOf(name); return EXT.first { $0.1.contains(e) }?.0 ?? "other" }

/// A plain word for a size, as Finder counts it.
public func sizeText(_ n: Int64) -> String {
    let d = Double(n)
    if n < 1000 { return "\(n) bytes" }
    if d < 1e6 { return "\(Int((d / 1000).rounded())) KB" }
    if d < 1e9 { return String(format: d < 1e7 ? "%.1f MB" : "%.0f MB", d / 1e6) }
    return String(format: "%.2f GB", d / 1e9)
}
