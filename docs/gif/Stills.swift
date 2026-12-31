import AppKit
@testable import MemoApp

/// 움직이지 않는 그림: today.png, today-dark.png, week.png, opacity.png, keys.png
@MainActor func stills(_ tmp: URL, _ out: URL) throws {
    func save(_ i: CGImage, _ name: String) throws { try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name)) }
    let desk = rig([
        (-3, [Row("주간 계획 세우기", .done), Row("도서관 책 반납", .done)]), (-1, [Row("택배 보내기", .todo), Row("운동 30분", .done)]),
        (0, [Row("오후 3시 팀 회의"), Row("발표 자료 고치기", .todo), Row("메일 답장하기", .todo), Row("점심 예약", .done), Row("장보기", .open), Row("퇴근길에 들르기", .note, 1), Row("우유", .todo, 1), Row("달걀", .done, 1), Row("읽을 글", .shut), Row("숨은 줄", .dot, 1), Row("화분에 물 주기", .dot)]),
    ], NSSize(width: 340, height: 500), tmp), a = Show(desk, plain(10, 10, .zero))
    for (look, name) in [(NSAppearance.Name.darkAqua, "today-dark.png"), (.aqua, "today.png")] { desk.panel.appearance = NSAppearance(named: look); spin(0.2); try save(a.shot(), name) }
    desk.strip.turn(-7); spin(0.2); desk.strip.turn(7); spin(0.3); try save(a.shot(), "week.png")
    try opacities(tmp.appendingPathComponent("opacity"), out.appendingPathComponent("opacity.png"))
    try save(chooser(), "keys.png")
}

/// 단축키를 바꾸는 창. 한 칸이 새 키를 기다리고 있다. 창의 단추와 제목은 켜져 있는 색으로 다시 그린다.
@MainActor private func chooser() -> CGImage {
    let w = KeysWindow(Keyboard()), v = w.window.contentView!.superview!, z = v.bounds.size, edge: CGFloat = 30
    w.window.appearance = NSAppearance(named: .aqua); w.rows[.shrink]!.field.performClick(nil); spin(0.1)
    let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
    let all = r.retagging(with: .sRGB)!.cgImage!, back = all.cropping(to: CGRect(x: 8, y: all.height / 2, width: 4, height: 4))!
    return still(z, edge: edge) {
        let whole = NSRect(origin: .zero, size: z), bar = NSRect(x: 0, y: z.height - 28, width: z.width, height: 28), shape = NSBezierPath(roundedRect: whole, xRadius: 12, yRadius: 12)
        pen.saveGState(); pen.setShadow(offset: CGSize(width: 0, height: -7), blur: 22, color: CGColor(gray: 0, alpha: 0.28)); color(0xF5F5F5).setFill(); shape.fill(); pen.restoreGState()
        pen.saveGState(); shape.addClip(); photo(all, whole); photo(back, bar); pen.restoreGState()
        for (i, c) in [0xFF5F57, 0xCDCDCD, 0xCDCDCD].enumerated() { disc(NSPoint(x: 20 + CGFloat(i) * 20, y: bar.midY - 2), 6, UInt32(c)) }
        write("단축키", 13, 0x1F1F1F, at: NSPoint(x: z.width / 2, y: bar.midY - 2), .semibold)
    }
}
