import Foundation

/// A calendar day, as the register means its dates: no time, no zone.
public struct CivilDate: Sendable, Hashable, Comparable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func < (a: CivilDate, b: CivilDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// "2026-11-09".
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// Days since 1970-01-01 (proleptic Gregorian), for counting between days.
    var ordinal: Int {
        // Howard Hinnant's days_from_civil.
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    init(ordinal z0: Int) {
        let z = z0 + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        self.init(year: yoe + era * 400 + (m <= 2 ? 1 : 0), month: m, day: d)
    }

    public func adding(days: Int) -> CivilDate { CivilDate(ordinal: ordinal + days) }

    public func days(until other: CivilDate) -> Int { other.ordinal - ordinal }

    /// Monday = 1 … Sunday = 7.
    public var weekday: Int { ((ordinal % 7) + 7 + 3) % 7 + 1 }
    /// Noon in Sydney time, so a register calendar day stays on the same day across time zones.
    public var date: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = Dates.sydney
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date(timeIntervalSince1970: 0)
    }
}

/// Dates as mergers.fyi publishes them. The pipeline stores a register date as
/// midday UTC ("2025-09-05T12:00:00Z") so it is the same calendar day in every
/// Australian zone; Tribunal dates are plain "2026-11-09". Either way the first
/// ten characters are the day, which is all the register ever means.
public enum Dates {
    public static let sydney = TimeZone(identifier: "Australia/Sydney")!

    /// Overridable so tests can pin "today".
    nonisolated(unsafe) public static var now: @Sendable () -> Date = { Date() }

    public static func today() -> CivilDate {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = sydney
        let c = cal.dateComponents([.year, .month, .day], from: now())
        return CivilDate(year: c.year!, month: c.month!, day: c.day!)
    }

    public static func day(_ value: String?) -> CivilDate? {
        guard let value, value.count >= 10 else { return nil }
        let s = Array(value.prefix(10))
        guard s[4] == "-", s[7] == "-",
              let y = Int(String(s[0..<4])), let m = Int(String(s[5..<7])), let d = Int(String(s[8..<10])),
              (1...12).contains(m), (1...31).contains(d)
        else { return nil }
        return CivilDate(year: y, month: m, day: d)
    }

    /// A register date string as a `Date` (midday Sydney time), for App Intents and Spotlight.
    public static func date(_ value: String?) -> Date? {
        day(value)?.date
    }

    // en-AU, as the Android app formats them: "June", "July", "Sept".
    static let monthsShort = ["Jan", "Feb", "Mar", "Apr", "May", "June", "July", "Aug", "Sept", "Oct", "Nov", "Dec"]
    static let monthsLong = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let weekdaysShort = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let weekdaysLong = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    public static func monthName(_ m: Int) -> String { monthsLong[m - 1] }

    /// "5 Sep 2025", or "5 Sep" within the current year when `compact`.
    public static func format(_ value: String?, compact: Bool = false) -> String? {
        guard let d = day(value) else { return nil }
        return format(d, compact: compact)
    }

    public static func format(_ d: CivilDate, compact: Bool = false) -> String {
        compact && d.year == today().year ? "\(d.day) \(monthsShort[d.month - 1])" : "\(d.day) \(monthsShort[d.month - 1]) \(d.year)"
    }

    /// "Mon 9 Nov".
    public static func weekdayShort(_ d: CivilDate) -> String {
        "\(weekdaysShort[d.weekday - 1]) \(d.day) \(monthsShort[d.month - 1])"
    }

    /// "Monday 9 November".
    public static func weekdayLong(_ d: CivilDate) -> String {
        "\(weekdaysLong[d.weekday - 1]) \(d.day) \(monthsLong[d.month - 1])"
    }

    public static func daysUntil(_ value: String?) -> Int? {
        day(value).map { today().days(until: $0) }
    }

    /// Whether something spread over days (a hearing) began before today and hasn't ended.
    public static func underWay(_ start: String?, _ end: String?) -> Bool {
        (daysUntil(start) ?? 0) < 0 && (daysUntil(end) ?? -1) >= 0
    }

    /// When a coming date is, for a list: "in 3 days", or for one already
    /// under way "under way, until 19 Nov".
    public static func upcoming(_ start: String?, _ end: String?) -> String? {
        underWay(start, end) ? "under way, until \(format(end, compact: true) ?? "")" : relative(start)
    }

    /// "9 Nov", or a span over days "9 – 19 Nov 2026" (compact within this year).
    public static func span(_ start: String?, _ end: String?, compact: Bool = false) -> String? {
        guard let a = day(start) else { return nil }
        guard let b = day(end), b > a else { return format(start, compact: compact) }
        let to = format(end, compact: compact) ?? ""
        return a.year == b.year && a.month == b.month ? "\(a.day) – \(to)" : "\(format(start, compact: true) ?? "") – \(to)"
    }

    /// "today", "tomorrow", "in 5 days", "yesterday", "3 days ago".
    public static func relative(_ value: String?) -> String? {
        guard let n = daysUntil(value) else { return nil }
        switch n {
        case 0: return "today"
        case 1: return "tomorrow"
        case -1: return "yesterday"
        case 2...: return "in \(n) days"
        default: return "\(-n) days ago"
        }
    }

    /// A timestamp with a zone ("2026-11-05T09:14:03+11:00"), for ordering within a day.
    public static func instant(_ value: String?) -> Date? {
        guard let value else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: value) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: value)
    }
}
