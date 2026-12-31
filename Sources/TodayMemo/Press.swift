import AppKit

/// 누를 수 있는 것의 공통 동작. 마우스를 올리면 커서가 손 모양이 되고 `hover`가 켜진다. 모양은 하위 클래스가 그린다.
class Press: NSButton {
    var act: () -> Void = {}
    var hover = false { didSet { if hover != oldValue { needsDisplay = true } } }
    private var area: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        title = ""; isBordered = false; refusesFirstResponder = true; focusRingType = .none
        target = self; action = #selector(fire)
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    convenience init(tip: String, act: @escaping () -> Void) { self.init(frame: .zero); self.act = act; name(tip) }

    /// 마우스를 올려 두면 나오는 도움말. 화면을 읽어 주는 기능도 이 이름을 쓴다.
    func name(_ tip: String) { if toolTip != tip { toolTip = tip; setAccessibilityLabel(tip) } }
    @objc private func fire() { act() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var isHidden: Bool { didSet { if isHidden { hover = false } } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let a = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(a); area = a
    }
    // 메모가 키보드를 받고 있으면 커서 영역이, 핀으로 띄워 두고 다른 앱을 쓰는 중이면 마우스 이동이 커서를 바꾼다
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseEntered(with event: NSEvent) { hover = true; NSCursor.pointingHand.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseExited(with event: NSEvent) { hover = false; NSCursor.arrow.set() }

    /// 얼마나 진하게 칠할지. 마우스를 올리면 옅게, 누르거나 켜져 있으면 조금 더 진하게
    func strength(on: Bool = false) -> CGFloat { on || isHighlighted ? 0.16 : hover ? 0.09 : 0 }
    func shade(_ rect: NSRect, _ radius: CGFloat, on: Bool = false) { if strength(on: on) > 0 { Look.tint(rect, radius, strength(on: on)) } }
}

/// 글자나 기호 하나짜리 작은 버튼
final class Chip: Press {
    var on = false { didSet { if on != oldValue { needsDisplay = true } } }
    convenience init(_ text: String, tip: String, act: @escaping () -> Void) {
        self.init(tip: tip, act: act)
        font = Look.small; contentTintColor = Look.ink
        attributedTitle = NSAttributedString(string: text, attributes: [.font: Look.small, .foregroundColor: Look.ink])
    }
    private var shape = ""
    func symbol(_ name: String) {
        guard shape != name else { return }
        shape = name
        image = NSImage(systemSymbolName: name, accessibilityDescription: toolTip)?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .regular))
        imagePosition = .imageOnly
    }
    override func draw(_ dirtyRect: NSRect) { shade(bounds, 6, on: on); super.draw(dirtyRect) }
}
