import AppKit

/// DMG를 열면 보이는 창의 바탕. 앱과 Applications 폴더의 아이콘은 Finder가 그 위에 올린다. 자리는 Resources/dmg/settings.py에 적는다.
/// 창보다 조금 크게 그린다. 제목 막대의 높이가 macOS마다 달라도 빈 곳이 생기지 않는다.
@MainActor func backdrop(_ out: URL) throws {
    let W: CGFloat = 640, H: CGFloat = 460, ink: UInt32 = 0x2C2814, soft: UInt32 = 0x6F6430
    func top(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: H - y) }          // 창의 왼쪽 위에서 잰 자리
    let big = still(NSSize(width: W, height: H)) {
        color(0xFFFCF0).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
        write("Applications 폴더로 끌어 놓기", 24, ink, at: top(W / 2, 46))
        let a = NSBezierPath(); a.move(to: top(270, 164)); a.line(to: top(366, 164)); a.move(to: top(348, 146)); a.line(to: top(367, 164)); a.line(to: top(348, 182))
        a.lineWidth = 7; a.lineCapStyle = .round; a.lineJoinStyle = .round; color(0xF0C94A).setStroke(); a.stroke()

        box(NSRect(x: 36, y: H - 388, width: W - 72, height: 104), 16, 0xFDF2B0)
        write("처음 열 때 한 번만", 16, ink, at: top(W / 2, 312), .bold)
        let steps = ["경고 창에서 완료", "시스템 설정 → 개인정보 보호 및 보안", "그래도 열기"], gap: CGFloat = 20, dot: CGFloat = 28
        var x = (W - steps.reduce(-gap) { $0 + width($1, 14, .semibold) + dot + gap }) / 2
        for (i, s) in steps.enumerated() {
            disc(top(x + 10, 353), 10, soft); write("\(i + 1)", 13, 0xFFFFFF, at: top(x + 10, 353), .bold)
            write(s, 14, ink, at: top(x + dot, 353), .semibold, align: 0); x += width(s, 14, .semibold) + dot + gap
        }
    }
    let small = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    small.interpolationQuality = .high; small.draw(big, in: NSRect(x: 0, y: 0, width: W, height: H))
    for (i, name) in [(small.makeImage()!, "background.png"), (big, "background@2x.png")] { try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name)) }
}
