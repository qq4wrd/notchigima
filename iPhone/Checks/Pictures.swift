import UIKit

// README의 아이폰 그림. 앱의 실제 화면을 그대로 그리고, 둘레의 아이폰 모양과 위쪽 상태 막대만 여기서 그린다.

/// 창 없이도 아이폰 화면의 위아래 여백이 있게 한다
private final class Glass: UIView { override var safeAreaInsets: UIEdgeInsets { UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0) } }

@MainActor func pictures() {
    func rgb(_ v: UInt32) -> UIColor { UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
    func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
    func shot(_ v: UIView, _ scale: CGFloat) -> UIImage {
        func sharpen(_ v: UIView) { v.contentScaleFactor = scale; v.layer.contentsScale = scale; v.setNeedsDisplay(); v.subviews.forEach(sharpen) }         // 창이 없는 화면은 흐리게 그려진다
        v.traitOverrides.userInterfaceStyle = .light; v.updateTraitsIfNeeded(); v.setNeedsLayout(); v.layoutIfNeeded(); sharpen(v); v.layoutIfNeeded(); wait(0.1)
        let f = UIGraphicsImageRendererFormat(); f.scale = scale
        return UIGraphicsImageRenderer(bounds: v.bounds, format: f).image { v.layer.render(in: $0.cgContext) }
    }
    func save(_ size: CGSize, _ name: String, _ draw: @escaping (CGContext) -> Void) {
        let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.preferredRange = .standard
        try! UIGraphicsImageRenderer(size: size, format: f).pngData { draw($0.cgContext) }.write(to: images.appendingPathComponent(name)); say(name)
    }
    func words(_ s: String, _ size: CGFloat, _ weight: UIFont.Weight = .semibold, _ c: UIColor, middle p: CGPoint) {
        let t = NSAttributedString(string: s, attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: c]), z = t.size(); t.draw(at: CGPoint(x: p.x - z.width / 2, y: p.y - z.height / 2))
    }

    // 맥의 그림(today.png)과 같은 메모
    let d = Day(), book = Book(root: top.appendingPathComponent("memo"), device: "sample00"), z = CGSize(width: 393, height: 852)
    for (n, rows) in [(-3, [Row("주간 계획 세우기", .done), Row("도서관 책 반납", .done)]), (-1, [Row("택배 보내기", .todo), Row("운동 30분", .done)]), (0, [Row("오후 3시 팀 회의"), Row("발표 자료 고치기", .todo), Row("메일 답장하기", .todo), Row("점심 예약", .done), Row("장보기", .open), Row("퇴근길에 들르기", .note, 1), Row("우유", .todo, 1), Row("달걀", .done, 1), Row("읽을 글", .shut), Row("숨은 줄", .dot, 1), Row("화분에 물 주기", .dot)])] { book.edit(d + n, rows) }
    let desk = Desk(book: book); desk.view = Glass(); desk.viewDidLoad(); desk.view.frame = CGRect(origin: .zero, size: z); wait(0.3)
    let phone = shot(desk.view, 4), mac = UIImage(contentsOfFile: images.appendingPathComponent("today.png").path)!, ink = rgb(0x2C2814)

    save(CGSize(width: 1020, height: 860), "phone.png") { c in
        rgb(0xC3CFD9).setFill(); UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 1020, height: 860), cornerRadius: 14).fill()
        func shade(_ r: CGRect, _ radius: CGFloat) { c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: UIColor(white: 0, alpha: 0.26).cgColor); UIColor.black.setFill(); UIBezierPath(roundedRect: r, cornerRadius: radius).fill(); c.restoreGState() }
        let m = CGRect(x: 96, y: 146, width: 340, height: 500); shade(m.insetBy(dx: 1, dy: 1), 12); mac.draw(in: m); words("맥", 18, .semibold, ink, middle: CGPoint(x: m.midX, y: 822))
        // 아이폰: 화면을 k배로 줄여서 둘레와 함께 그린다
        let k: CGFloat = 0.86, x: CGFloat = 572, y: CGFloat = 38, frame = CGRect(x: x, y: y, width: z.width * k, height: z.height * k)
        shade(frame.insetBy(dx: -9, dy: -9), 56); c.saveGState(); UIBezierPath(roundedRect: frame, cornerRadius: 47).addClip(); phone.draw(in: frame)
        UIColor.black.setFill(); UIBezierPath(roundedRect: CGRect(x: frame.midX - 53, y: y + 10, width: 106, height: 31), cornerRadius: 15.5).fill()
        words("9:41", 15, .semibold, ink, middle: CGPoint(x: x + 54, y: y + 26)); var right = frame.maxX - 32
        for n in ["battery.100percent", "wifi"] { let i = UIImage(systemName: n, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .medium))!.withTintColor(ink, renderingMode: .alwaysOriginal); right -= i.size.width; i.draw(at: CGPoint(x: right, y: y + 26 - i.size.height / 2)); right -= 5 }
        UIBezierPath(roundedRect: CGRect(x: frame.midX - 60, y: frame.maxY - 11, width: 120, height: 4.4), cornerRadius: 2.2).fill(with: .normal, alpha: 0.85); c.restoreGState()
        words("아이폰", 18, .semibold, ink, middle: CGPoint(x: frame.midX, y: 822))
    }
    // 자판 위의 단추 줄
    let bar = ToolBar(desk.pad); bar.frame = CGRect(x: 0, y: 0, width: 440, height: 46); let strip = shot(bar, 4), edge = Look.size(6), w = (440 - edge * 2) / 7
    save(CGSize(width: 440, height: 78), "phone-keys.png") { _ in
        rgb(0xF8E384).setFill(); let shape = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: 440, height: 78), cornerRadius: 12); shape.fill(); shape.addClip(); strip.draw(at: CGPoint(x: 0, y: 4))
        for (i, s) in bar.tools.compactMap(\.accessibilityLabel).enumerated() { words(s, 11.5, .medium, ink, middle: CGPoint(x: edge + w * (CGFloat(i) + 0.5), y: 59)) }
    }
    finish()
}
