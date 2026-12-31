import Foundation

public enum Kind: String, Codable, Sendable {
    case text, todo, done, moved, dot       // 그냥 글, 체크박스, 체크한 것, 다른 날로 옮긴 것, 불릿
    case open, shut, note                   // 펼친 토글, 접은 토글, 토글 안에 적은 글

    /// 편집기 안에서 줄 맨 앞에 숨겨 두는 글자. 키보드로는 칠 수 없는 글자라서 사용자가 쓴 글과 섞이지 않는다.
    /// 접은 토글은 안에 든 줄이 있으면 `Folds`가 정해 주는 다른 글자를 쓴다.
    var mark: unichar? {
        switch self { case .text: return nil; case .todo: return 0xE001; case .done: return 0xE002; case .moved: return 0xE003; case .dot: return 0xE004; case .open: return 0xE005; case .shut: return Folds.none; case .note: return 0xE007 }
    }
    init?(unit: unichar) {
        switch unit {
        case 0xE001: self = .todo; case 0xE002: self = .done; case 0xE003: self = .moved; case 0xE004: self = .dot; case 0xE005: self = .open; case 0xE007: self = .note
        case Folds.none, Folds.first...Folds.last: self = .shut
        default: return nil
        }
    }
}

/// 메모 한 줄. 토글 안에 든 줄은 토글보다 더 들여쓴 줄로 바로 아래에 이어진다.
public struct Row: Hashable, Codable, Sendable {
    public static let deep = 4              // 들여쓰기는 네 단계까지
    public var text: String, kind: Kind, indent: Int
    public init(_ text: String = "", _ kind: Kind = .text, _ indent: Int = 0) {
        let n = kind == .text ? 0 : max(0, min(Row.deep, indent))
        self.text = text; self.kind = kind == .note && n == 0 ? .text : kind; self.indent = n
    }
    public var blank: Bool { text.allSatisfy { $0.isWhitespace } }
    var item: Bool { kind != .text }
    func moved(_ by: Int) -> Row { Row(text, kind, indent + by) }
}

/// 접은 토글 안에 든 줄을 보관하는 곳.
///
/// 편집기 글에는 접힌 줄이 아예 없고, 토글 줄의 표시 글자가 여기 보관한 내용을 가리킨다. 그래서 커서, 선택, 지우기가 접힌 줄을 건드릴 일이 없다.
/// 보관한 내용은 고치지 않고 늘 새로 보관한다. 그래서 되돌리기(⌘Z)로 옛 표시 글자가 돌아오면 그때의 내용이 그대로 나온다.
public final class Folds {
    static let none: unichar = 0xE006, first: unichar = 0xE100, last: unichar = 0xEFFF
    private var rows: [unichar: [Row]] = [:], marks: [[Row]: unichar] = [:]
    public init() {}
    /// 들여쓰기는 토글에서 센 깊이라서 1부터 시작한다
    subscript(mark: unichar) -> [Row] { rows[mark] ?? [] }
    /// 보관하고, 그 내용을 가리키는 표시 글자를 돌려준다. 같은 내용이면 같은 글자다. 더 보관할 자리가 없으면 nil.
    func keep(_ r: [Row]) -> unichar? {
        if r.isEmpty { return Folds.none }
        if let m = marks[r] { return m }
        let m = Int(Folds.first) + rows.count
        guard m <= Int(Folds.last) else { return nil }
        rows[unichar(m)] = r; marks[r] = unichar(m)
        return unichar(m)
    }
}

/// [Row]와 편집기 글 사이의 변환. 목록 줄은 "탭 × 들여쓰기 + 표시 글자 + 탭 + 글"로 적는다.
public enum Script {
    public static let marks: CharacterSet = {
        var s = CharacterSet(charactersIn: "\u{E001}"..."\u{E007}")
        s.insert(charactersIn: Unicode.Scalar(Folds.first)!...Unicode.Scalar(Folds.last)!)
        return s
    }()

    static func lead(_ mark: unichar, _ indent: Int) -> String { String(repeating: "\t", count: indent) + String(utf16CodeUnits: [mark], count: 1) + "\t" }
    public static func prefix(_ kind: Kind, _ indent: Int) -> String {
        guard let m = kind.mark, kind != .note || indent > 0 else { return "" }
        return lead(m, indent)
    }
    public static func write(_ rows: [Row], _ folds: Folds) -> String {
        var out: [String] = [], i = 0
        while i < rows.count {
            let r = rows[i]; i += 1
            guard r.kind == .shut else { out.append(prefix(r.kind, r.indent) + r.text); continue }
            let inner = Array(rows[i...].prefix { $0.item && $0.indent > r.indent })
            if let m = folds.keep(inner.map { $0.moved(-r.indent) }) { out.append(lead(m, r.indent) + r.text); i += inner.count }
            else { out.append(prefix(.open, r.indent) + r.text) }           // 보관할 자리가 없으면 펼쳐 둔다
        }
        return out.joined(separator: "\n")
    }

    public static func read(_ s: String, _ folds: Folds) -> [Row] {
        let ns = s as NSString
        var rows: [Row] = [], i = 0
        repeat {
            let p = Editing.para(at: i, in: ns)
            let text = ns.substring(with: NSRange(location: p.body, length: p.end - p.body))
            rows.append(Row(text.components(separatedBy: marks).joined(), p.kind, p.indent))
            if p.kind == .shut { rows += folds[ns.character(at: p.mark)].map { $0.moved(p.indent) } }
            i = p.end + 1
        } while i <= ns.length
        return rows
    }

    /// 접은 토글 안에 든 줄을 뺀 나머지
    public static func shown(_ rows: [Row]) -> [Row] {
        var fold: Int? = nil
        return rows.filter { r in
            if let f = fold, r.item, r.indent > f { return false }
            fold = r.kind == .shut ? r.indent : nil
            return true
        }
    }

    /// 밖에서 들어온 글을 정리한다. 줄바꿈은 하나로 맞추고 보이지 않는 글자는 뺀다.
    public static func tidy(_ s: String) -> String {
        var t = s
        for b in ["\r\n", "\r", "\u{2028}", "\u{2029}", "\u{85}", "\u{0B}", "\u{0C}"] { t = t.replacingOccurrences(of: b, with: "\n") }
        t = t.replacingOccurrences(of: "\u{A0}", with: " ")
        for z in ["\u{200B}", "\u{FEFF}", "\u{FFFC}"] { t = t.replacingOccurrences(of: z, with: "") }
        return t.components(separatedBy: marks).joined()
    }
}
