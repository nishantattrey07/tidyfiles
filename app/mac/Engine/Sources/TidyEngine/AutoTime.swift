import Foundation

/// When new files are sorted by themselves.
public enum AutoWhen: String, Codable, Sendable, CaseIterable { case once, hour, evening }

/// The next time to sort after `last`: the next full hour, or the next evening at `minute` (counted from midnight). A time that is over already means: it was missed, sort now.
public func nextSort(_ when: AutoWhen, last: Date, minute: Int, now: Date = Date(), cal: Calendar = .current) -> Date? {
    var c = DateComponents(); c.minute = min(max(minute, 0), 1439) % 60; c.second = 0
    switch when { case .once: return nil; case .hour: c.minute = 0; case .evening: c.hour = min(max(minute, 0), 1439) / 60 }
    return cal.nextDate(after: min(last, now), matching: c, matchingPolicy: .nextTime) // a clock that was set back must not stop it for long
}
