import UIKit

/// 기록을 어디에, 어떤 이름으로, 어떻게 쓰는지.
///
/// 아이폰의 앱은 앱 밖의 폴더를 마음대로 열지 못한다. 사용자가 한 번 골라 주면 그 허락을 북마크로 기억해 두고 다음부터는 묻지 않고 연다.
enum Files {
    static let local = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TodayMemo", isDirectory: true)
    private static let prefs = UserDefaults.standard

    enum Place { case none, folder(URL), lost }                             // 아직 고르지 않음, 고른 폴더, 골랐지만 열 수 없음
    static func open() -> Place {
        guard let data = prefs.data(forKey: "folder") else { return .none }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale), enter(url) else { return .lost }
        if stale, let fresh = try? url.bookmarkData() { prefs.set(fresh, forKey: "folder") }
        return .folder(inside(url))
    }
    /// 방금 고른 폴더를 기억하고, 실제로 저장할 자리를 돌려준다
    static func keep(_ url: URL) throws -> URL {
        guard enter(url) else { throw CocoaError(.fileReadNoPermission) }
        prefs.set(try url.bookmarkData(), forKey: "folder")
        return inside(url)
    }
    /// 허락받은 폴더에 들어간다. 앱이 켜져 있는 동안 계속 쓰므로 나오지는 않는다.
    private static func enter(_ url: URL) -> Bool {
        _ = url.startAccessingSecurityScopedResource()
        return (try? FileManager.default.contentsOfDirectory(atPath: url.path)) != nil
    }
    /// iCloud Drive를 통째로 골랐거나 메모 폴더의 바깥을 골랐으면 그 안의 TodayMemo를 쓴다. 맥 앱이 쓰는 폴더와 같은 이름이다.
    static func inside(_ url: URL) -> URL {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        let whole = url.lastPathComponent == "com~apple~CloudDocs" || (names.contains("TodayMemo") && !names.contains { $0.hasPrefix(".todaymemo") })
        return whole ? url.appendingPathComponent("TodayMemo", isDirectory: true) : url
    }
    static func describe(_ url: URL) -> String {
        if url.path == local.path { return "이 아이폰에만 저장" }
        let parts = url.pathComponents
        return parts.firstIndex(of: "com~apple~CloudDocs").map { (["iCloud Drive"] + parts[($0 + 1)...]).joined(separator: "/") } ?? url.lastPathComponent
    }

    /// 기기마다 다른 짧은 이름. 앱을 지웠다가 다시 깔면 달라지지만, 예전 이름으로 적은 기록도 합쳐서 읽으므로 괜찮다.
    static let device = Shelf.device((UIDevice.current.identifierForVendor ?? UUID()).uuidString)

    // 동기화 프로그램이 같은 파일을 만지는 때와 겹치지 않게 순서를 맞춘다. 아직 내려받지 않은 파일은 받을 때까지 기다렸다가 읽는다.
    static func read(_ url: URL) throws -> Data {
        var problem: NSError?, out: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { at in out = Result { try Data(contentsOf: at) } }
        if let problem { throw problem }
        return try out.get()
    }
    static func write(_ data: Data, _ url: URL) throws {
        var problem: NSError?, out: Result<Void, Error> = .failure(CocoaError(.fileWriteUnknown))
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &problem) { at in out = Result { try data.write(to: at, options: .atomic) } }
        if let problem { throw problem }
        try out.get()
    }
    /// 폴더 안의 이름들. 아이폰은 맥과 달리 새 내용을 저절로 받지 않으므로, 최신이 아닌 기록은 여기서 받기 시작한다. 다 받으면 파일의 시각이 달라져서 다음번에 읽는다.
    static func list(_ url: URL) -> [String] {
        var names: [String] = []
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: nil) { at in names = (try? FileManager.default.contentsOfDirectory(atPath: at.path)) ?? [] }
        for f in names.filter({ $0.hasSuffix(".json") }).map({ url.appendingPathComponent($0) }) {
            if let s = try? f.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus, s != .current { try? FileManager.default.startDownloadingUbiquitousItem(at: f) }
        }
        return names
    }
}

/// 저장 폴더를 지켜본다. 지켜보는 앱이 있으면 iCloud가 새 내용을 더 빨리 가져오고, 가져온 것을 바로 알려 준다.
final class Watch: NSObject, NSFilePresenter {
    let presentedItemURL: URL?, presentedItemOperationQueue = OperationQueue()
    private let act: () -> Void
    init(_ folder: URL, act: @escaping () -> Void) { presentedItemURL = folder; self.act = act; super.init(); NSFileCoordinator.addFilePresenter(self) }
    /// 앱이 뒤로 갈 때 반드시 부른다. 멈춰 있는 앱이 지켜보고 있으면 다른 프로그램이 파일을 쓰지 못하고 기다린다.
    func stop() { NSFileCoordinator.removeFilePresenter(self) }
    func presentedItemDidChange() { tell() }
    func presentedSubitemDidAppear(at url: URL) { tell() }
    func presentedSubitemDidChange(at url: URL) { tell() }
    private func tell() { DispatchQueue.main.async(execute: act) }
}
