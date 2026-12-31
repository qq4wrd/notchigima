import XCTest
@testable import MemoCore

/// 화면 없이 글자를 쳐 보는 가짜 편집기. 앱의 편집기와 같은 순서로 규칙을 부른다.
struct Pad {
    var s = "", sel = NSRange(location: 0, length: 0), boxedAt = -1
    let folds = Folds()
    var ns: NSString { s as NSString }
    var rules: Editing { Editing(ns, folds) }
    init(_ rows: [Row] = [Row()]) { s = Script.write(rows, folds); sel = NSRange(location: ns.length, length: 0) }
    var rows: [Row] { Script.read(s, folds) }
    /// 화면에 보이는 줄. 접힌 줄은 들어 있지 않다.
    var seen: [Row] { Script.read(s, Folds()) }
    mutating func run(_ e: Edit?) { guard let e else { return }; apply(e); sweep() }
    private mutating func apply(_ e: Edit) { s = ns.replacingCharacters(in: e.range, with: e.text); sel = Editing.settle(ns, e.select, from: e.select) }
    private mutating func sweep() { while let e = rules.sweep(sel) { apply(e) } }
    private mutating func widen() { let r = rules.over(sel); if let e = rules.clear(r) { run(e) } else { sel = r } }
    mutating func type(_ text: String) {
        for c in text {
            if c == "\n" { run(rules.enter(sel)); boxedAt = -1; continue }
            if c == "\t" { tab(1); continue }
            if c == " ", sel == NSRange(location: boxedAt, length: 0) { boxedAt = -1; continue }
            boxedAt = -1; widen()
            let at = sel.location; s = ns.replacingCharacters(in: sel, with: String(c)); sel = NSRange(location: at + (String(c) as NSString).length, length: 0); sweep()
            if c == "]" || c == " ", let e = rules.autoformat(caret: sel.location) { run(e); if c == "]" { boxedAt = sel.location } }
        }
    }
    mutating func tab(_ by: Int) { run(rules.shift(sel, by: by)) }
    mutating func mark(_ kind: Kind) { run(rules.mark(sel, as: kind)) }
    mutating func back(_ n: Int = 1) {
        for _ in 0..<n {
            if let e = rules.backspace(sel) { run(e) } else if sel.location > 0 {
                let r = ns.rangeOfComposedCharacterSequence(at: sel.location - 1); s = ns.replacingCharacters(in: r, with: ""); sel = NSRange(location: r.location, length: 0); sweep()
            }
        }
    }
    mutating func forward() {
        if let e = rules.forwardDelete(sel) { run(e) } else if sel.location < ns.length { s = ns.replacingCharacters(in: ns.rangeOfComposedCharacterSequence(at: sel.location), with: ""); sweep() }
    }
    /// 글자(이모지 등) 한가운데는 고를 수 없다
    private func edge(_ i: Int) -> Int { i < ns.length ? ns.rangeOfComposedCharacterSequence(at: i).location : i }
    mutating func select(_ x: Int, _ y: Int) { let a = edge(x), b = edge(y); sel = Editing.settle(ns, NSRange(location: a, length: b - a), from: sel) }
    mutating func paste(_ t: String) { run(rules.paste(sel, Markdown.read(t))) }
    mutating func paste(_ rows: [Row]) { run(rules.paste(sel, rows)) }
    /// `line`번째로 보이는 줄의 체크박스나 세모를 누른다
    mutating func click(_ line: Int) { run(rules.click(line: start(line), caret: sel)) }
    func start(_ line: Int) -> Int { s.components(separatedBy: "\n").prefix(line).reduce(0) { $0 + ($1 as NSString).length + 1 } }
    /// `line`번째로 보이는 줄에서 `text` 바로 뒤에 커서를 둔다. `text`가 비어 있으면 글 맨 앞
    mutating func caret(_ line: Int, after text: String = "") {
        let p = Editing.para(at: start(line), in: ns), r = text.isEmpty ? NSRange(location: p.body, length: 0) : ns.range(of: text, options: [], range: NSRange(location: p.body, length: p.end - p.body))
        sel = NSRange(location: r.location + r.length, length: 0)
    }
}

final class EditingTests: XCTestCase {
    func testBracketsAndDash() {
        var p = Pad(); p.type("[]")
        XCTAssertEqual(p.rows, [Row("", .todo)])
        p.type(" 우유 사기\n전화하기\n\n- 메모\n\t딸린 줄\n\t더 딸린 줄\n\t\t한 단계까지만")
        XCTAssertEqual(p.rows, [Row("우유 사기", .todo), Row("전화하기", .todo), Row("메모", .dot), Row("딸린 줄", .dot, 1), Row("더 딸린 줄", .dot, 2), Row("한 단계까지만", .dot, 3)])
        p.tab(-1); XCTAssertEqual(p.rows.last, Row("한 단계까지만", .dot, 2))
    }
    func testOnlyAtTheStartOfALine() {
        var p = Pad(); p.type("a - b [] c"); XCTAssertEqual(p.rows, [Row("a - b [] c")])
        p = Pad(); p.type("[x] 끝난 일"); XCTAssertEqual(p.rows, [Row("끝난 일", .done)])
        p = Pad(); p.type("[ ]a"); XCTAssertEqual(p.rows, [Row("a", .todo)])
        p = Pad(); p.type("-"); XCTAssertEqual(p.rows, [Row("-")]); p.type("a"); XCTAssertEqual(p.rows, [Row("-a")])
        p = Pad([Row("가나다")]); p.select(0, 0); p.type("[]"); XCTAssertEqual(p.rows, [Row("가나다", .todo)])
        p.type("- "); XCTAssertEqual(p.rows, [Row("가나다", .dot)]); p.type("[]"); XCTAssertEqual(p.rows, [Row("가나다", .todo)])
    }
    func testEnter() {
        var p = Pad([Row("끝", .done)]); p.type("\n다음"); XCTAssertEqual(p.rows, [Row("끝", .done), Row("다음", .todo)])
        p = Pad([Row("가나다라", .done, 0)]); p.select(4, 4); p.type("\n"); XCTAssertEqual(p.rows, [Row("가나", .done), Row("다라", .todo)])
        p = Pad([Row("가", .done)]); p.select(0, 0); p.type("\n"); XCTAssertEqual(p.rows, [Row("", .todo), Row("가", .done)]); p.type("나"); XCTAssertEqual(p.rows[1], Row("나가", .done))
        p = Pad([Row("a", .dot), Row("", .dot, 1)]); p.type("\n"); XCTAssertEqual(p.rows, [Row("a", .dot), Row("", .dot)]); p.type("\n"); XCTAssertEqual(p.rows, [Row("a", .dot), Row("")])
    }
    func testBackspaceAndForwardDelete() {
        var p = Pad([Row("a", .todo), Row("b", .todo, 1)]); let body = p.ns.length - 1; p.select(body, body)
        p.back(); XCTAssertEqual(p.rows, [Row("a", .todo), Row("b", .todo)]); p.back(); XCTAssertEqual(p.rows, [Row("a", .todo), Row("b")]); p.back(); XCTAssertEqual(p.rows, [Row("ab", .todo)])
        p = Pad([Row("a", .todo), Row("b", .done, 0)]); p.sel = NSRange(location: 3, length: 0)
        XCTAssertNotNil(p.rules.forwardDelete(p.sel)); p.forward(); XCTAssertEqual(p.rows, [Row("ab", .todo)])
        p = Pad([Row("ab")]); XCTAssertNil(p.rules.forwardDelete(NSRange(location: 0, length: 0))); XCTAssertNil(p.rules.backspace(NSRange(location: 1, length: 0)))
        p = Pad([Row(""), Row("b", .done, 0)]); p.caret(0); p.forward(); XCTAssertEqual(p.rows, [Row("b", .done)], "빈 줄에서 지우면 빈 줄만 없어지고 아랫줄의 표시는 남는다")
    }
    func testWipingALineKeepsItsMark() {
        func wipe(_ line: Int, _ after: String) -> [Row]? { var p = Pad([Row("a"), Row("bcd", .todo, 1)]); p.caret(line, after: after); guard let e = p.rules.wipe(p.sel) else { return nil }; p.run(e); return p.rows }
        XCTAssertEqual(wipe(1, "bc"), [Row("a"), Row("d", .todo, 1)]); XCTAssertEqual(wipe(1, ""), [Row("a"), Row("bcd", .todo)]); XCTAssertNil(wipe(0, "a"))
    }
    func testDeletingAcrossLines() {
        let rows = [Row("abc", .todo), Row("def", .done, 1), Row("ghi")]
        var p = Pad(rows); p.select(4, 7); p.back(); XCTAssertEqual(p.rows, [Row("abdef", .todo), Row("ghi")], "줄 끝에서 다음 줄 앞까지")
        p = Pad(rows); p.select(0, 6); p.back(); XCTAssertEqual(p.rows, [Row("def", .done, 1), Row("ghi")], "한 줄 통째로")
        p = Pad(rows); p.select(0, p.ns.length); p.back(); XCTAssertEqual(p.rows, [Row()], "모두")
        p = Pad(rows); p.select(0, 5); p.type("x"); XCTAssertEqual(p.rows, [Row("x", .todo), Row("def", .done, 1), Row("ghi")], "한 줄 안에서는 표시가 남는다")
        p = Pad(rows); p.select(3, p.ns.length - 1); p.type("x"); XCTAssertEqual(p.rows, [Row("axi", .todo)])
    }
    func testToggleAndClick() {
        var p = Pad([Row("a", .todo), Row("b", .dot), Row("c", .todo)])
        p.select(0, p.ns.length); p.run(p.rules.toggle(p.sel)); XCTAssertEqual(p.rows, [Row("a", .done), Row("b", .dot), Row("c", .done)])
        p.run(p.rules.toggle(p.sel)); XCTAssertEqual(p.rows, [Row("a", .todo), Row("b", .dot), Row("c", .todo)])
        for k in [Kind.text, .dot, .moved] { p = Pad([Row("글", k)]); XCTAssertNil(p.rules.toggle(p.sel), "체크박스가 아니면 그대로 둔다") }
        p = Pad([Row("글", .todo)]); p.run(p.rules.toggle(p.sel)); XCTAssertEqual(p.rows, [Row("글", .done)]); p.run(p.rules.toggle(p.sel)); p.type("!"); XCTAssertEqual(p.rows, [Row("글!", .todo)])
        p.click(0); XCTAssertEqual(p.rows, [Row("글!", .done)]); XCTAssertNil(Pad([Row("a", .dot)]).rules.click(line: 0, caret: p.sel))
    }
    func testCaretStaysOutOfTheHiddenMark() {
        let s = Script.write([Row("a"), Row("b", .todo, 1), Row("c", .dot)], Folds()) as NSString                // "a\n\t☐\tb\n•\tc"
        func at(_ i: Int, _ n: Int = 0, from: Int = 0) -> NSRange { Editing.settle(s, NSRange(location: i, length: n), from: NSRange(location: from, length: 0)) }
        for i in 2...5 { XCTAssertEqual(at(i), NSRange(location: 5, length: 0)) }
        XCTAssertEqual(at(6), NSRange(location: 6, length: 0)); XCTAssertEqual(at(7), NSRange(location: 9, length: 0))
        XCTAssertEqual(at(4, 1, from: 5), NSRange(location: 1, length: 4), "⇧←는 윗줄 끝으로 넘어간다")
        XCTAssertEqual(at(2, 4), NSRange(location: 5, length: 1)); XCTAssertEqual(at(2, 5), NSRange(location: 2, length: 5), "줄바꿈까지 고르면 한 줄 통째로")
    }
    func testPaste() {
        var p = Pad(); p.paste("- [ ] a\n  - b\n    - [x] c\n- d\nplain\n"); XCTAssertEqual(p.rows, [Row("a", .todo), Row("b", .dot, 1), Row("c", .done, 2), Row("d", .dot), Row("plain")]); p.type("!"); XCTAssertEqual(p.rows.last, Row("plain!"))
        p = Pad([Row("", .todo)]); p.paste("하나\r\n둘\r\n\r\n셋\r\n"); XCTAssertEqual(p.rows, [Row("하나", .todo), Row("둘", .todo), Row("셋", .todo)])
        p = Pad([Row("abcd", .todo)]); p.select(4, 4); p.paste("- x\n- y"); p.type("|"); XCTAssertEqual(p.rows, [Row("ab", .todo), Row("x", .dot), Row("y|", .dot), Row("cd", .todo)])
        p = Pad([Row("abcd")]); p.select(2, 2); p.paste("X\nY"); p.type("|"); XCTAssertEqual(p.rows, [Row("abX"), Row("Y|cd")])
        p = Pad([Row("가", .todo)]); p.paste(" 나"); XCTAssertEqual(p.rows, [Row("가 나", .todo)])
        p = Pad(); p.paste("\u{E001}\t가짜 표시"); XCTAssertEqual(p.rows, [Row("\t가짜 표시")])
    }
    /// 사람이 읽는 md. 가운뎃점은 줄 끝의 빈칸이다.
    func testFileKeepsWhatWasWritten() {
        let rows = [Row("오후 3시 팀 회의"), Row("장소는 2층"), Row(""), Row("발표 자료", .todo), Row("점심 예약", .done), Row("택배", .moved), Row("화분", .dot), Row("장보기", .open), Row("퇴근길에", .note, 1), Row("봉투 챙기기", .note, 1),
                    Row("우유", .todo, 1), Row("저지방", .note, 2), Row("영수증", .note, 1), Row("읽을 글", .shut), Row("접힌 줄", .dot, 1), Row("끝"), Row("")]
        XCTAssertEqual(Markdown.file(rows), """
            오후 3시 팀 회의··
            장소는 2층

            - [ ] 발표 자료
            - [x] 점심 예약
            - → 택배
            - 화분
            - ▾ 장보기··
                퇴근길에··
                봉투 챙기기
                - [ ] 우유··
                    저지방

                영수증
            - ▸ 읽을 글
                - 접힌 줄

            끝

            """.replacingOccurrences(of: "·", with: " "))
        XCTAssertEqual(Markdown.file([]), ""); XCTAssertEqual(Markdown.file([Row("윗줄이 없는 깊은 줄", .todo, 2)]), "- [ ] 윗줄이 없는 깊은 줄\n")
    }
    func testCopy() {
        let rows = [Row("a", .todo), Row("b", .dot, 1), Row("c", .done), Row("d", .moved), Row("e")], p = Pad(rows)
        let all = p.rules.copy(NSRange(location: 0, length: p.ns.length)); XCTAssertEqual(all.text, "- [ ] a\n  - b\n- [x] c\n- [ ] d\ne"); XCTAssertEqual(all.rows, rows)
        XCTAssertEqual(Markdown.read(all.text).map(\.kind), [.todo, .dot, .done, .todo, .text])
        let part = Pad([Row("hello", .todo)]).rules.copy(NSRange(location: 3, length: 2)); XCTAssertEqual(part.text, "el"); XCTAssertNil(part.rows)
    }
    func testPatchKeepsTheCaret() {
        let a = "one\ntwo\nthree", e = Editing.patch(a as NSString, to: "zero\none\ntwo\nthree", caret: NSRange(location: 6, length: 0))!
        XCTAssertEqual(e.select.location, 11); XCTAssertEqual((a as NSString).replacingCharacters(in: e.range, with: e.text), "zero\none\ntwo\nthree")
        XCTAssertNil(Editing.patch(a as NSString, to: a, caret: NSRange(location: 0, length: 0)))
        let x = "a😀b", y = "a😁b", f = Editing.patch(x as NSString, to: y, caret: NSRange(location: 3, length: 0))!; XCTAssertEqual((x as NSString).replacingCharacters(in: f.range, with: f.text), y); XCTAssertEqual(f.range.length, 2)
    }
    func testPatchFollowsTheLineOfTheCaret() {
        // 다른 기기가 커서의 윗줄과 아랫줄을 한꺼번에 고쳐도 적던 줄에 남는다
        func at(_ old: [Row], _ line: Int, _ column: Int, _ new: [Row]) -> String {
            let p = Pad(old), i = Editing.para(at: p.start(line), in: p.ns).body + column, to = Script.write(new, p.folds) as NSString, e = Editing.patch(p.ns, to: to as String, caret: NSRange(location: i, length: 0))!
            XCTAssertEqual(p.ns.replacingCharacters(in: e.range, with: e.text), to as String)
            let x = Editing.settle(to, e.select, from: e.select).location, q = Editing.para(at: x, in: to); return to.substring(with: NSRange(location: q.body, length: x - q.body)) + "|" + to.substring(with: NSRange(location: x, length: q.end - x))
        }
        let old = [Row("우유"), Row("빵", .todo), Row("전화", .todo)]
        XCTAssertEqual(at(old, 2, 2, [Row("우유 2개"), Row("빵", .done), Row("전화", .todo), Row("맥에서", .dot)]), "전화|")
        XCTAssertEqual(at(old, 1, 0, [Row("먼저"), Row("우유"), Row("빵", .done), Row("전화하기", .todo)]), "|빵", "표시가 바뀐 줄도 같은 줄이다")
        XCTAssertEqual(at(old, 1, 1, [Row("우유 2개"), Row("빵", .todo, 0), Row("사이"), Row("전화", .done)]), "빵|")
        XCTAssertEqual(at([Row("", .todo), Row("가"), Row("", .todo)], 2, 0, [Row("새 줄"), Row("", .todo), Row("가"), Row("", .todo), Row("끝")]), "|", "빈 줄이 여럿이어도")
        XCTAssertEqual(at(old, 1, 1, [Row("우유 2개"), Row("전화 끝", .done)]).contains("|"), true, "적던 줄이 없어졌어도 글 안에 선다")
    }
    func testTypingOverWholeLinesLeavesTheNextLineAlone() {
        let rows = [Row("abc", .todo), Row("def", .done), Row("ghi")]
        var p = Pad(rows); p.select(0, p.start(1)); p.type("x"); XCTAssertEqual(p.rows, [Row("x", .todo), Row("def", .done), Row("ghi")], "세 번 눌러 고른 한 줄")
        p = Pad(rows); p.select(p.start(1) - 4, p.start(1)); p.type("x"); XCTAssertEqual(p.rows, [Row("x", .todo), Row("def", .done), Row("ghi")], "글 처음부터 다음 줄 앞까지")
        p = Pad(rows); p.select(0, p.start(2)); p.type("x"); XCTAssertEqual(p.rows, [Row("x"), Row("ghi")], "여러 줄")
        p = Pad(rows); p.select(p.start(1) - 4, p.start(1)); p.back(); XCTAssertEqual(p.rows, [Row("def", .done), Row("ghi")], "지우면 줄이 통째로 없어지고 아랫줄의 체크는 그대로다")
        p = Pad(rows); p.select(0, p.start(1)); p.paste("x"); XCTAssertEqual(p.rows, [Row("x", .todo), Row("def", .done), Row("ghi")])
    }

    // MARK: 아이폰의 자판 위 단추

    func testMarkButtons() {
        var p = Pad([Row("우유 사기")]); p.caret(0, after: "우유"); let at = p.sel.location
        p.mark(.todo); XCTAssertEqual(p.rows, [Row("우유 사기", .todo)]); XCTAssertEqual(p.sel, NSRange(location: at + 2, length: 0), "커서는 글의 같은 자리에 남는다")
        p.mark(.dot); XCTAssertEqual(p.rows, [Row("우유 사기", .dot)]); p.mark(.open); XCTAssertEqual(p.rows, [Row("우유 사기", .open)])
        p.mark(.open); XCTAssertEqual(p.rows, [Row("우유 사기")], "같은 단추를 다시 누르면 그냥 글로"); XCTAssertEqual(p.sel, NSRange(location: at, length: 0))
        p = Pad([Row("끝낸 일", .done)]); p.mark(.todo); XCTAssertEqual(p.rows, [Row("끝낸 일")], "체크한 것도 체크박스다")
        p = Pad([Row("옮긴 일", .moved)]); p.mark(.todo); XCTAssertEqual(p.rows, [Row("옮긴 일", .todo)])
        p = Pad(); p.mark(.todo); XCTAssertEqual(p.rows, [Row("", .todo)]); p.type("빈 줄에서 시작\n다음"); XCTAssertEqual(p.rows, [Row("빈 줄에서 시작", .todo), Row("다음", .todo)])
    }
    func testMarkButtonsOnManyLines() {
        var p = Pad([Row("하나"), Row(""), Row("둘", .done), Row("셋", .dot, 0)]); p.select(0, p.ns.length)
        p.mark(.todo); XCTAssertEqual(p.rows, [Row("하나", .todo), Row(""), Row("둘", .done), Row("셋", .todo)], "체크한 줄은 체크한 채로, 빈 줄은 빈 줄로"); XCTAssertEqual(p.sel, NSRange(location: 0, length: p.ns.length))
        p.mark(.todo); XCTAssertEqual(p.rows, [Row("하나"), Row(""), Row("둘"), Row("셋")])
    }
    func testMarkButtonsInsideAFold() {
        var p = Pad([Row("회의", .open), Row("준비", .todo, 1), Row("점심")]); p.caret(1)
        p.mark(.todo); XCTAssertEqual(p.rows[1], Row("준비", .note, 1), "토글 안에 남는다"); p.mark(.dot); XCTAssertEqual(p.rows[1], Row("준비", .dot, 1))
        p.click(0); p.caret(0, after: "회의"); XCTAssertEqual(p.seen, [Row("회의", .shut), Row("점심")])
        p.mark(.todo); XCTAssertEqual(p.rows, [Row("회의", .todo), Row("준비", .dot, 1), Row("점심")], "접은 토글 안에 든 줄은 펼쳐진다"); p.type("록"); XCTAssertEqual(p.rows[0].text, "회의록")
        p = Pad([Row("가장 깊은 줄", .note, Row.deep)]); p.mark(.open); XCTAssertEqual(p.rows, [Row("가장 깊은 줄", .note, Row.deep)])
    }

    // MARK: 토글

    func testToggleHoldsText() {
        var p = Pad(); p.type("> 회의\n첫 줄\n둘째 줄\n\n다음 글")
        XCTAssertEqual(p.rows, [Row("회의", .open), Row("첫 줄", .note, 1), Row("둘째 줄", .note, 1), Row("다음 글")], "안에 적다가 빈 줄에서 Enter를 치면 토글 밖으로 나온다")
        p = Pad(); p.type("> 장보기\n[]우유\n빵\n\n메모\n- 불릿\n\n\n끝")
        XCTAssertEqual(p.rows, [Row("장보기", .open), Row("우유", .todo, 1), Row("빵", .todo, 1), Row("메모", .note, 1), Row("불릿", .dot, 1), Row("끝")], "안에서도 체크박스와 불릿을 쓴다")
        p = Pad(); p.type("a > b"); XCTAssertEqual(p.rows, [Row("a > b")]); p = Pad([Row("할 일", .todo)]); p.caret(0); p.type("> "); XCTAssertEqual(p.rows, [Row("할 일", .open)])
        p = Pad(); p.type("> \n"); XCTAssertEqual(p.rows, [Row()], "빈 토글에서 Enter를 치면 그냥 글이 된다")
    }
    let meeting = [Row("회의", .open), Row("안건", .note, 1), Row("준비", .todo, 1), Row("자료", .done, 2), Row("점심", .todo)]
    func testFolding() {
        var p = Pad(meeting); let before = p.s
        p.click(0); XCTAssertEqual(p.seen, [Row("회의", .shut), Row("점심", .todo)], "접으면 안에 든 줄이 보이지 않는다")
        XCTAssertEqual(p.rows, [Row("회의", .shut)] + meeting.dropFirst(), "저장하는 내용에는 그대로 들어 있다")
        XCTAssertEqual(p.sel.location, p.ns.length); p.click(0); XCTAssertEqual(p.rows, meeting); XCTAssertEqual(p.s, before)
        p.caret(2, after: "준"); p.click(0); XCTAssertEqual(p.sel.location, Editing.para(at: 0, in: p.ns).end, "접히는 줄에 있던 커서는 제목 끝으로 간다")
        p.run(p.rules.toggle(p.sel)); XCTAssertEqual(p.rows, meeting, "⌘Enter로도 접고 편다")
    }
    func testFoldInsideFold() {
        let rows = [Row("밖", .open), Row("안", .open, 1), Row("깊은 글", .note, 2), Row("형제", .dot, 1)]
        var p = Pad(rows); p.click(1); p.click(0); XCTAssertEqual(p.seen, [Row("밖", .shut)]); XCTAssertEqual(p.rows.map(\.text), rows.map(\.text))
        p.click(0); XCTAssertEqual(p.seen, [Row("밖", .open), Row("안", .shut, 1), Row("형제", .dot, 1)], "안쪽 토글은 접힌 채로 돌아온다"); p.click(1); XCTAssertEqual(p.rows, rows)
    }
    func testEnterAroundAFold() {
        var p = Pad(meeting); p.click(0); p.caret(0, after: "회의"); p.type("\n새 토글\n안쪽"); XCTAssertEqual(p.rows, [Row("회의", .shut)] + meeting[1...3] + [Row("새 토글", .open), Row("안쪽", .note, 1), Row("점심", .todo)], "접은 토글 끝에서는 그 아래에 새 토글이 생긴다")
        p = Pad(meeting); p.caret(0, after: "회"); p.type("\n"); XCTAssertEqual(p.rows, [Row("회", .open), Row("의", .note, 1)] + meeting.dropFirst(), "펼친 토글에서는 안쪽 첫 줄이 된다")
        p = Pad(meeting); p.caret(0); p.type("\n"); XCTAssertEqual(p.rows, [Row()] + meeting, "맨 앞에서는 위에 빈 줄이 생긴다")
        p = Pad([Row("t", .open), Row("a", .note, 1), Row("", .note, 1), Row("b", .note, 1)]); p.caret(2); p.type("\n"); XCTAssertEqual(p.rows.map(\.kind), [.open, .note, .note, .note, .note], "토글 가운데의 빈 줄은 밖으로 나오지 않는다")
    }
    func testBackspaceAroundAFold() {
        let after = [Row("접은 것", .shut), Row("숨은 글", .note, 1), Row("숨은 일", .todo, 1), Row("아래 글")]
        var p = Pad(after); p.caret(1); p.back(); XCTAssertEqual(p.rows, [Row("접은 것아래 글", .shut)] + after[1...2], "아랫줄을 붙여도 안에 든 줄은 토글에 남는다")
        p = Pad(after); p.caret(0); p.back(); XCTAssertEqual(p.rows, [Row("접은 것")] + after.dropFirst(), "토글을 풀면 안에 든 줄이 보인다"); XCTAssertEqual(p.seen, p.rows)
        p = Pad([Row("위")] + after); p.caret(0, after: "위"); p.forward(); XCTAssertEqual(p.rows, [Row("위접은 것")] + after.dropFirst(), "토글이 윗줄에 붙어도 안에 든 줄은 잃지 않는다"); XCTAssertEqual(p.seen, p.rows)
        p = Pad([Row("t", .open), Row("a", .note, 1), Row("b", .note, 1)]); p.caret(1); p.back(); XCTAssertEqual(p.rows, [Row("ta", .open), Row("b", .note, 1)]); p.caret(1); p.back(); XCTAssertEqual(p.rows, [Row("ta", .open), Row("b")], "마지막 줄은 토글 밖으로 나온다")
        p = Pad([Row("t", .open), Row("a", .todo, 1)]); p.caret(1); p.back(); XCTAssertEqual(p.rows, [Row("t", .open), Row("a", .note, 1)], "토글 안에서는 표시만 떼인다")
    }
    func testDeletingASelectionWithAFold() {
        let rows = [Row("위", .todo), Row("접은 것", .shut), Row("숨은 글", .note, 1), Row("아래")]
        func cut(_ from: (Int, String), _ to: (Int, String), _ type: String? = nil) -> [Row] {
            var p = Pad(rows); p.caret(from.0, after: from.1); let a = p.sel.location; p.caret(to.0, after: to.1); p.select(a, p.sel.location)
            if let type { p.type(type) } else { p.back() }; XCTAssertEqual(p.s, Script.write(p.rows, p.folds)); return p.rows
        }
        XCTAssertEqual(cut((0, "위"), (1, "접은 것")), [Row("위", .todo), Row("아래")], "제목 끝까지 고르면 안에 든 줄까지 지운다")
        XCTAssertEqual(cut((0, "위"), (1, "접은")), [Row("위 것", .todo), Row("숨은 글", .note, 1), Row("아래")], "제목이 남으면 안에 든 줄도 남는다")
        XCTAssertEqual(cut((0, "위"), (1, "접은"), "!"), [Row("위! 것", .todo), Row("숨은 글", .note, 1), Row("아래")])
        XCTAssertEqual(cut((1, "접은"), (2, "아")), [Row("위", .todo), Row("접은래", .shut), Row("숨은 글", .note, 1)], "제목 가운데부터 고르면 토글은 그대로다")
        XCTAssertEqual(cut((1, ""), (1, "접은 것"), "새 이름"), [Row("위", .todo), Row("새 이름", .shut), Row("숨은 글", .note, 1), Row("아래")], "제목만 고쳐 써도 안에 든 줄은 그대로다")
        var p = Pad(rows); p.select(p.start(1), p.start(2)); p.type("새 이름"); XCTAssertEqual(p.rows[1...2], [Row("새 이름", .shut), Row("숨은 글", .note, 1)], "세 번 눌러 고르고 고쳐 써도 마찬가지다")
    }
    func testIndentingAFoldMovesWhatIsInside() {
        var p = Pad([Row("위", .dot)] + meeting); p.caret(1); p.tab(1); XCTAssertEqual(p.rows.map(\.indent), [0, 1, 2, 2, 3, 0]); p.tab(1); XCTAssertEqual(p.rows.map(\.indent), [0, 1, 2, 2, 3, 0], "윗줄보다 한 단계까지만"); p.tab(-1); XCTAssertEqual(p.rows, [Row("위", .dot)] + meeting)
        p.click(1); p.caret(1); p.tab(1); XCTAssertEqual(p.rows.map(\.indent), [0, 1, 2, 2, 3, 0], "접은 채로 옮겨도 같다"); XCTAssertEqual(p.seen.count, 3); p.tab(-1)
        p.caret(0); p.tab(-1); p.caret(1); p.tab(-1); XCTAssertEqual(p.rows.map(\.indent), [0, 0, 1, 1, 2, 0], "더 나갈 곳이 없으면 안에 든 줄도 그대로다")
        let deep = [Row("a", .dot), Row("b", .open), Row("c", .open, 1), Row("d", .open, 2), Row("e", .open, 3), Row("f", .note, 4)]; p = Pad(deep); p.caret(1); p.tab(1); XCTAssertEqual(p.rows, deep, "안쪽이 더 들어갈 수 없으면 움직이지 않는다")
    }
    func testTabPutsLinesIntoAFold() {
        var p = Pad([Row("t", .open), Row("a"), Row("b", .todo), Row("c")]); p.select(p.start(1), p.start(3)); p.tab(1); XCTAssertEqual(p.rows, [Row("t", .open), Row("a", .note, 1), Row("b", .todo, 1), Row("c")])
        p = Pad([Row("t", .shut), Row("숨은 글", .note, 1), Row("a", .todo)]); p.tab(1); XCTAssertEqual(p.rows, [Row("t", .open), Row("숨은 글", .note, 1), Row("a", .todo, 1)], "접은 토글에 넣으면 토글이 펼쳐진다"); p.type("!"); XCTAssertEqual(p.rows.last, Row("a!", .todo, 1))
        p = Pad([Row("그냥 글"), Row("a")]); p.tab(1); XCTAssertEqual(p.rows, [Row("그냥 글"), Row("a\t")], "토글이 없으면 탭 글자를 넣는다")
        p = Pad([Row("t", .open), Row("a", .note, 1)]); p.tab(-1); XCTAssertEqual(p.rows, [Row("t", .open), Row("a")])
    }
    func testNothingSlipsIntoAClosedFold() {
        var p = Pad([Row("t", .shut), Row("숨은 글", .note, 1), Row("가운데"), Row("딸린 글", .note, 1)])
        p.select(p.start(1), p.start(2)); p.back(); XCTAssertEqual(p.seen, [Row("t", .open), Row("숨은 글", .note, 1), Row("딸린 글", .note, 1)], "보이던 줄이 접힌 쪽으로 넘어가면 토글을 편다")
    }
    func testCopyAndPasteAFold() {
        let rows = [Row("위"), Row("t", .shut), Row("a", .note, 1), Row("b", .todo, 1)]
        var p = Pad(rows); let c = p.rules.copy(NSRange(location: 0, length: p.ns.length)); XCTAssertEqual(c.text, "위\n- t\n  a\n  - [ ] b"); XCTAssertEqual(c.rows, rows)
        p = Pad(); p.paste(c.rows!); XCTAssertEqual(p.rows, rows, "앱 안에서는 접힌 채로 그대로 붙는다")
        p = Pad(rows); p.select(p.start(1), p.ns.length); XCTAssertEqual(p.rules.copy(p.sel).rows, [Row("t", .open)], "제목만 고르면 제목만 복사한다")
        p = Pad([Row("t", .open), Row("a", .todo, 1), Row("b", .note, 1)]); p.select(p.start(1), p.ns.length); XCTAssertEqual(p.rules.copy(p.sel).rows, [Row("a", .todo), Row("b")], "안쪽만 복사하면 밖에 붙일 수 있게 깊이를 줄인다")
        p = Pad([Row("t", .shut), Row("a", .note, 1)]); p.paste("하나\n- 둘\n셋"); p.type("|"); XCTAssertEqual(p.rows, [Row("t하나", .open), Row("둘", .dot, 1), Row("셋|", .note, 1), Row("a", .note, 1)], "제목에 여러 줄을 붙이면 안으로 들어가고 토글이 펼쳐진다")
        p = Pad([Row("t", .open), Row("ab", .note, 1)]); p.caret(1, after: "a"); p.paste("X\nY"); p.type("|"); XCTAssertEqual(p.rows, [Row("t", .open), Row("aX", .note, 1), Row("Y|b", .note, 1)])
        p = Pad([Row("t", .open), Row("", .note, 1)]); p.paste("- [ ] x\n- [x] y"); XCTAssertEqual(p.rows, [Row("t", .open), Row("x", .todo, 1), Row("y", .done, 1)])
        p = Pad([Row("abc", .todo), Row("def")]); p.select(3, p.ns.length - 1); p.paste("1\n2"); XCTAssertEqual(p.rows, [Row("a", .todo), Row("1", .todo), Row("2", .todo), Row("f", .todo)])
        p = Pad(); p.paste("> 인용한 글"); XCTAssertEqual(p.rows, [Row("> 인용한 글")], "붙여 넣은 인용 표시는 토글로 바꾸지 않는다")
    }
    func testUndoingAFold() {
        var p = Pad(meeting); let open = p.s; p.click(0); let shut = p.s; p.click(0); p.caret(1, after: "안건"); p.type(" 추가"); p.click(0); XCTAssertNotEqual(p.s, shut)
        p.s = shut; XCTAssertEqual(p.rows, [Row("회의", .shut)] + meeting.dropFirst(), "되돌리면 그때의 내용이 나온다"); p.s = open; XCTAssertEqual(p.rows, meeting)
    }
    func testPatchFromAnotherMacKeepsTheCaretBelowAFold() {
        var p = Pad([Row("t", .shut), Row("a", .note, 1), Row("적는 중")]); let at = p.sel.location
        let e = Editing.patch(p.ns, to: Script.write([Row("t", .shut), Row("a 고침", .note, 1), Row("b", .todo, 1), Row("적는 중")], p.folds), caret: p.sel)!; p.run(e)
        XCTAssertEqual(p.sel.location, at); XCTAssertEqual(p.rows.map(\.text), ["t", "a 고침", "b", "적는 중"]); XCTAssertEqual(p.seen.count, 2)
    }
    func testFullShelfKeepsFoldsOpen() {
        let f = Folds(); for i in 0..<4000 { _ = f.keep([Row("\(i)", .note, 1)]) }
        XCTAssertNil(f.keep([Row("새 줄", .note, 1)])); let rows = [Row("t", .shut), Row("새 줄", .note, 1)]; XCTAssertEqual(Script.read(Script.write(rows, f), f), [Row("t", .open), Row("새 줄", .note, 1)])
        XCTAssertNil(Editing(Script.write(rows, f) as NSString, f).click(line: 0, caret: NSRange(location: 0, length: 0)))
    }

    /// 아무 키나 마구 눌러도 표시 글자가 글 속에 남지 않고, 커서가 범위를 벗어나지 않고, 접힌 줄이 모르는 새 사라지지 않는다
    func testRandomKeysNeverBreakThePage() {
        let bits = ["a", "가", " ", "-", "- ", "> ", "> ", "[", "]", "[]", "\n", "\n", "\n", "\t", "😀", "·", "x"], clips = ["one\ntwo", "- [ ] q\n  - r", "글", "\n\n", "- z\nend"]
        func size(_ rows: [Row]) -> Int { rows.reduce(0) { $0 + $1.text.filter { $0 != "\t" }.count } }
        for _ in 0..<600 {
            var p = Pad(), shelf: [Row]? = nil
            for step in 0..<90 {
                let before = p.rows, picked = p.sel.length > 0; var name = ""
                switch Int.random(in: 0..<21) {
                case 0..<7: name = "type"; p.type(bits.randomElement()!)
                case 7, 8: name = "back"; p.back()
                case 9: name = "shift"; p.tab(-1)
                case 10: name = "check"; p.run(p.rules.toggle(p.sel))
                case 11: name = "paste"; p.paste(clips.randomElement()!)
                case 12: name = "forward"; p.forward()
                case 13, 14, 15: name = "fold"; if let i = p.seen.indices.filter({ p.seen[$0].kind == .open || p.seen[$0].kind == .shut }).randomElement() { p.click(i) }
                case 16: if p.sel.length > 0 { shelf = p.rules.copy(p.sel).rows } else if let r = shelf { p.paste(r) }
                case 17: name = "mark"; p.mark([.todo, .dot, .open].randomElement()!)
                default: let a = Int.random(in: 0...p.ns.length), b = Bool.random() ? a : Int.random(in: 0...p.ns.length); p.select(min(a, b), max(a, b))
                }
                let at = "\(name) step \(step)\n\(before)\n\(p.rows)"
                XCTAssertLessThanOrEqual(p.sel.location + p.sel.length, p.ns.length, at)
                XCTAssertEqual(Script.write(p.rows, p.folds), p.s, at)
                XCTAssertEqual(Editing.settle(p.ns, p.sel, from: p.sel), p.sel, at)
                XCTAssertEqual(Script.shown(p.rows).map(\.text), p.seen.map(\.text), at)
                XCTAssertNil(p.rules.sweep(p.sel), at)
                if name == "fold" || name == "shift" || name == "check" || name == "mark" { XCTAssertEqual(p.rows.map(\.text), before.map(\.text), at) }
                if name == "mark" { XCTAssertEqual(p.rows.map(\.indent), before.map(\.indent), at) }
                if !picked, name == "back" || name == "forward" { XCTAssertGreaterThanOrEqual(size(p.rows), size(before) - 1, "한 번 눌러서 한 글자보다 많이 없어지지 않는다: " + at) }
                if !picked, name == "type" || name == "paste" { XCTAssertGreaterThanOrEqual(size(p.rows), size(before) - 4, at) }
                if p.sel != Editing.settle(p.ns, p.sel, from: p.sel) || Script.write(p.rows, p.folds) != p.s { return }
            }
        }
    }
}
