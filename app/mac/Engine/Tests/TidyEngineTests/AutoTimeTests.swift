import XCTest
@testable import TidyEngine

final class AutoTimeTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Kolkata")!; return c }
    private func at(_ d: Int, _ h: Int, _ m: Int, _ c: Calendar? = nil, month: Int = 12) -> Date { (c ?? cal).date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m))! }
    private func next(_ w: AutoWhen, _ last: Date, now: Date, _ minute: Int = 1140) -> Date? { nextSort(w, last: last, minute: minute, now: now, cal: cal) }

    func testTheNextTime() {
        XCTAssertNil(next(.once, at(4, 9, 0), now: at(4, 9, 0)))
        XCTAssertEqual(next(.hour, at(4, 9, 20), now: at(4, 9, 21)), at(4, 10, 0)); XCTAssertEqual(next(.hour, at(4, 10, 0), now: at(4, 10, 0)), at(4, 11, 0), "not twice in one hour")
        XCTAssertEqual(next(.evening, at(4, 9, 0), now: at(4, 9, 0)), at(4, 19, 0)); XCTAssertEqual(next(.evening, at(4, 19, 0), now: at(4, 19, 1)), at(5, 19, 0), "not twice in one evening")
        XCTAssertEqual(next(.evening, at(4, 20, 0), now: at(4, 20, 0), 21 * 60 + 30), at(4, 21, 30), "a later time, chosen in the evening")
    }
    func testAMissedTimeIsDueNow() {
        XCTAssertLessThan(next(.evening, at(4, 19, 0), now: at(7, 8, 0))!, at(7, 8, 0), "closed for days"); XCTAssertLessThan(next(.hour, at(4, 9, 0), now: at(4, 14, 5))!, at(4, 14, 5), "asleep")
    }
    func testAClockThatWasSetBackAndADayWithoutThatHour() {
        XCTAssertEqual(next(.evening, at(20, 19, 0), now: at(4, 9, 0)), at(4, 19, 0))
        var c = cal; c.timeZone = TimeZone(identifier: "Europe/Berlin")!; let n = nextSort(.evening, last: at(29, 1, 0, c, month: 3), minute: 150, now: at(29, 1, 0, c, month: 3), cal: c)!; XCTAssertEqual(c.component(.day, from: n), 29, "02:30 is left out that night, so it comes a little later"); XCTAssertEqual(c.component(.hour, from: n), 3)
    }
    func testOlderSettingsSortAtOnce() throws {
        let s = try JSONDecoder().decode(Prefs.self, from: Data(#"{"auto":true}"#.utf8)); XCTAssertEqual(s.autoWhen, .once); XCTAssertEqual(s.autoAt, 1140)
        XCTAssertEqual(try JSONDecoder().decode(Prefs.self, from: Data(#"{"auto":true,"autoWhen":"weekly"}"#.utf8)).autoWhen, .once, "a choice this version does not know")
        var r = Prefs(); r.autoWhen = .evening; r.autoAt = 1200; r.autoLast = 7; XCTAssertEqual(try JSONDecoder().decode(Prefs.self, from: JSONEncoder().encode(r)), r)
    }
}
