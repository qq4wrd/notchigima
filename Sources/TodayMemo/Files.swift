import Foundation
import IOKit

/// 기록을 어디에, 어떤 이름으로, 어떻게 쓰는지
enum Files {
    static let icloud = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    static let local = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/TodayMemo", isDirectory: true)

    /// 따로 고른 폴더가 있으면 그곳, 없으면 iCloud Drive, iCloud Drive가 꺼져 있으면 이 맥 안
    static var root: URL {
        if let path = UserDefaults.standard.string(forKey: "folder") { return URL(fileURLWithPath: path, isDirectory: true) }
        return FileManager.default.fileExists(atPath: icloud.path) ? icloud.appendingPathComponent("TodayMemo", isDirectory: true) : local
    }
    static func describe(_ url: URL) -> String {
        if url.path == local.path { return "이 맥에만 저장 (iCloud Drive가 꺼져 있음)" }
        return url.path.hasPrefix(icloud.path + "/") ? "iCloud Drive" + url.path.dropFirst(icloud.path.count) : (url.path as NSString).abbreviatingWithTildeInPath
    }

    /// 맥마다 다른 짧은 이름. 기기 고유 번호를 섞어 만들어서, 다른 맥으로 옮겨 온 설정과 겹치지 않는다. 번호 자체는 저장하지 않는다.
    static let device: String = {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(service) }
        let id = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
        var hash: UInt64 = 0xcbf29ce484222325
        for b in ("TodayMemo" + (id ?? ProcessInfo.processInfo.hostName)).utf8 { hash = (hash ^ UInt64(b)) &* 0x100000001b3 }
        let hex = String(hash, radix: 16)
        return String((String(repeating: "0", count: 16 - hex.count) + hex).prefix(8))
    }()

    // 동기화 프로그램이 같은 파일을 만지는 때와 겹치지 않게 순서를 맞춘다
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
}
