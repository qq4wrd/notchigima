import UIKit
import UniformTypeIdentifiers

/// 메모를 적는 곳. 글자 규칙은 맥과 같은 `Editing`이 정하고, 여기서는 그 결과를 화면에 적용한다.
/// 읽기만 하는 한 주 보기에도 같은 클래스를 쓴다.
///
/// 아이폰의 한글 자판은 조합하는 중이라고 알려 주지 않고, 방금 넣은 글자를 지우고 다시 넣으면서 글자를 만든다. 그 사이에 앱이 글이나 커서를 바꾸면 자모가 흩어진다.
/// 그래서 그냥 글자를 칠 때는 글도 커서도 건드리지 않고, 모양은 어긋난 줄에만 다시 입힌다.
final class NoteView: UITextView, UITextViewDelegate {
    /// 한 주 보기의 하루치. 누르면 `act`를 부른다.
    struct Block { let all: NSRange, act: () -> Void }

    var edited: () -> Void = {}
    private var storage: NSTextStorage?         // 글 저장소를 붙잡아 둔다
    private var folds = Folds()                 // 접은 토글 안에 든 줄
    private var boxedAt = -1                    // 방금 '[]'가 체크박스로 바뀐 자리
    private var last = NSRange(location: 0, length: 0)      // 바로 전의 커서
    private var working = false                 // 규칙에 따라 앱이 글을 바꾸는 중. 그동안 오는 알림은 넘긴다
    private var now = Past(), past: [Past] = [], ahead: [Past] = [], typedAt: Date?     // 되돌리기에 쓰는 모습들. typedAt은 방금 바뀐 것이 친 글자였을 때만
    private let history = History()
    private var blocks: [Block] = [], taps: Taps?
    private var ns: NSString { textStorage.string as NSString }
    private var rules: Editing { Editing(ns, folds) }

    static func make(editable: Bool) -> NoteView {
        let storage = NSTextStorage(string: ""), layout = MarkLayout()
        let box = NSTextContainer(size: CGSize(width: 300, height: CGFloat.greatestFiniteMagnitude))
        layout.delegate = layout
        box.widthTracksTextView = true; box.lineFragmentPadding = 0
        storage.addLayoutManager(layout); layout.addTextContainer(box)
        let v = NoteView(frame: CGRect(x: 0, y: 0, width: 300, height: 100), textContainer: box)
        v.storage = storage; v.delegate = v; v.taps = Taps(v); v.history.view = v
        v.isEditable = editable; v.isSelectable = true
        v.backgroundColor = .clear; v.tintColor = Look.ink
        v.textContainerInset = UIEdgeInsets(top: Look.size(10), left: Look.size(14), bottom: Look.size(10), right: Look.size(14))
        v.alwaysBounceVertical = true; v.keyboardDismissMode = .interactive
        // 맥과 같이, 친 글자를 다른 것으로 바꾸는 기능은 쓰지 않는다. 낱말 자동 수정은 사용자의 자판 설정을 따른다.
        v.smartDashesType = .no; v.smartQuotesType = .no; v.smartInsertDeleteType = .no; v.spellCheckingType = .no; v.inlinePredictionType = .no
        if #available(iOS 18, *) { v.writingToolsBehavior = .none; v.mathExpressionCompletionType = .no }
        v.textDragInteraction?.isEnabled = false
        v.typingAttributes = Look.style()
        return v
    }

    // MARK: 내용 바꾸기

    /// 접힌 줄까지 모두
    var rows: [Row] { Script.read(textStorage.string, folds) }
    /// 다른 장으로 넘어갈 때
    func show(_ rows: [Row]) {
        folds = Folds(); boxedAt = -1; working = true
        attributedText = NSAttributedString(string: Script.write(rows, folds), attributes: Look.style())
        working = false
        restyle(); caretToEnd(); forget()
    }
    func caretToEnd() { choose(NSRange(location: ns.length, length: 0)); scrollRangeToVisible(selectedRange) }
    /// 조합하던 글자를 그대로 굳힌다
    func commit() { if markedTextRange != nil { unmarkText(); settle() } }
    /// 같은 장의 내용이 밖에서 달라졌을 때. 커서를 제자리에 두고 달라진 곳만 바꾼다.
    func patch(to rows: [Row]) { if turn(into: Script.write(rows, folds)) { forget() } }
    /// 달라진 곳만 바꿔서 글을 `text`로 만든다. 이미 그 글이면 false
    @discardableResult private func turn(into text: String) -> Bool {
        guard let e = Editing.patch(ns, to: text, caret: selectedRange) else { return false }
        swap(e); restyle(); choose(Editing.settle(ns, e.select, from: e.select))
        return true
    }
    /// 글을 실제로 바꾼다. 자판은 자기가 바꾼 것만 알기 때문에 따로 알려 준다.
    private func swap(_ e: Edit) {
        working = true
        inputDelegate?.textWillChange(self); textStorage.replaceCharacters(in: e.range, with: e.text); inputDelegate?.textDidChange(self)
        working = false
    }
    /// 읽기만 하는 곳에 모양까지 정해서 넣을 때
    func show(_ text: NSAttributedString, _ list: [Block]) { attributedText = text; blocks = list }

    // MARK: 규칙 적용

    /// 커서를 옮긴다. 이미 그 자리면 자판을 방해하지 않게 그대로 둔다.
    private func choose(_ r: NSRange) {
        let a = min(max(0, r.location), ns.length), to = NSRange(location: a, length: min(r.length, ns.length - a))
        if to != selectedRange { let was = working; working = true; selectedRange = to; working = was }
        last = to; retype()
        if to != now.select, ns.isEqual(to: now.text) { now.select = to; typedAt = nil }            // 커서를 옮겼으면 다음 글자부터는 따로 되돌린다
    }
    /// `keep`: 이 변경을 한 번에 되돌릴 묶음으로 적을지
    private func run(_ e: Edit?, follow: Bool = true, keep: Bool = true) {
        guard isEditable, let e else { return }
        swap(e); choose(e.select); settle(typed: false, keep: keep)
        if follow { scrollRangeToVisible(selectedRange) }
    }
    /// 고른 곳에 글자를 쳐 넣기 직전에, 실제로 바꿀 만큼만 골라 둔다
    private func widen() {
        let r = rules.over(selectedRange)
        if let e = rules.clear(r) { run(e, keep: false) } else { choose(r) }        // 지운 것은 이어서 넣을 글자와 함께 되돌린다
    }
    /// 글이 바뀐 뒤의 정리
    private func settle(typed: Bool = true, keep: Bool = true) {
        guard isEditable, markedTextRange == nil else { return }
        if let e = rules.sweep(selectedRange) { return run(e, keep: keep) }
        choose(Editing.settle(ns, selectedRange, from: selectedRange))
        restyle(); if keep { record(typed: typed) }; edited()
    }
    /// 줄마다 모양을 입힌다. 이미 그 모양인 줄은 건드리지 않는다.
    private func restyle() {
        let s = ns
        var i = 0, wrong: [(NSRange, [NSAttributedString.Key: Any])] = []
        func check(_ from: Int, _ to: Int, _ look: [NSAttributedString.Key: Any]) { let r = NSRange(location: from, length: to - from); if r.length > 0, !wears(look, r) { wrong.append((r, look)) } }
        while i < s.length {
            let p = Editing.para(at: i, in: s), end = min(p.end + 1, s.length), look = Look.style(p.kind, p.indent)
            if p.item { check(p.start, p.body - 2, look); check(p.body - 2, p.body - 1, look.merging(Look.hidden) { $1 }); check(p.body - 1, end, look) } else { check(p.start, end, look) }
            i = p.end + 1
        }
        guard !wrong.isEmpty else { return }
        textStorage.beginEditing(); for (r, look) in wrong { textStorage.setAttributes(look, range: r) }; textStorage.endEditing()
    }
    private func wears(_ look: [NSAttributedString.Key: Any], _ range: NSRange) -> Bool {
        func same(_ now: [NSAttributedString.Key: Any]) -> Bool {
            // 한글처럼 글꼴에 없는 글자는 시스템이 다른 글꼴로 바꾸고, 원래 글꼴을 따로 적어 둔다
            let font = now[NSAttributedString.Key("NSOriginalFont")] ?? now[.font]
            return (font as? UIFont) == (look[.font] as? UIFont) && (now[.foregroundColor] as? UIColor) == (look[.foregroundColor] as? UIColor) && (now[.paragraphStyle] as? NSParagraphStyle) == (look[.paragraphStyle] as? NSParagraphStyle)
        }
        var all = true
        textStorage.enumerateAttributes(in: range) { now, _, stop in if !same(now) { all = false; stop.pointee = true } }
        return all
    }
    /// 다음에 칠 글자의 모양을 지금 줄에 맞춘다
    private func retype() {
        let p = Editing.para(at: selectedRange.location, in: ns), look = Look.style(p.kind, p.indent)
        if (typingAttributes[.paragraphStyle] as? NSParagraphStyle) != (look[.paragraphStyle] as? NSParagraphStyle) || (typingAttributes[.foregroundColor] as? UIColor) != (look[.foregroundColor] as? UIColor) || (typingAttributes[.font] as? UIFont) != Look.font { typingAttributes = look }
    }

    // MARK: 글자 넣기와 지우기

    // 자판이 글을 바꾸는 길은 여럿이다. 먼저 물어보기도 하고(shouldChangeTextIn), 묻지 않고 바로 넣기도 한다(insertText). 어느 길로 와도 같은 규칙을 지킨다.

    /// 글자를 그대로 넣는 대신 할 일이 있으면 하고 true
    private func rule(_ range: NSRange, _ text: String) -> Bool {
        let spare = text == " " && range == NSRange(location: boxedAt, length: 0)
        boxedAt = -1
        if spare { return true }                                                    // '[] '처럼 띄어 쓴 한 칸은 버린다
        if text == "\n" { run(rules.enter(range)) }
        else if text == "\t" { run(rules.shift(range, by: 1)) }
        else if text.contains(where: \.isNewline) { run(rules.paste(range, Markdown.read(text))) }
        else { return false }
        return true
    }
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard isEditable, !working, markedTextRange == nil else { return true }
        guard text.isEmpty else { return !rule(range, text) }
        let back = range.length > 0 && (range == selectedRange || (selectedRange.length == 0 && range.location + range.length == selectedRange.location))
        guard back, let e = rules.backspace(selectedRange) else { return true }
        run(e)
        return false
    }
    override func insertText(_ text: String) {
        guard isEditable else { return }
        if markedTextRange == nil { if rule(selectedRange, text) { return }; widen() }
        super.insertText(text)
    }
    override func deleteBackward() {
        if markedTextRange == nil, let e = rules.backspace(selectedRange) { run(e) } else { super.deleteBackward() }
    }
    /// 글이 바뀐 뒤. 한 글자를 막 쳤으면 '[]'나 '- '처럼 표시로 바꿀 것이 있는지도 본다.
    func textViewDidChange(_ textView: UITextView) {
        guard isEditable, !working else { return }
        let one = ns.length == (now.text as NSString).length + 1
        settle()
        let r = selectedRange, c = one && markedTextRange == nil && r.length == 0 && r.location > 0 ? ns.character(at: r.location - 1) : 0
        guard c == 32 || c == 93, let e = rules.autoformat(caret: r.location) else { return }
        run(e)
        if c == 93 { boxedAt = selectedRange.location }                             // ']'
    }
    override func setMarkedText(_ text: String?, selectedRange range: NSRange) {
        if markedTextRange == nil { widen() }
        boxedAt = -1
        super.setMarkedText(text, selectedRange: range)
    }
    override func unmarkText() {
        super.unmarkText()
        DispatchQueue.main.async { [weak self] in self?.settle() }                  // 조합이 끝났으니 미뤄 둔 정리를 한다
    }

    /// 커서가 숨은 표시 글자 안에 서지 않게 한다
    func textViewDidChangeSelection(_ textView: UITextView) {
        guard isEditable, !working, markedTextRange == nil else { return }
        choose(Editing.settle(ns, selectedRange, from: last))
    }

    // MARK: 되돌리기

    /// 되돌아갈 모습 하나. 접힌 줄은 `folds`에 계속 남아 있어서 글만 적어 두면 된다.
    private struct Past { var text = "", select = NSRange(location: 0, length: 0) }

    /// 시스템의 되돌리기는 여러 일을 한꺼번에 되돌릴 때가 있어서 쓰지 않는다. 자판 위의 단추, 세 손가락으로 쓸기, 흔들기, ⌘Z가 모두 이리로 온다.
    private final class History: UndoManager {
        weak var view: NoteView?
        override var canUndo: Bool { view?.past.isEmpty == false }
        override var canRedo: Bool { view?.ahead.isEmpty == false }
        override func undo() { view?.travel(back: true) }
        override func redo() { view?.travel(back: false) }
        override func registerUndo(withTarget target: Any, selector: Selector, object anObject: Any?) {}        // 시스템이 적으려는 것은 받지 않는다
    }
    override var undoManager: UndoManager? { history }
    /// 단추 한 번, Enter 한 번이 한 묶음이고, 쉬지 않고 이어서 친 글자도 한 묶음이다
    private func record(typed: Bool) {
        guard !ns.isEqual(to: now.text) else { return }
        if !typed || Date().timeIntervalSince(typedAt ?? .distantPast) > 1.5 { past.append(now); if past.count > 200 { past.removeFirst() } }
        ahead = []; now = Past(text: textStorage.string, select: selectedRange); typedAt = typed ? Date() : nil
    }
    private func travel(back: Bool) {
        commit()
        guard let p = back ? past.popLast() : ahead.popLast() else { return }
        if back { ahead.append(now) } else { past.append(now) }
        turn(into: p.text); now = p; typedAt = nil; choose(p.select)
        scrollRangeToVisible(selectedRange); edited()
    }
    private func forget() { past = []; ahead = []; now = Past(text: textStorage.string, select: selectedRange); typedAt = nil }

    // MARK: 자판 위의 단추와 하드웨어 자판

    func mark(_ kind: Kind) { commit(); run(rules.mark(selectedRange, as: kind)) }
    func shift(_ by: Int) { commit(); run(rules.shift(selectedRange, by: by)) }
    func undo() { history.undo() }

    override var keyCommands: [UIKeyCommand]? {
        var keys = [UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(outdent)), UIKeyCommand(input: "\r", modifierFlags: .command, action: #selector(check))]
        let r = selectedRange, p = Editing.para(at: r.location, in: ns)
        if r.length == 0, p.item, r.location == p.body, p.start > 0 { keys.append(UIKeyCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: [], action: #selector(lineAbove))) }
        for k in keys { k.wantsPriorityOverSystemBehavior = true }
        return isEditable ? keys : nil
    }
    @objc private func outdent() { shift(-1) }
    @objc private func check() { commit(); run(rules.toggle(selectedRange)) }
    /// 목록 줄의 글 맨 앞에서 ←를 누르면 숨은 표시 글자를 건너뛰고 윗줄 끝으로 간다
    @objc private func lineAbove() { choose(NSRange(location: Editing.para(at: selectedRange.location, in: ns).start - 1, length: 0)); scrollRangeToVisible(selectedRange) }

    // MARK: 복사와 붙여넣기

    /// 다른 앱에는 마크다운으로, 이 앱 안에는 접힌 토글까지 그대로 붙도록 두 가지로 넣는다. 맥 앱과 이름이 같아서 기기 사이의 클립보드로도 이어진다.
    private static let own = "app.todaymemo.rows"

    override func copy(_ sender: Any?) {
        guard selectedRange.length > 0 else { return }
        let c = rules.copy(selectedRange)
        var item: [String: Any] = [UTType.utf8PlainText.identifier: c.text]
        if let rows = c.rows, let data = try? JSONEncoder().encode(rows) { item[NoteView.own] = data }
        UIPasteboard.general.items = [item]
    }
    override func cut(_ sender: Any?) { guard isEditable, selectedRange.length > 0 else { return }; copy(sender); run(rules.backspace(selectedRange)) }
    override func paste(_ sender: Any?) {
        guard isEditable else { return }
        let board = UIPasteboard.general, own = board.data(forPasteboardType: NoteView.own).flatMap { try? JSONDecoder().decode([Row].self, from: $0) }
        guard let rows = own ?? board.string.flatMap({ $0.isEmpty ? nil : Markdown.read($0) }) else { return }
        commit(); run(rules.paste(selectedRange, rows.map { Row($0.text, $0.kind, $0.indent) }))
    }

    // MARK: 누르기

    /// 손가락 밑에 있는 줄에서 가장 가까운 글자의 위치. 줄이 없는 빈 곳이면 nil
    private func index(at p: CGPoint) -> Int? {
        guard ns.length > 0 else { return nil }
        let y = p.y - textContainerInset.top, glyph = layoutManager.glyphIndex(for: CGPoint(x: p.x - textContainerInset.left, y: y), in: textContainer), row = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        return y >= row.minY && y < row.maxY ? layoutManager.characterIndexForGlyph(at: glyph) : nil
    }
    /// 손가락 밑에 체크박스나 토글의 세모가 있으면 그 줄의 시작 위치. 손가락은 마우스보다 굵어서 맥보다 넓게 본다.
    func box(at finger: CGPoint) -> Int? {
        guard isEditable, let i = index(at: finger) else { return nil }
        let p = Editing.para(at: i, in: ns), x = finger.x - textContainerInset.left, left = CGFloat(p.indent) * Look.step
        guard p.fold || p.kind == .todo || p.kind == .done, x >= left - Look.size(12), x < left + Look.gutter else { return nil }
        func top(_ i: Int) -> CGFloat { layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: i), effectiveRange: nil).minY }
        return top(i) == top(p.start) ? p.start : nil                               // 글이 여러 줄로 넘어갔으면 첫 줄에만 표시가 있다
    }
    private func block(at p: CGPoint) -> Block? {
        guard !blocks.isEmpty, selectedRange.length == 0, let i = index(at: p) else { return nil }
        return blocks.first { i >= $0.all.location && i <= $0.all.location + $0.all.length }
    }
    func pressable(_ p: CGPoint) -> Bool { box(at: p) != nil || block(at: p) != nil }
    func press(_ p: CGPoint) {
        if let i = box(at: p) { commit(); run(rules.click(line: i, caret: selectedRange), follow: false) } else { block(at: p)?.act() }
    }

    /// 줄 높이가 글자보다 커서, 커서는 글자 높이에 맞춘다
    override func caretRect(for position: UITextPosition) -> CGRect {
        let r = super.caretRect(for: position), y = r.midY - textContainerInset.top, tail = layoutManager.extraLineFragmentRect          // tail: 글이 끝나고 새로 시작한 빈 줄
        guard r.height > 0, y.isFinite, tail.height > 0 || ns.length > 0 else { return r }
        let row = tail.height > 0 && y >= tail.minY ? tail : layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndex(for: CGPoint(x: 0, y: y), in: textContainer), effectiveRange: nil)
        return CGRect(x: r.minX, y: textContainerInset.top + row.minY + Look.base - Look.font.ascender, width: r.width, height: Look.font.ascender - Look.font.descender)
    }
}

/// 체크박스, 토글의 세모, 한 주 보기의 하루치를 누르는 동작. 그 자리를 눌렀을 때만 나서고, 그때는 커서를 옮기거나 자판을 띄우는 원래 동작보다 먼저다.
private final class Taps: NSObject, UIGestureRecognizerDelegate {
    private weak var view: NoteView?
    init(_ v: NoteView) {
        view = v; super.init()
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped)); tap.delegate = self; v.addGestureRecognizer(tap)
    }
    @objc private func tapped(_ g: UITapGestureRecognizer) { if let v = view { v.press(g.location(in: v)) } }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { view.map { $0.pressable(touch.location(in: $0)) } ?? false }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other !== view?.panGestureRecognizer }
}
