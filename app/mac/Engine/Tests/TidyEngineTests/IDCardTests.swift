import XCTest
@testable import TidyEngine

/// All names and numbers here are invented.
final class IDCardTests: XCTestCase {
    private func picture(_ text: String, card: Bool?, name: String = "scan 7.jpg", model: ModelSays? = nil) -> Suggestion {
        var r = Reading(); r.text = text; r.look = Look(mark: 1, sharp: 1, pixels: 4, w: 2, h: 2, card: card)
        return decide(FileInfo(path: "/t/" + name), r, Context(), model: model)
    }
    private let student = "Kaveri Hills University\nName : Rohan Mehta\nEnroll No: KH22CS0147\nProgram: Physics\nAuth. Signatory"

    func testACardWithTheWordsAndTheShapeIsAnID() {
        for t in [student, "ORBITAL FOODS PVT LTD\nVikram Sethi\nEmp Code: 1183\nDesignation: Supervisor\nBlood Group: A+", "IDENTITY CARD\nMallard Works\nName: Ravi Shetty\nToken 338",
                  "Valid Upto 30-06-29\nDOB 14-02-2005\nBlood Group O+\nThis card must be worn at all times\nIf found return to Kaveri Hills University", "हिमगिरि विश्वविद्यालय\nछात्र पहचान पत्र\nनाम : अमित वर्मा\nनामांकन संख्या : 220145"] {
            let s = picture(t, card: true); XCTAssertEqual(s.kind, "identity", t); XCTAssertTrue(s.sure, t); XCTAssertEqual(s.folder, "IDs", t)
        }
    }
    func testAVagueAnswerDoesNotTurnTheCardIntoAPhoto() { XCTAssertEqual(picture(student, card: true, name: "WhatsApp Image 2026-03-04 at 09.10.11.jpeg", model: ModelSays(kind: "note")).folder, "IDs") }
    func testTheWordsAloneWait() {
        let s = picture("Eastmere University\nHostel letter\nName: Hana Sato\nStudent No. 7712045\nValid until 31 May 2027", card: false)
        XCTAssertEqual(s.kind, "identity"); XCTAssertFalse(s.sure)
    }
    func testAPictureReadBeforeTheShapeWasKnownIsJudgedAsBefore() { XCTAssertEqual(picture(student, card: nil).kind, "photo") }
    func testCardsThatAreNoIDs() {
        for t in ["SARVODAYA BANK\nDEBIT CARD\n0000 1111 2222 3333\nVALID THRU 09/30\nKIRAN DESAI", "Vikram Sethi\nSales Head\nOrbital Foods Pvt Ltd\n+91 90000 00077\n14 Mill Road", "SIM CARD\nCard No 8991 0000 1111\nKeep this card safe\nValid for 90 days",
                  "FRESH BASKET STORE\nLoyalty Card\nMember No 88102\nCollect points on every visit", "SAFEHARBOUR HEALTH INSURANCE\nMember ID 90011223\nName: Lata Joshi\nPolicy No 5500\nValid till 31-03-2027"] {
            let s = picture(t, card: true); XCTAssertFalse(s.kind == "identity" && s.sure, t)
        }
    }
    func testAnExamTicketIsNotASureID() {
        XCTAssertFalse({ $0.kind == "identity" && $0.sure }(picture("NATIONAL ONLINE EXAMINATION\nHALL TICKET\nCandidate Name: Rohan Mehta\nRoll No: ME25S1180\nDate of Birth: 14-02-2005\nExam Date: 09 Nov 2026\nBring your Aadhaar card or passport", card: false)))
    }
    func testAppleAloneCannotMakeAnExamTicketAnID() {
        let s = picture("ADMIT CARD\nKaveri Hills University\nName: Asha Pillai\nEnrolment No: KH22CS0201\nDate of Birth: 04-05-2004\nSemester End Examination\nCentre: Block C", card: false, model: ModelSays(kind: "identity"))
        XCTAssertFalse(s.kind == "identity" && s.sure)
        let weak = picture("ADMIT CARD\nKaveri Hills University\nName: Asha Pillai\nEnrolment No: KH22CS0201\nSemester End Examination\nCentre: Block C\nAuthorised Signatory", card: false, model: ModelSays(kind: "identity"))
        XCTAssertFalse(weak.kind == "identity" && weak.sure)
    }
    func testALabelNeedsAValueAndCountsOnce() {
        XCTAssertFalse(idSigns("Class notes. Student ID and employee ID are examples of a primary key in a table", card: false).words)
        XCTAssertFalse(idSigns("Student ID 2201 is on the list of the winners today", card: false).words, "the same words are not a number and a card")
    }
    func testTheShapeOfACard() {
        XCTAssertTrue(looksLikeCard(long: 856, short: 540, letter: 27, lines: 8))
        XCTAssertFalse(looksLikeCard(long: 2970, short: 2100, letter: 42, lines: 20), "a page")
        XCTAssertFalse(looksLikeCard(long: 1600, short: 1000, letter: 14, lines: 20), "small letters")
        XCTAssertFalse(looksLikeCard(long: 1500, short: 700, letter: 28, lines: 20), "a phone screen")
        XCTAssertFalse(looksLikeCard(long: 856, short: 540, letter: 27, lines: 0))
    }
}
