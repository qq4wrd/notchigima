import AppKit
import MemoCore

/// 메모 종이. 바탕을 그리고 안쪽 배치를 맡는다.
final class PaperView: NSView {
    var arrange: (NSRect) -> Void = { _ in }, hover: (Bool) -> Void = { _ in }
    var opacity: CGFloat = 1 { didSet { needsDisplay = true } }
    var band: CGFloat = 0 { didSet { needsDisplay = true } }                // 위쪽 띠 높이
    var tint = NSRect.zero { didSet { needsDisplay = true } }               // '남은 일' 자리
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); arrange(bounds) }
    override func draw(_ dirtyRect: NSRect) {
        func fill(_ c: NSColor, _ r: NSRect) { c.withAlphaComponent(opacity).setFill(); r.fill(using: .copy) }
        let page = Look.solid(Look.paper), top = Look.solid(Look.band)
        NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10).addClip()
        fill(page, bounds)
        if !tint.isEmpty { fill(page.blended(withFraction: 0.5, of: top) ?? top, tint) }
        if band > 0 { fill(top, NSRect(x: 0, y: 0, width: bounds.width, height: band)) }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false); NSCursor.arrow.set() }
}

/// 투명도 막대. 다른 앱을 쓰다가도 한 번에 끌 수 있다.
final class Slider: NSSlider {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 위쪽 띠. 끌면 창이 움직인다. 최소화하면 얇아지고, 마우스를 올렸을 때만 버튼이 보인다.
final class HeaderView: NSView {
    let title = NSTextField(labelWithString: ""), slider = Slider(value: 1, minValue: 0.15, maxValue: 1, target: nil, action: nil)
    let today: Chip, week: Chip, mini: Chip, pin: Chip
    var slim = false, hovering = false, away = false, alarm = false         // 바꾼 뒤에 needsLayout을 켠다
    var slide: (CGFloat) -> Void = { _ in }

    init(today: @escaping () -> Void, week: @escaping () -> Void, mini: @escaping () -> Void, pin: @escaping () -> Void) {
        self.today = Chip("오늘", tip: "오늘로 돌아가기", act: today)
        self.week = Chip("주간", tip: "한 주를 한꺼번에 보기", act: week)
        self.mini = Chip("", tip: "최소화 (⌘4)", act: mini)
        self.pin = Chip("", tip: "다른 곳을 눌러도 닫지 않기 (⌘P)", act: pin)
        super.init(frame: .zero)
        title.lineBreakMode = .byTruncatingTail
        slider.controlSize = .mini; slider.isContinuous = true; slider.refusesFirstResponder = true; slider.trackFillColor = Look.dim
        slider.target = self; slider.action = #selector(slid)
        slider.toolTip = "투명도 (⌘1 진하게, ⌘2 중간, ⌘3 흐리게)"; slider.setAccessibilityLabel("투명도")
        for v in [title, slider, self.today, self.week, self.mini, self.pin] as [NSView] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    @objc private func slid() { slide(CGFloat(slider.doubleValue)) }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); needsLayout = true }
    override func layout() {
        super.layout()
        let h: CGFloat = slim ? 18 : 26, y = (bounds.height - h) / 2, size = title.intrinsicContentSize, tools = !slim || hovering
        var x = bounds.width - 6
        func right(_ v: NSView, _ w: CGFloat, _ show: Bool, gap: CGFloat = 0) { v.isHidden = !show; if show { x -= w; v.frame = NSRect(x: x + gap, y: y, width: w - gap * 2, height: h) } }
        right(pin, 26, !slim); right(mini, 26, tools)
        // 투명도 막대는 '주간'을 가리지 않는다. 창이 좁으면 날짜가 잘리지 않게 막대가 짧아진다.
        right(slider, min(80, max(40, x - (slim ? 0 : size.width + 18 + (away ? 68 : 34)))), tools, gap: 4)
        right(week, 34, !slim); right(today, 34, !slim && away)
        title.isHidden = slim && !alarm
        title.frame = NSRect(x: 14, y: (bounds.height - size.height) / 2, width: max(0, x - 18), height: size.height)
    }
}

/// 하단의 날짜 하나, 또는 한 주를 넘기는 화살표
final class Cell: Press {
    enum Face { case day(Day), back, next }
    var face = Face.back, selected = false, today = false, marked = false   // 바꾼 뒤에 needsDisplay를 켠다
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let x = bounds.width / 2, y: CGFloat = 28, ring = NSRect(x: x - 11.5, y: y - 11.5, width: 23, height: 23)
        func put(_ s: String, _ f: NSFont, _ c: NSColor, _ y: CGFloat) {
            let t = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c]), z = t.size()
            t.draw(at: NSPoint(x: x - z.width / 2, y: y - z.height / 2))
        }
        switch face {
        case .day(let d):
            put(Day.names[d.weekday], NSFont.systemFont(ofSize: Look.dates), Look.dim, 9)
            if selected { Look.ink.setFill(); NSBezierPath(ovalIn: ring).fill() }
            else {
                shade(ring, 11.5)
                if today { Look.dim.setStroke(); let o = NSBezierPath(ovalIn: ring.insetBy(dx: 0.7, dy: 0.7)); o.lineWidth = 1.4; o.stroke() }
            }
            put(String(d.ymd.day), NSFont.monospacedDigitSystemFont(ofSize: Look.dates, weight: .medium), selected ? Look.paper : Look.ink, y)
            if marked { Look.dim.setFill(); NSBezierPath(ovalIn: NSRect(x: x - 1.8, y: 42, width: 3.6, height: 3.6)).fill() }
        case .back, .next:
            shade(ring, 11.5)
            var way: CGFloat = 2.2; if case .next = face { way = -way }
            let v = NSBezierPath(); v.move(to: NSPoint(x: x + way, y: y - 4.6)); v.line(to: NSPoint(x: x - way, y: y)); v.line(to: NSPoint(x: x + way, y: y + 4.6))
            (hover ? Look.ink : Look.dim).setStroke(); v.lineWidth = 1.5; v.lineCapStyle = .round; v.lineJoinStyle = .round; v.stroke()
        }
    }
}

/// 아래쪽 날짜 줄
final class StripView: NSView {
    var pick: (Day) -> Void = { _ in }, turn: (Int) -> Void = { _ in }
    private var monday = Day().monday, cells: [Cell] = []
    init() {
        super.init(frame: .zero)
        cells.append(Cell(tip: "지난주") { [weak self] in self?.turn(-7) })
        for i in 0..<7 { cells.append(Cell(tip: "") { [weak self] in if let s = self { s.pick(s.monday + i) } }) }
        cells.append(Cell(tip: "다음 주") { [weak self] in self?.turn(7) })
        cells[8].face = .next
        for c in cells { addSubview(c) }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    func show(_ monday: Day, today: Day, selected: Day?, marked: (Day) -> Bool) {
        self.monday = monday
        for (i, c) in cells[1...7].enumerated() {
            let d = monday + i
            c.face = .day(d); c.selected = d == selected; c.today = d == today; c.marked = marked(d)
            c.name(d.title(from: today)); c.needsDisplay = true
        }
    }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let edge: CGFloat = 6, side: CGFloat = 26, w = (bounds.width - 2 * (edge + side)) / 7, h = bounds.height
        cells[0].frame = NSRect(x: edge, y: 0, width: side, height: h); cells[8].frame = NSRect(x: bounds.width - edge - side, y: 0, width: side, height: h)
        for i in 0..<7 { cells[i + 1].frame = NSRect(x: edge + side + w * CGFloat(i), y: 0, width: w, height: h) }
    }
}

/// 지난 장에 남은 일. 줄을 누르면 그 일이 오늘로 옮겨진다.
final class LeftView: NSView {
    var pick: (Int) -> Void = { _ in }
    private let name = NSTextField(labelWithString: ""), all: Chip, hide: Chip
    private var items: [String] = [], rows: [PickRow] = []
    init(all: @escaping () -> Void, hide: @escaping () -> Void) {
        self.all = Chip("모두 가져오기", tip: "모두 오늘로 가져오기", act: all); self.hide = Chip("×", tip: "숨기기", act: hide)
        super.init(frame: .zero)
        name.lineBreakMode = .byTruncatingTail
        for v in [name, self.all, self.hide] as [NSView] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    override var isFlipped: Bool { true }
    func show(_ title: String, _ list: [String]) {
        name.attributedStringValue = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: Look.dim])
        guard list != items else { return }
        items = list; rows.forEach { $0.removeFromSuperview() }
        rows = list.enumerated().map { i, t in let r = PickRow(tip: "오늘로 가져오기") { [weak self] in self?.pick(i) }; r.text = t; addSubview(r); return r }
    }
    /// 폭에 맞춰 늘어놓고, 필요한 높이를 돌려준다
    func fit(_ width: CGFloat) -> CGFloat {
        let size = name.intrinsicContentSize
        hide.frame = NSRect(x: width - 32, y: 6, width: 24, height: 26); all.frame = NSRect(x: width - 122, y: 6, width: 88, height: 26)
        name.frame = NSRect(x: 14, y: 19 - size.height / 2, width: max(0, width - 140), height: size.height)
        var y: CGFloat = 33
        for r in rows { let h = r.height(for: width - 16); r.frame = NSRect(x: 8, y: y, width: width - 16, height: h); y += h }
        return y + 7
    }
}
private final class PickRow: Press {
    var text = ""
    private let left: CGFloat = 31                                          // 아래 메모의 체크박스 줄과 글 시작을 맞춘다
    override var isFlipped: Bool { true }
    private func words(_ s: String, _ color: NSColor) -> NSAttributedString {
        let p = NSMutableParagraphStyle(); p.lineBreakStrategy = .hangulWordPriority; p.lineSpacing = 3
        return NSAttributedString(string: s, attributes: [.font: Look.font, .foregroundColor: color, .paragraphStyle: p])
    }
    func height(for width: CGFloat) -> CGFloat {
        ceil(words(text, Look.ink).boundingRect(with: NSSize(width: width - left - 6, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height) + 6
    }
    override func draw(_ dirtyRect: NSRect) {
        shade(bounds, 6)
        let plus = words("+", hover ? Look.ink : Look.dim)
        plus.draw(at: NSPoint(x: 15 - plus.size().width / 2, y: 3))
        words(text, Look.ink).draw(with: NSRect(x: left, y: 3, width: bounds.width - left - 6, height: bounds.height - 3), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }
}
