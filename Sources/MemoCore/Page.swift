import Foundation

/// 고친 순서를 정하는 시계. 다른 맥에서 본 시각보다 항상 나중이 되도록 해서, 맥끼리 시계가 조금 달라도 순서가 뒤집히지 않는다.
public final class Clock {
    public private(set) var last: Int64 = 0
    public init() {}
    public func next(_ now: Date = Date()) -> Int64 { last = max(Int64(now.timeIntervalSince1970 * 1000), last + 1); return last }
    public func see(_ t: Int64) { last = max(last, t) }
}

/// 저장하는 한 줄. 지운 줄도 `gone`으로 남겨서, 다른 맥의 옛 파일 때문에 되살아나지 않게 한다.
public struct Line: Codable, Equatable, Sendable {
    public let id: String           // 만든 시각 + 만든 맥. 글자 순서가 곧 만든 순서다
    public let after: String?       // 만들 때 바로 위에 있던 줄
    public var text: String, kind: Kind, indent: Int
    public var at: Int64            // 마지막으로 고친 시각
    public var by: String           // 마지막으로 고친 맥
    public var gone: Bool
    public var row: Row { Row(text, kind, indent) }
}

public struct Flag: Codable, Equatable, Sendable { public var on = false, at: Int64 = 0 }

/// 하루 한 장
public struct Page: Equatable, Sendable {
    public let day: Day
    public private(set) var lines: [String: Line] = [:]
    public private(set) var hidden = Flag()              // '남은 일' 상자를 숨겼는지
    public init(_ day: Day) { self.day = day }

    /// 보이는 줄을 위에서부터. 줄마다 '바로 윗줄'을 따라 늘어놓고, 같은 줄 밑에 여럿이면 나중에 만든 것이 위로 온다.
    public var shown: [Line] {
        var below: [String: [Line]] = [:]
        for l in lines.values { below[l.after.flatMap { lines[$0]?.id } ?? "", default: []].append(l) }
        for k in below.keys { below[k]!.sort { $0.id < $1.id } }
        var out: [Line] = [], stack = below[""] ?? []
        while let l = stack.popLast() { if !l.gone { out.append(l) }; stack += below[l.id] ?? [] }
        return out
    }
    public var rows: [Row] { shown.map(\.row) }
    public var written: Bool { lines.values.contains { !$0.gone && !$0.row.blank } }

    /// 다른 맥의 같은 날과 합친다. 줄마다 나중에 고친 쪽을 남긴다. 몇 번을, 어떤 순서로 합쳐도 결과가 같다.
    public mutating func merge(_ other: Page, clock: Clock? = nil) {
        for l in other.lines.values {
            clock?.see(l.at)
            if let mine = lines[l.id], (mine.at, mine.by) >= (l.at, l.by) { continue }
            lines[l.id] = l
        }
        if other.hidden.at > hidden.at { hidden = other.hidden }
        clock?.see(hidden.at)
    }

    /// 편집기의 지금 내용을 받아, 달라진 줄만 고친다. 달라진 것이 없으면 false.
    @discardableResult
    public mutating func replace(with new: [Row], clock: Clock, device: String) -> Bool {
        let old = shown
        if old.isEmpty && new == [Row()] { return false }
        var a = 0, b = 0
        while a < min(old.count, new.count), old[a].row == new[a] { a += 1 }
        while b < min(old.count, new.count) - a, old[old.count - 1 - b].row == new[new.count - 1 - b] { b += 1 }
        let was = Array(old[a..<(old.count - b)]), now = Array(new[a..<(new.count - b)])
        if was.isEmpty && now.isEmpty { return false }
        // 그대로 남은 줄끼리 먼저 짝을 짓고, 그 사이에 있는 줄은 차례대로 짝지어 '고친 줄'로 본다
        var above = a > 0 ? old[a - 1].id : nil, i = 0, j = 0
        for (x, y) in Page.common(was.map(\.row), now) + [(was.count, now.count)] {
            while i < x || j < y {
                if j >= y { var l = was[i]; l.text = ""; l.gone = true; stamp(&l, clock, device); lines[l.id] = l; i += 1; continue }
                if i < x { var l = was[i]; l.text = now[j].text; l.kind = now[j].kind; l.indent = now[j].indent; if l != was[i] { stamp(&l, clock, device); lines[l.id] = l }; above = l.id; i += 1; j += 1; continue }
                let t = clock.next(), hex = String(t, radix: 16)
                let l = Line(id: String(repeating: "0", count: max(0, 12 - hex.count)) + hex + "-" + device, after: above, text: now[j].text, kind: now[j].kind, indent: now[j].indent, at: t, by: device, gone: false)
                lines[l.id] = l; above = l.id; j += 1
            }
            if x < was.count { above = was[x].id; i = x + 1; j = y + 1 }
        }
        return true
    }
    private func stamp(_ l: inout Line, _ clock: Clock, _ device: String) { l.at = clock.next(); l.by = device }
    /// 두 목록에 똑같이 들어 있는 줄의 짝 (가장 긴 공통 부분)
    private static func common(_ a: [Row], _ b: [Row]) -> [(Int, Int)] {
        guard !a.isEmpty, !b.isEmpty, a.count * b.count <= 250_000 else { return [] }
        var best = [[Int]](repeating: [Int](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in a.indices.reversed() { for j in b.indices.reversed() { best[i][j] = a[i] == b[j] ? best[i + 1][j + 1] + 1 : max(best[i + 1][j], best[i][j + 1]) } }
        var out: [(Int, Int)] = [], i = 0, j = 0
        while i < a.count, j < b.count { if a[i] == b[j] { out.append((i, j)); i += 1; j += 1 } else if best[i + 1][j] >= best[i][j + 1] { i += 1 } else { j += 1 } }
        return out
    }
    public mutating func mark(_ ids: Set<String>, as kind: Kind, clock: Clock, device: String) {
        for id in ids { guard var l = lines[id], l.kind != kind else { continue }; l.kind = kind; stamp(&l, clock, device); lines[id] = l }
    }
    public mutating func hide(clock: Clock) { hidden = Flag(on: true, at: clock.next()) }

    // 파일 모양
    private struct File: Codable { var version = 1; var day: String; var hidden: Flag?; var lines: [Line] }
    public func encoded() throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(File(day: day.key, hidden: hidden.at > 0 ? hidden : nil, lines: lines.values.sorted { $0.id < $1.id }))
    }
    public init(decoding data: Data) throws {
        let f = try JSONDecoder().decode(File.self, from: data)
        guard let d = Day(f.day) else { throw CocoaError(.fileReadCorruptFile) }
        day = d; hidden = f.hidden ?? Flag()
        for var l in f.lines { l.text = Script.tidy(l.text).replacingOccurrences(of: "\n", with: " "); lines[l.id] = l }
    }
}
