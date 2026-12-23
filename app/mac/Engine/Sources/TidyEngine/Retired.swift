import Foundation

// What earlier versions left behind for pages that are gone: Spending, Details and Coming up.

private let rxRetired = Rx(#"^date-\d{4}-\d{2}-\d{2}$"#)
/// The reminders of Coming up, and no other message of the app.
public func retiredNotices(_ ids: [String]) -> [String] { ids.filter { rxRetired.test($0) } }
/// The app's own saved data for these pages, by exact name.
public let RETIRED_FILES = ["money.json", "reminders.json"]
extension Store {
    public var hasRetired: Bool { RETIRED_FILES.contains { FileManager.default.fileExists(atPath: join(support, $0)) } }
    public func dropRetired() { for n in RETIRED_FILES { try? FileManager.default.removeItem(atPath: join(support, n)) } }
}
