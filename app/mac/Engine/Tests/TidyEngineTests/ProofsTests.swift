import XCTest
@testable import TidyEngine

/// All names, numbers and papers here are invented.
final class ProofsTests: XCTestCase {
    private func paper(_ text: String, name: String = "scan 12.docx", model: ModelSays? = nil, trained: Bool = false) -> Suggestion {
        var r = Reading(); r.text = text; var c = Context(); if trained { c.trained = PaperReader.shared; c.bayes = Bayes() }
        return decide(FileInfo(path: "/t/" + name), r, c, model: model)
    }
    private let fee = "Kaveri Hills University\nFee Statement (Student Copy)\nName : Rohan Mehta\nRegistration Id : KH22CS0147\nSemester : 4\nDoc No. : F-0212\nDate : 14/07/2025\n1 Tuition Fee 62,000.00\n2 Hostel Charges 48,000.00\nTotal Payable Amount 110,000.00\nPaid Amount 110,000.00"
    private let exam = "NATIONAL ONLINE EXAMINATION\nHALL TICKET\nCandidate Name: Rohan Mehta\nRoll No: ME25S1180\nDate of Birth: 14-02-2005\nExam Date: 09 Nov 2026 Shift: Afternoon\nGate closure 02:30 PM\nSeat number 114\nBring your Aadhaar card or passport\nReport from 01:00 PM to 02:00 PM"

    func testAFeeStatementIsAboutMoneyAndNotAboutStudy() { let s = paper(fee, trained: true); XCTAssertEqual(s.folder, "Finance"); XCTAssertTrue(s.sure) }
    func testAListOfFeesIsNoReceipt() { let s = paper("Kaveri Hills University\nFee structure 2026-27\nB.Sc: tuition 62,000 per semester\nB.Com: tuition 48,000 per semester\nHostel 48,000\nFees once paid are not refunded", trained: true); XCTAssertFalse(s.folder == "Finance" && s.sure) }
    func testAnExamTicketIsNoJourneyAndNoID() {
        for m in [nil, ModelSays(kind: "ticket"), ModelSays(kind: "identity")] { let s = paper(exam, model: m, trained: true); XCTAssertFalse(s.sure); XCTAssertEqual(s.folder, "Documents") }
    }
    func testATicketNeedsAJourney() {
        XCTAssertFalse(paper("Summer concert\nEntry ticket\nRow C, seat 12\nGate opens at 18:00\nRiverton Park", model: ModelSays(kind: "ticket")).sure)
        XCTAssertTrue(hasTrip("From: Port Sela To: Riverton\nCoach B2")); XCTAssertTrue(hasTrip("Flight ZZ 204, seat 21A")); XCTAssertTrue(hasTrip("KHU - PSL, 6 June"))
        XCTAssertFalse(hasTrip("open from 02:00 PM to 05:00 PM")); XCTAssertFalse(hasTrip("the class moved from room 4 to room 9"))
    }
    func testTalkingAboutMoneyIsNoProof() {
        XCTAssertFalse(moneySigns("This report compares the monthly cost of three servers. Small: $212 a month. Total cost over three years: $7,632.00").real)
        XCTAssertFalse(moneySigns("Token cost calculator\nInput $3.00 Output $15.00\nTotal cost $0.05").real)
        XCTAssertTrue(moneySigns("Bill to: Tarang Textiles\n4 locks 3,200.00\nAmount due 3,200.00").real)
        XCTAssertTrue(moneySigns(fee).all)
    }
    func testAppleDoesNotMakeAReceiptOfACalculator() {
        let s = paper("Token receipt calculator\nEnter the price per million tokens\nInput $3.00 Output $15.00\nTotal cost $0.05\nCopy receipt", name: "tool.html", model: ModelSays(kind: "bill")); XCTAssertFalse(s.folder == "Finance" && s.sure)
    }
    func testASimpleBillNeedsNoNumberAndNoName() { XCTAssertEqual(paper("Lake Road Pharmacy\nCash memo\nCough syrup 95.00\nTotal 95.00\nThank you", model: ModelSays(kind: "receipt")).folder, "Finance") }
}
