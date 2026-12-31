import Foundation

/// 편집기에 적용할 변경 하나: `range`를 `text`로 바꾸고 커서를 `select`에 둔다.
public struct Edit: Equatable, Sendable {
    public var range: NSRange, text: String, select: NSRange
    init(_ from: Int, _ to: Int, _ text: String, caret: Int) { range = NSRange(location: from, length: to - from); self.text = text; select = NSRange(location: caret, length: 0) }
}

/// 편집기 글의 한 줄이 어디서 어디까지이고 무슨 줄인지
public struct Para: Equatable, Sendable {
    public var start: Int, body: Int, end: Int      // 줄 처음, 글 처음(표시 글자 다음), 줄 끝(줄바꿈 앞)
    public var kind: Kind, indent: Int
    public var item: Bool { kind != .text }
    public var fold: Bool { kind == .open || kind == .shut }
    public var mark: Int { body - 2 }               // 표시 글자의 자리 (목록 줄에서만)
}

/// 글자를 칠 때의 규칙. 화면과 떼어 놓아서 따로 테스트할 수 있다.
public struct Editing {
    let s: NSString, folds: Folds
    public init(_ s: NSString, _ folds: Folds) { self.s = s; self.folds = folds }
    static func len(_ s: String) -> Int { (s as NSString).length }

    // MARK: 줄 찾기

    public static func para(at i: Int, in s: NSString) -> Para {
        let i = max(0, min(i, s.length))
        let up = s.range(of: "\n", options: .backwards, range: NSRange(location: 0, length: i))
        let down = s.range(of: "\n", options: [], range: NSRange(location: i, length: s.length - i))
        let start = up.location == NSNotFound ? 0 : up.location + 1, end = down.location == NSNotFound ? s.length : down.location
        var p = start
        while p < end, p - start < Row.deep, s.character(at: p) == 9 { p += 1 }
        if p + 1 < end, let kind = Kind(unit: s.character(at: p)), s.character(at: p + 1) == 9 {
            return Para(start: start, body: p + 2, end: end, kind: kind, indent: p - start)
        }
        return Para(start: start, body: start, end: end, kind: .text, indent: 0)
    }
    private func para(_ i: Int) -> Para { Editing.para(at: i, in: s) }
    private func text(_ a: Int, _ b: Int) -> String { s.substring(with: NSRange(location: a, length: b - a)) }
    private func above(_ p: Para) -> Para? { p.start > 0 ? para(p.start - 1) : nil }
    private func below(_ p: Para) -> Para? { p.end < s.length ? para(p.end + 1) : nil }

    /// `range`에 걸친 줄들
    private func paras(_ range: NSRange) -> [Para] {
        let end = range.location + range.length
        var out = [para(range.location)]
        while let l = out.last, l.end + 1 <= end, l.end < s.length { out.append(para(l.end + 1)) }
        if out.count > 1, let l = out.last, end == l.start { out.removeLast() }         // 다음 줄 맨 앞에서 끝난 선택
        return out
    }
    /// 이 줄을 품은 줄. 사이에 그냥 글이 있으면 끊긴 것으로 본다.
    private func parent(_ p: Para) -> Para? {
        var q = p.indent > 0 ? above(p) : nil
        while let x = q, x.item { if x.indent < p.indent { return x }; q = above(x) }
        return nil
    }
    /// 토글 바로 안에 든 줄인지
    private func inside(_ p: Para) -> Bool { parent(p)?.fold == true }
    /// 이 줄에 딸린 줄(더 들여쓴 줄)들
    private func family(_ p: Para) -> [Para] {
        var out: [Para] = [], q = below(p)
        while let x = q, x.item, x.indent > p.indent { out.append(x); q = below(x) }
        return out
    }
    /// 접은 토글 안에 보관된 줄들. 들여쓰기는 토글에서 센 깊이다.
    private func kept(_ p: Para) -> [Row] { p.kind == .shut ? folds[s.character(at: p.mark)] : [] }
    /// 접은 토글 안에 든 줄을 편집기 글로. 줄이 있으면 앞에 줄바꿈이 붙는다.
    private func inner(_ p: Para) -> String { let r = kept(p); return r.isEmpty ? "" : "\n" + Script.write(r.map { $0.moved(p.indent) }, folds) }

    // MARK: 커서와 선택

    /// 글 처음부터 다음 줄 앞까지 골랐으면, 표시까지 줄을 통째로 고른 것으로 본다
    private func lines(_ sel: NSRange) -> NSRange {
        let p = para(sel.location), end = sel.location + sel.length
        return p.item && sel.location == p.body && end > p.end && para(end).start == end ? NSRange(location: p.start, length: end - p.start) : sel
    }
    /// 지우거나 바꿀 때, 윗줄에서 시작한 선택이 아랫줄의 표시 글자를 반쯤 남기지 않게 넓힌다
    private func cover(_ sel: NSRange) -> NSRange {
        let r = lines(sel), end = r.location + r.length, q = para(end)
        guard r.length > 0, q.item, end < q.body, r.location < q.start, r.location != para(r.location).start else { return r }
        return NSRange(location: r.location, length: q.body - r.location)
    }

    /// 고른 곳에 글자를 쳐 넣거나 붙여 넣을 때 실제로 바꿀 범위.
    /// 줄을 통째로 골랐어도 아랫줄이 딸려 올라오지 않게 줄바꿈은 남기고, 한 줄만 골랐으면 그 줄의 표시도 남긴다.
    public func over(_ sel: NSRange) -> NSRange {
        let r = lines(sel), p = para(r.location), end = r.location + r.length
        guard r.length > 0, r.location <= p.body else { return cover(r) }
        let to = end > p.end && para(end).start == end ? end - 1 : end
        return p.item && r.location < p.body && to == p.end ? NSRange(location: p.body, length: to - p.body) : cover(NSRange(location: r.location, length: to - r.location))
    }
    /// `r`에 글자를 쳐 넣으면 접은 토글의 표시만 없어지고 안에 든 줄이 사라질 때, 먼저 할 일(지우고 펼치기). 그럴 일이 없으면 nil.
    public func clear(_ r: NSRange) -> Edit? {
        let q = para(r.location + r.length)
        return r.length > 0 && r.location <= q.mark && !kept(q).isEmpty && !whole(r) ? backspace(r) : nil
    }

    /// 커서가 숨은 표시 글자 안에 서지 않게 한다
    public static func settle(_ s: NSString, _ new: NSRange, from old: NSRange) -> NSRange {
        let p = para(at: new.location, in: s)
        if new.length == 0 { return p.item && new.location < p.body ? NSRange(location: p.body, length: 0) : new }
        var a = new.location, b = a + new.length
        if p.item, a < p.body {
            if a > p.start { a = old.location == p.body && new.location < old.location && p.start > 0 ? p.start - 1 : p.body }
            else if b <= p.end { a = p.body }                           // 한 줄 안에서 고른 것이면 표시는 남긴다
        }
        let q = para(at: b, in: s)
        if q.item, b > q.start, b < q.body { b = q.body }
        return NSRange(location: min(a, b), length: max(0, b - a))
    }

    // MARK: 바꾸기

    /// `r`을 `t`로 바꾸고 커서를 그 뒤에 둔다. 접은 토글의 표시는 지워지는데 제목이 남으면, 안에 든 줄을 그 아래에 펼쳐서 잃지 않게 한다.
    /// `r`이 제목 끝까지 고른 것이면 토글을 통째로 고른 것으로 보고 안에 든 줄도 함께 지운다.
    private func put(_ r: NSRange, _ t: String, whole: Bool = false) -> Edit {
        let a = r.location, b = a + r.length, q = para(b), caret = a + Editing.len(t)
        guard q.kind == .shut, a <= q.mark, b > q.mark, !whole else { return Edit(a, b, t, caret: caret) }
        return Edit(a, q.end, t + text(b, q.end) + inner(q), caret: caret)
    }
    private func whole(_ sel: NSRange) -> Bool { let b = sel.location + sel.length, q = para(b); return b == q.end && b > q.body }

    /// 줄의 표시와 깊이를 바꾼다. 접은 토글을 다른 것으로 바꾸면 안에 든 줄이 아래에 펼쳐진다.
    private func turn(_ p: Para, _ kind: Kind, _ indent: Int) -> Edit {
        let t = lead(p, kind, indent), caret = p.start + Editing.len(t)
        return p.kind == .shut && kind != .shut ? Edit(p.start, p.end, t + text(p.body, p.end) + inner(p), caret: caret) : Edit(p.start, p.body, t, caret: caret)
    }
    private func lead(_ p: Para, _ kind: Kind, _ indent: Int) -> String {
        kind == .shut && p.kind == .shut ? Script.lead(s.character(at: p.mark), indent) : Script.prefix(kind, indent)
    }
    /// 이어진 줄들을 `lines`로 바꾼다. `move`는 첫 줄의 표시가 늘어난 길이, `picked`는 바꾼 뒤에도 골라 둘 줄 수
    private func swap(_ ps: [Para], _ lines: [String], _ sel: NSRange, move: Int, picked: Int) -> Edit? {
        let a = ps[0].start, b = ps[ps.count - 1].end, t = lines.joined(separator: "\n")
        guard text(a, b) != t else { return nil }
        var e = Edit(a, b, t, caret: max(a, sel.location + move))
        if sel.length > 0 { e.select = NSRange(location: a, length: Editing.len(lines.prefix(picked).joined(separator: "\n"))) }
        return e
    }

    // MARK: 키

    public func enter(_ sel: NSRange) -> Edit {
        let r = cover(sel), p = para(r.location)
        guard p.item, r.location >= p.body else { return put(r, "\n", whole: whole(sel)) }
        if r.length == 0, p.body == p.end {                                                     // 빈 줄: 한 단계 나오거나 그냥 글로
            let next = below(p), stays: Bool
            switch p.kind {
            case .note: stays = next.map { $0.item && $0.indent >= p.indent } ?? false          // 토글 가운데면 한 줄을 더 띄운다
            case .open: stays = !family(p).isEmpty
            case .shut: stays = !kept(p).isEmpty
            default: stays = false
            }
            if !stays { return p.kind != .note && inside(p) ? turn(p, .note, p.indent) : p.indent > 0 ? turn(p, p.kind, p.indent - 1) : turn(p, .text, 0) }
        }
        if r.length == 0, r.location == p.body, p.body < p.end {                                // 글 맨 앞: 위에 빈 줄
            let t = Script.prefix(p.kind == .dot ? .dot : p.fold || p.kind == .note ? .note : .todo, p.indent) + "\n"
            return Edit(p.start, p.start, t, caret: r.location + Editing.len(t))
        }
        let t: String
        switch p.kind {
        case .open: t = Script.prefix(.note, min(Row.deep, p.indent + 1))                       // 펼친 토글: 안에 적는다
        case .shut: t = Script.prefix(.open, p.indent)                                          // 접은 토글: 아래에 새 토글
        case .dot, .note: t = Script.prefix(p.kind, p.indent)
        default: t = Script.prefix(.todo, p.indent)
        }
        return put(r, "\n" + t, whole: whole(sel))
    }

    /// nil이면 편집기의 원래 동작에 맡긴다
    public func backspace(_ sel: NSRange) -> Edit? {
        if sel.length > 0 { return put(cover(sel), "", whole: whole(sel)) }
        let p = para(sel.location)
        guard p.item, sel.location <= p.body else { return nil }
        if p.kind == .note {                                                                    // 토글 가운데면 윗줄에 붙이고, 마지막 줄이면 한 단계 나온다
            if p.start > 0, let n = below(p), n.item, n.indent >= p.indent { return Edit(p.start - 1, p.body, "", caret: p.start - 1) }
            return turn(p, .note, p.indent - 1)
        }
        if inside(p) { return turn(p, .note, p.indent) }                                        // 토글 안에서는 표시만 떼고 토글 안에 남는다
        if p.fold, p.indent > 0 { return shift(NSRange(location: p.body, length: 0), by: -1) }
        return p.indent > 0 ? turn(p, p.kind, p.indent - 1) : turn(p, .text, 0)
    }
    /// ⌘⌫. 목록 줄에서는 글만 지우고 표시는 남긴다. 글이 없으면 ⌫와 같다.
    public func wipe(_ sel: NSRange) -> Edit? {
        let p = para(sel.location)
        guard sel.length == 0, p.item else { return nil }
        return sel.location > p.body ? Edit(p.body, sel.location, "", caret: p.body) : backspace(sel)
    }
    public func forwardDelete(_ sel: NSRange) -> Edit? {
        if sel.length > 0 { return backspace(sel) }
        let p = para(sel.location)
        guard p.end == sel.location, let n = below(p), n.item else { return nil }
        if !p.item, p.start == p.end { return Edit(p.start, n.start, "", caret: p.start + n.body - n.start) }          // 빈 줄에서는 그 줄만 지운다
        return put(NSRange(location: sel.location, length: n.body - sel.location), "")
    }

    /// Tab과 Shift+Tab. 바로 윗줄보다 한 단계까지만 들어간다. 토글을 옮기면 안에 든 줄도 같은 만큼 옮겨진다.
    /// 토글 아래의 그냥 글에서 Tab을 누르면 그 토글 안으로 들어간다.
    public func shift(_ sel: NSRange, by step: Int) -> Edit? {
        var ps = paras(sel)
        let picked = ps.count
        var chain: [(indent: Int, fold: Bool)] = [], q = above(ps[0])                           // 바로 윗줄과, 그 줄을 품은 줄들
        while let x = q, x.item { chain.insert((x.indent, x.fold), at: 0); q = parent(x) }
        guard ps.contains(where: \.item) || (step > 0 && chain.contains { $0.fold }) else { return step > 0 && sel.length == 0 ? Edit(sel.location, sel.location, "\t", caret: sel.location + 1) : nil }

        var top: Int? = nil                                                                     // 고른 토글 가운데 가장 바깥 것의 깊이
        for p in ps { if let t = top, !p.item || p.indent <= t { top = nil }; if top == nil, p.fold { top = p.indent } }
        while let t = top, let n = below(ps[ps.count - 1]), n.item, n.indent > t { ps.append(n) }

        var lines: [String] = [], move = 0, root: (indent: Int, by: Int)? = nil
        for p in ps {
            var kind = p.kind, n = p.indent
            if let r = root, p.item, p.indent > r.indent { n += r.by }
            else {
                if p.item { n = max(step > 0 ? p.indent : 0, min(p.indent + step, (chain.last?.indent ?? -1) + 1, limit(p))) }
                else if step > 0, let t = chain.last(where: \.fold) { kind = .note; n = min(Row.deep, t.indent + 1) }
                root = p.fold ? (p.indent, n - p.indent) : nil
            }
            let t = lead(p, kind, n)
            if lines.isEmpty { move = Editing.len(t) - (p.body - p.start) }
            lines.append(t + text(p.body, p.end))
            if t.isEmpty { chain = [] } else { chain.removeAll { $0.indent >= n }; chain.append((n, p.fold)) }
        }
        return swap(ps, lines, sel, move: move, picked: picked)
    }
    /// 들어갈 수 있는 가장 깊은 곳. 토글은 안에 든 줄까지 함께 들어갈 수 있어야 한다.
    private func limit(_ p: Para) -> Int {
        guard p.fold else { return Row.deep }
        func depth(_ x: Para) -> Int { x.indent + (kept(x).map(\.indent).max() ?? (x.fold ? 1 : 0)) }
        return Row.deep - ((family(p) + [p]).map(depth).max()! - p.indent)
    }

    /// ⌘Enter. 체크하거나 푼다. 토글이면 접거나 편다. 일반 글이나 불릿은 그대로 둔다.
    public func toggle(_ sel: NSRange) -> Edit? {
        let ps = paras(sel), check = ps.contains { $0.kind == .todo }
        if ps.count == 1, ps[0].fold { return flip(ps[0], sel) }
        let leads = ps.map { p in lead(p, p.kind == .todo || p.kind == .done ? (check ? .done : .todo) : p.kind, p.indent) }
        return swap(ps, zip(ps, leads).map { $1 + text($0.body, $0.end) }, sel, move: Editing.len(leads[0]) - (ps[0].body - ps[0].start), picked: ps.count)
    }
    /// 체크박스나 토글의 세모를 눌렀을 때. `i`는 그 줄 안의 아무 자리나 된다.
    public func click(line i: Int, caret: NSRange) -> Edit? {
        let p = para(i)
        if p.fold { return flip(p, caret) }
        guard p.kind == .todo || p.kind == .done else { return nil }
        var e = Edit(p.start, p.body, lead(p, p.kind == .todo ? .done : .todo, p.indent), caret: 0)
        e.select = caret
        return e
    }
    /// 아이폰의 자판 위 단추. 고른 줄을 체크박스, 불릿, 토글로 바꾸고, 이미 모두 그 종류면 그냥 글로 되돌린다.
    /// 깊이는 그대로 둔다. 그래서 토글 안에 든 줄은 그냥 글이 되어도 토글 안에 남는다.
    public func mark(_ sel: NSRange, as kind: Kind) -> Edit? {
        func same(_ p: Para) -> Bool { p.kind == kind || (kind == .todo && p.kind == .done) || (kind == .open && p.kind == .shut) }
        let ps = paras(sel), some = ps.contains { $0.body < $0.end }                            // 여러 줄을 골랐으면 사이의 빈 줄은 그대로 둔다
        let mine = ps.filter { $0.body < $0.end || !some }, off = mine.allSatisfy(same)
        var lines: [String] = [], grown = 0
        for p in ps {
            var to = off ? (p.indent > 0 ? .note : .text) : same(p) ? p.kind : kind
            if !mine.contains(p) || (to == .open && p.indent == Row.deep) { to = p.kind }       // 가장 깊은 줄은 토글이 될 수 없다. 안에 줄을 넣을 자리가 없다
            let t = lead(p, to, p.indent)
            if lines.isEmpty { grown = Editing.len(t) - (p.body - p.start) }
            lines.append(t + text(p.body, p.end) + (p.kind == .shut && to != .shut ? inner(p) : ""))
        }
        return swap(ps, lines, sel, move: grown, picked: ps.count)
    }
    /// 토글을 접거나 편다. 접히는 줄에 커서가 있으면 제목 끝으로 옮긴다.
    private func flip(_ p: Para, _ sel: NSRange) -> Edit? {
        let title = text(p.body - 1, p.end), t: String
        var to = p.end
        if p.kind == .open {
            if let l = family(p).last { to = l.end }
            let rows = to > p.end ? Script.read(text(p.end + 1, to), folds) : []
            guard let m = folds.keep(rows.map { $0.moved(-p.indent) }) else { return nil }
            t = String(utf16CodeUnits: [m], count: 1) + title
        } else { t = String(utf16CodeUnits: [Kind.open.mark!], count: 1) + title + inner(p) }
        let grown = Editing.len(t) - (to - p.mark)
        func moved(_ i: Int) -> Int { i <= p.end ? i : i <= to ? p.end : i + grown }
        var e = Edit(p.mark, to, t, caret: moved(sel.location))
        e.select.length = moved(sel.location + sel.length) - e.select.location
        return e
    }

    /// 줄 맨 앞에서 '- '를 치면 불릿, '[]'를 치면 체크박스, '[x]'를 치면 체크된 체크박스, '> '를 치면 토글
    public func autoformat(caret: Int) -> Edit? {
        let p = para(caret)
        guard caret > p.body, caret - p.body < 12, p.kind != .shut else { return nil }
        let kind: Kind
        switch text(p.body, caret).drop(while: { $0 == " " }) {
        case "[]", "[ ]": kind = .todo
        case "[x]", "[X]": kind = .done
        case "- ", "* ": kind = .dot
        case "> ": guard p.indent < Row.deep else { return nil }; kind = .open
        default: return nil
        }
        let t = Script.prefix(kind, p.indent)
        return Edit(p.start, caret, t, caret: p.start + Editing.len(t))
    }

    /// 고친 뒤에 어긋난 곳을 바로잡는다. 제자리를 벗어난 표시 글자는 지우고, 접은 토글 바로 아래에 딸린 줄이 보이면 그 토글을 편다.
    public func sweep(_ sel: NSRange) -> Edit? {
        var i = 0
        while i < s.length {
            let r = s.rangeOfCharacter(from: Script.marks, options: [], range: NSRange(location: i, length: s.length - i))
            guard r.location != NSNotFound else { return nil }
            let p = para(r.location), at = r.location
            if p.item, at == p.mark {
                if p.kind == .shut, !family(p).isEmpty { return flip(p, sel) }
                if p.kind != .note || p.indent > 0 { i = at + 1; continue }
            }
            // 제자리를 벗어난 표시. 안에 보관된 줄이 있었으면 그 줄 아래에 펼쳐 놓는다
            let rows = folds[s.character(at: at)], gap = at + 1 < p.end && s.character(at: at + 1) == 9 ? 2 : 1
            let t = text(at + gap, p.end) + (rows.isEmpty ? "" : "\n" + Script.write(rows.map { $0.moved(p.indent) }, folds)), grown = Editing.len(t) - (p.end - at)
            func moved(_ i: Int) -> Int { i <= at ? i : i <= p.end ? max(at, i - gap) : i + grown }
            var e = Edit(at, p.end, t, caret: moved(sel.location))
            e.select.length = moved(sel.location + sel.length) - e.select.location
            return e
        }
        return nil
    }

    // MARK: 복사와 붙여넣기

    /// 한 줄의 일부면 글만, 줄이 통째로 들어가면 다른 앱에 붙일 마크다운과 이 앱 안에서 그대로 되살릴 줄들
    public func copy(_ sel: NSRange) -> (text: String, rows: [Row]?) {
        let sel = lines(sel), ps = paras(sel), a = sel.location, b = a + sel.length
        if ps.count == 1, a > ps[0].body || b < ps[0].end { return (s.substring(with: sel).components(separatedBy: Script.marks).joined(), nil) }
        var rows: [Row] = []
        for p in ps {
            let from = max(p.body, min(a, p.end)), to = max(from, min(b, p.end)), all = p.kind == .shut && a <= p.mark && b >= p.end
            rows.append(Row(text(from, to), p.kind == .shut && !all ? .open : p.kind, p.indent))
            if all { rows += kept(p).map { $0.moved(p.indent) } }
        }
        let base = rows.map(\.indent).min() ?? 0
        rows = rows.map { $0.moved(-base) }
        return (rows.map(Markdown.write).joined(separator: "\n"), rows)
    }

    /// `clip`은 이 앱에서 복사한 줄들이거나 `Markdown.read`로 읽은 글
    public func paste(_ sel: NSRange, _ clip: [Row]) -> Edit? {
        guard !clip.isEmpty else { return nil }
        let r = over(sel), a = r.location, b = a + r.length, p = para(a), rest = text(b, max(b, p.end))
        if b > p.end, let cut = backspace(r) { return then(cut) { $0.paste($1, clip) } }            // 여러 줄을 골랐으면 먼저 지우고 붙인다
        if clip.count == 1, !clip[0].item { return Edit(a, b, clip[0].text, caret: a + Editing.len(clip[0].text)) }

        if p.fold {                                                                                 // 토글 제목: 첫 줄은 제목에 붙이고 나머지는 안에 넣는다
            let level = min(Row.deep, p.indent + 1), first = clip[0].item ? "" : clip[0].text
            let rows = clip.dropFirst(clip[0].item ? 0 : 1).map { $0.item ? $0.moved(level) : Row($0.text, .note, level) }
            let t = Script.prefix(.open, p.indent) + text(p.body, a) + first + "\n" + Script.write(rows, folds), glue = rows.last!.kind == .note
            return Edit(p.start, p.end, t + (rest.isEmpty || glue ? rest : "\n" + Script.prefix(.note, level) + rest) + inner(p), caret: p.start + Editing.len(t))
        }
        var rows = clip.map { $0.item ? $0.moved(p.indent) : Row($0.text, .note, p.indent) }        // 토글 안에 붙이면 토글 안에 남는다
        if p.item, p.kind != .note, !clip.contains(where: \.item) {                                 // 목록 줄에 여러 줄을 붙이면 줄마다 같은 항목이 된다
            rows = clip.filter { !$0.blank }.map { Row($0.text.trimmingCharacters(in: .whitespaces), p.kind == .dot ? .dot : .todo, p.indent) }
            if rows.isEmpty { return Edit(a, b, "", caret: a) }
        } else if !clip[0].item {
            let t = rows[0].text + "\n" + Script.write(Array(rows.dropFirst()), folds)
            return Edit(a, b, t, caret: a + Editing.len(t))
        }
        let from = a > p.body ? a : p.start, t = (a > p.body ? "\n" : "") + Script.write(rows, folds)
        return Edit(from, b, t + (rest.isEmpty ? "" : "\n" + lead(p, p.kind, p.indent)), caret: from + Editing.len(t))
    }
    /// 변경 하나를 적용한 글에 다음 변경을 이어서, 한 번에 적용하고 한 번에 되돌릴 수 있는 변경으로 묶는다
    private func then(_ first: Edit, _ next: (Editing, NSRange) -> Edit?) -> Edit {
        let mid = Editing(s.replacingCharacters(in: first.range, with: first.text) as NSString, folds)
        guard let e = next(mid, first.select) else { return first }
        var both = Editing.patch(s, to: mid.s.replacingCharacters(in: e.range, with: e.text), caret: first.select) ?? Edit(0, 0, "", caret: 0)
        both.select = e.select
        return both
    }

    /// 다른 맥에서 온 글로 바꿀 때, 달라진 가운데 부분만 바꾸고 커서를 제자리에 둔다
    public static func patch(_ s: NSString, to new: String, caret: NSRange) -> Edit? {
        let n = new as NSString
        var a = 0, b = 0
        while a < min(s.length, n.length), s.character(at: a) == n.character(at: a) { a += 1 }
        while b < min(s.length, n.length) - a, s.character(at: s.length - 1 - b) == n.character(at: n.length - 1 - b) { b += 1 }
        if a == s.length && a == n.length { return nil }
        if a > 0, a < s.length || a < n.length, UTF16.isLeadSurrogate(s.character(at: a - 1)) { a -= 1 }         // 이모지를 반으로 자르지 않는다
        if b > 0, UTF16.isTrailSurrogate(s.character(at: s.length - b)) { b -= 1 }
        let from = a, to = s.length - b, size = n.length - b - a
        func moved(_ i: Int) -> Int {
            if i <= from { return i }
            if i <= to, let x = follow(i, s, n) { return x }
            return i >= to ? i + size - (to - from) : from + min(i - from, size)
        }
        var e = Edit(from, to, n.substring(with: NSRange(location: a, length: size)), caret: 0)
        let x = moved(caret.location), y = moved(caret.location + caret.length)
        e.select = NSRange(location: x, length: max(0, y - x))
        return e
    }
    /// 바뀐 부분에 있던 자리가 새 글에서 어디인지. 같은 글이 적힌 줄을 찾아 그 줄의 같은 칸으로 본다. 그 줄이 없어졌으면 nil
    private static func follow(_ i: Int, _ s: NSString, _ n: NSString) -> Int? {
        func lines(_ s: NSString) -> [(p: Para, text: String)] {
            var out: [(Para, String)] = [], at = 0
            while at <= s.length { let p = para(at: at, in: s); out.append((p, s.substring(with: NSRange(location: p.body, length: p.end - p.body)))); at = p.end + 1 }
            return out
        }
        let old = lines(s), new = lines(n), d = new.map(\.text).difference(from: old.map(\.text))
        guard var k = old.lastIndex(where: { $0.p.start <= i }) else { return nil }
        let column = max(0, i - old[k].p.body), was = k
        for case .remove(let o, _, _) in d.removals { if o == was { return nil }; if o < was { k -= 1 } }
        for case .insert(let o, _, _) in d.insertions where o <= k { k += 1 }
        return new[k].p.body + column
    }
}

/// 다른 앱과 주고받는 글. 마크다운에는 토글이 없어서 토글은 안쪽을 들여쓴 불릿으로 내보낸다.
public enum Markdown {
    public static func write(_ r: Row) -> String {
        let mark: String
        switch r.kind { case .text, .note: mark = ""; case .todo, .moved: mark = "- [ ] "; case .done: mark = "- [x] "; case .dot, .open, .shut: mark = "- " }
        return String(repeating: "  ", count: r.indent) + mark + r.text
    }
    /// 하루치를 사람이 읽는 파일로. 적은 그대로 남기되, 마크다운에 없는 토글은 세모(`▾` 펼침, `▸` 접힘)를, 옮긴 일은 화살표를 붙인 불릿으로 적는다.
    /// 줄 끝의 빈칸 두 개와 목록 뒤의 빈 줄은, 마크다운을 보여 주는 앱에서 윗줄에 붙어 버리지 않게 하려고 넣는다.
    public static func file(_ rows: [Row]) -> String {
        let marks: [Kind: String] = [.todo: "- [ ] ", .done: "- [x] ", .moved: "- → ", .dot: "- ", .open: "- ▾ ", .shut: "- ▸ "]
        var rows = rows, holders: [Int] = []                                // 지금 줄을 품은 목록 줄들의 들여쓰기
        while let l = rows.last, l.kind == .text, l.blank { rows.removeLast() }
        let lines = rows.map { r -> (text: String, depth: Int, list: Bool) in
            holders = r.item ? holders.filter { $0 < r.indent } : []
            let depth = holders.count, mark = marks[r.kind]
            if mark != nil { holders.append(r.indent) }
            return (mark == nil && r.blank ? "" : String(repeating: "    ", count: depth) + (mark ?? "") + r.text, depth, mark != nil)
        }
        return lines.indices.map { i in
            let l = lines[i]
            guard i + 1 < lines.count, case let n = lines[i + 1], !n.list, !n.text.isEmpty, !l.text.isEmpty else { return l.text + "\n" }
            return l.text + (n.depth == l.depth + (l.list ? 1 : 0) ? "  \n" : "\n\n")
        }.joined()
    }
    private static let box = try! NSRegularExpression(pattern: #"^(\s*)(?:[-*+•]\s+)?\[([ xX]?)\]\s*(.*)$"#)
    private static let dot = try! NSRegularExpression(pattern: #"^(\s*)[-*+•]\s+(.*)$"#)

    /// '- [ ]', '[]', '- '로 시작하는 줄을 알아본다. 들여쓰기는 앞의 빈칸 너비를 비교해서 정한다.
    /// '> '는 메일이나 문서의 인용 표시로 더 많이 쓰이므로 토글로 바꾸지 않는다.
    public static func read(_ clip: String) -> [Row] {
        var lines = Script.tidy(clip).components(separatedBy: "\n"), widths: [Int] = []
        while lines.count > 1, lines.last!.isEmpty { lines.removeLast() }
        return lines.map { line in
            let s = line as NSString, all = NSRange(location: 0, length: s.length)
            func row(_ space: NSRange, _ text: NSRange, _ kind: Kind) -> Row {
                let w = s.substring(with: space).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
                while let l = widths.last, l > w { widths.removeLast() }
                if widths.last != w { widths.append(w) }
                return Row(s.substring(with: text).trimmingCharacters(in: .whitespaces), kind, widths.count - 1)
            }
            if let m = box.firstMatch(in: line, range: all) { return row(m.range(at: 1), m.range(at: 3), s.substring(with: m.range(at: 2)).lowercased() == "x" ? .done : .todo) }
            if let m = dot.firstMatch(in: line, range: all) { return row(m.range(at: 1), m.range(at: 2), .dot) }
            return Row(line)
        }
    }
}
