#if os(macOS)
import AppKit
import MemoCore
#else
import UIKit
#endif

/// 색, 글꼴, 치수, 그림. 맥 앱과 아이폰 앱이 함께 쓴다. 여기서 쓰는 맥의 이름(NSColor 등)은 `iPhone/Names.swift`가 아이폰의 것에 이어 준다.
enum Look {
    #if os(macOS)
    static let unit: CGFloat = 1
    #else
    /// 맥의 치수에 곱할 배율. 아이폰은 글자가 조금 더 크고, 설정에서 고른 글자 크기를 따라간다.
    static let unit: CGFloat = min(1.6, UIFontMetrics.default.scaledValue(for: 17) / 15)
    #endif
    static func size(_ n: CGFloat) -> CGFloat { (n * unit).rounded() }

    static let paper = pair(0xFDF2B0, 0x2B281B), band = pair(0xF8E384, 0x363120)
    static let ink = pair(0x2C2814, 0xF3ECCA), dim = pair(0x6F6430, 0xB0A67D)
    static let font = NSFont.systemFont(ofSize: 15 * unit), small = NSFont.systemFont(ofSize: 13 * unit)
    static let line = size(25), base = size(18)                             // 줄 높이, 줄 위에서 글자 밑선까지
    static let step = size(24), gutter = size(25)                           // 들여쓰기 한 단계, 체크박스 자리

    private static func pair(_ light: UInt32, _ dark: UInt32) -> NSColor {
        func rgb(_ v: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
        let day = rgb(light), night = rgb(dark)
        #if os(macOS)
        return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? night : day }
        #else
        return UIColor { $0.userInterfaceStyle == .dark ? night : day }
        #endif
    }

    /// 지금 화면(밝음, 어두움)에 맞는 실제 색
    static func solid(_ c: NSColor) -> NSColor {
        #if os(macOS)
        return c.usingColorSpace(.sRGB) ?? c
        #else
        return c.resolvedColor(with: .current)
        #endif
    }
    /// 마우스를 올렸거나 누른 자리를 옅게 칠한다
    static func tint(_ rect: NSRect, _ radius: CGFloat, _ strength: CGFloat) {
        solid(ink).withAlphaComponent(strength).setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
    /// 맥의 치수로 그리는 그림을 `p`를 왼쪽 위로 삼아 `unit`배로 그린다
    private static func scaled(at p: NSPoint, _ draw: () -> Void) {
        #if os(macOS)
        let pen = NSGraphicsContext.current?.cgContext
        #else
        let pen = UIGraphicsGetCurrentContext()
        #endif
        pen?.saveGState(); pen?.translateBy(x: p.x, y: p.y); pen?.scaleBy(x: unit, y: unit)
        draw()
        pen?.restoreGState()
    }

    // MARK: 메모의 한 줄

    static func style(_ kind: Kind = .text, _ indent: Int = 0) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = line; p.maximumLineHeight = line
        p.lineBreakStrategy = .hangulWordPriority
        p.defaultTabInterval = size(28)
        if kind != .text {
            // 토글 안의 글은 표시가 없으므로 토글 제목과 같은 자리에서 시작한다. 마지막 들여쓰기 탭을 조금 앞에 세워서 숨은 표시 글자가 들어갈 자리를 남긴다.
            var stops: [CGFloat] = []
            for i in 0..<indent { stops.append(CGFloat(i + 1) * step) }
            let left = CGFloat(indent) * step + (kind == .note ? gutter - step : gutter)
            if kind == .note, indent > 0 { stops[indent - 1] -= size(10) }
            stops.append(left)
            p.headIndent = left
            p.tabStops = stops.map { NSTextTab(textAlignment: .left, location: $0) }
        }
        return [.font: font, .foregroundColor: kind == .done || kind == .moved ? dim : ink, .paragraphStyle: p]
    }
    /// 줄 앞에 숨겨 둔 표시 글자
    static let hidden: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 1), .foregroundColor: NSColor.clear]
    static let struck: [NSAttributedString.Key: Any] = [.strikethroughStyle: NSUnderlineStyle.single.rawValue, .strikethroughColor: dim]

    /// 한 줄을 모양까지 갖춰서
    static func row(_ r: Row) -> NSAttributedString {
        let out = NSMutableAttributedString(string: Script.prefix(r.kind, r.indent) + r.text, attributes: style(r.kind, r.indent))
        let body = out.length - (r.text as NSString).length
        if r.kind != .text { out.addAttributes(hidden, range: NSRange(location: body - 2, length: 1)) }
        if r.kind == .done { out.addAttributes(struck, range: NSRange(location: body, length: out.length - body)) }
        return out
    }

    private static func line(_ points: [(CGFloat, CGFloat)], _ width: CGFloat) {
        let l = NSBezierPath()
        for (i, q) in points.enumerated() { let to = NSPoint(x: q.0, y: q.1); if i == 0 { l.move(to: to) } else { l.line(to: to) } }
        l.lineWidth = width; l.lineCapStyle = .round; l.lineJoinStyle = .round; l.stroke()
    }
    /// 체크박스, 불릿, 화살표, 토글의 세모를 그린다. `p`는 줄의 왼쪽 위이고 아래로 갈수록 y가 크다. `hot`은 마우스를 올린 상태다.
    static func draw(_ kind: Kind, at p: NSPoint, hot: Bool = false) {
        scaled(at: NSPoint(x: p.x, y: p.y + base - 18 * unit)) {                            // 글자 밑선에 맞춘다
            switch kind {
            case .text, .note: break
            case .open, .shut:
                if hot { tint(NSRect(x: -0.5, y: 3.2, width: 19, height: 19), 5, 0.09) }
                let open: [NSPoint] = [NSPoint(x: 4.9, y: 10.2), NSPoint(x: 13.1, y: 10.2), NSPoint(x: 9, y: 16.2)], shut: [NSPoint] = [NSPoint(x: 6.4, y: 8.6), NSPoint(x: 6.4, y: 16.8), NSPoint(x: 12.4, y: 12.7)]
                let t = NSBezierPath(), corners = kind == .open ? open : shut
                t.move(to: corners[0]); t.line(to: corners[1]); t.line(to: corners[2]); t.close(); t.lineWidth = 1.6; t.lineJoinStyle = .round
                (hot ? ink : dim).set(); t.fill(); t.stroke()
            case .dot: ink.set(); NSBezierPath(ovalIn: NSRect(x: 6.5, y: 10, width: 5, height: 5)).fill()
            case .moved: dim.set(); line([(3, 12.7), (14, 12.7)], 1.4); line([(10, 8.7), (14, 12.7), (10, 16.7)], 1.4)
            case .todo, .done:
                let box = NSBezierPath(roundedRect: NSRect(x: 1.7, y: 5.4, width: 14.6, height: 14.6), xRadius: 4, yRadius: 4)
                (hot && kind == .todo ? ink : dim).set(); box.lineWidth = 1.4; box.stroke()
                if kind == .done { box.fill(); paper.set(); line([(5.4, 12.9), (8, 15.5), (12.8, 9.9)], 1.7) }
            }
        }
    }

    // MARK: 제목과 한 주 보기

    /// 위쪽 제목. `week`는 한 주를 모아 볼 때 그 주의 월요일이다.
    static func title(_ day: Day, week: Day?, today: Day, alarm: Bool) -> NSAttributedString {
        let out = NSMutableAttributedString(string: week.map { "\($0.short) – \(($0 + 6).short)" } ?? day.title(from: today), attributes: [.font: NSFont.systemFont(ofSize: 15 * unit, weight: .semibold), .foregroundColor: ink])
        let note = alarm ? "저장 안 됨" : week != nil ? "" : day == today + 1 ? "내일" : day == today + -1 ? "어제" : ""
        out.append(NSAttributedString(string: note.isEmpty ? "" : "  " + note, attributes: [.font: small, .foregroundColor: dim]))
        return out
    }
    /// 작은 제목: 한 주 보기의 날짜, 남은 일
    static func head(_ s: String) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 13 * unit, weight: .semibold), .foregroundColor: dim]) }

    /// 한 주에 적은 것을 날짜별로. 접은 토글은 접힌 채로 보인다. `days`에는 하루치가 들어간 자리와 그 제목의 자리가 들어 있다.
    static func week(_ monday: Day, today: Day, page: (Day) -> Page) -> (text: NSAttributedString, days: [(day: Day, all: NSRange, head: NSRange)]) {
        let out = NSMutableAttributedString(string: "")
        var days: [(day: Day, all: NSRange, head: NSRange)] = []
        for d in (0..<7).map({ monday + $0 }) where page(d).written {
            if out.length > 0 { out.append(NSAttributedString(string: "\n\n", attributes: style())) }
            let from = out.length
            out.append(head(d.title(from: today)))
            let title = NSRange(location: from, length: out.length - from)
            for r in Script.shown(page(d).rows) where !r.blank { out.append(NSAttributedString(string: "\n", attributes: style())); out.append(row(r)) }
            days.append((d, NSRange(location: from, length: out.length - from), title))
        }
        return (out, days)
    }

    // MARK: 하단의 날짜

    /// 날짜 하나, 또는 한 주를 넘기는 화살표
    enum Face { case day(Day), back, next }
    /// `width`는 칸의 너비. `hot`은 마우스를 올린 상태, `shade`는 동그라미를 얼마나 진하게 칠할지
    static func draw(_ face: Face, width: CGFloat, selected: Bool, today: Bool, marked: Bool, hot: Bool, shade: CGFloat) {
        scaled(at: .zero) {
            let x = width / unit / 2, y: CGFloat = 28, ring = NSRect(x: x - 11.5, y: y - 11.5, width: 23, height: 23), letters: CGFloat = 13 * 0.9
            func put(_ s: String, _ f: NSFont, _ c: NSColor, _ y: CGFloat) {
                let t = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c]), z = t.size()
                t.draw(at: NSPoint(x: x - z.width / 2, y: y - z.height / 2))
            }
            switch face {
            case .day(let d):
                put(Day.names[d.weekday], NSFont.systemFont(ofSize: letters), dim, 9)
                if selected { ink.setFill(); NSBezierPath(ovalIn: ring).fill() }
                else {
                    if shade > 0 { tint(ring, 11.5, shade) }
                    if today { dim.setStroke(); let o = NSBezierPath(ovalIn: ring.insetBy(dx: 0.7, dy: 0.7)); o.lineWidth = 1.4; o.stroke() }
                }
                put(String(d.ymd.day), NSFont.monospacedDigitSystemFont(ofSize: letters, weight: .medium), selected ? paper : ink, y)
                if marked { dim.setFill(); NSBezierPath(ovalIn: NSRect(x: x - 1.8, y: 42, width: 3.6, height: 3.6)).fill() }
            case .back, .next:
                if shade > 0 { tint(ring, 11.5, shade) }
                var way: CGFloat = 2.2; if case .next = face { way = -way }
                (hot ? ink : dim).setStroke(); line([(x + way, y - 4.6), (x - way, y), (x + way, y + 4.6)], 1.5)
            }
        }
    }

    // MARK: 남은 일

    private static func words(_ s: String, _ color: NSColor) -> NSAttributedString {
        let p = NSMutableParagraphStyle(); p.lineBreakStrategy = .hangulWordPriority; p.lineSpacing = 3 * unit
        return NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: p])
    }
    private static let left = size(31)                                      // 아래 메모의 체크박스 줄과 글 시작을 맞춘다
    /// 남은 일 한 줄의 높이
    static func height(pick s: String, width: CGFloat) -> CGFloat {
        ceil(words(s, ink).boundingRect(with: NSSize(width: width - left - 6, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height) + size(6)
    }
    static func draw(pick s: String, in r: NSRect, hot: Bool) {
        let plus = words("+", hot ? ink : dim), top = size(3)
        plus.draw(at: NSPoint(x: size(15) - plus.size().width / 2, y: top))
        words(s, ink).draw(with: NSRect(x: left, y: top, width: r.width - left - 6, height: r.height - top), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }
}

/// 줄 높이를 언제나 같게 맞추고(한글과 영문이 섞여도 흔들리지 않는다), 목록 줄 앞에 표시를 그린다
final class MarkLayout: NSLayoutManager, NSLayoutManagerDelegate {
    var hot = -1            // 마우스를 올린 체크박스나 세모가 있는 줄의 시작 위치
    func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>, lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange) -> Bool {
        lineFragmentRect.pointee.size.height = Look.line
        lineFragmentUsedRect.pointee.size.height = Look.line
        baselineOffset.pointee = Look.base
        return true
    }
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let text = textStorage?.string else { return }
        let s = text as NSString
        enumerateLineFragments(forGlyphRange: glyphsToShow) { rect, _, _, glyphs, _ in
            let i = self.characterIndexForGlyph(at: glyphs.location), p = Editing.para(at: i, in: s)
            if p.item, i == p.start { Look.draw(p.kind, at: NSPoint(x: origin.x + rect.minX + CGFloat(p.indent) * Look.step, y: origin.y + rect.minY), hot: i == self.hot) }
        }
    }
}
