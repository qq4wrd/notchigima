import UIKit

/// 글자나 기호 하나짜리 작은 단추. 보이는 것보다 넓은 자리를 눌러도 듣는다.
final class Chip: UIButton {
    var on = false { didSet { if on != oldValue { setNeedsDisplay() } } }
    convenience init(_ text: String, tip: String, act: @escaping () -> Void = {}) {
        self.init(type: .custom)
        setAttributedTitle(NSAttributedString(string: text, attributes: [.font: Look.small, .foregroundColor: Look.ink]), for: .normal)
        ready(tip, act)
    }
    convenience init(symbol: String, tip: String, act: @escaping () -> Void = {}) {
        self.init(type: .custom)
        setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15 * Look.unit, weight: .regular)), for: .normal)
        ready(tip, act)
    }
    private func ready(_ tip: String, _ act: @escaping () -> Void) {
        tintColor = Look.ink; accessibilityLabel = tip; contentMode = .redraw
        addAction(UIAction { _ in act() }, for: .touchUpInside)
    }
    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { setNeedsDisplay() } } }
    override func draw(_ rect: CGRect) { if on || isHighlighted { Look.tint(bounds, 6 * Look.unit, 0.16) } }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { bounds.insetBy(dx: 0, dy: min(0, (bounds.height - 44) / 2)).contains(point) }
}

/// 위쪽 띠: 날짜, 오늘, 주간, 더 보기
final class HeaderView: UIView {
    let title = UILabel(), today: Chip, week: Chip, more: Chip, wait = UIActivityIndicatorView(style: .medium)
    var away = false                                                        // 바꾼 뒤에 setNeedsLayout을 부른다

    init(today: @escaping () -> Void, week: @escaping () -> Void, menu: @escaping () -> [UIMenuElement]) {
        self.today = Chip("오늘", tip: "오늘로 돌아가기", act: today)
        self.week = Chip("주간", tip: "한 주를 한꺼번에 보기", act: week)
        more = Chip(symbol: "ellipsis", tip: "더 보기")
        super.init(frame: .zero)
        more.menu = UIMenu(children: [UIDeferredMenuElement.uncached { $0(menu()) }]); more.showsMenuAsPrimaryAction = true
        title.lineBreakMode = .byTruncatingTail; title.accessibilityTraits = .header; wait.color = Look.dim; wait.accessibilityLabel = "가져오는 중"
        for v in [title, wait, self.today, self.week, more] as [UIView] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    override func layoutSubviews() {
        super.layoutSubviews()
        let h = Look.size(28), y = ((bounds.height - h) / 2).rounded(), left = Look.size(14), size = title.intrinsicContentSize
        var x = bounds.width - Look.size(6)
        func right(_ v: UIView, _ w: CGFloat, _ show: Bool) { v.isHidden = !show; if show { x -= w; v.frame = CGRect(x: x, y: y, width: w, height: h) } }
        right(more, Look.size(34), true); right(week, Look.size(38), true); right(today, Look.size(38), away)
        title.frame = CGRect(x: left, y: ((bounds.height - size.height) / 2).rounded(), width: max(0, min(size.width, x - left - 8)), height: size.height)
        wait.center = CGPoint(x: min(title.frame.maxX + Look.size(16), x - 10), y: bounds.midY)
    }
}

/// 하단의 날짜 하나, 또는 한 주를 넘기는 화살표
final class Cell: UIControl {
    var act: () -> Void = {}
    var face = Look.Face.back, today = false, marked = false                // isSelected까지 바꾼 뒤에 setNeedsDisplay를 부른다
    init(_ tip: String, act: @escaping () -> Void) {
        super.init(frame: .zero)
        self.act = act; isAccessibilityElement = true; accessibilityTraits = .button; accessibilityLabel = tip; backgroundColor = .clear; contentMode = .redraw
        addAction(UIAction { [weak self] _ in self?.act() }, for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { setNeedsDisplay() } } }
    override func draw(_ rect: CGRect) { Look.draw(face, width: bounds.width, selected: isSelected, today: today, marked: marked, hot: isHighlighted, shade: isHighlighted ? 0.16 : 0) }
}

/// 아래쪽 날짜 줄. 옆으로 밀어도 한 주가 넘어간다.
final class StripView: UIView {
    var pick: (Day) -> Void = { _ in }, turn: (Int) -> Void = { _ in }
    private var monday = Day().monday, cells: [Cell] = []
    init() {
        super.init(frame: .zero)
        cells.append(Cell("지난주") { [weak self] in self?.turn(-7) })
        for i in 0..<7 { cells.append(Cell("") { [weak self] in if let s = self { s.pick(s.monday + i) } }) }
        cells.append(Cell("다음 주") { [weak self] in self?.turn(7) })
        cells[8].face = .next
        for c in cells { addSubview(c) }
        swipes { [weak self] in self?.turn($0) }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    func show(_ monday: Day, today: Day, selected: Day?, marked: (Day) -> Bool) {
        self.monday = monday
        for (i, c) in cells[1...7].enumerated() {
            let d = monday + i
            c.face = .day(d); c.isSelected = d == selected; c.today = d == today; c.marked = marked(d)
            c.accessibilityLabel = d.title(from: today); c.accessibilityTraits = c.isSelected ? [.button, .selected] : .button; c.setNeedsDisplay()
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let edge = Look.size(6), side = Look.size(26), w = (bounds.width - 2 * (edge + side)) / 7, h = bounds.height
        cells[0].frame = CGRect(x: 0, y: 0, width: edge * 2 + side, height: h); cells[8].frame = CGRect(x: bounds.width - edge * 2 - side, y: 0, width: edge * 2 + side, height: h)
        for i in 0..<7 { cells[i + 1].frame = CGRect(x: edge + side + w * CGFloat(i), y: 0, width: w, height: h) }
    }
}
extension UIView {
    /// 옆으로 밀면 한 주를 넘긴다. 왼쪽으로 밀면 다음 주
    func swipes(_ turn: @escaping (Int) -> Void) {
        for (way, days) in [(UISwipeGestureRecognizer.Direction.left, 7), (.right, -7)] { let g = Swipe { turn(days) }; g.direction = way; addGestureRecognizer(g) }
    }
}
private final class Swipe: UISwipeGestureRecognizer {
    private let act: () -> Void
    init(_ act: @escaping () -> Void) { self.act = act; super.init(target: nil, action: nil); addTarget(self, action: #selector(done)) }
    @objc private func done() { act() }
}

/// 지난 장에 남은 일. 줄을 누르면 그 일이 오늘로 옮겨진다.
final class LeftView: UIView {
    var pick: (Int) -> Void = { _ in }
    private let name = UILabel(), all: Chip, hide: Chip
    private var items: [String] = [], rows: [PickRow] = []
    init(all: @escaping () -> Void, hide: @escaping () -> Void) {
        self.all = Chip("모두 가져오기", tip: "모두 오늘로 가져오기", act: all); self.hide = Chip("×", tip: "숨기기", act: hide)
        super.init(frame: .zero)
        for v in [name, self.all, self.hide] as [UIView] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    func show(_ title: String, _ list: [String]) {
        name.attributedText = Look.head(title)
        guard list != items else { return }
        items = list; rows.forEach { $0.removeFromSuperview() }
        rows = list.enumerated().map { i, t in let r = PickRow(t) { [weak self] in self?.pick(i) }; addSubview(r); return r }
    }
    /// 폭에 맞춰 늘어놓고, 필요한 높이를 돌려준다
    func fit(_ width: CGFloat) -> CGFloat {
        let size = name.intrinsicContentSize, h = Look.size(26), top = Look.size(6), edge = Look.size(8), side = width - edge * 2
        hide.frame = CGRect(x: width - edge - Look.size(28), y: top, width: Look.size(28), height: h); all.frame = CGRect(x: hide.frame.minX - Look.size(92), y: top, width: Look.size(92), height: h)
        name.frame = CGRect(x: Look.size(14), y: top + (h - size.height) / 2, width: max(0, all.frame.minX - Look.size(18)), height: size.height)
        var y = Look.size(33)
        for r in rows { let h = r.height(side); r.frame = CGRect(x: edge, y: y, width: side, height: h); y += h }
        return y + edge
    }
}
private final class PickRow: UIControl {
    private let text: String
    private let gap = Look.size(4)                                          // 손가락으로 누르기 좋게 위아래로 넓힌다
    init(_ text: String, act: @escaping () -> Void) {
        self.text = text; super.init(frame: .zero)
        isAccessibilityElement = true; accessibilityTraits = .button; accessibilityLabel = text; accessibilityHint = "오늘로 가져오기"; backgroundColor = .clear; contentMode = .redraw
        addAction(UIAction { _ in act() }, for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { setNeedsDisplay() } } }
    func height(_ width: CGFloat) -> CGFloat { Look.height(pick: text, width: width) + gap * 2 }
    override func draw(_ rect: CGRect) {
        if isHighlighted { Look.tint(bounds, 6 * Look.unit, 0.16) }
        UIGraphicsGetCurrentContext()?.translateBy(x: 0, y: gap)
        Look.draw(pick: text, in: CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - gap * 2), hot: isHighlighted)
    }
}

/// 자판 위의 단추 줄. 아이폰 자판에는 Tab과 단축키가 없어서 맥의 키가 하는 일을 여기서 한다.
final class ToolBar: UIView {
    private var tools: [Tool] = []
    init(_ note: NoteView) {
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 46))
        autoresizingMask = .flexibleHeight; backgroundColor = Look.band
        func add(_ face: Tool.Face, _ tip: String, _ act: @escaping (NoteView) -> Void) { let t = Tool(face, tip) { [weak note] in if let note { act(note) } }; tools.append(t); addSubview(t) }
        add(.mark(.todo), "체크박스") { $0.mark(.todo) }
        add(.mark(.dot), "불릿") { $0.mark(.dot) }
        add(.mark(.shut), "토글") { $0.mark(.open) }
        add(.symbol("decrease.indent"), "내어쓰기") { $0.shift(-1) }
        add(.symbol("increase.indent"), "들여쓰기") { $0.shift(1) }
        add(.symbol("arrow.uturn.backward"), "실행 취소") { $0.undo() }
        add(.symbol("keyboard.chevron.compact.down"), "자판 닫기") { _ = $0.resignFirstResponder() }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    // 블루투스 자판을 쓰면 이 줄만 화면 맨 아래에 뜬다. 그때는 홈 막대만큼 키운다.
    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: 46 + safeAreaInsets.bottom) }
    override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); invalidateIntrinsicContentSize() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let edge = Look.size(6), w = (bounds.width - edge * 2) / CGFloat(tools.count)
        for (i, t) in tools.enumerated() { t.frame = CGRect(x: edge + w * CGFloat(i), y: 0, width: w, height: 46) }
    }
}
private final class Tool: UIControl {
    enum Face { case mark(Kind), symbol(String) }
    private let face: Face
    init(_ face: Face, _ tip: String, act: @escaping () -> Void) {
        self.face = face; super.init(frame: .zero)
        isAccessibilityElement = true; accessibilityTraits = .button; accessibilityLabel = tip; backgroundColor = .clear; contentMode = .redraw
        addAction(UIAction { _ in act() }, for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { setNeedsDisplay() } } }
    override func draw(_ rect: CGRect) {
        if isHighlighted { Look.tint(bounds.insetBy(dx: 3, dy: 5), 6 * Look.unit, 0.16) }
        switch face {
        case .mark(let k): Look.draw(k, at: CGPoint(x: bounds.midX - 9 * Look.unit, y: bounds.midY - 12.7 * Look.unit - (Look.base - 18 * Look.unit)), hot: false)
        case .symbol(let name):
            guard let i = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16 * Look.unit, weight: .regular))?.withTintColor(Look.solid(Look.dim), renderingMode: .alwaysOriginal) else { return }
            i.draw(at: CGPoint(x: bounds.midX - i.size.width / 2, y: bounds.midY - i.size.height / 2))
        }
    }
}
