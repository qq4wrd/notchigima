import Foundation

/// 모든 장을 들고 있고, 폴더의 파일과 맞춘다. 화면 쪽(메인 스레드)에서만 부른다.
///
/// 파일은 `2026-12/2026-12-31.<맥>.json`처럼 날짜와 맥마다 하나씩이다. 맥은 자기 파일에만 쓰고, 읽을 때는 같은 날의 파일을 모두 합친다.
/// 그래서 여러 대가 같은 날을 고쳐도 같은 파일을 두고 부딪치지 않는다.
public final class Book {
    public let device: String
    public let clock = Clock()
    public private(set) var root: URL
    public private(set) var pages: [Day: Page] = [:]
    /// 다른 맥에서 온 내용 때문에 달라진 날들
    public var changed: (Set<Day>) -> Void = { _ in }
    /// 저장에 실패하면 이유를, 다시 성공하면 nil을 알린다
    public var trouble: (Error?) -> Void = { _ in }

    // 파일을 읽고 쓰는 방법. 앱에서는 iCloud와 순서를 맞추는 방법으로 바꿔 끼운다.
    public var read: (URL) throws -> Data = { try Data(contentsOf: $0) }
    public var write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    public var main: (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }
    /// 합치기 직전에 부른다. 한글을 조합하는 중처럼 편집기를 건드리면 안 될 때 true. 그동안은 다른 맥의 내용을 합치지 않고 기다린다.
    public var busy: () -> Bool = { false }

    private let reading = DispatchQueue(label: "memo.read", qos: .userInitiated), writing = DispatchQueue(label: "memo.write", qos: .userInitiated)
    private var unsaved: Set<Day> = [], seen: [String: String] = [:]          // seen: 이미 읽은 파일의 크기와 시각 (reading 큐에서만)

    /// 저장 폴더에 다 쓸 때까지 장을 잠시 두는 곳(이 맥 안). 저장 폴더에 쓰지 못한 채 앱이 꺼져도 여기서 되살린다.
    private let outbox: URL?

    public init(root: URL, device: String, outbox: URL? = nil) { self.root = root; self.device = device; self.outbox = outbox?.path == root.path ? nil : outbox }

    public func page(_ day: Day) -> Page { pages[day] ?? Page(day) }

    // MARK: 고치기

    @discardableResult public func edit(_ day: Day, _ rows: [Row]) -> Bool { change(day) { $0.replace(with: rows, clock: clock, device: device) } }
    public func hideLeft(_ day: Day) { change(day) { $0.hide(clock: clock); return true } }
    @discardableResult private func change(_ day: Day, _ act: (inout Page) -> Bool) -> Bool {
        var p = page(day)
        guard act(&p) else { return false }
        pages[day] = p; unsaved.insert(day)
        return true
    }

    // MARK: 지난 장에 남은 일

    /// 남은 일 하나. 딸린 줄까지 `ids`에 들어 있다.
    public struct Pick: Equatable, Sendable { public let title: String, ids: [String] }

    /// 오늘보다 앞선 날 가운데 마지막으로 적은 장에서 체크하지 않은 것들
    public func left(for today: Day) -> (from: Day, picks: [Pick])? {
        guard !page(today).hidden.on, let from = pages.values.filter({ $0.day < today && $0.written }).map(\.day).max() else { return nil }
        let ls = page(from).shown
        var picks: [Pick] = [], a = 0
        while a < ls.count {
            guard ls[a].kind == .todo, !ls[a].row.blank else { a += 1; continue }
            var b = a + 1
            while b < ls.count, ls[b].kind != .text, ls[b].indent > ls[a].indent { b += 1 }
            picks.append(Pick(title: ls[a].text, ids: ls[a..<b].map(\.id))); a = b
        }
        return picks.isEmpty ? nil : (from, picks)
    }

    /// 고른 일을 오늘 장 끝에 옮겨 적고, 원래 장에는 옮겼다는 표시를 남긴다
    public func take(_ picks: [Pick], from: Day, to today: Day) {
        var rows = page(today).rows, moved: Set<String> = []
        let source = page(from)
        let tail = rows.last.map { $0.blank && $0.indent == 0 } == true ? [rows.removeLast()] : []          // 새로 적으려고 비워 둔 마지막 줄은 맨 아래에 남긴다
        for p in picks {
            let ls = p.ids.compactMap { source.lines[$0] }
            for l in ls where !l.gone && l.kind != .done && l.kind != .moved {
                rows.append(Row(l.text, l.kind, l.indent - (ls.first?.indent ?? 0)))
                if l.kind == .todo { moved.insert(l.id) }
            }
        }
        guard !moved.isEmpty else { return }
        if tail.first.map({ $0.item }) == true || rows.isEmpty { rows += tail }
        edit(today, rows)
        change(from) { $0.mark(moved, as: .moved, clock: clock, device: device); return true }
    }

    // MARK: 파일

    /// `days` 안에서 새로 생기거나 달라진 파일만 읽어 합친다
    public func load(_ days: ClosedRange<Day>, then: @escaping () -> Void = {}) {
        let root = root, read = read
        reading.async { [self] in
            var found: [Page] = [], m = days.lowerBound
            var months: [String] = []
            while m <= days.upperBound { if months.last != m.month { months.append(m.month) }; m = m + 1 }
            for month in months {
                let dir = root.appendingPathComponent(month, isDirectory: true)
                for var name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] {
                    if name.hasPrefix("."), name.hasSuffix(".icloud") {             // 아직 내려받지 않은 파일의 자리 표시
                        name = String(name.dropFirst().dropLast(7))
                        #if os(macOS)
                        try? FileManager.default.startDownloadingUbiquitousItem(at: dir.appendingPathComponent(name))
                        #endif
                        continue
                    }
                    guard name.hasSuffix(".json"), let day = Day(String(name.prefix(10))), days.contains(day) else { continue }
                    let url = dir.appendingPathComponent(name)
                    guard let a = try? FileManager.default.attributesOfItem(atPath: url.path) else { continue }
                    let stamp = "\(a[.size] ?? 0) \((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
                    if seen[url.path] == stamp { continue }
                    guard let data = try? read(url), let p = try? Page(decoding: data), p.day == day else { continue }      // 덜 온 파일은 다음에 다시 읽는다
                    seen[url.path] = stamp; found.append(p)
                }
            }
            main { self.absorb(found, from: root, then) }
        }
    }
    private func absorb(_ found: [Page], from: URL, _ then: @escaping () -> Void) {
        guard from == root else { return then() }
        if busy(), !found.isEmpty { return DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.absorb(found, from: from, then) } }
        var news: Set<Day> = []
        for p in found {
            var mine = page(p.day)
            let before = mine
            mine.merge(p, clock: clock)
            if mine != before { pages[p.day] = mine; news.insert(p.day) }
        }
        if !news.isEmpty { changed(news) }
        then()
    }

    /// 고친 장을 이 맥의 파일에 적는다. `wait`이면 다 적을 때까지 기다린다(앱을 끝낼 때).
    public func save(wait: Bool = false) {
        for day in unsaved {
            unsaved.remove(day)
            let p = page(day), to = file(day, in: root), spare = outbox.flatMap { $0.path == root.path ? nil : file(day, in: $0) }, write = write
            writing.async { [self] in
                do {
                    let data = try p.encoded(), fm = FileManager.default
                    if let spare { try? fm.createDirectory(at: spare.deletingLastPathComponent(), withIntermediateDirectories: true); try? data.write(to: spare, options: .atomic) }
                    try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try write(data, to)
                    if let spare { try? fm.removeItem(at: spare) }
                    main { self.trouble(nil) }
                } catch { main { self.unsaved.insert(day); self.trouble(error) } }
            }
        }
        if wait { writing.sync {} }
    }
    public var pending: Bool { !unsaved.isEmpty }
    private func file(_ day: Day, in folder: URL) -> URL { folder.appendingPathComponent(day.month, isDirectory: true).appendingPathComponent("\(day.key).\(device).json") }

    /// 지난번에 저장 폴더에 쓰지 못한 장이 있으면 되살려서 다시 저장한다. iCloud Drive를 나중에 켠 경우에도 이 맥에만 있던 기록이 이렇게 옮겨진다.
    public func recover(then: @escaping () -> Void = {}) {
        guard let outbox else { return then() }
        reading.async { [self] in
            var found: [Page] = []
            for case let u as URL in FileManager.default.enumerator(at: outbox, includingPropertiesForKeys: nil) ?? .init() where u.pathExtension == "json" {
                if let data = try? Data(contentsOf: u), let p = try? Page(decoding: data) { found.append(p) }
            }
            main { [self] in
                absorb(found, from: root) { [self] in unsaved.formUnion(found.map(\.day)); save(); then() }
            }
        }
    }

    /// 저장 폴더를 바꾼다. 지금까지 본 장을 새 폴더에도 적고, 새 폴더에 있던 기록과 합친다.
    public func move(to new: URL) {
        save(wait: true)
        root = new
        reading.async { self.seen = [:] }
        unsaved = Set(pages.values.filter { !$0.lines.isEmpty }.map(\.day))
        save()
    }
}
