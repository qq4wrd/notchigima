import Foundation

/// 키 하나와 함께 누르는 키들. 글자가 아니라 자판 위치로 기억해서 한글 상태에서도 듣는다. 숫자 키패드의 키는 같은 숫자로 본다.
public struct Keys: Hashable, Sendable {
    public struct Mods: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Mods(rawValue: 1), option = Mods(rawValue: 2), shift = Mods(rawValue: 4), command = Mods(rawValue: 8)
        public var text: String { [(Mods.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { contains($0.0) }.map(\.1).joined() }
    }
    public let code: Int, mods: Mods
    public init(_ code: Int, _ mods: Mods) { self.code = Keys.pad[code] ?? code; self.mods = mods }

    private static let pad = [82: 29, 83: 18, 84: 19, 85: 20, 86: 21, 87: 23, 88: 22, 89: 26, 91: 28, 92: 25, 76: 36, 65: 47, 78: 27]
    /// 이 키가 있는 자리 모두. 숫자와 Enter는 키패드에도 있다.
    public var places: [Int] { [code] + Keys.pad.filter { $0.value == code }.keys.sorted() }

    /// F1부터 F20까지. 혼자 눌러도 글자가 쳐지지 않는다.
    public static let functions = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
    /// 옮겨 다니는 키: 화살표, Home, End, Page Up, Page Down
    public static let arrows: Set = [123, 124, 125, 126, 115, 119, 116, 121]
    /// 글을 적고 고칠 때 쓰는 키: 지우기, 탭, Esc, 옮겨 다니는 키
    static let writing = arrows.union([51, 117, 48, 53])
    /// 메모 안에서 이미 다른 일을 하는 키: ⌘A, ⌘Z, ⇧⌘Z, ⌘X, ⌘C, ⌘V, ⌘W
    static let editing: Set = [Keys(0, .command), Keys(6, .command), Keys(6, [.command, .shift]), Keys(7, .command), Keys(8, .command), Keys(9, .command), Keys(13, .command)]

    /// "⌥⇧T"처럼. `letter`는 글자가 있는 키의 이름을 지금 자판에 맞게 알려 준다.
    public func text(_ letter: (Int) -> String? = { _ in nil }) -> String { mods.text + (Keys.names[code] ?? letter(code) ?? Keys.letters[code] ?? "키 \(code)") }

    private static let names: [Int: String] = [36: "Enter", 49: "Space", 48: "Tab", 51: "⌫", 117: "⌦", 53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down"]
        .merging(functions.enumerated().map { ($0.element, "F\($0.offset + 1)") }) { a, _ in a }
    /// 자판을 알 수 없을 때 쓰는, 미국 자판의 글자
    private static let letters: [Int: String] = Dictionary(uniqueKeysWithValues: zip(
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 50],
        "ASDFHGZXCVBQWERYT123465=97-80]OU[IPLJ'K;\\,/NM.`".map(String.init)))
}

/// 단축키로 하는 일. 이름은 설정에 저장되므로 바꾸지 않는다.
public enum Act: String, CaseIterable, Sendable {
    case open, shrink                                   // 어느 앱을 쓰고 있든 듣는다
    case faint, middle, solid, mini, pin, check         // 메모에 커서가 있을 때만 듣는다

    public var anywhere: Bool { self == .open || self == .shrink }
    public var title: String {
        switch self {
        case .open: return "열고 닫기"
        case .shrink, .mini: return "최소화 / 되돌리기"
        case .faint: return "투명도 흐리게"
        case .middle: return "투명도 중간"
        case .solid: return "투명도 진하게"
        case .pin: return "고정 / 풀기"
        case .check: return "체크, 토글 접기"
        }
    }
    /// 처음에 정해져 있는 키
    public var first: Keys {
        switch self {
        case .open: return Keys(17, [.option, .shift])
        case .shrink: return Keys(46, [.option, .shift])
        case .faint: return Keys(18, .command)
        case .middle: return Keys(19, .command)
        case .solid: return Keys(20, .command)
        case .mini: return Keys(21, .command)
        case .pin: return Keys(35, .command)
        case .check: return Keys(36, .command)
        }
    }
}

/// 지금 쓰는 단축키. 처음 값에서 바꾼 것만 기억한다.
public struct Shortcuts: Equatable, Sendable {
    private var changed: [Act: Keys?] = [:]             // 안쪽이 nil이면 쓰지 않기로 한 것
    public init() {}

    /// nil이면 쓰지 않는다
    public subscript(_ act: Act) -> Keys? { changed[act] ?? act.first }
    public var isFirst: Bool { changed.isEmpty }
    /// `k`를 눌렀을 때 할 일
    public func act(_ k: Keys, anywhere: Bool) -> Act? { Act.allCases.first { $0.anywhere == anywhere && self[$0] == k } }

    // MARK: 바꾸기

    /// 이 키를 쓸 수 없는 까닭
    public enum Problem: Equatable, Sendable { case bare, editing, commandOnly, system, used(Act) }

    /// `act`에 `k`를 쓸 수 없으면 그 까닭. `system`은 macOS가 쓰는 키들
    public func problem(_ k: Keys, for act: Act, system: Set<Keys> = []) -> Problem? {
        if system.contains(k) { return .system }
        if let p = Shortcuts.never(k, act) { return p }
        // 이 앱의 다른 일이 쓰는 키면 서로 바꾼다. 내 키를 그쪽에서 쓸 수 없으면 바꾸지 못한다.
        if let other = owner(k, but: act), let mine = self[act], Shortcuts.never(mine, other) != nil { return .used(other) }
        return nil
    }
    /// 어느 맥에서나 쓸 수 없는 키
    private static func never(_ k: Keys, _ act: Act) -> Problem? {
        let function = Keys.functions.contains(k.code), writing = Keys.writing.contains(k.code)
        if k.mods.isDisjoint(with: [.command, .option, .control]), !function { return writing ? .editing : .bare }
        if Keys.editing.contains(k) || writing && !k.mods.contains(.control) { return .editing }
        if act.anywhere, k.mods == .command, !function { return .commandOnly }                  // 다른 앱의 ⌘T, ⌘S 같은 키를 가로채게 된다
        return nil
    }
    private func owner(_ k: Keys, but act: Act) -> Act? { Act.allCases.first { $0 != act && self[$0] == k } }

    /// `act`의 키를 바꾼다. nil이면 쓰지 않는다. 다른 일이 쓰던 키면 서로 바꾸고, 그 일을 돌려준다.
    @discardableResult public mutating func set(_ act: Act, _ k: Keys?) -> Act? {
        let mine = self[act], other = k.flatMap { owner($0, but: act) }
        if let other { put(other, mine) }
        put(act, k)
        return other
    }
    private mutating func put(_ act: Act, _ k: Keys?) { if k == act.first { changed[act] = nil } else { changed[act] = .some(k) } }

    // MARK: 저장

    /// 설정에 적는 모양: 이름마다 [키, 함께 누르는 키]. 쓰지 않는 것은 빈 목록
    public var saved: [String: [Int]] { Dictionary(uniqueKeysWithValues: changed.map { ($0.key.rawValue, $0.value.map { [$0.code, $0.mods.rawValue] } ?? []) }) }
    /// 알 수 없는 것과 쓸 수 없는 키는 넘긴다. 그 일은 처음 값으로 듣는다.
    public init(saved: [String: [Int]]) {
        for act in Act.allCases {
            guard let v = saved[act.rawValue] else { continue }
            if v.isEmpty { put(act, nil) } else if v.count == 2, (0...127).contains(v[0]), (0...15).contains(v[1]) {
                let k = Keys(v[0], Keys.Mods(rawValue: v[1])); if Shortcuts.never(k, act) == nil { put(act, k) }
            }
        }
        if Act.allCases.contains(where: { act in self[act].map { owner($0, but: act) != nil } ?? false }) { changed = [:] }          // 서로 겹치는 설정은 믿을 수 없다
    }
}
