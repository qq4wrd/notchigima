import UIKit

// 편집기: 자판, 단추, 손가락

@MainActor func pad(_ rows: [Row] = [Row()]) -> NoteView {
    let v = NoteView.make(editable: true)
    v.frame = CGRect(x: 0, y: 0, width: 393, height: 600); v.show(rows); v.layoutIfNeeded()
    return v
}
@MainActor func hangul(_ v: NoteView, _ steps: [String]) { for (i, s) in steps.enumerated() { if i > 0 { v.deleteBackward() }; v.insertText(s) } }          // 아이폰의 한글 자판처럼 지웠다가 다시 넣는다
@MainActor func edits(_ v: NoteView, _ act: () -> Void) -> Int {                             // `act`를 하는 동안 글이나 모양이 바뀐 횟수
    final class Count { var n = 0 }
    let c = Count(), o = NotificationCenter.default.addObserver(forName: NSTextStorage.didProcessEditingNotification, object: v.textStorage, queue: nil) { _ in c.n += 1 }
    act(); NotificationCenter.default.removeObserver(o)
    return c.n
}

@MainActor func editor() { keyboards(); letters(); buttons(); fingers(); others(); looks(); finish() }

/// 자판이 글을 넣을 수 있는 세 가지 길에서 결과가 같다. "⌫"는 지우기
@MainActor func keyboards() {
    func asked(_ v: NoteView, _ s: String) -> (NSRange, String, Bool) {
        let r = v.selectedRange, t = s == "⌫" ? "" : s, at = t.isEmpty && r.length == 0 ? NSRange(location: max(0, r.location - 1), length: min(1, r.location)) : r
        return (at, t, v.textView(v, shouldChangeTextIn: at, replacementText: t))
    }
    func straight(_ v: NoteView, _ s: String) { if s == "⌫" { v.deleteBackward() } else { v.insertText(s) } }
    func asks(_ v: NoteView, _ s: String) { if asked(v, s).2 { straight(v, s) } }
    func replaces(_ v: NoteView, _ s: String) {
        let (at, t, go) = asked(v, s)
        guard go, let a = v.position(from: v.beginningOfDocument, offset: at.location), let b = v.position(from: a, offset: at.length) else { return }
        v.replace(v.textRange(from: a, to: b)!, withText: t)
    }
    for (name, key) in [("바로 넣기", straight), ("물어보고 넣기", asks), ("물어보고 바꾸기", replaces)] as [(String, (NoteView, String) -> Void)] {
        func go(_ what: String, _ keys: [String], _ want: [Row], from: [Row] = [Row()], line: Int = #line) {
            let v = pad(from); for k in keys { key(v, k) }
            same(v.rows, want, "\(name): \(what)", line: line)
            while v.undoManager!.canUndo { v.undo() }; same(v.rows, from, "\(name): \(what), 모두 되돌리기", line: line)
        }
        go("목록", ["[", "]", " ", "우", "유", "\n", "빵", "\n", "\n", "끝"], [Row("우유", .todo), Row("빵", .todo), Row("끝")])
        go("불릿과 탭", ["-", " ", "가", "\n", "\t", "나"], [Row("가", .dot), Row("나", .dot, 1)])
        go("토글", [">", " ", "가", "\n", "나"], [Row("가", .open), Row("나", .note, 1)])
        go("띄어 쓴 괄호", ["[", " ", "]", "가"], [Row("가", .todo)])
        go("글 가운데의 괄호는 그대로", ["a", "[", "]"], [Row("a[]")])
        go("잘못 친 것을 지우고 나서", ["-", "x", "⌫", " "], [Row("", .dot)])
        go("지우기만 해서는 표시가 생기지 않음", ["⌫", "⌫", "⌫"], [Row("-")], from: [Row("-  x")])
        go("빈 체크박스에서 지우기", ["⌫"], [Row("가", .todo), Row("")], from: [Row("가", .todo), Row("", .todo)])
        go("한 번 더 지우기", ["⌫", "⌫"], [Row("가", .todo)], from: [Row("가", .todo), Row("", .todo)])
        go("두 줄을 한꺼번에", ["하나\n둘"], [Row("하나", .todo), Row("둘", .todo)], from: [Row("", .todo)])
        go("체크박스에 한글", ["ㅎ", "⌫", "하", "⌫", "한", "ㄱ", "⌫", "그", "⌫", "글"], [Row("한글", .todo)], from: [Row("", .todo)])
    }
}
@MainActor func letters() {
    var v = pad([Row("", .todo)])
    same(edits(v) { hangul(v, ["ㅎ", "하", "한"]); hangul(v, ["ㄱ", "그", "글"]) }, 10, "한글을 만드는 동안 자판이 바꾼 열 번 말고는 앱이 손대지 않는다")
    same(v.rows, [Row("한글", .todo)], "한글"); same(v.selectedRange, NSRange(location: 4, length: 0), "커서")
    v = pad([Row("하", .dot)]); v.replace(v.textRange(from: v.position(from: v.endOfDocument, offset: -1)!, to: v.endOfDocument)!, withText: "한"); same(v.rows, [Row("한", .dot)], "마지막 글자를 바꿔 넣는 자판")
    v = pad([Row("", .todo)]); v.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0)); v.setMarkedText("漢", selectedRange: NSRange(location: 1, length: 0)); v.commit(); same(v.rows, [Row("漢", .todo)], "조합하는 글자를 밑줄로 보여 주는 자판")
    v = pad([Row("a"), Row("b"), Row("c")]); v.selectedRange = NSRange(location: 0, length: 5); hangul(v, ["ㅎ", "하"]); same(v.rows, [Row("하")], "모두 고르고 치기")
    v = pad([Row("지울 것", .todo), Row("남을 것", .todo)]); v.selectedRange = NSRange(location: 2, length: 5); v.insertText("새"); same(v.rows, [Row("새", .todo), Row("남을 것", .todo)], "한 줄을 고르고 쳐도 다음 줄은 남는다")
    v = pad([Row("😀한글", .todo), Row("👨‍👩‍👧", .dot)]); v.deleteBackward(); same(v.rows, [Row("😀한글", .todo), Row("", .dot)], "이모지는 한 번에 지워진다")
}
@MainActor func buttons() {
    let v = pad([Row("우유")])
    v.mark(.todo); same(v.rows, [Row("우유", .todo)], "체크박스 단추"); v.mark(.dot); same(v.rows, [Row("우유", .dot)], "불릿 단추"); v.mark(.dot); same(v.rows, [Row("우유")], "한 번 더 누르면 풀린다")
    v.mark(.open); v.insertText("\n"); v.insertText("안"); same(v.rows, [Row("우유", .open), Row("안", .note, 1)], "토글 단추")
    v.shift(-1); same(v.rows, [Row("우유", .open), Row("안")], "내어쓰기"); v.shift(1); same(v.rows, [Row("우유", .open), Row("안", .note, 1)], "들여쓰기")
}
@MainActor func fingers() {
    let v = pad([Row("할 일", .todo), Row("접을 것", .open), Row("안쪽", .todo, 1), Row("글"), Row("길어서 두 줄로 넘어가는 할 일이다 아주 길어서 두 줄로 넘어가는 할 일이다", .todo)]), was = v.selectedRange
    func at(_ line: Int, _ x: CGFloat) -> CGPoint { CGPoint(x: v.textContainerInset.left + x, y: v.textContainerInset.top + Look.line * (CGFloat(line) + 0.5)) }
    for (p, want, what) in [(at(0, 10), true, "체크박스"), (at(0, 40), false, "글자"), (at(3, 5), false, "그냥 글"), (at(4, 10), true, "긴 줄의 첫 줄"), (at(5, 10), false, "긴 줄의 둘째 줄"), (CGPoint(x: 20, y: 580), false, "빈 종이")] { same(v.pressable(p), want, "누를 수 있는 곳: " + what) }
    v.press(at(0, 10)); same(v.rows[0], Row("할 일", .done), "눌러서 체크"); same(v.selectedRange, was, "커서는 그대로"); same(v.isFirstResponder, false, "자판도 뜨지 않는다")
    v.press(at(1, 10)); same(v.rows[1].kind, .shut, "눌러서 접기"); v.press(at(1, 10)); v.press(at(2, Look.step + 8)); same(v.rows[2], Row("안쪽", .done, 1), "토글 안의 체크박스")
    // 한 주 보기에서는 하루치를 누르면 그날로 간다
    let w = NoteView.make(editable: false), d = Day("2026-12-31")!; var hit = ""; w.frame = v.frame
    let t = Look.week(d.monday, today: d) { x in var p = Page(x); if x == d || x == d + -1 { p.replace(with: [Row("하나", .todo), Row("둘", .dot)], clock: Clock(), device: "a") }; return p }
    w.show(t.text, t.days.map { x in NoteView.Block(all: x.all) { hit = x.day.key } }); w.layoutIfNeeded()
    w.press(CGPoint(x: 60, y: 30)); same(hit, "2026-12-30", "한 주 보기의 첫날"); w.press(CGPoint(x: 60, y: 10 + Look.line * 5.5)); same(hit, "2026-12-31", "둘째 날")
}
/// 다른 기기에서 온 내용
@MainActor func others() {
    let v = pad([Row("맥에서", .todo), Row("적는 중")]); v.patch(to: [Row("맥에서 고침", .done), Row("새 줄", .dot), Row("적는 중"), Row("아랫줄")]); v.insertText("!")
    same(v.rows, [Row("맥에서 고침", .done), Row("새 줄", .dot), Row("적는 중!"), Row("아랫줄")], "커서가 적던 줄에 남는다")
    v.show([Row("다른 날")]); same(v.rows, [Row("다른 날")], "다른 장"); same(v.undoManager?.canUndo, false, "다른 날로 되돌아가지 않는다")
}
@MainActor func looks() {
    let v = pad([Row("a"), Row("한글", .todo), Row("끝", .done), Row("t", .open), Row("n", .note, 1)]); for s in ["\n", "가", "[", "]", " ", "x"] { v.insertText(s) }; v.mark(.dot)
    same(edits(v) { v.restyle() }, 0, "이미 입힌 모양은 다시 입히지 않는다")
    let s = v.textStorage.string as NSString; var i = 0
    while i < s.length {
        let p = Editing.para(at: i, in: s); func size(_ i: Int) -> CGFloat? { (v.textStorage.attribute(.font, at: i, effectiveRange: nil) as? UIFont)?.pointSize }
        if p.item { same(size(p.mark), 1, "표시 글자는 숨긴다") }; if p.end > p.body { same(size(p.body), Look.font.pointSize, "글자 크기") }
        i = p.end + 1
    }
    for (rows, y) in [([Row("가")], 0), ([Row("가"), Row("")], 1), ([Row()], 0), ([Row("", .todo)], 0)] as [([Row], CGFloat)] {
        v.show(rows); same(v.caretRect(for: v.endOfDocument).minY.rounded(), (v.textContainerInset.top + Look.line * y + Look.base - Look.font.ascender).rounded(), "커서 높이 \(rows.map(\.text))")
    }
}

/// 되돌리기: 단추 한 번, Enter 한 번, 이어서 친 글자가 각각 한 번에 되돌아간다
@MainActor func undoing() {
    let v = pad([Row("우유")]), s = Steps(); var told = 0; v.edited = { told += 1 }
    func now(_ rows: [Row], _ caret: Int, _ what: String, line: Int = #line) { same(v.rows, rows, what, line: line); same(v.selectedRange, NSRange(location: caret, length: 0), what + "의 커서", line: line) }
    func undo(_ rows: [Row], _ caret: Int, line: Int = #line) { s.add("되돌리기") { v.undo(); now(rows, caret, "되돌리기", line: line) } }
    func redo(_ rows: [Row], _ caret: Int, line: Int = #line) { s.add("다시 실행") { v.undoManager!.redo(); now(rows, caret, "다시 실행", line: line) } }
    let full = [Row("우유", .open), Row("안녕", .note, 1)], empty = [Row("우유", .open), Row("", .note, 1)]
    s.add("토글") { v.mark(.open) }; s.add("Enter") { v.insertText("\n") }; s.add("안") { v.insertText("안") }; s.add("녕") { v.insertText("녕") }; s.add("내어쓰기") { v.shift(-1) }; s.add("들여쓰기") { v.shift(1); now(full, 10, "다 적은 것") }
    undo([Row("우유", .open), Row("안녕")], 7); undo(full, 10); undo(empty, 8); undo([Row("우유", .open)], 4); undo([Row("우유")], 2)
    s.add("더 되돌릴 것이 없음") { same(v.undoManager!.canUndo, false, "더 없음"); v.undo(); now([Row("우유")], 2, "그대로") }
    redo([Row("우유", .open)], 4); redo(empty, 8); redo(full, 10); undo(empty, 8)
    s.add("새로 치기") { v.insertText("!"); same(v.undoManager!.canRedo, false, "새로 치면 다시 실행할 것은 없어진다") }; undo(empty, 8)
    s.add("ㅎ") { v.insertText("ㅎ") }; s.add("하") { v.deleteBackward(); v.insertText("하") }; s.add("한, 그리고 쉬기", 1.7) { v.deleteBackward(); v.insertText("한") }; s.add("글") { hangul(v, ["ㄱ", "그", "글"]); now([Row("우유", .open), Row("한글", .note, 1)], 10, "한글") }
    undo([Row("우유", .open), Row("한", .note, 1)], 9); undo(empty, 8)
    s.add("x") { v.insertText("x") }; s.add("커서 옮기기") { v.selectedRange = NSRange(location: 2, length: 0) }; s.add("y") { v.insertText("y"); now([Row("y우유", .open), Row("x", .note, 1)], 3, "두 곳에 치기") }; undo([Row("우유", .open), Row("x", .note, 1)], 2); undo(empty, 8)
    s.add("고르기") { v.show([Row("하나", .todo), Row("둘", .todo), Row("셋")]); v.selectedRange = NSRange(location: 2, length: 6) }; s.add("고른 곳에 치기") { v.insertText("새"); same(v.rows, [Row("새", .todo), Row("셋")], "고른 곳에 치기") }
    s.add("고른 것까지 되돌리기") { v.undo(); same(v.rows, [Row("하나", .todo), Row("둘", .todo), Row("셋")], "지운 줄이 한 번에 돌아온다"); same(v.selectedRange, NSRange(location: 2, length: 6), "골랐던 곳도") }
    s.add("체크하고 접기") { v.show([Row("할 일", .todo), Row("접을 것", .open), Row("안", .note, 1), Row("밖")]); v.press(CGPoint(x: 26, y: 24)); v.press(CGPoint(x: 26, y: 52)); same(v.rows.map(\.kind), [.done, .shut, .note, .text], "체크하고 접기") }
    s.add("펴기") { v.undo(); same(v.rows.map(\.kind), [.done, .open, .note, .text], "펴기") }; s.add("다시 접기") { v.undoManager!.redo(); same(v.rows.map(\.text), ["할 일", "접을 것", "안", "밖"], "접힌 줄이 남아 있다") }; s.add("둘 다") { v.undo(); v.undo(); same(v.rows[0].kind, .todo, "체크도 풀린다") }
    s.add("[") { v.show([Row()]); v.insertText("[") }; s.add("]") { v.insertText("]"); now([Row("", .todo)], 2, "체크박스") }; undo([Row("[]")], 2); undo([Row()], 0)
    s.add("다른 기기") { v.insertText("a"); v.patch(to: [Row("맥"), Row("a")]); same(v.undoManager!.canUndo, false, "다른 기기의 내용을 합치기 전으로는 가지 않는다"); v.insertText("b") }; undo([Row("맥"), Row("a")], 3)
    s.add("알리기") { let n = told; v.insertText("z"); v.undo(); same(told, n + 2, "되돌린 것도 저장된다") }
    s.run()
}
