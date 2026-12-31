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
    /// 저장 폴더에 있는 파일들. 숨은 것까지 모두
    var files: [String] { (FileManager.default.enumerator(atPath: dir.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".json") || $0.hasSuffix(".md") }.sorted() }
    func text(_ d: Day) -> String? { try? String(contentsOf: dir.appendingPathComponent("\(d.month)/\(d.key).md"), encoding: .utf8) }
}

final class BookTests: XCTestCase {
    let d = Day("2026-12-31")!
    var base: URL!
    override func setUp() { base = FileManager.default.temporaryDirectory.appendingPathComponent("memo-" + UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: base) }
    /// `text`면 사람이 읽는 md도 함께 옮긴다. iCloud에서는 둘이 따로 도착할 수 있다.
    func sync(_ from: Mac, _ to: Mac, text: Bool = false) {
        let fm = FileManager.default
        for path in from.files where path.contains("." + from.name + ".") || (text && path.hasSuffix(".md")) {
            let t = to.dir.appendingPathComponent(path)
            try! fm.createDirectory(at: t.deletingLastPathComponent(), withIntermediateDirectories: true); try? fm.removeItem(at: t); try! fm.copyItem(at: from.dir.appendingPathComponent(path), to: t)
        }
    }
    /// 1.1이 적던 자리(md가 놓이는 폴더)에 기록을 둔다
    func past(_ name: String, _ day: Day, _ rows: [Row], in dir: URL) {
        let m = Mac(name, base.appendingPathComponent("past-" + UUID().uuidString)), to = dir.appendingPathComponent("\(day.month)/\(day.key).\(name).json"), fm = FileManager.default
        m.write(day, rows); try! fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! fm.moveItem(at: m.dir.appendingPathComponent(".todaymemo/\(day.month)/\(day.key).\(name).json"), to: to)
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
        let f = b.dir.appendingPathComponent(".todaymemo/2026-12/2026-12-31.a.json"), whole = try Data(contentsOf: f)
        try whole.prefix(20).write(to: f); b.load(d); XCTAssertEqual(b.rows(d), []); try whole.write(to: f); b.load(d); XCTAssertEqual(b.rows(d), [Row("온전한 글")])
    }
    // MARK: 사람이 읽는 md와 숨긴 기록

    func testOnlyMarkdownIsInSight() {
        let a = Mac("a", base); a.write(d, [Row("팀 회의"), Row("발표", .todo), Row("예약", .done)])
        XCTAssertEqual(a.files, [".todaymemo/2026-12/2026-12-31.a.json", "2026-12/2026-12-31.md"]); XCTAssertEqual(a.text(d), "팀 회의\n- [ ] 발표\n- [x] 예약\n")
        a.write(d, [Row("팀 회의"), Row("발표", .done)]); XCTAssertEqual(a.text(d), "팀 회의\n- [x] 발표\n")
        a.write(d, [Row()]); XCTAssertEqual(a.files, [".todaymemo/2026-12/2026-12-31.a.json"], "모두 지운 날은 md도 없앤다. 지웠다는 기록은 남는다")
    }
    func testEveryMacEndsWithTheSameText() {
        let a = Mac("a", base), b = Mac("b", base)
        a.write(d, [Row("함께", .todo)]); sync(a, b, text: true); b.load(d)
        a.write(d, [Row("함께", .done)]); b.write(d, [Row("함께", .todo), Row("b에서", .dot)]); meet([a, b])                // 서로 모르는 채로 고친 뒤 만난다
        for x in [a, b] { x.book.publish(); x.book.save(wait: true); XCTAssertEqual(x.text(d), "- [x] 함께\n- b에서\n") }
    }
    func testWaitsForTheTextTheOtherMacSends() {
        let a = Mac("a", base), b = Mac("b", base)
        a.write(d, [Row("하나")]); sync(a, b); b.load(d); b.book.publish(); b.book.save(wait: true); XCTAssertNil(b.text(d), "보낸 쪽의 md가 올 테니 같은 이름의 파일을 만들지 않는다")
        sync(a, b, text: true); a.write(d, [Row("하나"), Row("둘", .todo)]); sync(a, b); b.load(d); b.book.publish(); b.book.save(wait: true)
        XCTAssertEqual(b.text(d), "하나\n- [ ] 둘\n", "이미 있는 md가 옛 글이면 고친다")
    }
    func testOldRecordsMoveOutOfSight() {
        let a = Mac("a", base), long = d + -70
        past("a", d, [Row("내 글", .todo)], in: a.dir); past("b", d, [Row("다른 맥의 글", .dot)], in: a.dir); past("a", long, [Row("오래된 글")], in: a.dir)
        a.book.adopt(); a.load(d); a.load(long); a.book.publish(); a.book.save(wait: true)
        XCTAssertEqual(a.files, [".todaymemo/2026-10/2026-10-22.a.json", ".todaymemo/2026-12/2026-12-31.a.json", "2026-10/2026-10-22.md", "2026-12/2026-12-31.b.json", "2026-12/2026-12-31.md"], "자기 기록만 옮긴다. 다른 맥의 것은 그 맥이 옮긴다")
        XCTAssertEqual(a.text(long), "오래된 글\n"); XCTAssertEqual(Set(a.rows(d)), [Row("내 글", .todo), Row("다른 맥의 글", .dot)]); XCTAssertEqual(a.text(d), Markdown.file(a.rows(d)))
        let again = Mac("a", base); again.load(d); XCTAssertEqual(again.rows(d), a.rows(d))
    }
    func testOldRecordStaysUntilTheNewOneIsWritten() {
        struct Full: Error {}
        let a = Mac("a", base), old = "2026-12/2026-12-31.a.json"; past("a", d, [Row("잃으면 안 되는 글")], in: a.dir); let write = a.book.write
        a.book.write = { _, _ in throw Full() }; a.load(d); a.book.save(wait: true); XCTAssertEqual(a.files, [old]); XCTAssertTrue(a.book.pending)
        a.book.write = { try write($0.prefix(30), $1) }; a.book.save(wait: true); XCTAssertTrue(a.files.contains(old), "쓰다 만 파일이면 예전 것을 지우지 않는다")
        a.book.write = write; let b = Mac("a", base); b.load(d); b.book.save(wait: true)
        XCTAssertEqual(b.rows(d), [Row("잃으면 안 되는 글")]); XCTAssertEqual(b.files, [".todaymemo/2026-12/2026-12-31.a.json", "2026-12/2026-12-31.md"])
    }
    func testTypingBeforeTheOldRecordIsReadLosesNothing() {
        let a = Mac("a", base); past("a", d, [Row("예전 글")], in: a.dir)
        a.write(d, [Row("방금 적은 글")]); XCTAssertTrue(a.files.contains("2026-12/2026-12-31.a.json"), "아직 읽지 않은 예전 기록은 지우지 않는다")
        a.load(d); a.book.save(wait: true); XCTAssertEqual(Set(a.rows(d)), [Row("예전 글"), Row("방금 적은 글")]); XCTAssertFalse(a.files.contains("2026-12/2026-12-31.a.json"))
        let again = Mac("a", base); again.load(d); XCTAssertEqual(again.rows(d), a.rows(d))
    }
    func testUnsentOldRecordIsRecovered() {
        let cloud = base.appendingPathComponent("cloud"), here = base.appendingPathComponent("here"); past("a", d, [Row("보내지 못한 글", .todo)], in: here)
        let b = Book(root: cloud, device: "a", outbox: here), e = XCTestExpectation(); b.main = { $0() }; b.recover { e.fulfill() }; _ = XCTWaiter().wait(for: [e], timeout: 5); b.save(wait: true)
        XCTAssertEqual(try String(contentsOf: cloud.appendingPathComponent("2026-12/2026-12-31.md"), encoding: .utf8), "- [ ] 보내지 못한 글\n")
        XCTAssertFalse(FileManager.default.fileExists(atPath: here.appendingPathComponent("2026-12/2026-12-31.a.json").path)); XCTAssertTrue(FileManager.default.fileExists(atPath: cloud.appendingPathComponent(".todaymemo/2026-12/2026-12-31.a.json").path))
    }
    /// 두 기기가 같은 폴더를 따로 만들면 iCloud와 Google Drive가 하나의 이름을 바꿔 둔다
    func testFindsRecordsInRenamedFolders() {
        let a = Mac("a", base), fm = FileManager.default
        for (i, path) in [".todaymemo/2026-12 2", ".todaymemo (1)/2026-12", ".todaymemo (1)/2026-12 (1)"].enumerated() {
            let m = Mac("m\(i)", base); m.write(d, [Row("글\(i)", .dot)]); let to = a.dir.appendingPathComponent(path); try! fm.createDirectory(at: to, withIntermediateDirectories: true)
            try! fm.copyItem(at: m.dir.appendingPathComponent(".todaymemo/2026-12/2026-12-31.m\(i).json"), to: to.appendingPathComponent("2026-12-31.m\(i).json"))
        }
        a.load(d); XCTAssertEqual(Set(a.rows(d).map(\.text)), ["글0", "글1", "글2"])
    }
    func testNewFolderKeepsWhatWasThere() {
        let a = Mac("a", base), b = Mac("b", base); a.write(d, [Row("a의 글", .dot)]); b.write(d, [Row("b의 글", .dot)])
        b.book.move(to: a.dir); b.load(d); b.book.save(wait: true)                              // b가 a의 폴더를 고른다
        XCTAssertEqual(Set(b.rows(d)), [Row("a의 글", .dot), Row("b의 글", .dot)]); XCTAssertEqual(a.text(d), Markdown.file(b.rows(d)), "먼저 있던 글이 md에서 빠지지 않는다")
    }

    /// 아이폰에서 폴더를 고르기 전에 적은 메모. 한 달이 넘어서 화면에 올리지 않은 날까지 모두 옮겨진다.
    func testChoosingAFolderLaterMovesEverythingFromThisDevice() {
        let here = base.appendingPathComponent("here"), cloud = Mac("mac", base), old = d + -200; cloud.write(d, [Row("맥에서", .dot)])
        func open() -> Book { let b = Book(root: here, device: "phone", outbox: here); b.main = { $0() }; return b }
        let first = open(); first.edit(old, [Row("예전에 적은 것")]); first.save(wait: true)
        let b = open(), e = XCTestExpectation(); b.edit(d, [Row("폰에서", .todo)]); b.move(to: cloud.dir)
        b.load(d...d) { e.fulfill() }; _ = XCTWaiter().wait(for: [e], timeout: 5); b.save(wait: true)
        cloud.load(d); cloud.load(old); XCTAssertEqual(Set(cloud.rows(d)), [Row("맥에서", .dot), Row("폰에서", .todo)]); XCTAssertEqual(cloud.rows(old), [Row("예전에 적은 것")])
        XCTAssertEqual(cloud.text(old), "예전에 적은 것\n"); XCTAssertEqual((FileManager.default.enumerator(atPath: here.path)?.allObjects as? [String] ?? []).filter { $0.contains("2026-12-31") || $0.contains(old.key) }, [])
    }
    func testSettledComesAfterTheSave() {
        let a = Mac("a", base), e = XCTestExpectation(); var there = false; a.book.edit(d, [Row("가")]); a.book.save()
        a.book.settled { there = a.files.count == 2; e.fulfill() }; _ = XCTWaiter().wait(for: [e], timeout: 5); XCTAssertTrue(there)
    }
    func testDeviceNameNeverChanges() {
        XCTAssertEqual(Shelf.device("00000000-0000-0000-0000-000000000000"), "97ca2853", "이름이 바뀌면 자기 기록을 다른 기기의 것으로 읽는다"); XCTAssertNotEqual(Shelf.device("a"), Shelf.device("b"))
    }
    func testMovingTheFolder() {
        let a = Mac("a", base), other = base.appendingPathComponent("other"); a.write(d, [Row("가")]); a.book.move(to: other); a.load(d); a.book.save(wait: true)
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
        let cloud = base.appendingPathComponent("cloud"), here = base.appendingPathComponent("here"), spare = here.appendingPathComponent(".todaymemo/2026-12/2026-12-31.a.json").path, fm = FileManager.default
        func open() -> Book { let b = Book(root: cloud, device: "a", outbox: here); b.main = { $0() }; return b }
        let a = open(); a.write = { _, _ in throw Full() }; a.edit(d, [Row("잃으면 안 되는 글", .todo)]); a.save(wait: true)
        XCTAssertTrue(fm.fileExists(atPath: spare))                                    // 여기서 앱이 꺼진다
        let b = open(), e = XCTestExpectation(); b.recover { e.fulfill() }; _ = XCTWaiter().wait(for: [e], timeout: 5); b.save(wait: true)
        XCTAssertEqual(b.page(d).rows, [Row("잃으면 안 되는 글", .todo)]); XCTAssertFalse(fm.fileExists(atPath: spare)); XCTAssertTrue(fm.fileExists(atPath: cloud.appendingPathComponent(".todaymemo/2026-12/2026-12-31.a.json").path))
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
            for x in m { x.book.publish(); x.book.save(wait: true); XCTAssertEqual(x.text(d) ?? "", x.book.page(d).written ? Markdown.file(x.rows(d)) : "", "md도 합친 글과 같다") }
        }
    }
}
