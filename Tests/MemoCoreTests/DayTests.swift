import XCTest
@testable import MemoCore

final class DayTests: XCTestCase {
    func testMatchesTheSystemCalendar() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let start = cal.date(from: DateComponents(year: 1999, month: 12, day: 25, hour: 13))!
        for n in stride(from: 0, to: 15000, by: 7) {
            let date = cal.date(byAdding: .day, value: n, to: start)!, c = cal.dateComponents([.year, .month, .day, .weekday], from: date), d = Day(date, zone: cal.timeZone)
            XCTAssertEqual([d.ymd.year, d.ymd.month, d.ymd.day], [c.year!, c.month!, c.day!])
            XCTAssertEqual((d.weekday + 1) % 7 + 1, c.weekday!)
            XCTAssertEqual(Day(d.key), d)
        }
    }
    func testMidnightIsLocal() {
        let seoul = TimeZone(identifier: "Asia/Seoul")!, t = 1798729199.0                       // 2026-12-31 23:59:59 한국 시각
        XCTAssertEqual(Day(Date(timeIntervalSince1970: t), zone: seoul).key, "2026-12-31")
        XCTAssertEqual(Day(Date(timeIntervalSince1970: t + 1), zone: seoul).key, "2027-01-01")
    }
    func testTitles() {
        let d = Day("2026-12-31")!
        XCTAssertEqual(d.title(from: d), "12/31 (목)")
        XCTAssertEqual((d + 1).title(from: d), "1/1 (금)")
        XCTAssertEqual(Day("2025-03-05")!.title(from: d), "25/3/5 (수)")
        XCTAssertEqual(d.monday.key, "2026-12-28"); XCTAssertEqual((d.monday + 6).key, "2027-01-03")
        for bad in ["2026-02-30", "2026-13-01", "26-1-1", "2026-12-31x", ""] { XCTAssertNil(Day(bad), bad) }
    }
}
