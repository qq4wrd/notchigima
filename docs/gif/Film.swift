import AppKit
import CoreImage.CIFilterBuiltins
@testable import MemoApp

// MARK: 움직임. `t`는 장면이 시작하고 지난 초, `a`는 움직이기 시작하는 때, `d`는 걸리는 시간이다.

func span(_ t: Double, _ a: Double, _ d: Double) -> CGFloat { CGFloat(min(1, max(0, (t - a) / d))) }
/// 빠르게 나와서 부드럽게 멈춘다
func glide(_ t: Double, _ a: Double, _ d: Double) -> CGFloat { 1 - pow(1 - span(t, a, d), 4) }
/// 부드럽게 출발해서 부드럽게 멈춘다
func sway(_ t: Double, _ a: Double, _ d: Double) -> CGFloat { let x = span(t, a, d); return x * x * x * (x * (x * 6 - 15) + 10) }
/// 조금 지나쳤다가 돌아온다
func spring(_ t: Double, _ a: Double, _ d: Double) -> CGFloat { let x = span(t, a, d) - 1; return 1 + 2.4 * x * x * x + 1.4 * x * x }
func mix(_ a: CGFloat, _ b: CGFloat, _ p: CGFloat) -> CGFloat { a + (b - a) * p }
/// 여러 곳을 차례로 지난다. `way`는 (도착하는 때, 자리)
func path(_ t: Double, _ way: [(Double, CGFloat)]) -> CGFloat {
    guard let i = way.lastIndex(where: { $0.0 <= t }) else { return way[0].1 }
    return i + 1 == way.count ? way[i].1 : mix(way[i].1, way[i + 1].1, sway(t, way[i].0, way[i + 1].0 - way[i].0))
}

/// 시간에 따라 그리는 장면을 이어 붙인다. 1초에 25장.
@MainActor final class Film {
    let size: NSSize, gif: Gif
    private let ctx: CGContext, g: NSGraphicsContext
    init(_ w: CGFloat, _ h: CGFloat, scale k: CGFloat = 2) {
        size = NSSize(width: w, height: h)
        let W = Int(w * k), H = Int(h * k)
        ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        ctx.scaleBy(x: k, y: k); ctx.interpolationQuality = .high
        g = NSGraphicsContext(cgContext: ctx, flipped: false); gif = Gif(W, H)
    }
    private func frame(_ cs: Int, _ back: UInt32, _ draw: () -> Void) {
        autoreleasepool {
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g
            color(back).setFill(); NSRect(origin: .zero, size: size).fill(); draw()
            NSGraphicsContext.restoreGraphicsState()
            gif.add(ctx.data!.assumingMemoryBound(to: UInt32.self), cs)
        }
    }
    /// 검은 장면은 64가지 색이면 충분하다. 앱이 나오는 장면은 그림자가 부드럽게 보이도록 더 쓴다.
    func scene(_ sec: Double, _ back: UInt32, shades: Int = 64, _ draw: (Double) -> Void) {
        gif.cut(shades)
        for i in 0..<Int((sec * 25).rounded()) { frame(4, back) { draw(Double(i) / 25) } }
    }
    /// 끝났다는 것을 알 수 있게 화면이 흐려져 사라지고 잠깐 빈다
    func close(_ back: UInt32 = 0) {
        let end = ctx.makeImage()!, n = 14
        gif.cut()
        for i in 1...n { frame(i == n ? 60 : 6, back) { group(alpha: 1 - sway(Double(i), 0, Double(n))) { pen.draw(end, in: NSRect(origin: .zero, size: size)) } } }
    }
}

// MARK: 그리기

@MainActor var pen: CGContext { NSGraphicsContext.current!.cgContext }

/// 안에서 그린 것을 한꺼번에 옅게, 작게, 기울여서, 옮겨서 그린다
@MainActor func group(alpha: CGFloat = 1, scale: CGFloat = 1, turn: CGFloat = 0, about p: NSPoint = .zero, dx: CGFloat = 0, dy: CGFloat = 0, _ draw: () -> Void) {
    guard alpha > 0.004, scale > 0.004 else { return }
    let c = pen
    c.saveGState(); c.translateBy(x: p.x + dx, y: p.y + dy); c.rotate(by: turn); c.scaleBy(x: scale, y: scale); c.translateBy(x: -p.x, y: -p.y)
    if alpha < 0.996 { c.setAlpha(alpha); c.beginTransparencyLayer(auxiliaryInfo: nil); draw(); c.endTransparencyLayer() } else { draw() }
    c.restoreGState()
}
/// 조금 작은 크기에서 튀어 오르며 나타난다
@MainActor func pop(_ t: Double, _ from: Double, _ d: Double = 0.3, about p: NSPoint, _ draw: () -> Void) { group(alpha: span(t, from, 0.1), scale: mix(0.7, 1, spring(t, from, d)), about: p, draw) }
@MainActor func box(_ r: NSRect, _ radius: CGFloat, _ v: UInt32, _ alpha: CGFloat = 1, shadow: CGFloat = 0) {
    let c = pen
    c.saveGState(); if shadow > 0 { c.setShadow(offset: CGSize(width: 0, height: -shadow * 0.3), blur: shadow, color: CGColor(gray: 0, alpha: 0.24)) }
    color(v, alpha).setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill(); c.restoreGState()
}
@MainActor func disc(_ p: NSPoint, _ radius: CGFloat, _ v: UInt32) { color(v).setFill(); NSBezierPath(ovalIn: NSRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)).fill() }

private func set(_ s: String, _ size: CGFloat, _ v: UInt32, _ w: NSFont.Weight) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: w), .foregroundColor: color(v), .kern: size > 26 ? -size * 0.022 : 0])
}
func width(_ s: String, _ size: CGFloat, _ w: NSFont.Weight = .heavy) -> CGFloat { CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(set(s, size, 0, w)), nil, nil, nil)) }
/// `p`는 글자의 세로 가운데. `align`이 0이면 왼쪽, 0.5면 가운데, 1이면 오른쪽을 맞춘다.
@MainActor func write(_ s: String, _ size: CGFloat, _ v: UInt32, at p: NSPoint, _ w: NSFont.Weight = .heavy, align: CGFloat = 0.5) {
    let l = CTLineCreateWithAttributedString(set(s, size, v, w)), n = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil))
    pen.textPosition = CGPoint(x: p.x - n * align, y: p.y - size * 0.355); CTLineDraw(l, pen)
}
/// 광고 아래에 붙는 것 같은 작고 옅은 글씨
@MainActor func fine(_ s: String, _ size: CGFloat, at p: NSPoint, align: CGFloat = 0.5, _ alpha: CGFloat = 1) { group(alpha: 0.42 * alpha) { write(s, size, 0, at: p, .regular, align: align) } }
/// 낱말이 하나씩 떠오르며 나타난다
@MainActor func rise(_ s: String, _ size: CGFloat, _ v: UInt32, at p: NSPoint, _ t: Double, _ from: Double, _ w: NSFont.Weight = .heavy, align: CGFloat = 0.5) {
    let whole = set(s, size, v, w), l = CTLineCreateWithAttributedString(whole), left = p.x - CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) * align
    var i = 0
    for (n, word) in s.components(separatedBy: " ").enumerated() {
        let k = (word as NSString).length, q = glide(t, from + Double(n) * 0.07, 0.42), x = left + CTLineGetOffsetForStringIndex(l, i, nil); i += k + 1
        group(alpha: q, dy: (q - 1) * size * 0.42) { pen.textPosition = CGPoint(x: x, y: p.y - size * 0.355); CTLineDraw(CTLineCreateWithAttributedString(set(word, size, v, w)), pen) }
    }
}
@MainActor func glyph(_ name: String, _ size: CGFloat, _ v: UInt32, at p: NSPoint) {
    let i = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(.init(pointSize: size, weight: .semibold).applying(.init(paletteColors: [color(v)])))!
    i.draw(in: NSRect(x: p.x - i.size.width / 2, y: p.y - i.size.height / 2, width: i.size.width, height: i.size.height))
}
@MainActor func photo(_ i: CGImage, _ r: NSRect, shadow: CGFloat = 0) {
    let c = pen
    c.saveGState(); if shadow > 0 { c.setShadow(offset: CGSize(width: 0, height: -shadow * 0.3), blur: shadow, color: CGColor(gray: 0, alpha: 0.24)) }
    c.draw(i, in: r); c.restoreGState()
}
@MainActor func arrow(at p: NSPoint, down: Bool = false, scale: CGFloat = 1.5) {
    if down { color(0x2F6FDE, 0.35).setFill(); NSBezierPath(ovalIn: NSRect(x: p.x - 20, y: p.y - 20, width: 40, height: 40)).fill() }
    let c = Stage.arrow; pen.draw(c.image, in: NSRect(x: p.x - c.hot.x * scale, y: p.y - (c.size.height - c.hot.y) * scale, width: c.size.width * scale, height: c.size.height * scale))
}

/// 따로 그려 두는 그림. 둘레에 번질 자리를 `edge`만큼 남긴다.
@MainActor func still(_ size: NSSize, edge: CGFloat = 0, _ draw: () -> Void) -> CGImage {
    let c = CGContext(data: nil, width: Int((size.width + edge * 2) * 2), height: Int((size.height + edge * 2) * 2), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: 2, y: 2); c.translateBy(x: edge, y: edge)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false); draw(); NSGraphicsContext.restoreGraphicsState()
    return c.makeImage()!
}
private let lens = CIContext(options: [.workingColorSpace: NSNull()])
/// 초점이 나간 것처럼 번지게 한다
func blurred(_ i: CGImage, _ radius: CGFloat) -> CGImage {
    guard radius > 0.3 else { return i }
    let f = CIFilter.gaussianBlur(), c = CIImage(cgImage: i); f.inputImage = c; f.radius = Float(radius * 2)
    return lens.createCGImage(f.outputImage!, from: c.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
}
