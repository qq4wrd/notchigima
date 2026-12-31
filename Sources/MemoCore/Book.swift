import Foundation

/// 모든 장을 들고 있고, 저장 폴더(`Shelf`)의 파일과 맞춘다. 화면 쪽(메인 스레드)에서만 부른다.
///
/// 기기는 자기 기록에만 쓰고, 읽을 때는 같은 날의 기록을 모두 합친다. 그래서 여러 대가 같은 날을 고쳐도 같은 기록을 두고 부딪치지 않는다.
public final class Book {
    public let device: String
    public let clock = Clock()
    public private(set) var root: URL
    public private(set) var pages: [Day: Page] = [:]
    /// 다른 맥에서 온 내용 때문에 달라진 날들
    public var changed: (Set<Day>) -> Void = { _ in }
    /// 저장에 실패하면 이유를, 다시 성공하면 nil을 알린다
    public var trouble: (Error?) -> Void = { _ in }

    // 파일을 읽고 쓰는 방법 (`Shelf` 참고)
    public var read = Shelf(URL(fileURLWithPath: "/")).read, write = Shelf(URL(fileURLWithPath: "/")).write, list = Shelf(URL(fileURLWithPath: "/")).list
    private var shelf: Shelf { var s = Shelf(root); s.read = read; s.write = write; s.list = list; return s }
    public var main: (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }
    /// 합치기 직전에 부른다. 한글을 조합하는 중처럼 편집기를 건드리면 안 될 때 true. 그동안은 다른 맥의 내용을 합치지 않고 기다린다.
    public var busy: () -> Bool = { false }

    private let reading = DispatchQueue(label: "memo.read", qos: .userInitiated), writing = DispatchQueue(label: "memo.write", qos: .userInitiated)
    private var unsaved: Set<Day> = [], seen: [String: String] = [:]          // seen: 이미 읽은 파일의 크기와 시각 (reading 큐에서만)
    private var old: [Day: Set<URL>] = [:]              // 새 자리에 옮겨 적고 나면 지울, 예전 버전이 적은 이 기기의 파일
    private var stale: [Day: Bool] = [:]                // 다른 기기의 내용이 들어와서 md를 다시 봐야 하는 날. 값은 md가 없을 때 새로 만들지

    /// 저장 폴더에 다 쓸 때까지 장을 잠시 두는 곳(이 기기 안). 저장 폴더에 쓰지 못한 채 앱이 꺼져도 여기서 되살린다. 이곳이 곧 저장 폴더면 쓰지 않는다.
    private var outbox: URL? { spare?.path == root.path ? nil : spare }
    private let spare: URL?

    public init(root: URL, device: String, outbox: URL? = nil) { self.root = root; self.device = device; spare = outbox }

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

    /// 읽은 기록 하나. `old`는 옮겨 적고 나면 지울 예전 파일, `sent`는 다른 기기가 지금 방식으로 적은 것(그 기기가 md도 적는다)
    private struct Found { let page: Page, old: URL?, sent: Bool }

    /// `days` 안에서 새로 생기거나 달라진 기록만 읽어 합친다
    public func load(_ days: ClosedRange<Day>, then: @escaping () -> Void = {}) {
        let shelf = shelf
        reading.async { [self] in
            var found: [Found] = [], months: Set<String> = [], m = days.lowerBound
            while m <= days.upperBound { months.insert(m.month); m = m + 1 }
            for r in shelf.records(months) where days.contains(r.day) && seen[r.url.path] != r.stamp {
                guard let p = shelf.page(r) else { continue }
                let own = r.url.lastPathComponent == "\(r.day.key).\(device).json"
                seen[r.url.path] = r.stamp; found.append(Found(page: p, old: r.past && own ? r.url : nil, sent: !r.past && !own))
            }
            main { self.absorb(found, from: shelf.root, then) }
        }
    }
    private func absorb(_ found: [Found], from: URL, _ then: @escaping () -> Void) {
        guard from == root else { return then() }
        if busy(), !found.isEmpty { return DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.absorb(found, from: from, then) } }
        var news: Set<Day> = []
        for f in found {
            let day = f.page.day
            var mine = page(day)
            let before = mine
            mine.merge(f.page, clock: clock)
            if mine != before { pages[day] = mine; news.insert(day) }
            if let url = f.old { old[day, default: []].insert(url); unsaved.insert(day) }
        }
        for day in Set(found.map(\.page.day)) {
            let rows = page(day).rows
            stale[day] = stale[day] == true || !found.contains { $0.sent && $0.page.day == day && $0.page.rows == rows }
        }
        if !old.isEmpty { save() }
        if !news.isEmpty { changed(news) }
        then()
    }

    /// 고친 장을 적는다. `wait`이면 다 적을 때까지 기다린다(앱을 끝낼 때).
    public func save(wait: Bool = false) {
        for day in unsaved {
            unsaved.remove(day); stale[day] = nil
            let p = page(day), shelf = shelf, to = shelf.record(day, device), past = old.removeValue(forKey: day) ?? [], here = outbox.map { Shelf($0) }
            writing.async { [self] in
                do {
                    let data = try p.encoded(), fm = FileManager.default, spare = here?.record(day, device)
                    if let spare { try? fm.createDirectory(at: spare.deletingLastPathComponent(), withIntermediateDirectories: true); try? data.write(to: spare, options: .atomic) }
                    try shelf.put(data, to)
                    try shelf.copy(p)
                    if let spare, let here { try? fm.removeItem(at: spare); try? fm.removeItem(at: here.text(day)) }
                    if !past.isEmpty, (try? shelf.read(to)) == data { for u in past { try? fm.removeItem(at: u) } }          // 새 자리에 그대로 적힌 것을 확인한 뒤에만 지운다
                    main { self.trouble(nil) }
                } catch { main { self.unsaved.insert(day); if !past.isEmpty { self.old[day, default: []].formUnion(past) }; self.trouble(error) } }
            }
        }
        if wait { writing.sync {} }
    }
    public var pending: Bool { !unsaved.isEmpty }
    /// 지금까지 맡긴 저장이 끝나면 부른다
    public func settled(_ then: @escaping () -> Void) { writing.async { self.main(then) } }

    /// 다른 기기의 내용이 들어온 날의 md를 합친 글로 맞춘다. 보낸 기기도 md를 적어 보내므로, 그 파일이 도착할 틈을 두고 가끔 부른다.
    /// 보낸 기기가 적은 글과 같으면 md가 아직 없어도 만들지 않는다. 같은 이름의 파일을 두 기기가 만들면 iCloud가 '2026-12-31 2.md'를 남긴다.
    public func publish() {
        let days = stale, shelf = shelf
        stale = [:]
        for (day, make) in days {
            let p = page(day)
            writing.async { [self] in do { try shelf.copy(p, make: make) } catch { main { self.stale[day] = make || self.stale[day] == true } } }
        }
    }

    /// 지난번에 저장 폴더에 쓰지 못한 장이 있으면 되살려서 다시 저장한다. iCloud Drive를 나중에 켠 경우에도 이 기기에만 있던 기록이 이렇게 옮겨진다.
    public func recover(then: @escaping () -> Void = {}) {
        guard let outbox else { return then() }
        reading.async { [self] in
            var found: [Found] = []
            for case let u as URL in FileManager.default.enumerator(at: outbox, includingPropertiesForKeys: nil) ?? .init() where u.pathExtension == "json" {
                if let data = try? Data(contentsOf: u), let p = try? Page(decoding: data) { found.append(Found(page: p, old: u, sent: false)) }
            }
            main { [self] in absorb(found, from: root, then) }
        }
    }
    /// 1.1까지 md 자리에 적어 둔 이 기기의 기록을, 오래된 달까지 모두 새 자리로 옮긴다. 켤 때 한 번 부른다.
    public func adopt() {
        let root = root, list = list
        reading.async { [self] in
            let months = list(root).filter { m in Day(m + "-01") != nil && list(root.appendingPathComponent(m, isDirectory: true)).contains { $0.contains(".\(device).json") } }
            main { for m in months { let first = Day(m + "-01")!; self.load(first...(first + 30)) } }
        }
    }

    /// 저장 폴더를 바꾼다. 새 폴더에 있던 기록과 먼저 합친 다음, 지금까지 본 장을 그곳에도 적는다. 이 기기 안에만 있던 기록은 아직 보지 않은 것까지 모두 옮긴다.
    public func move(to new: URL) {
        save(wait: true)
        root = new; old = [:]; stale = [:]
        reading.async { self.seen = [:] }
        let days = pages.values.filter { !$0.lines.isEmpty }.map(\.day)
        if let first = days.min(), let last = days.max() { unsaved = Set(days); load(first...last) { self.save() } }
        recover()
    }
}
