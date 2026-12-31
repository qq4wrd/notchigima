import Foundation

/// 날짜 하나. 시각이나 시간대가 끼어들지 않도록 1970-01-01부터 센 날 수로만 들고 있는다.
public struct Day: Hashable, Comparable, Sendable {
    public let serial: Int

    public init(serial: Int) { self.serial = serial }

    /// 어떤 순간이 이 맥의 현지 시각으로 며칠인지
    public init(_ date: Date = Date(), zone: TimeZone = .autoupdatingCurrent) {
        serial = Int(((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86400).rounded(.down))
    }

    /// "2026-12-31"
    public init?(_ key: String) {
        let p = key.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard key.count == 10, p.count == 3, let y = p[0], let m = p[1], let d = p[2], (1...12).contains(m), (1...31).contains(d) else { return nil }
        self.init(year: y, month: m, day: d)
        guard self.key == key else { return nil }          // 2월 30일 같은 날짜
    }

    public init(year: Int, month: Int, day: Int) {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400, yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        serial = era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
    }

    public var ymd: (year: Int, month: Int, day: Int) {
        let z = serial + 719468, era = (z >= 0 ? z : z - 146096) / 146097, doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
    }

    /// 월요일이 0, 일요일이 6
    public var weekday: Int { ((serial + 3) % 7 + 7) % 7 }
    public var monday: Day { self + -weekday }
    public static let names = ["월", "화", "수", "목", "금", "토", "일"]

    public var key: String { let d = ymd; return Day.pad(d.year, 4) + "-" + Day.pad(d.month, 2) + "-" + Day.pad(d.day, 2) }
    public var month: String { String(key.prefix(7)) }
    /// "12/31"
    public var short: String { let d = ymd; return "\(d.month)/\(d.day)" }
    /// "12/31 (목)". 해가 다르고 한 달 넘게 떨어진 날만 "25/12/31 (수)"처럼 해를 붙인다
    public func title(from today: Day) -> String {
        let far = ymd.year != today.ymd.year && abs(serial - today.serial) > 31
        return (far ? Day.pad(ymd.year % 100, 2) + "/" : "") + "\(short) (\(Day.names[weekday]))"
    }

    public static func + (a: Day, n: Int) -> Day { Day(serial: a.serial + n) }
    public static func < (a: Day, b: Day) -> Bool { a.serial < b.serial }
    private static func pad(_ n: Int, _ width: Int) -> String { let s = String(n); return String(repeating: "0", count: max(0, width - s.count)) + s }
}
