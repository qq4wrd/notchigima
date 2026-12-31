import AppKit
import MemoCore

/// 단축키를 바꾸는 창. 칸을 누르고 새 키를 누르면 바로 바뀐다.
@MainActor
final class KeysWindow: NSObject, NSWindowDelegate {
    private let keyboard: Keyboard, page = KeysPage(), rows: [Act: KeyRow]
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 430), styleMask: [.titled, .closable], backing: .buffered, defer: true)
    private let heads = ["어느 앱에서나", "메모에 커서가 있을 때"].map { NSTextField(labelWithString: $0) }
    private let hint = NSTextField(labelWithString: "Esc: 취소, ⌫: 쓰지 않기"), first = NSButton(title: "기본값으로", target: nil, action: nil)

    private var act: Act?                               // 새 키를 기다리는 칸
    private var held = Keys.Mods(), alone = false       // 누르고 있는 ⌘, ⌥, ⌃, ⇧와, 그것만 들어왔는지
    private var refused: Keys?, note: (act: Act, text: String, bad: Bool)?, ear: Any?

    init(_ keyboard: Keyboard) {
        self.keyboard = keyboard
        rows = Dictionary(uniqueKeysWithValues: Act.allCases.map { ($0, KeyRow($0.title)) })
        super.init()
        window.title = "단축키"; window.titlebarAppearsTransparent = true; window.delegate = self; window.contentView = page
        window.isReleasedWhenClosed = false; window.isRestorable = false; window.autorecalculatesKeyViewLoop = true
        window.level = .floating; window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        for h in heads { h.font = .systemFont(ofSize: 12, weight: .semibold); h.textColor = .secondaryLabelColor; page.addSubview(h) }
        for a in Act.allCases { rows[a]!.field.act = { [weak self] in self?.wait(a) }; page.addSubview(rows[a]!) }
        hint.font = .systemFont(ofSize: 11); hint.textColor = .secondaryLabelColor; hint.alignment = .right; page.addSubview(hint)
        first.target = self; first.action = #selector(startOver); page.addSubview(first)
        page.click = { [weak self] in self?.stop() }
        keyboard.changed.append { [weak self] in self?.show() }
        show(); window.center()
    }
    func open() {
        keyboard.check(); show()
        NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil)
    }
    func windowDidResignKey(_ notification: Notification) { let lost = alone; stop(missed: lost) }
    /// 쓰던 앱으로 돌아간다. 새 키로 메모를 열어 둔 채 닫을 때는 메모에 그대로 있는다.
    func windowWillClose(_ notification: Notification) {
        stop(); note = nil
        if NSApp.isActive, window.isKeyWindow { NSWorkspace.shared.menuBarOwningApplication?.activate(options: []) }
    }
    @objc private func startOver() { stop(); note = nil; keyboard.reset() }

    // MARK: 새 키 받기

    /// `a`의 칸이 새 키를 기다린다. 기다리던 칸을 다시 누르면 그만둔다.
    private func wait(_ a: Act) {
        let again = act == a
        stop(); note = nil
        if !again {
            act = a; keyboard.mute()
            ear = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] e in self?.hear(e) == true ? nil : e }
        }
        show()
    }
    /// `missed`는 함께 누르는 키만 들어오고 끝났을 때
    private func stop(missed: Bool = false) {
        guard let a = act else { return }
        if let ear { NSEvent.removeMonitor(ear) }
        act = nil; ear = nil; held = []; alone = false; refused = nil
        if missed { note = (a, KeysWindow.missed, true) } else if note?.bad == true { note = nil }
        keyboard.unmute(); show()
    }
    /// 기다리는 동안 들어온 키. 다른 곳에 넘기지 않을 것이면 true
    private func hear(_ e: NSEvent) -> Bool {
        guard let a = act else { return false }
        let k = Keys(e)
        if e.type == .flagsChanged {
            // ⌘, ⌥, ⌃를 눌렀다 떼는 사이에 다른 키가 들어오지 않았으면, macOS나 다른 앱이 먼저 가져갔을 수 있다
            if !k.mods.isSubset(of: held) { refused = nil; note = nil; alone = alone || !k.mods.isSubset(of: .shift) }
            held = k.mods
            if held.isEmpty, alone { alone = false; note = (a, KeysWindow.missed, true) }
            show(); return false
        }
        guard !e.isARepeat else { return true }
        alone = false; refused = nil; note = nil
        if k == Keys(53, []) { stop() } else if k == Keys(51, []) { take(a, nil) } else if let p = keyboard.keys.problem(k, for: a, system: Keyboard.system) { refused = k; note = (a, KeysWindow.why(p), true); show() } else { take(a, k) }
        return true
    }
    private func take(_ a: Act, _ k: Keys?) {
        let other = keyboard.set(a, k)
        if let other { note = (a, KeysWindow.name(other, a) + (keyboard.keys[other] == nil ? "의 키를 가져왔습니다. 그쪽은 이제 키가 없습니다." : "의 키와 서로 바꿨습니다."), false) }
        stop()
    }

    // MARK: 안내

    private static let missed = "키가 들어오지 않았습니다. macOS나 다른 앱이 이미 쓰는 키일 수 있습니다."
    private static func name(_ other: Act, _ a: Act) -> String { (other.anywhere == a.anywhere ? "" : other.anywhere ? "어느 앱에서나 쓰는 " : "메모에서 쓰는 ") + "'\(other.title)'" }
    private static func why(_ p: Shortcuts.Problem) -> String {
        switch p {
        case .bare: return "⌘, ⌥, ⌃ 가운데 하나와 함께 눌러 주세요."
        case .editing: return "메모에서 이미 쓰는 키입니다. 다른 키를 눌러 주세요."
        case .commandOnly: return "⌘만 함께 누르면 다른 앱의 단축키가 막힙니다. ⌥나 ⌃를 더해 주세요."
        case .system: return "macOS가 쓰는 단축키입니다. 다른 키를 눌러 주세요."
        case .used(let other): return "어느 앱에서나 쓰는 '\(other.title)'의 키입니다. 다른 키를 눌러 주세요."
        }
    }
    private func show() {
        for (a, r) in rows {
            let mine = act == a, said = note?.act == a ? note : nil, stuck = mine ? nil : keyboard.stuck[a].map { $0 + " 쓰고 있어서 작동하지 않습니다. 눌러서 바꿔 주세요." }
            r.field.show(mine ? refused.map(Keyboard.text) ?? (alone ? held.text : "새 키를 누르세요") : keyboard.names[a] ?? "없음", mine ? refused == nil ? .waiting : .bad : keyboard.names[a] == nil ? .off : .still)
            r.field.setAccessibilityLabel(a.title + ": " + r.field.text)
            r.say(said?.text ?? stuck ?? "", bad: said?.bad ?? true)
        }
        hint.isHidden = act == nil; first.isEnabled = !keyboard.keys.isFirst
        arrange()
    }
    /// 안내가 나온 줄은 그만큼 커진다. 창은 한 줄짜리 안내 하나까지는 그대로다.
    private func arrange() {
        let wide: CGFloat = 400
        var y: CGFloat = 2
        page.boxes = []; page.lines = []
        for (h, anywhere) in zip(heads, [true, false]) {
            h.frame = NSRect(x: 26, y: y + 11, width: wide - 52, height: 16); y += 32
            let top = y
            for a in Act.allCases where a.anywhere == anywhere {
                if y > top { page.lines.append(NSRect(x: 28, y: y - 0.5, width: wide - 56, height: 1)) }
                let r = rows[a]!, tall = r.fit(wide - 32)
                r.frame = NSRect(x: 16, y: y, width: wide - 32, height: tall); y += tall
            }
            page.boxes.append(NSRect(x: 16, y: top, width: wide - 32, height: y - top))
        }
        let tall = max(430, y + 58), size = first.intrinsicContentSize, button = NSRect(x: 16, y: tall - 16 - size.height, width: size.width, height: size.height)
        first.frame = first.frame(forAlignmentRect: button)
        hint.frame = NSRect(x: button.maxX + 8, y: button.midY - 7, width: wide - 28 - button.maxX - 8, height: 14)
        page.needsDisplay = true
        if page.frame.height != tall {
            var f = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: wide, height: tall))
            f.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - f.height); window.setFrame(f, display: true)
        }
    }
}

/// 창의 바탕. 묶음마다 상자를 그린다.
private final class KeysPage: NSView {
    var boxes: [NSRect] = [], lines: [NSRect] = [], click: () -> Void = {}
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill(); for b in boxes { NSBezierPath(roundedRect: b, xRadius: 8, yRadius: 8).fill() }
        NSColor.separatorColor.setFill(); for l in lines { l.fill(using: .sourceOver) }
    }
    override func mouseDown(with event: NSEvent) { click() }
    override func keyDown(with event: NSEvent) { if event.keyCode == 53 { window?.performClose(nil) } else { super.keyDown(with: event) } }          // Esc
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard Keys(event) == Keys(13, .command) else { return super.performKeyEquivalent(with: event) }          // ⌘W
        window?.performClose(nil); return true
    }
}

/// 한 줄: 하는 일, 지금 키, 그 아래의 안내
private final class KeyRow: NSView {
    let field = KeyField(tip: "") {}
    private let name: NSTextField, note = NSTextField(wrappingLabelWithString: "")
    init(_ title: String) {
        name = NSTextField(labelWithString: title)
        super.init(frame: .zero)
        name.font = .systemFont(ofSize: 13); note.font = .systemFont(ofSize: 11); note.alignment = .right; note.isSelectable = false
        for v in [name, field, note] as [NSView] { addSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    override var isFlipped: Bool { true }
    func say(_ s: String, bad: Bool) { note.stringValue = s; note.textColor = bad ? Look.warn : .secondaryLabelColor; note.isHidden = s.isEmpty }
    /// 폭에 맞춰 놓고, 필요한 높이를 돌려준다
    func fit(_ width: CGFloat) -> CGFloat {
        let w = field.wide, h = note.isHidden ? 0 : ceil(note.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: width - 24, height: 200)).height)
        name.frame = NSRect(x: 12, y: 10, width: width - 36 - w, height: 16)
        field.frame = NSRect(x: width - 12 - w, y: 5, width: w, height: 26)
        note.frame = NSRect(x: 12, y: 33, width: width - 24, height: h)
        return h > 0 ? 40 + h : 36
    }
}

/// 단축키 하나를 보여 주는 칸. 누르면 새 키를 기다린다.
final class KeyField: Press {
    enum Face { case still, off, waiting, bad }
    private(set) var text = "", face = Face.still
    override init(frame: NSRect) { super.init(frame: frame); refusesFirstResponder = false; focusRingType = .default }          // 키보드로도 고를 수 있게
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }
    private var words: NSAttributedString {
        let c: NSColor = face == .waiting ? .controlAccentColor : face == .bad ? Look.warn : face == .off ? .secondaryLabelColor : .labelColor
        return NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: face == .still || face == .bad ? .medium : .regular), .foregroundColor: c])
    }
    var wide: CGFloat { max(78, ceil(words.size().width) + 26) }
    func show(_ s: String, _ f: Face) { text = s; face = f; needsDisplay = true }

    private func shape(_ inset: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset), xRadius: 6, yRadius: 6) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.labelColor.withAlphaComponent(0.05 + strength() / 2).setFill(); shape(1).fill()
        let edge = shape(face == .waiting ? 1 : 1.5); edge.lineWidth = face == .waiting ? 2 : 1
        (face == .waiting ? .controlAccentColor : face == .bad ? Look.warn : NSColor.labelColor.withAlphaComponent(0.2)).setStroke(); edge.stroke()
        let w = words, z = w.size(); w.draw(at: NSPoint(x: bounds.midX - z.width / 2, y: bounds.midY - z.height / 2))
    }
    override var focusRingMaskBounds: NSRect { bounds.insetBy(dx: 1, dy: 1) }
    override func drawFocusRingMask() { shape(1).fill() }
}
