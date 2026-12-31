import AppKit
@testable import MemoApp

/// 위아래 모서리를 다르게 둥글린 네모
func slab(_ r: NSRect, top a: CGFloat, bottom b: CGFloat) -> NSBezierPath {
    let p = NSBezierPath(); p.move(to: NSPoint(x: r.midX, y: r.maxY))
    p.appendArc(from: NSPoint(x: r.maxX, y: r.maxY), to: NSPoint(x: r.maxX, y: r.minY), radius: a); p.appendArc(from: NSPoint(x: r.maxX, y: r.minY), to: NSPoint(x: r.minX, y: r.minY), radius: b)
    p.appendArc(from: NSPoint(x: r.minX, y: r.minY), to: NSPoint(x: r.minX, y: r.maxY), radius: b); p.appendArc(from: NSPoint(x: r.minX, y: r.maxY), to: NSPoint(x: r.maxX, y: r.maxY), radius: a)
    p.close(); return p
}

/// 노치 있는 맥북의 화면. 14인치 맥북 프로를 '텍스트 크게'(1147x745)로 쓸 때의 치수이고, 왼쪽 아래가 원점이다.
@MainActor enum Screen {
    static let size = NSSize(width: 1147, height: 745), bar: CGFloat = 28, hole = NSSize(width: 140, height: 24), black = color(0x17181A)

    /// 바탕 화면과 메뉴바. 이 앱의 체크 아이콘 가운데를 돌려준다.
    @discardableResult static func desktop() -> NSPoint {
        let ink = color(0x2C2C28), z = size, mid = z.height - bar / 2
        color(0xC3CFD9).setFill(); NSRect(origin: .zero, size: z).fill()
        color(0xF3F5F7).setFill(); NSRect(x: 0, y: z.height - bar, width: z.width, height: bar).fill()
        func text(_ s: String, _ x: CGFloat, _ w: NSFont.Weight, right: Bool = false) -> CGFloat {
            let t = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 13.5, weight: w), .foregroundColor: ink]), n = t.size()
            t.draw(at: NSPoint(x: right ? x - n.width : x, y: mid - n.height / 2)); return n.width
        }
        var x: CGFloat = 20; for (i, m) in ["문서", "파일", "편집", "보기", "윈도우", "도움말"].enumerated() { x += text(m, x, i == 0 ? .bold : .medium) + 18 }
        // 오른쪽부터: 시계, 제어 센터, 검색, Wi-Fi, 배터리, 한글 입력기, 소리, 그리고 이 앱
        let clock = DateFormatter(); clock.locale = Locale(identifier: "ko_KR"); clock.dateFormat = "M월 d일 (E) '오후 2:40'"
        x = z.width - 14; x -= text(clock.string(from: Date()), x, .medium, right: true) + 24
        for name in ["switch.2", "magnifyingglass", "wifi", "battery.75", "한", "speaker.wave.2.fill"] {
            if name == "한" {
                let r = NSRect(x: x - 9, y: mid - 7.5, width: 18, height: 15), t = NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: 10.5, weight: .bold), .foregroundColor: color(0xF3F5F7)])
                ink.setFill(); NSBezierPath(roundedRect: r, xRadius: 3.5, yRadius: 3.5).fill(); t.draw(at: NSPoint(x: r.midX - t.size().width / 2, y: r.midY - t.size().height / 2))
            } else {
                let i = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(.init(pointSize: 13.5, weight: .medium).applying(.init(paletteColors: [ink])))!
                i.draw(in: NSRect(x: x - i.size.width / 2, y: mid - i.size.height / 2, width: i.size.width, height: i.size.height))
            }
            x -= 35
        }
        ink.setStroke(); let b = NSPoint(x: x - 9, y: mid - 9), box = NSBezierPath(roundedRect: NSRect(x: b.x + 2.75, y: b.y + 2.75, width: 12.5, height: 12.5), xRadius: 3, yRadius: 3), tick = NSBezierPath()
        tick.move(to: NSPoint(x: b.x + 5.9, y: b.y + 8.7)); tick.line(to: NSPoint(x: b.x + 8.1, y: b.y + 6.5)); tick.line(to: NSPoint(x: b.x + 12.2, y: b.y + 11.2))
        for p in [box, tick] { p.lineWidth = 1.5; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke() }
        return NSPoint(x: x, y: mid)
    }
    /// 노치. 위쪽 테두리에 조금 겹치게 그려서 이음선이 남지 않게 한다.
    static func notch() {
        let l = (size.width - hole.width) / 2, r = l + hole.width, t = size.height, n = t - hole.height, p = NSBezierPath()
        p.move(to: NSPoint(x: l - 5, y: t)); p.appendArc(from: NSPoint(x: l, y: t), to: NSPoint(x: l, y: n), radius: 5); p.appendArc(from: NSPoint(x: l, y: n), to: NSPoint(x: r, y: n), radius: 9)
        p.appendArc(from: NSPoint(x: r, y: n), to: NSPoint(x: r, y: t), radius: 9); p.appendArc(from: NSPoint(x: r, y: t), to: NSPoint(x: r + 5, y: t), radius: 5); p.line(to: NSPoint(x: r + 5, y: t + 6)); p.line(to: NSPoint(x: l - 5, y: t + 6)); p.close()
        black.setFill(); p.fill()
    }
    /// 메모가 열리는 자리. `Desk.place`와 같이 아이콘 가운데에 맞추고 메뉴바에서 6pt 아래에 둔다.
    static func place(_ z: NSSize, under icon: NSPoint) -> NSRect { NSRect(x: min(max(icon.x - z.width / 2, 8), size.width - z.width - 8), y: size.height - bar - 6 - z.height, width: z.width, height: z.height) }
}

/// 맥북 한 대. `at`은 화면이 놓이는 자리, `k`는 화면을 줄인 배율이다.
@MainActor struct Laptop {
    let at: NSRect, k: CGFloat
    init(at p: NSPoint, width: CGFloat) { k = width / Screen.size.width; at = NSRect(x: p.x, y: p.y, width: width, height: Screen.size.height * k) }
    func out(_ p: NSPoint) -> NSPoint { NSPoint(x: at.minX + p.x * k, y: at.minY + p.y * k) }
    func out(_ r: NSRect) -> NSRect { NSRect(origin: out(r.origin), size: NSSize(width: r.width * k, height: r.height * k)) }
    /// 화면 안은 `Screen`의 치수로 그린다
    func draw(_ inside: () -> Void) {
        let c = NSGraphicsContext.current!.cgContext, base = NSRect(x: at.minX - 38, y: at.minY - 21, width: at.width + 76, height: 13), lid = at.insetBy(dx: -8, dy: -8)
        c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -5), blur: 16, color: CGColor(gray: 0, alpha: 0.22)); color(0xCFD2D6).setFill(); slab(base, top: 2, bottom: 10).fill(); c.restoreGState()
        color(0xAEB2B7).setFill(); slab(NSRect(x: base.midX - 54, y: base.maxY - 5, width: 108, height: 5), top: 0.5, bottom: 4.5).fill()
        slab(lid.insetBy(dx: -1.5, dy: 0).offsetBy(dx: 0, dy: 1.5), top: 17, bottom: 1).fill()
        Screen.black.setFill(); slab(lid, top: 15.5, bottom: 1).fill()
        c.saveGState(); slab(at, top: 8, bottom: 0.5).addClip(); c.translateBy(x: at.minX, y: at.minY); c.scaleBy(x: k, y: k); inside(); c.restoreGState()
        c.saveGState(); c.translateBy(x: at.minX, y: at.minY); c.scaleBy(x: k, y: k); Screen.notch(); c.restoreGState()
    }
}

/// 열기: 전체 화면에서 노치 옆 아이콘으로 여는 모습
@MainActor func opening(_ tmp: URL) -> Gif {
    let W: CGFloat = 800, mac = Laptop(at: NSPoint(x: 50, y: 128), width: 700); var spot = NSPoint.zero
    let s = Stage(W, 128 + mac.at.height + 24, caption: 52) {
        color(0xECECE7).setFill(); NSRect(x: 0, y: 0, width: W, height: 700).fill()
        mac.draw {
            spot = Screen.desktop()
            NSGraphicsContext.current!.cgContext.scaleBy(x: 1.2, y: 1.2)          // 쓰고 있던 앱
            document(NSRect(x: 48, y: 40, width: 700, height: 510), title: 26, margin: 30, picture: NSRect(x: 372, y: 70, width: 346, height: 390), text: NSRect(x: 78, y: 60, width: 262, height: 400))
        }
    }
    let z = NSSize(width: 340, height: 390), icon = mac.out(spot), k = mac.k
    s.banner = true; s.zoom = k; s.place = mac.out(Screen.place(z, under: spot))
    let desk = rig([(0, [Row("오후 3시 팀 회의"), Row("점심 예약", .done), Row("발표 자료 고치기", .todo), Row("메일 답장하기", .todo)])], z, tmp), a = Show(desk, s)
    let away = mac.out(NSPoint(x: 330, y: 250)), hit = NSPoint(x: icon.x + 2, y: icon.y - 3)
    func ring(_ times: Int) {
        for _ in 0..<times { for i in 0..<15 { let t = CGFloat(i) / 14, r = 8 + 17 * t; s.over = { c in c.setStrokeColor(color(0x2F6FDE, 1 - t * t).cgColor); c.setLineWidth(3 - t); c.strokeEllipse(in: CGRect(x: icon.x - r, y: icon.y - r, width: r * 2, height: r * 2)) }; s.frame(0.05) } }
        s.over = nil
    }
    func gone() { s.memo = nil; s.caret = nil }

    s.cursor = away; s.frame(0.8)
    a.say([], "노치 옆 체크 아이콘"); ring(2); s.frame(0.2)
    a.say([], "누르면 바로 아래에 열림"); a.move(hit, 0.8); s.frame(0.35)
    s.down = true; s.over = { c in c.setFillColor(CGColor(gray: 0, alpha: 0.13)); c.addPath(CGPath(roundedRect: CGRect(x: icon.x - 15 * k, y: icon.y - 12 * k, width: 30 * k, height: 24 * k), cornerWidth: 5 * k, cornerHeight: 5 * k, transform: nil)); c.fillPath() }; s.frame(0.14)
    s.down = false; s.over = nil; a.fade([0.2, 0.55, 0.85, 1]); a.hold(1.5)
    a.say([], "바로 적기"); a.enter(); a.type("장보기"); a.hold(1.2)
    precondition(a.pad.rows.last == Row("장보기", .todo), "unexpected rows: \(a.pad.rows)")
    a.say([], "다른 곳을 누르면 닫힘"); a.move(away, 0.7); s.frame(0.3)
    s.down = true; s.frame(0.12); a.fade([0.6, 0.25]); s.down = false; gone(); s.frame(1)
    a.say(["⌥", "⇧", "T"], "어느 앱에서든 열고 닫기"); s.frame(0.6)
    s.lit = [0, 1, 2]; a.fade([0.2, 0.55, 0.85, 1]); a.snap(0.1); s.lit = []; a.hold(1.4)
    s.lit = [0, 1, 2]; a.fade([0.6, 0.25]); gone(); s.frame(0.16); s.lit = []; s.frame(1)
    s.close()
    return s.gif
}
