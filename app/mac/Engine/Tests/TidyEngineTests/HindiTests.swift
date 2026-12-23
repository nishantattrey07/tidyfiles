import XCTest
@testable import TidyEngine

/// A phone photo of a Hindi electricity bill. The table is what Tesseract gave for the practice picture; the second list is what macOS gave for its numbers.
final class HindiTests: XCTestCase {
    private let table = """
5	1	1	1	1	1	98	108	138	46	95.997345	बिजली
5	1	1	1	1	2	250	108	84	46	95.401634	बिल
5	1	2	1	1	1	98	219	100	19	94.733116	राजस्थान
5	1	2	1	1	2	206	211	56	27	96.599876	ऊर्जा
5	1	2	1	1	3	270	211	78	27	95.872711	वितरण
5	1	2	1	1	4	358	216	99	29	95.182884	(अभ्यास)
5	1	3	1	1	1	98	287	106	28	62.197269	उपभोक्ता
5	1	3	1	1	2	213	290	70	25	93.214035	संख्या:
5	1	3	1	1	3	296	294	83	21	0.000000	9982
5	1	3	1	2	1	98	334	47	27	95.976608	बिल
5	1	3	1	2	2	153	336	71	25	93.165382	संख्या:
5	1	3	1	2	3	254	340	48	21	0.000000	774.
5	1	3	1	3	1	98	380	79	29	91.813156	दिनांक:
5	1	3	1	3	2	191	385	150	22	0.000000	0/2/2026
5	1	3	1	4	1	98	427	35	29	96.912735	देय
5	1	3	1	4	2	141	427	59	27	92.394180	तिथि:
5	1	3	1	4	3	213	432	151	22	0.000000	26/]2/2026
5	1	3	1	5	1	104	513	58	35	96.639404	यूनिट
5	1	3	2	1	1	104	581	55	27	96.497864	ऊर्जा
5	1	3	2	1	2	168	589	58	27	86.314293	शुल्क
5	1	4	1	1	1	104	656	36	19	94.221497	कर
5	1	5	1	1	1	98	748	62	35	96.787323	कुल
5	1	5	1	1	2	170	738	71	35	95.984795	राशि
5	1	6	1	1	1	855	519	48	21	0.000000	22
5	1	6	1	2	1	761	589	13	19	31.833473	र
5	1	6	1	2	2	805	587	98	25	0.000000	,590.00
5	1	7	1	1	1	787	656	13	19	83.296959	र
5	1	7	1	1	2	812	654	91	21	86.957825	250.00
5	1	8	1	1	1	726	749	18	24	59.316525	र
5	1	8	1	1	2	782	746	126	33	0.000000	,840.00
"""
    func testHindiWordsAndCleanNumbers() {
        let W = 1008, H = 1260, h = wordsFromTSV(table, width: W, height: H); XCTAssertEqual(h.count, 30)
        func n(_ t: String, _ x: Double, _ y: Double, _ w: Double) -> SeenWord { SeenWord(t, x: x / Double(W), y: y / Double(H), w: w / Double(W), h: 24 / Double(H), sure: 0.9) }
        let mac = [n("9982", 296, 292, 84), n("7741", 254, 338, 60), n("10/12/2026", 191, 384, 150), n("26/12/2026", 213, 431, 151), n("212", 855, 517, 48), n("1,590.00", 780, 586, 122), n("250.00", 812, 653, 91), n("1,840.00", 755, 745, 152), n("Pahic", 98, 382, 80)]
        let t = joinReadings(mac: mac, hindi: h)!; print(t)
        XCTAssertTrue(t.hasPrefix("बिजली बिल\n")); XCTAssertTrue(t.contains("दिनांक: 10/12/2026")); XCTAssertTrue(t.contains("देय तिथि: 26/12/2026")); XCTAssertTrue(t.contains("कुल राशि  ₹1,840.00")); XCTAssertFalse(t.contains("Pahic"))
        var r = Reading(); r.text = t; r.how = "ocr"; let s = decide(FileInfo(path: "/x/WhatsApp Image 2026-12-12 at 18.22.10.jpeg"), r)
        XCTAssertEqual(s.kind, "bill"); XCTAssertEqual(s.folder, "Finance"); XCTAssertEqual(s.date, "2026-12-10"); XCTAssertEqual(s.amount?.text, "₹1,840"); print("#", s.stem)
    }
    func testNoHindiMeansNoJoin() { XCTAssertNil(joinReadings(mac: [SeenWord("Total", x: 0.1, y: 0.1, w: 0.1, h: 0.02)], hindi: [SeenWord("शि", x: 0, y: 0, w: 0.1, h: 0.1, sure: 0.5)])) }
    func testStrayHindiOnAnEnglishPageIsLeftOut() {
        func row(_ t: String, _ i: Int, _ sure: Double) -> SeenWord { SeenWord(t, x: Double(i % 10) / 10, y: Double(i / 10) / 50, w: 0.08, h: 0.015, sure: sure) }
        let stray = (0..<20).map { row("फल", $0 * 10, 0.6) }, noise = (0..<380).map { row("०8००८", $0, 0.1) }, mac = (0..<300).map { row("counter", $0, 0.9) }
        XCTAssertNil(joinReadings(mac: mac, hindi: stray + noise))
        XCTAssertNotNil(joinReadings(mac: mac, hindi: stray + noise.prefix(60)), "a page in both languages keeps its Hindi")
    }
    func testSpotsHindiInDrawingOrder() {
        XCTAssertFalse(brokenHindi("प्रमाण पत्र\nसरस्वती विद्यालय, जयपुर\nप्रमाणित किया जाता है कि आशा वर्मा ने वार्षिक परीक्षा उत्तीर्ण की है।")); XCTAssertFalse(brokenHindi("Plain English text"))
        XCTAssertTrue(brokenHindi("प्रमाण पत्र ि कया जाता है ि क आशा वमार् ने वािषर्क परीक्षा ी ि")) ; XCTAssertTrue(brokenHindi("\u{FFFD}माण प\u{FFFD} सर\u{FFFD}ती विद्यालय"))
    }
    func testShopNameOnASlip() {
        XCTAssertEqual(findSender("Blue Lotus Coffee\nReceipt no 88\nDate: 14/12/2026\nFilter coffee x1 90.00\nTotal ₹250.00")?.name, "Blue Lotus Coffee")
        XCTAssertEqual(findSender("Anand & Sons\nBill no 12\nRice 5kg 400\nTotal 400")?.name, "Anand & Sons")
        XCTAssertNil(findSender("Rent Agreement\nReceipt no 1\nTotal 5")); XCTAssertNil(findSender("Weekly Reading Plan\nMonday\nTotal pages"))
    }
}
