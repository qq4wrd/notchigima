import XCTest
@testable import MemoCore

/// 맥 한 대. 저마다 자기 폴더를 갖고, `sync`가 iCloud처럼 파일을 옮긴다.
final class Mac {
    let name: String, book: Book, dir: URL
    init(_ name: String, _ base: URL) {
        self.name = name; dir = base.appendingPathComponent(name); book = Book(root: dir, device: name)
        book.main = { $0() }                      // 테스트에서는 읽는 큐에서 바로 이어서 처리한다
    }
    func load(_ d: Day) { let e = XCTestExpectation(); book.load((d + -31)...(d + 7)) { e.fulfill() }; _ = XCTWaiter().wait(for: [e], timeout: 5) }
    func write(_ d: Day, _ rows: [Row]) { book.edit(d, rows); book.save(wait: true) }
    func rows(_ d: Day) -> [Row] { book.page(d).rows }
}

final class BookTests: XCTestCase {
    let d = Day("2026-12-31")!
    var base: URL!
    override func setUp() { base = FileManager.default.temporaryDirectory.appendingPathComponent("memo-" + UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: base) }
    func sync(_ from: Mac, _ to: Mac) {
        let fm = FileManager.default
        for case let u as URL in fm.enumerator(at: from.dir, includingPropertiesForKeys: nil) ?? .init() where u.lastPathComponent.contains("." + from.name + ".") {
            let t = to.dir.appendingPathComponent(u.deletingLastPathComponent().lastPathComponent).appendingPathComponent(u.lastPathComponent)
            try! fm.createDirectory(at: t.deletingLastPathComponent(), withIntermediateDirectories: true); try? fm.removeItem(at: t); try! fm.copyItem(at: u, to: t)
        }
    }
    func meet(_ macs: [Mac]) { for a in macs { for b in macs where a !== b { sync(a, b) } }; for m in macs { m.load(d) } }

    func testThreeMacs() {
        let m = ["mini1", "book", "mini2"].map { Mac($0, base) }
        m[0].write(d, [Row("하나", .todo), Row("둘", .todo), Row("셋", .todo)]); meet(m)
        XCTAssertEqual(m[2].rows(d), m[0].rows(d))
        // 서로 모르는 채로 같은 날을 고친다
        m[0].write(d, [Row("하나", .done), Row("둘", .todo), Row("셋", .todo)])
        m[1].write(d, [Row("하나", .todo), Row("둘", .todo), Row("셋", .done), Row("맥북에서", .dot)])
        m[2].write(d, [Row("하나", .todo), Row("셋", .todo), Row("미니2에서")])
        meet(m)
        XCTAssertEqual(Set(m[0].rows(d).map(\.text)), ["하나", "셋", "맥북에서", "미니2에서"])
        XCTAssertEqual(m[0].rows(d).prefix(2), [Row("하나", .done), Row("셋", .done)])
        XCTAssertEqual(m[0].rows(d), m[1].rows(d)); XCTAssertEqual(m[1].rows(d), m[2].rows(d))
    }
    func testBothStartTheSameEmptyDay() {
        let a = Mac("a", base), b = Mac("b", base)
        a.write(d, [Row("a1", .todo), Row("a2", .todo)]); b.write(d, [Row("b1", .todo), Row("b2", .todo)]); meet([a, b])
        XCTAssertEqual(a.rows(d), b.rows(d)); XCTAssertEqual(a.rows(d).count, 4)
        let t = a.rows(d).map(\.text); XCTAssertTrue(t == ["a1", "a2", "b1", "b2"] || t == ["b1", "b2", "a1", "a2"], "줄이 뒤섞이지 않는다: \(t)")
    }
    func testOldFileDoesNotBringBackADeletedLine() {
        let a = Mac("a", base), b = Mac("b", base)
        a.write(d, [Row("지울 것"), Row("남길 것")]); meet([a, b]); b.write(d, [Row("지울 것"), Row("남길 것"), Row("b")]); meet([a, b])
        a.write(d, [Row("남길 것"), Row("b")]); meet([a, b]); let c = Mac("b", base); c.load(d)            // 앱을 껐다 켠 b
        XCTAssertEqual(c.rows(d), [Row("남길 것"), Row("b")])
    }
    func testLaterEditWinsEvenIfAClockIsSlow() {
        let a = Mac("a", base), b = Mac("b", base)
        a.book.clock.see(Int64(Date().timeIntervalSince1970 * 1000) + 3_600_000)                         // a의 시계가 한 시간 빠르다
        a.write(d, [Row("처음")]); meet([a, b]); b.write(d, [Row("b가 나중에 고침")]); meet([a, b])
        XCTAssertEqual(a.rows(d), [Row("b가 나중에 고침")])
    }
    func testLeftovers() {
        let a = Mac("a", base)
        a.write(d, [Row("보고서", .todo), Row("표 정리", .todo, 1), Row("다 한 것", .done, 1), Row("은행", .todo), Row("점심", .done), Row("메모", .dot), Row("", .todo)])
        let next = d + 1; a.write(next, [Row("미리 적은 일", .todo), Row("", .todo)])
        let left = a.book.left(for: next)!; XCTAssertEqual(left.from, d); XCTAssertEqual(left.picks.map(\.title), ["보고서", "은행"])
        a.book.take([left.picks[0]], from: d, to: next)
        XCTAssertEqual(a.rows(next), [Row("미리 적은 일", .todo), Row("보고서", .todo), Row("표 정리", .todo, 1), Row("", .todo)])
        XCTAssertEqual(a.rows(d).map(\.kind), [.moved, .moved, .done, .todo, .done, .dot, .todo])
        XCTAssertEqual(a.book.left(for: next)!.picks.map(\.title), ["은행"]); a.book.hideLeft(next); XCTAssertNil(a.book.left(for: next))
        a.book.save(wait: true); let b = Mac("a", base); b.load(next); XCTAssertNil(b.book.left(for: next)); XCTAssertEqual(b.rows(next).count, 4)
        XCTAssertEqual(a.book.left(for: d + 5)!.from, next, "주말을 건너뛰어도 마지막 장에서 찾는다")
    }
    func testFoldsAcrossMacs() {
        let a = Mac("a", base), b = Mac("b", base), rows = [Row("회의", .open), Row("안건", .note, 1), Row("준비", .todo, 1), Row("점심")]
        a.write(d, rows); meet([a, b]); XCTAssertEqual(b.rows(d), rows)
        a.write(d, [Row("회의", .shut)] + rows.dropFirst())                                              // a에서 접는 동안
        b.write(d, [rows[0], Row("안건 고침", .note, 1), rows[2], Row("덧붙임", .note, 1), rows[3]])       // b에서는 안쪽을 고친다
        meet([a, b]); XCTAssertEqual(a.rows(d), [Row("회의", .shut), Row("안건 고침", .note, 1), Row("준비", .todo, 1), Row("덧붙임", .note, 1), Row("점심")]); XCTAssertEqual(a.rows(d), b.rows(d))
        a.book.save(wait: true); let again = Mac("a", base); again.load(d); XCTAssertEqual(again.rows(d), a.rows(d))
    }
    func testLeftoversInsideAFold() {
        let a = Mac("a", base), next = d + 1
        a.write(d, [Row("회의", .shut), Row("자료 만들기", .todo, 1), Row("표는 부록에", .note, 2), Row("끝난 것", .done, 1)])
        a.write(next, [Row("오늘 토글", .shut), Row("", .note, 1)])
        let left = a.book.left(for: next)!; XCTAssertEqual(left.picks.map(\.title), ["자료 만들기"], "접힌 토글 안의 일도 남은 일로 찾는다")
        a.book.take(left.picks, from: d, to: next); XCTAssertEqual(a.rows(next), [Row("오늘 토글", .shut), Row("", .note, 1), Row("자료 만들기", .todo), Row("표는 부록에", .note, 1)])
        XCTAssertEqual(a.rows(d).map(\.kind), [.shut, .moved, .note, .done])
    }
    func testLookingWritesNothing() {
        let a = Mac("a", base); a.load(d); a.book.edit(d, [Row()]); XCTAssertFalse(a.book.pending); a.book.save(wait: true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: a.dir.path))
    }
    func testBrokenFileIsSkippedAndReadLater() throws {
        let a = Mac("a", base), b = Mac("b", base); a.write(d, [Row("온전한 글")]); sync(a, b)
        let f = b.dir.appendingPathComponent("2026-12/2026-12-31.a.json"), whole = try Data(contentsOf: f)
        try whole.prefix(20).write(to: f); b.load(d); XCTAssertEqual(b.rows(d), []); try whole.write(to: f); b.load(d); XCTAssertEqual(b.rows(d), [Row("온전한 글")])
    }
    func testMovingTheFolder() {
        let a = Mac("a", base), other = base.appendingPathComponent("other"); a.write(d, [Row("가")]); a.book.move(to: other); a.book.save(wait: true)
        let b = Book(root: other, device: "z"); b.main = { $0() }; let e = XCTestExpectation(); b.load(d...d) { e.fulfill() }; _ = XCTWaiter().wait(for: [e], timeout: 5); XCTAssertEqual(b.page(d).rows, [Row("가")])
    }
    func testFailedSaveIsKept() {
        struct Full: Error {}
        let a = Mac("a", base); var said = 0; a.book.trouble = { if $0 != nil { said += 1 } }; let write = a.book.write
        a.book.write = { _, _ in throw Full() }; a.write(d, [Row("가")]); XCTAssertEqual(said, 1); XCTAssertTrue(a.book.pending)
        a.book.write = write; a.book.save(wait: true); let b = Mac("a", base); b.load(d); XCTAssertEqual(b.rows(d), [Row("가")])
    }
    func testNotesSurviveWhenTheFolderCannotBeWritten() {
        struct Full: Error {}
        let cloud = base.appendingPathComponent("cloud"), here = base.appendingPathComponent("here"), spare = here.appendingPathComponent("2026-12/2026-12-31.a.json").path, fm = FileManager.default
        func open() -> Book { let b = Book(root: cloud, device: "a", outbox: here); b.main = { $0() }; return b }
        let a = open(); a.write = { _, _ in throw Full() }; a.edit(d, [Row("잃으면 안 되는 글", .todo)]); a.save(wait: true)
        XCTAssertTrue(fm.fileExists(atPath: spare))                                    // 여기서 앱이 꺼진다
        let b = open(), e = XCTestExpectation(); b.recover { e.fulfill() }; _ = XCTWaiter().wait(for: [e], timeout: 5); b.save(wait: true)
        XCTAssertEqual(b.page(d).rows, [Row("잃으면 안 되는 글", .todo)]); XCTAssertFalse(fm.fileExists(atPath: spare)); XCTAssertTrue(fm.fileExists(atPath: cloud.appendingPathComponent("2026-12/2026-12-31.a.json").path))
    }
    /// 세 대가 아무렇게나 고치고 아무 때나 파일이 오가도, 다 만나면 셋이 같은 화면이 된다
    func testRandomEditsConverge() {
        var g = SystemRandomNumberGenerator()
        for round in 0..<40 {
            let m = ["a", "b", "c"].map { Mac($0 + "\(round)", base) }; var made = 0
            for _ in 0..<60 {
                let x = m.randomElement(using: &g)!
                if Int.random(in: 0..<3, using: &g) == 0 { let y = m.randomElement(using: &g)!; if x !== y { sync(x, y); y.load(d) }; continue }
                var r = x.rows(d); if r.isEmpty { r = [Row()] }
                let i = Int.random(in: 0..<r.count, using: &g)
                switch Int.random(in: 0..<6, using: &g) {
                case 0, 1: made += 1; r.insert(Row("줄\(made)", .todo), at: Int.random(in: 0...r.count, using: &g))
                case 2: r[i].text += "+"
                case 3: r[i] = Row(r[i].text, r[i].kind == .todo ? .done : .todo)
                case 4: if r.count > 1 { r.remove(at: i) }
                default: made += 2; r.insert(contentsOf: [Row("둘\(made)a", .dot), Row("둘\(made)b", .dot)], at: i)
                }
                let before = x.rows(d); x.write(d, r); if r != before && !(before.isEmpty && r == [Row()]) { XCTAssertEqual(x.rows(d), r, "고친 그대로 보인다") }
            }
            meet(m); XCTAssertEqual(m[0].rows(d), m[1].rows(d)); XCTAssertEqual(m[1].rows(d), m[2].rows(d))
            let again = Mac(m[0].name, base); again.load(d); XCTAssertEqual(again.rows(d), m[0].rows(d), "껐다 켜도 같다")
        }
    }
}
