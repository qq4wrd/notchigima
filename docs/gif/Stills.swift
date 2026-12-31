import AppKit
@testable import MemoApp

/// 움직이지 않는 그림: today.png, today-dark.png, week.png, opacity.png
@MainActor func stills(_ tmp: URL, _ out: URL) throws {
    func save(_ i: CGImage, _ name: String) throws { try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name)) }
    let desk = rig([
        (-3, [Row("주간 계획 세우기", .done), Row("도서관 책 반납", .done)]), (-1, [Row("택배 보내기", .todo), Row("운동 30분", .done)]),
        (0, [Row("오후 3시 팀 회의"), Row("발표 자료 고치기", .todo), Row("메일 답장하기", .todo), Row("점심 예약", .done), Row("장보기", .open), Row("퇴근길에 들르기", .note, 1), Row("우유", .todo, 1), Row("달걀", .done, 1), Row("읽을 글", .shut), Row("숨은 줄", .dot, 1), Row("화분에 물 주기", .dot)]),
    ], NSSize(width: 340, height: 500), tmp), a = Show(desk, plain(10, 10, .zero))
    for (look, name) in [(NSAppearance.Name.darkAqua, "today-dark.png"), (.aqua, "today.png")] { desk.panel.appearance = NSAppearance(named: look); spin(0.2); try save(a.shot(), name) }
    desk.strip.turn(-7); spin(0.2); desk.strip.turn(7); spin(0.3); try save(a.shot(), "week.png")
    try opacities(tmp.appendingPathComponent("opacity"), out.appendingPathComponent("opacity.png"))
}
