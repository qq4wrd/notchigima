import XCTest
@testable import MemoCore

/// 맥은 Google Drive에, 아이폰은 iCloud Drive에 적고, 그 사이를 맥이 잇는다
final class BridgeTests: XCTestCase {
    let d = Day("2026-12-31")!
    var base: URL!, mac: Mac!, phone: Mac!, bridge: Bridge!
    override func setUp() {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("bridge-" + UUID().uuidString)
        mac = Mac("mac", base); phone = Mac("phone", base); bridge = Bridge(Shelf(mac.dir), Shelf(phone.dir), device: "mac"); bridge.main = { $0() }
    }
    override func tearDown() { try? FileManager.default.removeItem(at: base) }
    @discardableResult func carry(_ months: Set<String>? = nil) -> (news: Set<Day>, problem: Error?) {
        var out: (Set<Day>, Error?) = ([], nil); bridge.carry(months) { out = ($0, $1) }; bridge.wait(); return out
    }
    /// 폴더 안의 모든 파일과 적은 시각. 같은 내용을 다시 적기만 해도 달라진다(동기화 프로그램은 그것도 올린다).
    func state() -> [String: Date] {
        var out: [String: Date] = [:]
        for m in [mac!, phone!] { for f in m.files { out[m.name + "/" + f] = (try? FileManager.default.attributesOfItem(atPath: m.dir.appendingPathComponent(f).path))?[.modificationDate] as? Date } }
        return out
    }

    func testBothSidesEndUpTheSame() {
        mac.write(d, [Row("맥에서", .todo)]); carry(); phone.load(d); XCTAssertEqual(phone.rows(d), [Row("맥에서", .todo)])
        phone.write(d, [Row("맥에서", .done), Row("폰에서", .dot)]); XCTAssertEqual(carry().news, [d], "맥 쪽에 새로 들어온 날을 알려 준다")
        mac.load(d); XCTAssertEqual(mac.rows(d), phone.rows(d)); XCTAssertEqual(mac.rows(d), [Row("맥에서", .done), Row("폰에서", .dot)])
        for m in [mac!, phone!] { XCTAssertEqual(m.text(d), "- [x] 맥에서\n- 폰에서\n") }
        XCTAssertEqual(phone.files, [".todaymemo/2026-12/2026-12-31.macb.json", ".todaymemo/2026-12/2026-12-31.phone.json", "2026-12/2026-12-31.md"])
    }
    func testStopsWhenNothingIsNew() {
        mac.write(d, [Row("가")]); phone.write(d, [Row("나")]); XCTAssertEqual(carry().news, [d]); let once = state(); XCTAssertEqual(once.count, 6)
        for _ in 0..<4 { XCTAssertEqual(carry().news, []) }; XCTAssertEqual(state(), once, "서로 끝없이 주고받지 않는다")
        let again = Bridge(Shelf(mac.dir), Shelf(phone.dir), device: "mac"); again.main = { $0() }; again.carry { XCTAssertEqual($0, []); XCTAssertNil($1) }; again.wait(); XCTAssertEqual(state(), once, "앱을 껐다 켜도 그대로다")
    }
    func testDeletedLinesStayDeleted() {
        mac.write(d, [Row("지울 것"), Row("남길 것")]); carry(); phone.load(d); phone.write(d, [Row("남길 것")]); carry(); mac.load(d); XCTAssertEqual(mac.rows(d), [Row("남길 것")])
        mac.write(d, [Row()]); carry(); phone.load(d); XCTAssertFalse(phone.book.page(d).written); XCTAssertNil(phone.text(d)); XCTAssertNil(mac.text(d))
    }
    /// 서로 모르는 채로 같은 날을 고치고, 그사이에 다른 맥의 기록도 들어온다
    func testEditsOnThreeDevices() {
        let other = Mac("other", base); mac.write(d, [Row("하나", .todo), Row("둘", .todo)]); carry(); phone.load(d)
        phone.write(d, [Row("하나", .done), Row("둘", .todo)]); mac.write(d, [Row("하나", .todo), Row("둘 고침", .todo)])
        other.write(d, [Row("다른 맥에서", .dot)]); let from = other.dir.appendingPathComponent(".todaymemo/2026-12/2026-12-31.other.json"); try! FileManager.default.copyItem(at: from, to: mac.dir.appendingPathComponent(".todaymemo/2026-12/2026-12-31.other.json"))
        carry(); for m in [mac!, phone!] { m.load(d) }
        XCTAssertEqual(mac.rows(d), phone.rows(d)); XCTAssertEqual(Set(mac.rows(d)), [Row("하나", .done), Row("둘 고침", .todo), Row("다른 맥에서", .dot)])
    }
    func testEveryMonthAtFirstAndOnlySomeLater() {
        let old = d + -400; mac.write(old, [Row("작년 것")]); carry(["2026-12"]); phone.load(old); XCTAssertEqual(phone.rows(old), []); carry(); phone.load(old); XCTAssertEqual(phone.rows(old), [Row("작년 것")])
    }
    func testOldTextIsCorrectedOnTheNextRound() throws {
        mac.write(d, [Row("가")]); carry(); phone.load(d); let old = phone.text(d)!
        phone.write(d, [Row("가"), Row("나")]); try old.write(to: phone.dir.appendingPathComponent("2026-12/2026-12-31.md"), atomically: true, encoding: .utf8)          // 기록만 먼저 도착했다
        carry(); XCTAssertEqual(phone.text(d), old, "보낸 기기의 md가 올 테니 바로 고치지 않는다"); carry(); carry(); XCTAssertEqual(phone.text(d), Markdown.file(phone.rows(d)))
    }
    func testUnreadableRecordIsTriedAgain() throws {
        phone.write(d, [Row("온전한 글")]); let f = phone.dir.appendingPathComponent(".todaymemo/2026-12/2026-12-31.phone.json"), whole = try Data(contentsOf: f)
        try whole.prefix(20).write(to: f); carry(); XCTAssertEqual(mac.files, []); XCTAssertEqual(try Data(contentsOf: f), whole.prefix(20), "덜 온 파일은 건드리지 않는다")
        try whole.write(to: f); carry(); mac.load(d); XCTAssertEqual(mac.rows(d), [Row("온전한 글")])
    }
    func testOwnOldRecordMovesOutOfSight() throws {
        let fm = FileManager.default, to = phone.dir.appendingPathComponent("2026-12"); try fm.createDirectory(at: to, withIntermediateDirectories: true)
        for (name, text) in [("mac", "예전에 이 맥이 적은 글"), ("other", "다른 맥의 글")] { let m = Mac(name, base.appendingPathComponent("old")); m.write(d, [Row(text)]); try fm.moveItem(at: m.dir.appendingPathComponent(".todaymemo/2026-12/2026-12-31.\(name).json"), to: to.appendingPathComponent("2026-12-31.\(name).json")) }
        carry(); carry(); mac.load(d); XCTAssertEqual(Set(mac.rows(d).map(\.text)), ["예전에 이 맥이 적은 글", "다른 맥의 글"]); XCTAssertEqual(phone.files, [".todaymemo/2026-12/2026-12-31.macb.json", "2026-12/2026-12-31.md", "2026-12/2026-12-31.other.json"], "이 맥의 것만 옮긴다")
    }
    func testFullDiskLosesNothing() throws {
        struct Full: Error {}
        var far = Shelf(phone.dir); far.write = { _, _ in throw Full() }; let b = Bridge(Shelf(mac.dir), far, device: "mac"); b.main = { $0() }
        mac.write(d, [Row("가")]); let before = state(); b.carry { XCTAssertNotNil($1) }; b.wait(); XCTAssertEqual(state(), before); XCTAssertNil(carry().problem); phone.load(d); XCTAssertEqual(phone.rows(d), [Row("가")])
    }
    func testRandomEditsConverge() {
        for round in 0..<25 {
            tearDown(); setUp(); var made = 0
            for _ in 0..<40 {
                let x = Bool.random() ? mac! : phone!
                switch Int.random(in: 0..<7) {
                case 0, 1: carry()
                case 2: x.load(d)
                default:
                    x.load(d); var r = x.rows(d); if r.isEmpty { r = [Row()] }; let i = r.indices.randomElement()!
                    switch Int.random(in: 0..<4) { case 0: made += 1; r.insert(Row("줄\(made)", .todo), at: i); case 1: r[i].text += "+"; case 2: r[i] = Row(r[i].text, r[i].kind == .todo ? .done : .todo); default: if r.count > 1 { r.remove(at: i) } }
                    x.write(d, r)
                }
            }
            for _ in 0..<3 { carry() }; for m in [mac!, phone!] { m.load(d); m.book.publish(); m.book.save(wait: true) }
            XCTAssertEqual(mac.rows(d), phone.rows(d), "\(round)번째"); let text = mac.book.page(d).written ? Markdown.file(mac.rows(d)) : ""; for m in [mac!, phone!] { XCTAssertEqual(m.text(d) ?? "", text) }
        }
    }
}
