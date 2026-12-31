import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
@testable import MemoApp

func color(_ v: UInt32, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a) }
func spin(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

/// 장면 한 장을 그린다: 바탕, 메모, 커서, 누른 키
@MainActor final class Stage {
    let size: NSSize, gif: Gif
    private let ctx: CGContext, g: NSGraphicsContext, line: CGFloat
    private var back: CGImage!, owed = 0.0
    var memo: CGImage?, place = NSRect.zero, zoom: CGFloat = 1, alpha: CGFloat = 1, shade = true, over: ((CGContext) -> Void)?
    var caret: NSRect?, caretAlpha: CGFloat = 1, cursor: NSPoint?, hand = false, down = false, words = NSRect.zero          // words: 글을 적는 자리. 여기서는 커서가 I 모양이다
    var keys: [String] = [], lit: Set<Int> = [], note = "", banner = false          // banner: 자막을 크게, 어두운 바탕 위에

    init(_ w: CGFloat, _ h: CGFloat, caption: CGFloat, _ paint: () -> Void) {
        size = NSSize(width: w, height: h); line = caption
        let W = Int(w * 2), H = Int(h * 2)
        ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        ctx.scaleBy(x: 2, y: 2); ctx.interpolationQuality = .high; g = NSGraphicsContext(cgContext: ctx, flipped: false); gif = Gif(W, H)
        draw(paint); back = ctx.makeImage()
    }
    private func draw(_ body: () -> Void) { NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g; body(); NSGraphicsContext.restoreGraphicsState() }

    func frame(_ sec: Double) {
        draw {
            ctx.draw(back, in: NSRect(origin: .zero, size: size))
            if let memo, alpha > 0 {
                ctx.saveGState(); ctx.setAlpha(alpha); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                if shade { ctx.setShadow(offset: CGSize(width: 0, height: -10 * zoom), blur: 34 * zoom, color: CGColor(gray: 0, alpha: 0.26)) }
                ctx.draw(memo, in: place)
                ctx.endTransparencyLayer(); ctx.restoreGState()
            }
            over?(ctx)
            if let caret { color(0x2C2814, caretAlpha * alpha).setFill(); caret.fill(using: .sourceOver) }
            caption(); pointer()
        }
        owed += sec * 100
        let cs = max(2, Int(owed.rounded())); owed -= Double(cs)
        gif.add(ctx.data!.assumingMemoryBound(to: UInt32.self), cs)
    }

    /// 끝났다는 것을 알 수 있게, 화면이 서서히 흐려져 사라지고 잠깐 빈다. 되풀이될 때 어디가 처음인지 보인다.
    func close(_ blank: UInt32 = 0xECECE7) {
        let end = ctx.makeImage()!, n = 12
        gif.cut()
        for i in 1...n {
            let p = CGFloat(i) / CGFloat(n), a = 1 - p * p * (3 - 2 * p)
            draw { color(blank).setFill(); NSRect(origin: .zero, size: size).fill(); ctx.saveGState(); ctx.setAlpha(a); if a > 0 { ctx.draw(end, in: NSRect(origin: .zero, size: size)) }; ctx.restoreGState() }
            gif.add(ctx.data!.assumingMemoryBound(to: UInt32.self), i == n ? 50 : 7)
        }
    }

    private func caption() {
        guard !keys.isEmpty || !note.isEmpty else { return }
        let k: CGFloat = banner ? 1.6 : 1, u = 30 * k
        let f = NSFont.systemFont(ofSize: 15 * k, weight: banner ? .semibold : .medium), t = NSAttributedString(string: note, attributes: [.font: NSFont.systemFont(ofSize: 15 * k, weight: banner ? .bold : .semibold), .foregroundColor: color(banner ? 0xFFFFFF : 0x3A3A36)])
        let widths = keys.map { max(u, (NSAttributedString(string: $0, attributes: [.font: f]).size().width + 20 * k).rounded()) }
        let gap: CGFloat = keys.isEmpty || note.isEmpty ? 0 : 6 * k, total = widths.reduce(0) { $0 + $1 + 6 * k } + gap + t.size().width
        var x = ((size.width - total) / 2).rounded()
        if banner { let r = NSRect(x: x - 30, y: line - 34, width: total + 60, height: 68); color(0x2C2814).setFill(); NSBezierPath(roundedRect: r, xRadius: 34, yRadius: 34).fill() }
        for (i, key) in keys.enumerated() {
            let r = NSRect(x: x, y: line - u / 2, width: widths[i], height: u)
            keycap(key, r, down: lit.contains(i), f, dark: banner); x += widths[i] + 6 * k
        }
        t.draw(at: NSPoint(x: x + gap, y: line - t.size().height / 2))
    }
    private func pointer() {
        guard let p = cursor else { return }
        if down { color(0x2F6FDE, 0.3).setFill(); NSBezierPath(ovalIn: NSRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)).fill() }
        let c = hand ? Stage.finger : words.contains(p) ? Stage.beam : Stage.arrow
        ctx.draw(c.image, in: NSRect(x: p.x - c.hot.x, y: p.y - c.size.height + c.hot.y, width: c.size.width, height: c.size.height))
    }
    static let arrow = plain(.arrow, white: false)
    private static let finger = plain(.pointingHand, white: true), beam = plain(.iBeam, white: false)
    /// 이 맥의 포인터 색 설정과 상관없이, 화살표는 검은색에 흰 테두리, 손은 흰색에 검은 테두리로 바꾼다
    private static func plain(_ c: NSCursor, white: Bool) -> (image: CGImage, size: NSSize, hot: NSPoint) {
        let z = c.image.size, W = Int((z.width * 2).rounded()), H = Int((z.height * 2).rounded())
        let x = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: x, flipped: false)
        c.image.draw(in: NSRect(x: 0, y: 0, width: W, height: H), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let px = x.data!.assumingMemoryBound(to: UInt8.self)
        for i in 0..<W * H {
            let a = Int(px[i * 4 + 3]), top = max(Int(px[i * 4]), Int(px[i * 4 + 1]), Int(px[i * 4 + 2])), v = white ? (a > 235 ? a - min(a, top) : 0) : top
            for k in 0..<3 { px[i * 4 + k] = UInt8(v) }
        }
        return (x.makeImage()!, z, c.hotSpot)
    }
}

/// 키보드의 키 하나. 누르면 색이 뒤집힌다.
func keycap(_ s: String, _ r: NSRect, down: Bool, _ f: NSFont, dark: Bool = false) {
    let c = r.height * 0.23, face: UInt32 = dark ? (down ? 0xF8E384 : 0xFFFFFF) : (down ? 0x3A3A36 : 0xFFFFFF), edge: UInt32 = dark ? 0x8C8568 : 0xB4B4AC
    color(edge).setFill(); NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: -r.height / 15), xRadius: c, yRadius: c).fill()
    color(face).setFill(); NSBezierPath(roundedRect: r, xRadius: c, yRadius: c).fill()
    if !dark { color(down ? face : edge).setStroke(); let e = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: c - 0.5, yRadius: c - 0.5); e.lineWidth = 1; e.stroke() }
    let t = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: color(down && !dark ? 0xFFFFFF : 0x2C2C28)]), z = t.size()
    t.draw(at: NSPoint(x: r.midX - z.width / 2, y: r.midY - z.height / 2))
}

/// 두벌식으로 칠 때 화면에 차례로 보이는 글
func keystrokes(_ text: String) -> [String] {
    let L = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"), V = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ"), T = Array(" ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
    let half: [Character: Character] = ["ㅘ": "ㅗ", "ㅙ": "ㅗ", "ㅚ": "ㅗ", "ㅝ": "ㅜ", "ㅞ": "ㅜ", "ㅟ": "ㅜ", "ㅢ": "ㅡ"]
    let pair: [String: Character] = ["ㄱㅅ": "ㄳ", "ㄴㅈ": "ㄵ", "ㄴㅎ": "ㄶ", "ㄹㄱ": "ㄺ", "ㄹㅁ": "ㄻ", "ㄹㅂ": "ㄼ", "ㄹㅅ": "ㄽ", "ㄹㅌ": "ㄾ", "ㄹㅍ": "ㄿ", "ㄹㅎ": "ㅀ", "ㅂㅅ": "ㅄ"]
    func syllable(_ l: Int, _ v: Int, _ t: Int) -> String { String(Character(UnicodeScalar(UInt32(0xAC00 + (l * 21 + v) * 28 + t))!)) }
    var out: [String] = [], done = "", before: (l: Int, v: Int, t: Int)?
    for ch in text {
        guard let u = ch.unicodeScalars.first?.value, (0xAC00...0xD7A3).contains(u) else { done.append(ch); out.append(done); before = nil; continue }
        let n = Int(u) - 0xAC00, l = n / 588, v = n % 588 / 28, t = n % 28
        // 새로 친 자음은 모음이 올 때까지 앞 글자의 받침으로 붙어 보인다
        let joined = before.flatMap { b in b.t == 0 ? L[l] : pair[String([T[b.t], L[l]])] }.flatMap { T.firstIndex(of: $0) }
        if let b = before, let j = joined { out.append(String(done.dropLast()) + syllable(b.l, b.v, j)) } else { out.append(done + String(L[l])) }
        if let h = half[V[v]] { out.append(done + syllable(l, V.firstIndex(of: h)!, 0)) }
        out.append(done + syllable(l, v, 0))
        if t > 0 { out.append(done + syllable(l, v, t)) }
        done.append(ch); before = (l, v, t)
    }
    return out
}

/// 실제 앱의 창을 화면 밖에서 움직이며 찍는다
@MainActor final class Show {
    let desk: Desk, s: Stage, pad: NoteView
    var focus = true, taken: ((CGImage, NSRect?) -> Void)?           // taken: 찍은 메모와 커서 자리를 받아 간다 (광고에서 쓴다)
    private var on: Press?, spot = NSPoint.zero
    private let here = NSRange(location: NSNotFound, length: 0)
    init(_ desk: Desk, _ s: Stage) { self.desk = desk; self.s = s; pad = desk.pad; desk.panel.makeFirstResponder(pad) }

    func shot() -> CGImage {
        let v = desk.paper
        for _ in 0..<2 { v.needsLayout = true; v.layoutSubtreeIfNeeded() }
        let b = v.bounds, r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(b.width * 2), pixelsHigh: Int(b.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        r.size = b.size; v.cacheDisplay(in: b, to: r)
        return r.retagging(with: .sRGB)!.cgImage!
    }
    private func blinker() -> NSRect? {
        guard focus, pad.selectedRange().length == 0, let lm = pad.layoutManager, let tc = pad.textContainer else { return nil }
        lm.ensureLayout(for: tc)
        let i = pad.selectedRange().location, t = pad.string as NSString, n = t.length, o = pad.textContainerOrigin
        var y: CGFloat = 0, x: CGFloat = 0
        if n == 0 { y = 0 } else if i == n, t.character(at: n - 1) == 10 { y = lm.extraLineFragmentRect.minY } else {
            let g = lm.glyphIndexForCharacter(at: min(i, n - 1)), b = lm.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: tc)
            y = lm.lineFragmentRect(forGlyphAt: g, effectiveRange: nil).minY; x = i == n ? b.maxX : b.minX
        }
        let w = pad.convert(NSPoint(x: o.x + x, y: o.y + y + 12.5), to: nil)
        let z = s.zoom
        return NSRect(x: s.place.minX + (w.x * z * 2).rounded() / 2, y: s.place.minY + (w.y - 9.5) * z, width: max(1, 1.5 * z), height: 19 * z)
    }

    func snap(_ sec: Double) { spin(0.001); s.memo = shot(); s.caret = blinker(); taken?(s.memo!, s.caret); s.frame(sec) }
    /// 멈춰서 보여 준다. 그동안 커서가 깜박인다.
    func hold(_ sec: Double) {
        spin(0.001); s.memo = shot()
        var left = sec, lit = true
        while left > 0.001 { let d = min(0.5, left); s.caret = lit ? blinker() : nil; s.frame(d); left -= d; lit.toggle() }
    }
    func say(_ keys: [String], _ note: String) { s.keys = keys; s.note = note; s.lit = [] }

    // MARK: 키보드

    /// 줄 맨 앞에 기호를 친다
    func mark(_ keys: [String], _ note: String, _ typed: [String]) {
        say(keys, note); s.frame(0.3)
        for (i, c) in typed.enumerated() { s.lit = [i]; pad.insertText(c, replacementRange: here); snap(0.2) }
        s.lit = []; snap(0.35)
    }
    func type(_ text: String) {
        let base = pad.selectedRange().location
        var old: [UInt16] = []
        for step in keystrokes(text) {
            let new = Array(step.utf16)
            var k = 0; while k < min(old.count, new.count), old[k] == new[k] { k += 1 }
            pad.insertText(String(utf16CodeUnits: Array(new[k...]), count: new.count - k), replacementRange: k == old.count ? here : NSRange(location: base + k, length: old.count - k))
            old = new; snap(0.06)
        }
        precondition(pad.string.contains(text), "typed text is wrong: \(pad.string)")
    }
    func enter() { pad.insertNewline(nil); snap(0.2) }
    /// 여러 키를 함께 누른다
    func chord(_ keys: [String], _ note: String, _ act: () -> Void) {
        say(keys, note); s.frame(0.35)
        s.lit = Set(keys.indices); act(); snap(0.22); s.lit = []
    }
    static func key(_ code: UInt16) -> NSEvent { NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)! }

    // MARK: 마우스

    private func stage(_ w: NSPoint) -> NSPoint { NSPoint(x: s.place.minX + w.x * s.zoom, y: s.place.minY + w.y * s.zoom) }
    func move(_ p: NSPoint, _ sec: Double = 0.6) {
        on?.hover = false; on = nil; (pad.layoutManager as? MarkLayout)?.hot = -1; if s.memo != nil { s.memo = shot() }; s.hand = false
        let f = focus ? pad.enclosingScrollView!.frame : .zero, h = desk.paper.bounds.height
        let z = s.zoom
        s.words = focus && s.memo != nil ? NSRect(x: s.place.minX + f.minX * z, y: s.place.minY + (h - f.maxY) * z, width: f.width * z, height: f.height * z) : .zero
        let a = s.cursor ?? NSPoint(x: s.size.width + 10, y: p.y - 60), n = max(3, Int(sec / 0.04))
        for i in 1...n { let t = CGFloat(i) / CGFloat(n), e = t * t * (3 - 2 * t); s.cursor = NSPoint(x: a.x + (p.x - a.x) * e, y: a.y + (p.y - a.y) * e); s.frame(0.04) }
    }
    func tap(_ b: Press, x: CGFloat? = nil, _ act: (() -> Void)? = nil) {
        move(stage(b.convert(NSPoint(x: x ?? b.bounds.midX + 5, y: b.bounds.midY + (b is Cell ? 10 : 6)), to: nil)))        // 누르는 것이 가려지지 않게 조금 아래를
        on = b; b.hover = true; s.hand = true; snap(0.4)
        b.highlight(true); s.down = true; snap(0.14)
        b.highlight(false); s.down = false; if let act { act() } else { b.act(); snap(0.04) }
    }
    private func event(_ t: NSEvent.EventType) -> NSEvent { NSEvent.mouseEvent(with: t, location: spot, modifierFlags: [], timestamp: 0, windowNumber: desk.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
    /// 체크박스나 토글의 세모를 누른다
    func box(_ text: String) {
        let t = pad.string as NSString, p = Editing.para(at: t.range(of: text).location, in: t), lm = pad.layoutManager!, o = pad.textContainerOrigin
        spot = pad.convert(NSPoint(x: o.x + CGFloat(p.indent) * Look.step + 14, y: o.y + lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: p.start), effectiveRange: nil).minY + 18), to: nil)
        move(stage(spot)); press()
    }
    /// 누른 결과가 보이게 옆으로 비킨다
    func leave(_ x: CGFloat = 34, _ y: CGFloat = -30) { s.frame(0.18); if let c = s.cursor { move(NSPoint(x: c.x + x, y: c.y + y), 0.28) } }
    func press() {
        pad.mouseMoved(with: event(.mouseMoved)); s.hand = true; snap(0.35)
        precondition(pad.box(under: event(.leftMouseDown)) != nil, "nothing to click here")
        s.down = true; snap(0.14)
        pad.mouseDown(with: event(.leftMouseDown)); pad.mouseMoved(with: event(.mouseMoved)); s.down = false; snap(0.04)
    }

    // MARK: 앱과 같은 시간, 같은 각도로 움직이는 것

    func fade(_ steps: [CGFloat]) { for a in steps { s.alpha = a; snap(0.04) } }
    /// LeafView와 같은 책장 넘김: 0.34초, 90도, 원근 1100
    func turn(_ old: CGImage, forward: Bool) {
        let f = desk.leaf.frame, now = shot(), ci = CIContext(options: [.workingColorSpace: NSNull()]), rgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let r = NSRect(x: s.place.minX + f.minX, y: s.place.maxY - f.maxY, width: f.width, height: f.height), w = r.width, h = r.height
        let sheet = CIImage(cgImage: old.cropping(to: CGRect(x: f.minX * 2, y: f.minY * 2, width: w * 2, height: h * 2))!)
        func ease(_ x: Double) -> CGFloat { var a = 0.0, b = 1.0; for _ in 0..<30 { let m = (a + b) / 2, v = 3 * (1 - m) * (1 - m) * m * 0.42 + 3 * (1 - m) * m * m * 0.58 + m * m * m; if v < x { a = m } else { b = m } }; return CGFloat(3 * (1 - a) * a * a + a * a * a) }
        s.memo = now; s.caret = nil
        for i in 1...11 {
            let p = ease(min(1, Double(i) * 0.03 / 0.34)), a = p * .pi / 2
            func at(_ d: CGFloat, _ y: CGFloat) -> CGPoint { let k = 1 / (1 - d * sin(a) / 1100), x = forward ? -w / 2 + d * cos(a) : w / 2 - d * cos(a); return CGPoint(x: (w / 2 + x * k) * 2, y: (h / 2 + y * k) * 2) }
            let near = forward ? CGFloat(0) : w, far = forward ? w : CGFloat(0), c = CIFilter.perspectiveTransform(), dark = CIFilter.colorMatrix(), m = 1 - 0.14 * p
            c.inputImage = sheet; c.topLeft = at(near, h / 2); c.bottomLeft = at(near, -h / 2); c.topRight = at(far, h / 2); c.bottomRight = at(far, -h / 2)
            dark.inputImage = c.outputImage; dark.rVector = CIVector(x: m, y: 0, z: 0, w: 0); dark.gVector = CIVector(x: 0, y: m, z: 0, w: 0); dark.bVector = CIVector(x: 0, y: 0, z: m, w: 0)
            let img = p < 0.98 ? dark.outputImage.flatMap { ci.createCGImage($0, from: CGRect(x: 0, y: 0, width: w * 2, height: h * 2), format: .RGBA8, colorSpace: rgb) } : nil
            s.over = { ctx in if let img { ctx.saveGState(); ctx.setAlpha(0.95 * (1 - p)); ctx.draw(img, in: r); ctx.restoreGState() } }
            s.frame(0.03)
        }
        s.over = nil
    }
}
