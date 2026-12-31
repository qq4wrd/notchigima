// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TodayMemo",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "MemoCore"),                                          // 날짜, 기록, 합치기, 글자 규칙 (화면 없음)
        .executableTarget(name: "TodayMemo", dependencies: ["MemoCore"]),   // 메뉴바 앱
        .testTarget(name: "MemoCoreTests", dependencies: ["MemoCore"]),
    ]
)
