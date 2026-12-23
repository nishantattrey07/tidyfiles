import XCTest
@testable import TidyEngine

/// Spending, Details and Coming up are gone. Only what the app saved for them goes, and nothing else.
final class RetiredTests: XCTestCase {
    func testOnlyTheOldRemindersAreTakenBack() {
        XCTAssertEqual(retiredNotices(["date-2026-12-30", "code-quiet", "date-", "date-2026-12-30-x", "my date-2026-12-30", UUID().uuidString, "date-2027-01-02"]), ["date-2026-12-30", "date-2027-01-02"])
    }
    func testOnlyTheTwoSavedListsGo() throws {
        let w = World(["note.txt": "a"]), s = Store(support: join(w.home, "support")), all = ["money.json", "reminders.json", "settings.json", "cards.json", "private.json", "baseline.json", "my money.json"]; XCTAssertFalse(s.hasRetired)
        for n in all { try Data("{}".utf8).write(to: URL(fileURLWithPath: join(s.support, n))) }; XCTAssertTrue(s.hasRetired); s.dropRetired(); s.dropRetired()
        XCTAssertFalse(s.hasRetired); XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: s.support)), Set(all).subtracting(RETIRED_FILES)); XCTAssertTrue(FileManager.default.fileExists(atPath: join(w.root, "note.txt")))
    }
}
