import XCTest
@testable import TidyEngine

// Does it put everyday papers in the right drawer? Short texts in the words such papers use, many of them easy to mix up.
// All made up here, so this number says that the rules hold together. It does not say how well your own papers will do.
private let PAPERS: [(String, String)] = [
    ("Finance", "Jio Fiber\nBill number 5521\nBill period 01 Nov to 30 Nov\nPlan charges ₹999.00\nGST ₹179.82\nTotal payable ₹1,178.82\nDue date 15/12/2026"),
    ("Finance", "BSES Rajdhani\nElectricity bill for October\nConsumer number 100200\nUnits consumed 210\nEnergy charges 1290\nAmount payable Rs. 1,622\nPay before 21-11-2026"),
    ("Finance", "Tax Invoice\nSold by: Appario Retail\nOrder number 402-88\nUSB cable 1 x 299\nIGST 45.61\nTotal 299.00\nAmount in words: two hundred ninety nine only"),
    ("Finance", "Swiggy\nOrder summary\nPaneer roll x2 240\nDelivery fee 35\nTotal paid ₹275\nPaid via UPI\nThank you for your order"),
    ("Finance", "Payment successful\n₹450\nPaid to Sharma Medicos\nUPI transaction ID 4482991\nFrom: State Bank"),
    ("Finance", "HDFC Bank\nStatement of account\nStatement period 01/11/2026 to 30/11/2026\nOpening balance 12,000\nWithdrawal Deposit Closing balance 9,120"),
    ("Finance", "Credit card statement\nMinimum amount due 1,200\nTotal amount due 24,300\nAvailable credit limit 75,700\nTransactions: Swiggy 420, Uber 210"),
    ("Finance", "Payslip for November 2026\nEmployee ID 88\nBasic salary 40,000\nHRA 16,000\nProvident fund 4,800\nNet pay 51,200"),
    ("Finance", "FORM NO. 16\nCertificate under section 203 of the Income-tax Act for tax deducted at source\nAssessment year 2026-27\nTDS"),
    ("Finance", "Invoice\nHetzner Online GmbH\nInvoice no. R0012\nServer CX22 4.15\nVAT 0.79\nTotal €4.94"),
    ("Finance", "नकद रसीद\nरसीद संख्या 41\nचाय पत्ती 120\nचीनी 90\nकुल राशि ₹210\nभुगतान रसीद"),
    ("Finance", "बिजली बिल\nउपभोक्ता संख्या 7781\nबिल संख्या 12\nदेय तिथि 20/12/2026\nकुल देय राशि ₹1,840"),
    ("Travel", "IndiGo\nBoarding pass\nPNR A7K2QX\nFlight 6E 2043 DEL to BLR\nBoarding time 06:10\nSeat 14C Gate 32B"),
    ("Travel", "Electronic Reservation Slip\nIRCTC\nPNR 2839912\nTrain no 12951 Rajdhani\nCoach B4 Berth 22\nPassenger details\nTotal fare 2,405"),
    ("Travel", "Your booking confirmation\nHotel Sea Breeze, Goa\nCheck-in 24 Dec\nCheck-out 27 Dec\nGuests 2\nRoom type deluxe\nTotal price ₹9,600"),
    ("Travel", "E-ticket itinerary\nPassenger ASHA VERMA\nDeparture Delhi 09:20\nArrival Tokyo Narita 20:05\nBaggage 23 kg"),
    ("IDs", "Government of India\nUnique Identification Authority of India\nAadhaar\nDOB 01/01/1999 Female\n1234 5678 9012"),
    ("IDs", "INCOME TAX DEPARTMENT  GOVT. OF INDIA\nPermanent Account Number Card\nABCDE1234F\nName ASHA VERMA"),
    ("IDs", "Republic of India Passport\nSurname VERMA\nGiven name ASHA\nPlace of birth Pune\nDate of expiry 02/02/2032"),
    ("Documents", "RENT AGREEMENT\nThis agreement is made between the landlord and the tenant, hereinafter called the parties. Monthly rent of Rs 18,000 is payable by the 5th. Term of 11 months. In witness whereof"),
    ("Documents", "NON-DISCLOSURE AGREEMENT\nThe parties agree to keep all confidential information secret. Governing law: India. Termination by notice."),
    ("Documents", "Policy schedule\nPolicy number 8812\nSum insured ₹5,00,000\nPremium ₹7,840\nNominee: R Verma\nInsurer: Star Health"),
    ("Documents", "This is to certify that Asha Verma has successfully completed the course on Data Structures. Awarded on 12 May 2026"),
    ("Documents", "Asha Verma\nCurriculum vitae\nWork experience: two years, backend engineer\nEducation: B.Tech\nSkills: Rust, SQL\nProjects\nlinkedin.com/in/asha"),
    ("Documents", "City Diagnostic Centre\nLab report\nPatient name: A. Verma\nTest: Haemoglobin 13.1 reference range 12-15\nSample collected 02/12/2026"),
    ("Documents", "To whom it may concern\nSubject: leave application\nDear Sir,\nI kindly request leave for two days.\nYours sincerely,\nAsha"),
    ("Documents", "To the Principal\nDear Madam,\nPlease accept my application for the science club.\nYours faithfully,\nRavi"),
    ("Study", "Operating systems lecture notes\nUnit 1: processes\nDefinition: a process is a program in execution\nExercise 1\nHomework for next week"),
    ("Study", "Abstract. We propose a new index for graph search. Our results show lower latency on two datasets.\n1 Introduction\n2 Related work\nReferences [1] et al. arXiv 2401"),
    ("Study", "Question paper\nMathematics, semester III\nAnswer all questions\nTime: 3 hours  Maximum marks: 80\nQ1. State and prove the theorem"),
    ("Books", "The Small Boat\nCopyright © 2019 by the author. All rights reserved. No part of this publication may be reproduced.\nISBN 978-0-00\nTable of contents\nChapter 1"),
    ("Finance", "Uber\nYour trip on 3 December\nTrip fare ₹212\nTaxes ₹10\nTotal ₹222\nPayment: UPI\nReceipt"),
    ("Finance", "College of Arts\nFee receipt\nReceipt no 551\nReceived from Asha Verma\nTuition fee 22,000\nTotal amount paid ₹22,000"),
    ("Finance", "Apollo Pharmacy\nCash memo\nDolo 650 x 1  30.00\nVitamin C x 1 45.00\nTotal ₹75.00\nGSTIN 07AAA"),
    ("Study", "Notes on contract law, lecture 4\nAn agreement needs offer and acceptance. Definition of consideration. Exercise: is an invoice an offer? Homework: read chapter 3"),
    ("Documents", "Offer letter\nDear Asha, we are pleased to offer you the position of engineer. This employment agreement sets out your salary and notice period. Termination: 60 days."),
    // Other languages
    ("Finance", "Rechnung\nRechnungsnummer 2026-118\nRechnungsdatum 03.12.2026\nNettobetrag 100,00 €\nMwSt 19,00 €\nGesamtbetrag 119,00 €"),
    ("Finance", "Factura\nNúmero de factura 88\nFecha 03/12/2026\nBase 50,00 €\nIVA 10,50 €\nTotal a pagar 60,50 €"),
    ("Finance", "請求書\n請求書番号 1182\n発行日 2026年12月3日\nご請求金額 ¥12,800\n小計 ¥11,636"),
    ("Finance", "वीज बिल\nबिल क्रमांक 771\nदिनांक 03/12/2026\nएकूण रक्कम ₹1,320"),
    ("Travel", "Bordkarte\nAbflug 09:20\nFlug LH 760\nSitz 14A\nGate B22"),
]
private func read(_ text: String, _ name: String = "scan0001.pdf") -> Suggestion { var f = FileInfo(path: "/r/\(name)"); f.birth = 1_797_724_800_000; var c = Context(); c.bayes = Bayes(); var r = Reading(); r.text = text; return decide(f, r, c) }

final class AccuracyTests: XCTestCase {
    func testEverydayPapers() {
        var right = 0, sure = 0, wrong: [String] = [], sureWrong: [String] = []
        for (want, text) in PAPERS {
            let r = read(text); if r.sure { sure += 1 }
            if r.folder == want { right += 1 } else { let s = "\(want) but got \(r.folder) (\(r.kind) \(r.conf)): \(text.prefix(50).replacingOccurrences(of: "\n", with: " / "))"; wrong.append(s); if r.sure { sureWrong.append(s) } }
        }
        print("# \(right) of \(PAPERS.count) right, \(sure) sure, \(sureWrong.count) sure and wrong"); wrong.forEach { print("#   \($0)") }
        XCTAssertEqual(sureWrong, []); XCTAssertGreaterThanOrEqual(Double(right) / Double(PAPERS.count), 0.9)
    }
    func testNoClearSignWaitsForYou() {
        for t in ["Remember the blue one for Saturday, and ask about the second key at the desk.", "Team lunch options\nPlace A is near\nPlace B is cheaper", "Things I like about the new office and what to change next year"] { XCTAssertFalse(read(t).sure, t) }
    }
    func testNamesInOtherLanguages() {
        XCTAssertEqual(read("Rechnung\nHetzner Online GmbH\nRechnungsnummer 2026-118\nRechnungsdatum 03.12.2026\nGesamtbetrag 119,00 €").stem, "2026-12-03 Hetzner invoice €119")
        XCTAssertEqual(read("請求書\n請求書番号 1182\n発行日 2026年12月3日\nご請求金額 ¥12,800").stem, "2026-12-03 Invoice ¥12,800")
    }
}
