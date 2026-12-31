import AppKit
import MemoCore

/// 메모를 적는 곳. 글자 규칙은 MemoCore의 `Editing`이 정하고, 여기서는 그 결과를 화면에 적용한다.
/// 읽기만 하는 한 주 보기에도 같은 클래스를 쓴다.
final class NoteView: NSTextView {
    /// 한 주 보기의 하루치. 누르면 `act`를 부르고, 마우스를 올리면 제목에 밑줄이 그어진다.
    struct Block { let all: NSRange, head: NSRange, act: () -> Void }

    var edited: () -> Void = {}, escape: () -> Void = {}
    private var storage: NSTextStorage?         // NSTextView는 글 저장소를 붙잡아 두지 않으므로 여기서 붙잡는다
    private var folds = Folds()                 // 접은 토글 안에 든 줄
    private var boxedAt = -1                    // 방금 '[]'가 체크박스로 바뀐 자리
    private var blocks: [Block] = [], lit: NSRange?, area: NSTrackingArea?
    private var ns: NSString { string as NSString }
    private var rules: Editing { Editing(ns, folds) }

    static func make(editable: Bool) -> NoteView {
        let storage = NSTextStorage(string: ""), layout = MarkLayout()
        let box = NSTextContainer(size: NSSize(width: 300, height: CGFloat.greatestFiniteMagnitude))
        layout.delegate = layout
        box.widthTracksTextView = true; box.lineFragmentPadding = 0
        storage.addLayoutManager(layout); layout.addTextContainer(box)
        let v = NoteView(frame: NSRect(x: 0, y: 0, width: 300, height: 100), textContainer: box)
        v.storage = storage
        v.isEditable = editable; v.isSelectable = true; v.isRichText = false; v.importsGraphics = false; v.allowsUndo = editable
        v.drawsBackground = false; v.focusRingType = .none
        v.isVerticallyResizable = true; v.isHorizontallyResizable = false; v.autoresizingMask = [.width]
        v.minSize = .zero; v.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        v.isAutomaticDashSubstitutionEnabled = false; v.isAutomaticQuoteSubstitutionEnabled = false; v.isAutomaticTextReplacementEnabled = false
        v.isAutomaticSpellingCorrectionEnabled = false; v.isContinuousSpellCheckingEnabled = false; v.isGrammarCheckingEnabled = false
        v.isAutomaticLinkDetectionEnabled = false; v.isAutomaticDataDetectionEnabled = false; v.smartInsertDeleteEnabled = false
        v.insertionPointColor = Look.ink
        v.selectedTextAttributes = [.backgroundColor: NSColor.selectedTextBackgroundColor]      // 글자색은 바꾸지 않는다. 숨은 표시 글자가 드러나지 않게
        v.typingAttributes = Look.style()
        return v
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: 내용 바꾸기

    /// 접힌 줄까지 모두
    var rows: [Row] { Script.read(string, folds) }
    /// 다른 장으로 넘어갈 때
    func show(_ rows: [Row]) {
        folds = Folds(); string = Script.write(rows, folds); boxedAt = -1
        restyle(); undoManager?.removeAllActions(); caretToEnd()
    }
    func caretToEnd() { setSelectedRange(NSRange(location: ns.length, length: 0)); scrollRangeToVisible(selectedRange()) }
    /// 조합하던 글자를 그대로 굳힌다
    func commit() { if hasMarkedText() { inputContext?.discardMarkedText(); super.unmarkText(); settle() } }
    /// 같은 장의 내용이 밖에서 달라졌을 때. 커서를 제자리에 두고 달라진 곳만 바꾼다.
    func patch(to rows: [Row]) {
        guard let e = Editing.patch(ns, to: Script.write(rows, folds), caret: selectedRange()) else { return }
        textStorage?.replaceCharacters(in: e.range, with: e.text)
        restyle(); undoManager?.removeAllActions(); setSelectedRange(fit(e.select))
    }
    /// 읽기만 하는 곳에 모양까지 정해서 넣을 때
    func show(_ text: NSAttributedString, _ list: [Block]) { lit = nil; textStorage?.setAttributedString(text); blocks = list }

    // MARK: 규칙 적용

    private func fit(_ r: NSRange) -> NSRange { let a = min(max(0, r.location), ns.length); return NSRange(location: a, length: min(r.length, ns.length - a)) }

    private func run(_ e: Edit?, follow: Bool = true) {
        guard isEditable, let e, shouldChangeText(in: e.range, replacementString: e.text) else { return }
        textStorage?.replaceCharacters(in: e.range, with: e.text)
        didChangeText()
        setSelectedRange(fit(e.select))
        if follow { scrollRangeToVisible(selectedRange()) }
    }
    /// 고른 곳에 글자를 쳐 넣기 직전에, 실제로 바꿀 만큼만 골라 둔다
    private func widen() {
        let r = rules.over(selectedRange())
        if let e = rules.clear(r) { breakUndoCoalescing(); run(e) } else if r != selectedRange() { setSelectedRange(r) }
    }

    override func didChangeText() { super.didChangeText(); aim(nil); settle() }
    /// 글이 바뀐 뒤의 정리. 한글을 조합하는 동안에는 손대지 않는다.
    private func settle() {
        guard isEditable, !hasMarkedText() else { return }
        if let e = rules.sweep(selectedRange()) { return run(e) }
        let at = Editing.settle(ns, selectedRange(), from: selectedRange())
        if at != selectedRange() { setSelectedRange(at) }
        restyle(); edited()
    }
    private func restyle() {
        guard let t = textStorage else { return }
        let s = t.string as NSString
        t.beginEditing()
        var i = 0
        while i < s.length {
            let p = Editing.para(at: i, in: s), whole = NSRange(location: p.start, length: min(p.end + 1, s.length) - p.start)
            t.setAttributes(Look.style(p.kind, p.indent), range: whole)
            if p.item { t.addAttributes(Look.hidden, range: NSRange(location: p.body - 2, length: 1)) }
            if p.kind == .done, p.end > p.body { t.addAttributes(Look.struck, range: NSRange(location: p.body, length: p.end - p.body)) }
            i = p.end + 1
        }
        t.endEditing()
        retype()
    }
    private func retype() { let p = Editing.para(at: selectedRange().location, in: ns); typingAttributes = Look.style(p.kind, p.indent) }

    // MARK: 글자 넣기

    override func insertText(_ string: Any, replacementRange: NSRange) {
        guard isEditable else { return }
        let typed = (string as? String) ?? (string as? NSAttributedString)?.string ?? "", composing = hasMarkedText()
        if !composing, typed == " ", selectedRange() == NSRange(location: boxedAt, length: 0) { boxedAt = -1; return }          // '[] '처럼 띄어 쓴 한 칸은 버린다
        boxedAt = -1
        if !composing, typed.contains(where: \.isNewline) { return run(rules.paste(replacementRange.location == NSNotFound ? selectedRange() : replacementRange, Markdown.read(typed))) }
        if !composing, replacementRange.location == NSNotFound { widen() }
        super.insertText(string, replacementRange: replacementRange)
        guard !hasMarkedText() else { return }
        if typed == "]" || typed == " ", selectedRange().length == 0, let e = rules.autoformat(caret: selectedRange().location) {
            breakUndoCoalescing(); run(e); breakUndoCoalescing()
            if typed == "]" { boxedAt = selectedRange().location }
        }
    }
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        guard isEditable else { return }
        if !hasMarkedText(), replacementRange.location == NSNotFound { widen() }
        boxedAt = -1
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
    }
    override func unmarkText() {
        super.unmarkText()
        DispatchQueue.main.async { [weak self] in self?.settle() }          // 조합이 끝났으니 미뤄 둔 정리를 한다
    }
    override func insertNewline(_ sender: Any?) { breakUndoCoalescing(); run(rules.enter(selectedRange())) }
    override func insertLineBreak(_ sender: Any?) { insertNewline(sender) }
    override func insertNewlineIgnoringFieldEditor(_ sender: Any?) { insertNewline(sender) }
    override func insertTab(_ sender: Any?) { run(rules.shift(selectedRange(), by: 1)) }
    override func insertBacktab(_ sender: Any?) { run(rules.shift(selectedRange(), by: -1)) }

    // MARK: 지우기와 옮겨 다니기

    override func deleteBackward(_ sender: Any?) { if let e = rules.backspace(selectedRange()) { run(e) } else { super.deleteBackward(sender) } }
    override func deleteForward(_ sender: Any?) { if let e = rules.forwardDelete(selectedRange()) { run(e) } else { super.deleteForward(sender) } }
    override func deleteToBeginningOfLine(_ sender: Any?) { if let e = rules.wipe(selectedRange()) { run(e) } else { super.deleteToBeginningOfLine(sender) } }
    override func deleteWordBackward(_ sender: Any?) {
        let r = selectedRange(), p = Editing.para(at: r.location, in: ns)
        if r.length > 0 || (p.item && r.location <= p.body) { deleteBackward(sender) } else { super.deleteWordBackward(sender) }
    }
    override func moveLeft(_ sender: Any?) {
        let r = selectedRange(), p = Editing.para(at: r.location, in: ns)
        guard r.length == 0, p.item, r.location <= p.body else { return super.moveLeft(sender) }
        if p.start > 0 { setSelectedRange(NSRange(location: p.start - 1, length: 0)); scrollRangeToVisible(selectedRange()) }
    }
    override func moveBackward(_ sender: Any?) { moveLeft(sender) }

    /// 커서와 선택은 모두 여기를 거친다. 숨은 표시 글자 안에 서지 않게 하고, 네모 선택은 쓰지 않는다.
    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        guard isEditable, !hasMarkedText(), let first = ranges.first?.rangeValue, first.location + first.length <= ns.length else { return super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting) }
        super.setSelectedRanges([NSValue(range: Editing.settle(ns, first, from: selectedRange()))], affinity: affinity, stillSelecting: stillSelecting)
        retype()
    }

    // MARK: 복사와 붙여넣기

    /// 다른 앱에는 마크다운으로, 이 앱 안에는 접힌 토글까지 그대로 붙도록 두 가지로 넣는다
    private static let own = NSPasteboard.PasteboardType("app.todaymemo.rows")

    override func copy(_ sender: Any?) {
        guard selectedRange().length > 0 else { return }
        let c = rules.copy(selectedRange()), board = NSPasteboard.general
        board.clearContents(); board.setString(c.text, forType: .string)
        if let rows = c.rows, let data = try? JSONEncoder().encode(rows) { board.setData(data, forType: NoteView.own) }
    }
    override func cut(_ sender: Any?) { guard isEditable, selectedRange().length > 0 else { return }; copy(sender); breakUndoCoalescing(); run(rules.backspace(selectedRange())) }
    override func paste(_ sender: Any?) {
        guard isEditable else { return }
        let board = NSPasteboard.general, own = board.data(forType: NoteView.own).flatMap { try? JSONDecoder().decode([Row].self, from: $0) }
        guard let rows = own ?? board.string(forType: .string).flatMap({ $0.isEmpty ? nil : Markdown.read($0) }) else { return }
        breakUndoCoalescing(); run(rules.paste(selectedRange(), rows.map { Row($0.text, $0.kind, $0.indent) })); breakUndoCoalescing()
    }
    override func pasteAsPlainText(_ sender: Any?) { paste(sender) }
    override func pasteAsRichText(_ sender: Any?) { paste(sender) }

    // MARK: 마우스와 키

    override func mouseDown(with event: NSEvent) {
        if let i = box(under: event) { commit(); breakUndoCoalescing(); return run(rules.click(line: i, caret: selectedRange()), follow: false) }
        super.mouseDown(with: event)                                                // 끌어서 고르는 동안 여기서 머물다가 손을 떼면 돌아온다
        if selectedRange().length == 0 { block(under: event)?.act() }
    }
    /// 마우스 밑에 있는 줄에서 가장 가까운 글자의 위치. 줄이 없는 빈 곳이면 nil
    private func index(under event: NSEvent) -> Int? {
        guard let layoutManager, let textContainer, ns.length > 0 else { return nil }
        let at = convert(event.locationInWindow, from: nil), y = at.y - textContainerOrigin.y
        let glyph = layoutManager.glyphIndex(for: NSPoint(x: at.x - textContainerOrigin.x, y: y), in: textContainer), row = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        return y >= row.minY && y < row.maxY ? layoutManager.characterIndexForGlyph(at: glyph) : nil
    }
    /// 마우스 밑에 체크박스나 토글의 세모가 있으면 그 줄의 시작 위치
    private func box(under event: NSEvent) -> Int? {
        guard isEditable, let layoutManager, let i = index(under: event) else { return nil }
        let p = Editing.para(at: i, in: ns), x = convert(event.locationInWindow, from: nil).x - textContainerOrigin.x, left = CGFloat(p.indent) * Look.step
        guard p.fold || p.kind == .todo || p.kind == .done, x >= left - 5, x < left + Look.gutter - 4 else { return nil }
        // 글이 여러 줄로 넘어갔으면 첫 줄에만 표시가 있다
        return layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: i), effectiveRange: nil).minY == layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: p.start), effectiveRange: nil).minY ? p.start : nil
    }
    private func block(under event: NSEvent) -> Block? {
        guard !blocks.isEmpty, let i = index(under: event) else { return nil }
        return blocks.first { i >= $0.all.location && i <= $0.all.location + $0.all.length }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let a = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(a); area = a
    }
    override func mouseMoved(with event: NSEvent) { if !aim(event) { super.mouseMoved(with: event) } }
    override func cursorUpdate(with event: NSEvent) { if !aim(event) { super.cursorUpdate(with: event) } }
    override func mouseEntered(with event: NSEvent) { if !aim(event) { super.mouseEntered(with: event) } }
    override func mouseExited(with event: NSEvent) { aim(nil); NSCursor.arrow.set(); super.mouseExited(with: event) }

    /// 누를 수 있는 것 위에 있으면 그것을 도드라지게 하고 손 모양 커서를 쓴다. 커서를 여기서 정했으면 true
    @discardableResult private func aim(_ event: NSEvent?) -> Bool {
        let i = event.flatMap { box(under: $0) }, head = event.flatMap { block(under: $0) }?.head
        if let marks = layoutManager as? MarkLayout, marks.hot != i ?? -1 { marks.hot = i ?? -1; needsDisplay = true }
        if head != lit {
            if let old = lit { for key in [NSAttributedString.Key.underlineStyle, .foregroundColor] { layoutManager?.removeTemporaryAttribute(key, forCharacterRange: old) } }
            if let new = head { layoutManager?.addTemporaryAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: Look.ink], forCharacterRange: new) }
            lit = head
        }
        guard event != nil else { return false }
        if i != nil || head != nil { NSCursor.pointingHand.set(); return true }
        if !isEditable { NSCursor.arrow.set(); return true }
        NSCursor.iBeam.set(); return false
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, !hasMarkedText() { return escape() }         // Esc
        super.keyDown(with: event)
    }
    /// 메뉴 막대가 없는 앱이라 ⌘C 같은 키를 직접 받는다. 글자가 아니라 자판 위치로 보아서 한글 상태에서도 듣는다.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let shift = event.modifierFlags.contains(.shift)
        guard event.modifierFlags.contains(.command), event.modifierFlags.isDisjoint(with: [.option, .control]) else { return super.performKeyEquivalent(with: event) }
        if [0, 6, 7, 9, 36, 76].contains(event.keyCode) { commit() }                // 한글을 조합하던 중이면 먼저 끝낸다
        switch event.keyCode {
        case 0: selectAll(nil)                                                      // ⌘A
        case 6: if shift { undoManager?.redo() } else { undoManager?.undo() }       // ⌘Z, ⇧⌘Z
        case 7: cut(nil)                                                            // ⌘X
        case 8: copy(nil)                                                           // ⌘C
        case 9: paste(nil)                                                          // ⌘V
        case 36, 76: if isEditable { breakUndoCoalescing(); run(rules.toggle(selectedRange())) }        // ⌘Enter
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}
