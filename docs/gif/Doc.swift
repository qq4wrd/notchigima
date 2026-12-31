import AppKit
@testable import MemoApp

/// 메모 뒤에 놓이는 다른 앱의 창: 글과 그림이 있는 문서. 메모가 놓이는 쪽에는 그림을 두어서, 비치는 정도가 바로 보이고 글자끼리 겹치지 않는다.
@MainActor func document(_ r: NSRect, title: CGFloat, margin: CGFloat, picture: NSRect, text: NSRect? = nil) {
    let c = NSGraphicsContext.current!.cgContext
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -8), blur: 26, color: CGColor(gray: 0, alpha: 0.2))
    color(0xFFFFFF).setFill(); NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10).fill(); c.restoreGState()
    for (i, v) in [0xE8837A, 0xE9BE5E, 0x7CC47F].enumerated() { color(UInt32(v)).setFill(); NSBezierPath(ovalIn: NSRect(x: r.minX + 14 + CGFloat(i) * 17, y: r.maxY - 22, width: 10, height: 10)).fill() }
    NSAttributedString(string: "여행 계획", attributes: [.font: NSFont.systemFont(ofSize: title, weight: .bold), .foregroundColor: color(0x33383D)]).draw(at: NSPoint(x: r.minX + margin, y: r.maxY - 32 - title * 1.35))
    if let text {
        let p = NSMutableParagraphStyle(); p.paragraphSpacing = 11; p.minimumLineHeight = 22; p.maximumLineHeight = 22; p.lineBreakStrategy = .hangulWordPriority
        NSAttributedString(string: """
            첫날은 점심 전에 도착해서 짐을 맡기고 호숫가를 한 바퀴 걷습니다.
            둘째 날은 아침 일찍 산에 오르고, 내려오는 길에 시장에 들릅니다.
            마지막 날은 늦은 아침을 먹고 기차를 탑니다.
            """, attributes: [.font: NSFont.systemFont(ofSize: 13.5), .foregroundColor: color(0x596067), .paragraphStyle: p]).draw(with: text, options: [.usesLineFragmentOrigin])
    }
    scenery(picture, round: 7)
}

/// 산과 해가 있는 풍경
@MainActor func scenery(_ r: NSRect, round: CGFloat = 0, sun: (CGFloat, CGFloat) = (0.27, 0.76), size: CGFloat = 0.2, tall: CGFloat = 1) {
    let c = NSGraphicsContext.current!.cgContext
    c.saveGState(); NSBezierPath(roundedRect: r, xRadius: round, yRadius: round).addClip()
    func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
    func ridge(_ v: UInt32, _ q: [(CGFloat, CGFloat)]) { let b = NSBezierPath(); b.move(to: at(0, 0)); for (x, y) in q { b.line(to: at(x, y * tall)) }; b.line(to: at(1, 0)); b.close(); color(v).setFill(); b.fill() }
    color(0xBFE0F2).setFill(); r.fill()
    let d = r.height * size, o = at(sun.0, sun.1); color(0xF08A4B).setFill(); NSBezierPath(ovalIn: NSRect(x: o.x - d / 2, y: o.y - d / 2, width: d, height: d)).fill()
    ridge(0x83AAC8, [(0, 0.42), (0.16, 0.56), (0.32, 0.43), (0.58, 0.84), (0.8, 0.5), (1, 0.68)])
    ridge(0x4A7A9E, [(0, 0.24), (0.3, 0.52), (0.5, 0.29), (0.76, 0.55), (1, 0.27)])
    ridge(0x6FAE78, [(0, 0.2), (0.35, 0.14), (0.7, 0.2), (1, 0.13)])
    c.restoreGState()
}

/// 투명도 세 단계를 나란히 보여 주는 그림 (opacity.png)
@MainActor func opacities(_ tmp: URL, _ file: URL) throws {
    let W: CGFloat = 1020, H: CGFloat = 316, z = NSSize(width: 236, height: 176)
    let desk = rig([(0, [Row("오후 3시 팀 회의"), Row("발표 자료 고치기", .todo), Row("메일 답장하기", .todo), Row("점심 예약", .done), Row("화분에 물 주기", .dot)])], NSSize(width: 340, height: 320), tmp)
    let a = Show(desk, plain(10, 10, .zero)); a.focus = false
    desk.minimize(); desk.panel.setFrame(NSRect(origin: .zero, size: z), display: false); spin(0.2)
    let shots = ([18, 19, 20] as [UInt16]).map { code -> (CGImage, CGFloat) in precondition(desk.panel.keys(Show.key(code))); spin(0.1); return (a.shot(), desk.paper.opacity) }
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * 2), pixelsHigh: Int(H * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
    r.size = NSSize(width: W, height: H)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); let c = NSGraphicsContext.current!.cgContext
    color(0xC3CFD9).setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: W, height: H), xRadius: 14, yRadius: 14).fill()
    for (i, (m, v)) in shots.enumerated() {
        let x = 24 + CGFloat(i) * 330
        document(NSRect(x: x, y: 64, width: 270, height: 230), title: 15, margin: 18, picture: NSRect(x: x + 18, y: 82, width: 234, height: 150))
        c.saveGState()
        if v > 0.95 { c.setShadow(offset: CGSize(width: 0, height: -8), blur: 26, color: CGColor(gray: 0, alpha: 0.26)) }
        c.draw(m, in: NSRect(x: x + 76, y: 78, width: z.width, height: z.height)); c.restoreGState()
        let t = NSAttributedString(string: ["⌘1  흐리게", "⌘2  중간", "⌘3  진하게"][i], attributes: [.font: NSFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: color(0x2C2C28)])
        t.draw(at: NSPoint(x: x + 156 - t.size().width / 2, y: 22))
    }
    NSGraphicsContext.restoreGraphicsState()
    try r.representation(using: .png, properties: [:])!.write(to: file)
    print("opacity", "\(r.pixelsWide)x\(r.pixelsHigh)", shots.map { String(format: "%.2f", $0.1) })
}
