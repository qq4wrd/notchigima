import Foundation

/// 저장 폴더 하나. 무엇을 어디에 두는지와, 그것을 읽고 쓰는 방법을 안다. 화면과 상관없이 어느 큐에서나 쓴다.
///
/// 하루에 두 가지를 둔다.
/// - `2026-12/2026-12-31.md`: 사람이 읽는 글. 모두 합친 결과를 적어 두는 사본이라서, 앱은 이 파일에서 내용을 가져오지 않는다.
/// - `.todaymemo/2026-12/2026-12-31.<기기>.json`: 합치는 데 쓰는 기록. 날짜와 기기마다 하나씩이다. 점으로 시작하는 폴더라서 Finder에는 보이지 않는다.
public struct Shelf {
    public let root: URL
    // 파일을 읽고 쓰는 방법. 앱에서는 동기화 프로그램과 순서를 맞추는 방법으로 바꿔 끼운다.
    public var read: (URL) throws -> Data = { try Data(contentsOf: $0) }
    public var write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    public var list: (URL) -> [String] = { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) ?? [] }
    public init(_ root: URL) { self.root = root }

    /// 기록 파일의 이름에 넣을, 기기마다 다른 여덟 글자. 기기 고유 번호로 만들어서 다른 기기로 옮겨 온 설정과 겹치지 않는다. 번호 자체는 어디에도 남기지 않는다.
    public static func device(_ id: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for b in ("TodayMemo" + id).utf8 { hash = (hash ^ UInt64(b)) &* 0x100000001b3 }
        let hex = String(hash, radix: 16)
        return String((String(repeating: "0", count: 16 - hex.count) + hex).prefix(8))
    }

    static let hidden = ".todaymemo"
    func record(_ day: Day, _ device: String) -> URL { folder(Shelf.hidden).appendingPathComponent(day.month, isDirectory: true).appendingPathComponent("\(day.key).\(device).json") }
    func text(_ day: Day) -> URL { folder(day.month).appendingPathComponent(day.key + ".md") }
    private func folder(_ name: String) -> URL { root.appendingPathComponent(name, isDirectory: true) }

    /// 찾은 기록 하나. `past`는 1.1까지 쓰던 자리(md가 놓이는 폴더)에 있는 것이고, `stamp`는 파일이 달라졌는지 알아보는 크기와 시각이다.
    struct Record { let day: Day, url: URL, past: Bool, stamp: String }

    /// `months`("2026-12")에 있는 기록을 모두 찾는다. 두 기기가 같은 폴더를 따로 만들면 '2026-12 2'나 '.todaymemo (1)'이 생길 수 있어서 이름의 앞부분만 본다.
    func records(_ months: Set<String>) -> [Record] {
        let top = list(root)
        var out: [Record] = []
        for (base, past) in top.filter({ $0.hasPrefix(Shelf.hidden) }).map({ (folder($0), false) }) + [(root, true)] {
            for month in past ? top : list(base) where months.contains(String(month.prefix(7))) {
                let dir = base.appendingPathComponent(month, isDirectory: true)
                for name in list(dir) {
                    if name.hasPrefix("."), name.hasSuffix(".json.icloud") {        // 아직 내려받지 않은 파일의 자리 표시
                        #if os(macOS) || os(iOS)
                        try? FileManager.default.startDownloadingUbiquitousItem(at: dir.appendingPathComponent(String(name.dropFirst().dropLast(7))))
                        #endif
                        continue
                    }
                    let url = dir.appendingPathComponent(name)
                    guard name.hasSuffix(".json"), let day = Day(String(name.prefix(10))), let a = try? FileManager.default.attributesOfItem(atPath: url.path) else { continue }
                    out.append(Record(day: day, url: url, past: past, stamp: "\(a[.size] ?? 0) \((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"))
                }
            }
        }
        return out
    }
    /// 기록이 있는 달("2026-12")을 모두
    func months() -> Set<String> {
        let top = list(root)
        return Set((top + top.filter { $0.hasPrefix(Shelf.hidden) }.flatMap { list(folder($0)) }).map { String($0.prefix(7)) }.filter { Day($0 + "-01") != nil })
    }
    /// 읽지 못했거나 덜 온 파일이면 nil. 다음에 다시 읽는다.
    func page(_ r: Record) -> Page? { (try? read(r.url)).flatMap { try? Page(decoding: $0) }.flatMap { $0.day == r.day ? $0 : nil } }

    func put(_ data: Data, _ to: URL) throws {
        try FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try write(data, to)
    }
    /// 사람이 읽는 md를 적는다. 이미 같은 글이면 건드리지 않고, 적은 것을 모두 지운 날이면 파일도 치운다. `make`가 false면 없는 파일을 새로 만들지는 않는다.
    func copy(_ p: Page, make: Bool = true) throws {
        let to = text(p.day), new = Data((p.written ? Markdown.file(p.rows) : "").utf8), now = try? read(to)
        if now == new || (now == nil && (!make || new.isEmpty)) { return }
        if new.isEmpty { try FileManager.default.removeItem(at: to) } else { try put(new, to) }
    }
}
