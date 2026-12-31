import Foundation

/// 저장 폴더 두 곳을 서로 맞춘다. 아이폰은 iCloud Drive에 있는 폴더만 쓸 수 있어서, 맥이 Google Drive 같은 다른 곳에 저장하면 맥이 그 사이를 이어 준다.
///
/// 날마다 양쪽의 기록을 모두 합쳐 보고, 모자란 쪽에만 합친 기록을 적는다. 합친 것을 다시 합쳐도 그대로이므로 끝없이 주고받지 않는다.
/// `Book`의 파일과 겹치지 않게 이름은 따로 쓴다(`<기기>b`). 그래서 `Book`에는 다른 기기가 보낸 기록으로 보인다.
public final class Bridge {
    private struct Seen { let files: Set<String>; var page: Page? }         // page: md가 이 글과 같은지 아직 보지 않은, 합친 장
    private let near: Shelf, far: Shelf, device: String
    private let queue = DispatchQueue(label: "memo.bridge", qos: .utility)
    private var seen: [Day: Seen] = [:], queued = 0
    public var main: (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }

    /// `near`는 이 맥의 `Book`이 쓰는 폴더, `far`는 이어 줄 폴더
    public init(_ near: Shelf, _ far: Shelf, device: String) { self.near = near; self.far = far; self.device = device }

    /// `months`("2026-12")의 기록을 맞춘다. nil이면 모든 달. `then`에는 `near`에 새로 들어온 날과, 적지 못했으면 그 이유를 넘긴다.
    public func carry(_ months: Set<String>? = nil, then: @escaping (Set<Day>, Error?) -> Void = { _, _ in }) {
        guard queued < 2 else { return }                                    // 하나가 기다리고 있으면 그것이 지금 것까지 맞춘다
        queued += 1
        queue.async { [self] in
            let (news, problem) = pass(months ?? near.months().union(far.months()))
            main { self.queued -= 1; then(news, problem) }
        }
    }
    /// 맡긴 일이 끝날 때까지 기다린다(앱을 끝낼 때). 동기화 프로그램이 멈춰 있으면 오래 붙잡지 않는다. 못 맞춘 것은 다음에 켤 때 맞춘다.
    public func wait(_ seconds: Double = 5) { let done = DispatchSemaphore(value: 0); queue.async { done.signal() }; _ = done.wait(timeout: .now() + seconds) }

    private func pass(_ months: Set<String>) -> (news: Set<Day>, problem: Error?) {
        let ends = [near, far], found = ends.map { Dictionary(grouping: $0.records(months), by: \.day) }
        var news: Set<Day> = [], problem: Error?
        for day in Set(found.flatMap(\.keys)) {
            let records = found.map { $0[day] ?? [] }, files = Set(records.joined().map { $0.url.path + " " + $0.stamp })
            if let s = seen[day], s.files == files {
                // 지난번에 맞춘 뒤로 그대로다. 보낸 기기가 적은 md가 도착할 틈을 두었으니, 이제 md가 옛 글이면 고친다
                if let p = s.page { for e in ends { try? e.copy(p, make: false) }; seen[day]!.page = nil }
                continue
            }
            let pages = zip(ends, records).map { e, rs in rs.map { e.page($0) } }
            let sums = pages.map { $0.reduce(into: Page(day)) { sum, p in if let p { sum.merge(p) } } }
            var both = sums[0], quiet = !pages.joined().contains { $0 == nil }              // quiet: 다 읽었고, 새로 적은 것이 없다
            both.merge(sums[1])
            for (e, (sum, rs)) in zip(ends, zip(sums, records)) {
                // 이 맥이 1.1까지 `far`에 적어 둔 기록은 숨김 폴더로 옮긴다. `near`의 것은 `Book`이 옮긴다
                let old = e.root == far.root ? rs.filter { $0.past && $0.url.lastPathComponent == "\(day.key).\(device).json" } : []
                guard sum != both || !old.isEmpty else { continue }
                quiet = false
                do {
                    let data = try both.encoded(), to = e.record(day, device + "b")
                    try e.put(data, to); try e.copy(both)
                    if e.root == near.root { news.insert(day) }
                    if try !old.isEmpty && e.read(to) == data { for r in old { try? FileManager.default.removeItem(at: r.url) } }      // 그대로 적힌 것을 확인한 뒤에만 지운다
                } catch { problem = error }
            }
            seen[day] = quiet ? Seen(files: files, page: both) : nil                        // 적었으면 다음번에 다시 읽어서 확인한다
        }
        return (news, problem)
    }
}
