import Foundation

/// A calendar day in the phone's own time zone, such as "2026-12-26". Plain text order is date order.
public typealias DateKey = String

/// Day arithmetic done on whole days, so clock changes and time zones can't shift a date.
public enum Day {
    public static func key(for date: Date = .now, in timeZone: TimeZone = .current) -> DateKey {
        // Always Gregorian, whatever calendar the phone is set to.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return format(c.year!, c.month!, c.day!)
    }

    /// Midday on that day, for showing it or handing it to a date picker.
    public static func date(_ key: DateKey, in timeZone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = key.split(separator: "-").map { Int($0) ?? 0 }
        guard parts.count == 3 else { return .now }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? .now
    }

    /// A time on that day, from the minutes after midnight.
    public static func date(_ key: DateKey, minute: Double, in timeZone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let whole = Int(minute)
        return calendar.date(bySettingHour: whole / 60, minute: whole % 60, second: 0, of: date(key, in: timeZone)) ?? date(key, in: timeZone)
    }

    /// Minutes after midnight, whatever the day.
    public static func minute(of time: Date, in timeZone: TimeZone = .current) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.hour, .minute], from: time)
        return Double(c.hour! * 60 + c.minute!)
    }

    public static func adding(_ days: Int, to key: DateKey) -> DateKey {
        self.key(number: number(key) + days)
    }

    public static func between(_ start: DateKey, _ end: DateKey) -> Int {
        number(end) - number(start)
    }

    /// `count` days ending at `end`, oldest first.
    public static func last(_ count: Int, endingAt end: DateKey) -> [DateKey] {
        let last = number(end)
        return (0..<count).map { key(number: last - count + 1 + $0) }
    }

    /// The Monday-to-Sunday week containing `key`.
    public static func week(of key: DateKey) -> [DateKey] {
        let day = number(key)
        let monday = day - ((day + 3) % 7 + 7) % 7 // 1 January 1970 was a Thursday.
        return (0..<7).map { self.key(number: monday + $0) }
    }

    static func isKey(_ text: String) -> Bool {
        text.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil
    }

    private static func format(_ year: Int, _ month: Int, _ day: Int) -> DateKey {
        func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return "\(year)-\(pad(month))-\(pad(day))"
    }

    /// Days since 1 January 1970. Out-of-range months and days roll over, as they do on the web.
    static func number(_ key: DateKey) -> Int {
        let parts = key.split(separator: "-").map { Int($0) ?? 0 }
        guard parts.count == 3 else { return 0 }
        let months = parts[0] * 12 + parts[1] - 1
        let (year, month) = (months / 12, months % 12 + 1)
        // Counting years from March puts the leap day last.
        let y = month > 2 ? year : year - 1
        let era = y / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5
        return era * 146_097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719_468 + parts[2] - 1
    }

    static func key(number: Int) -> DateKey {
        let z = number + 719_468
        let era = z / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let m = (5 * dayOfYear + 2) / 153
        let month = m < 10 ? m + 3 : m - 9
        return format(yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, dayOfYear - (153 * m + 2) / 5 + 1)
    }
}
