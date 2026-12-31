import AppKit
import MemoCore

/// 다른 앱을 앞에서 밀어내지 않고 글자만 받는 창
final class NotePanel: NSPanel {
    var keys: (NSEvent) -> Bool = { _ in false }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if keys(event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

/// 메모 창과 그 안에서 일어나는 일
@MainActor
final class Desk: NSObject, NSWindowDelegate {
    private let book: Book, prefs = UserDefaults.standard
    private let panel: NotePanel, paper = PaperView(), strip = StripView()
    private let pad = NoteView.make(editable: true), all = NoteView.make(editable: false), leaf = LeafView()
    private let body: NSScrollView, weekly: NSScrollView, leftBox: NSScrollView
    private var header: HeaderView!, left: LeftView!

    private var today = Day(), view = Day(), monday = Day().monday, week = false
    private(set) var mini: Bool
    private var pinned: Bool, alarm = false
    private var shown = false               // 열려 있는지. 닫히면서 옅어지는 동안은 이미 닫힌 것으로 본다
    private var picks: [Book.Pick] = [], from = Day()
    private var typedAt = Date.distantPast, openedAt = Date.distantPast, closedAt = Date.distantPast, owed = false, beat = 0
    private var saving: Timer?, monitor: Any?
    private var bridge: Bridge?             // 저장 위치가 iCloud Drive가 아닐 때, 아이폰이 쓰는 폴더와 잇는다
    private(set) var stuck = false          // 아이폰이 쓰는 폴더에 적지 못했는지

    init(book: Book) {
        self.book = book
        mini = prefs.bool(forKey: "mini"); pinned = prefs.bool(forKey: "pinned")
        panel = NotePanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 500), styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: true)
        body = Desk.scroll(pad); weekly = Desk.scroll(all); leftBox = Desk.scroll(nil)
        super.init()
        left = LeftView(all: { [weak self] in if let s = self { s.take(s.picks) } }, hide: { [weak self] in self?.hideLeft() })
        left.pick = { [weak self] in if let s = self, s.picks.indices.contains($0) { s.take([s.picks[$0]]) } }
        leftBox.documentView = left
        header = HeaderView(today: { [weak self] in self?.home() }, week: { [weak self] in self?.flipWeek() }, mini: { [weak self] in self?.minimize() }, pin: { [weak self] in self?.flipPin() })
        header.slide = { [weak self] in self?.fade(to: $0) }

        panel.isFloatingPanel = true; panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]          // 전체 화면 앱 위에도 뜬다
        panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false; panel.animationBehavior = .none
        panel.isOpaque = false; panel.backgroundColor = .clear
        panel.title = "오늘 할 일"; panel.delegate = self
        panel.keys = { [weak self] in self?.key($0) ?? false }

        paper.wantsLayer = true; leaf.wantsLayer = true
        for v in [body, weekly, leftBox, leaf, strip, header] as [NSView] { paper.addSubview(v) }
        paper.arrange = { [weak self] in self?.arrange($0) }
        paper.hover = { [weak self] in self?.header.hovering = $0; self?.header.needsLayout = true }
        panel.contentView = paper
        all.textContainerInset = NSSize(width: 14, height: 10)
        pad.edited = { [weak self] in self?.typed() }
        for v in [pad, all] { v.escape = { [weak self] in self?.escape() } }
        strip.pick = { [weak self] in self?.show($0) }
        strip.turn = { [weak self] in self?.browse($0) }

        book.busy = { [weak self] in self?.typing() ?? false }
        book.changed = { [weak self] in self?.arrived($0) }
        book.trouble = { [weak self] in self?.trouble($0 != nil) }
        limit(); refresh(); paint()
        reload { [weak self] in self?.pad.caretToEnd() }
        Timer.scheduledTimer(timeInterval: 4, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(switched), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }
    private static func scroll(_ v: NSView?) -> NSScrollView {
        let s = NSScrollView()
        s.drawsBackground = false; s.borderType = .noBorder; s.hasVerticalScroller = true; s.autohidesScrollers = true; s.scrollerStyle = .overlay
        s.documentView = v
        return s
    }

    // MARK: 배치

    private func arrange(_ b: NSRect) {
        let top: CGFloat = mini ? 20 : 40, foot: CGFloat = mini ? 0 : 50
        header.frame = NSRect(x: 0, y: 0, width: b.width, height: top)
        strip.frame = NSRect(x: 0, y: b.height - foot, width: b.width, height: foot)
        leaf.frame = NSRect(x: 0, y: top, width: b.width, height: max(0, b.height - top - foot))
        var y = top
        if !leftBox.isHidden {
            let full = left.fit(b.width), h = min(full, leaf.frame.height * 0.42)
            left.setFrameSize(NSSize(width: b.width, height: full))
            leftBox.frame = NSRect(x: 0, y: y, width: b.width, height: h); paper.tint = leftBox.frame; y += h
        } else if !paper.tint.isEmpty { paper.tint = .zero }
        let rest = NSRect(x: 0, y: y, width: b.width, height: max(0, b.height - foot - y))
        body.frame = rest; weekly.frame = rest
        let inset = NSSize(width: mini ? 12 : 14, height: mini ? 0 : 10)
        if pad.textContainerInset != inset { pad.textContainerInset = inset }
        for (box, v) in [(body, pad), (weekly, all)] { v.minSize = NSSize(width: 0, height: box.contentSize.height); v.setFrameSize(NSSize(width: box.contentSize.width, height: v.frame.height)); v.sizeToFit() }
    }

    private func refresh() {
        let name = NSMutableAttributedString(string: week ? "\(monday.short) – \((monday + 6).short)" : view.title(from: today), attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold), .foregroundColor: Look.ink])
        let note = alarm ? "저장 안 됨" : week ? "" : view == today + 1 ? "내일" : view == today + -1 ? "어제" : ""
        name.append(NSAttributedString(string: note.isEmpty ? "" : "  " + note, attributes: [.font: Look.small, .foregroundColor: Look.dim]))
        header.title.attributedStringValue = name
        header.slim = mini; header.alarm = alarm; header.away = week || view != today; header.week.on = week; header.pin.on = pinned
        header.mini.name(mini ? "날짜와 버튼 다시 보기 (⌘4)" : "최소화 (⌘4)"); header.mini.symbol(mini ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
        header.pin.symbol(pinned ? "pin.fill" : "pin"); header.needsLayout = true

        strip.show(monday, today: today, selected: week ? nil : view, marked: { book.page($0).written })
        strip.isHidden = mini; body.isHidden = week; weekly.isHidden = !week
        let l = week || mini || view != today ? nil : book.left(for: today)
        picks = l?.picks ?? []; from = l?.from ?? today; leftBox.isHidden = picks.isEmpty
        left.show("\(from == today + -1 ? "어제" : from.short + "에") 남은 일", picks.map(\.title))
        if week { writeWeek() }
        paper.band = mini ? 0 : 40; paper.needsLayout = true
    }

    /// 한 주에 적은 것을 날짜별로. 접은 토글은 접힌 채로 보인다. 하루치를 누르면 그날로 간다.
    private func writeWeek() {
        let out = NSMutableAttributedString(string: "")
        var blocks: [NoteView.Block] = []
        for d in (0..<7).map({ monday + $0 }) where book.page(d).written {
            if out.length > 0 { out.append(NSAttributedString(string: "\n\n", attributes: Look.style())) }
            let from = out.length
            out.append(NSAttributedString(string: d.title(from: today), attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: Look.dim]))
            let head = NSRange(location: from, length: out.length - from)
            for r in Script.shown(book.page(d).rows) where !r.blank { out.append(NSAttributedString(string: "\n", attributes: Look.style())); out.append(Look.row(r)) }
            blocks.append(NoteView.Block(all: NSRange(location: from, length: out.length - from), head: head, act: { [weak self] in self?.show(d) }))
        }
        all.show(out, blocks)
    }
    private func hideLeft() { book.hideLeft(today); later(); refresh(); panel.makeFirstResponder(pad) }
    private func take(_ p: [Book.Pick]) {
        pad.commit()
        book.take(p, from: from, to: today)
        pad.patch(to: book.page(view).rows); pad.caretToEnd()
        later(); refresh(); panel.makeFirstResponder(pad)
    }

    // MARK: 장 넘기기

    private func show(_ day: Day) {
        pad.commit()
        if day != view { store(); view = day; pad.show(book.page(day).rows) }
        monday = day.monday; week = false
        refresh(); reload()
        if shown { panel.makeFirstResponder(pad) }
    }
    private func home() { show(today) }
    /// 앞뒤 주로 넘긴다. 보고 있던 장이 책장처럼 넘어간다.
    private func browse(_ days: Int) {
        pad.commit()
        let old = leaf.picture()
        monday = monday + days; look()
        leaf.turn(old, forward: days > 0)
    }
    private func flipWeek() { if week { show(view.monday == monday ? view : today) } else { pad.commit(); monday = view.monday; look() } }
    /// 한 주 보기로
    private func look() { week = true; refresh(); reload(); if shown { panel.makeFirstResponder(all) } }
    private func flipPin() { pinned.toggle(); prefs.set(pinned, forKey: "pinned"); refresh() }

    /// 다른 맥의 내용을 합치기 직전에 불린다. 한글을 조합하는 중이면 기다리게 하고, 아니면 방금 친 글자까지 먼저 넘겨서 합치다가 덮이지 않게 한다.
    private func typing() -> Bool {
        if pad.hasMarkedText() { return true }
        if book.edit(view, pad.rows) { later() }
        return false
    }
    private func typed() {
        typedAt = Date()
        if book.edit(view, pad.rows) { later(); refresh() }
    }
    private func later() {
        saving?.invalidate()
        saving = Timer.scheduledTimer(timeInterval: 0.6, target: self, selector: #selector(saveNow), userInfo: nil, repeats: false)
    }
    @objc private func saveNow() { store() }
    private func store() { book.save(); if bridge != nil { book.settled { [weak self] in self?.carry() } } }

    private func reload(_ then: @escaping () -> Void = {}) {
        book.load(monday...(monday + 6))
        book.load((today + -31)...(today + 7), then: then)
    }
    private func arrived(_ days: Set<Day>) {
        if days.contains(view) { pad.patch(to: book.page(view).rows) }
        refresh()
    }
    private func trouble(_ on: Bool) { if on != alarm { alarm = on; refresh() } }

    /// 4초마다. 날이 바뀌면 새 장을 띄우고(한창 적고 있으면 1분 쉴 때까지 기다린다), 다른 맥에서 온 내용을 읽는다.
    @objc private func tick() {
        let now = Day()
        if now != today { owed = owed || (view == today && !week); today = now; refresh(); reload() }
        if owed, !(panel.isKeyWindow && Date().timeIntervalSince(typedAt) < 60), !pad.hasMarkedText() { owed = false; show(today) }
        beat += 1
        if shown || beat % 15 == 0 { reload(); if book.pending { store() }; book.publish() }
        if shown || beat % 5 == 0 { carry(all: beat % 150 == 0) }
    }

    /// 아이폰과 잇기를 켜고 끈 뒤에, 그리고 저장 위치를 바꾼 뒤에 부른다
    func link() {
        bridge = prefs.bool(forKey: "phone") && Files.apart ? Bridge(Files.shelf(Files.root), Files.shelf(Files.phone), device: book.device) : nil
        stuck = false; carry(all: true)
    }
    /// 아이폰이 쓰는 폴더와 맞춘다. 평소에는 요즘 것과 보고 있는 것만 보고, 가끔 모든 달을 살핀다.
    private func carry(all: Bool = false) {
        guard let bridge else { return }
        bridge.carry(all ? nil : Set([today + -31, today, today + 7, monday, monday + 6, view].map(\.month))) { [weak self] news, problem in
            guard let self, self.bridge === bridge else { return }
            self.stuck = problem != nil
            if !news.isEmpty { self.reload() }
        }
    }

    // MARK: 열고 닫기

    /// 메뉴바 아이콘을 눌렀을 때
    func toggle(at mouse: NSPoint) { if shown { close() } else { open(at: mouse) } }
    /// 단축키를 눌렀을 때. 떠 있지만 글자를 받지 않는 상태면 닫지 않고 적을 수 있게 한다.
    func toggle() { if shown && panel.isKeyWindow { close() } else { open() } }

    func open(at mouse: NSPoint? = nil) {
        tick()
        if !shown {
            if Date().timeIntervalSince(closedAt) > 300, week || view != today { show(today) }        // 5분 넘게 닫혀 있었으면 오늘 장부터
            if !panel.isVisible { panel.alphaValue = 0 }
            place(at: mouse); calm(paper)
        }
        shown = true
        refresh(); reload(); carry()
        panel.orderFrontRegardless(); panel.makeKey(); openedAt = Date()
        appear(1, 0.16); Pointer.follow(true)
        panel.makeFirstResponder(week ? all : pad)
        if monitor == nil { monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.outside() } }
    }
    func close() {
        guard shown else { return }
        pad.commit(); store()
        shown = false; closedAt = Date()
        appear(0, 0.12)
        Timer.scheduledTimer(timeInterval: 0.13, target: self, selector: #selector(gone), userInfo: nil, repeats: false)
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }
    /// 다 옅어졌으면 창을 치운다. 그사이에 다시 열었으면 그대로 둔다.
    @objc private func gone() { if !shown { panel.orderOut(nil); Pointer.follow(false) } }
    /// 열 때는 서서히 나타나고 닫을 때는 서서히 사라진다
    private func appear(_ alpha: CGFloat, _ time: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in context.duration = time; panel.animator().alphaValue = alpha }
    }
    /// 닫힐 때 마우스가 올라가 있던 버튼이 칠해진 채로 다시 열리지 않게 한다
    private func calm(_ v: NSView) { (v as? Press)?.hover = false; for x in v.subviews { calm(x) } }

    /// 창 바깥을 눌렀을 때. 고정했거나 최소화했으면 그대로 둔다.
    private func outside() { if shown, !pinned, !mini { close() } }
    /// 다른 앱으로 옮겨 갔을 때. 막 열었을 때 뒤늦게 오는 알림은 넘긴다.
    @objc private func switched() { if Date().timeIntervalSince(openedAt) > 1 { outside() } }
    /// Esc. 고정했거나 최소화했으면 창은 두고, 쓰던 앱이 다시 키보드를 받게 한다.
    private func escape() {
        guard pinned || mini else { return close() }
        pad.commit(); panel.orderOut(nil); panel.orderFrontRegardless()
    }
    func finish() { pad.commit(); book.save(wait: true); carry(); bridge?.wait() }
    func move(to folder: URL) { pad.commit(); book.move(to: folder); reload(); link() }

    /// 고정했거나 최소화했으면 지난번 자리에, 아니면 메뉴바 아이콘 아래에 연다
    private func place(at mouse: NSPoint?) {
        let old = kept(), size = old?.size ?? (mini ? NSSize(width: 300, height: 180) : NSSize(width: 340, height: 500))
        if mini || pinned, let old, NSScreen.screens.contains(where: { $0.visibleFrame.contains(NSPoint(x: old.midX, y: old.maxY - 10)) }) { return panel.setFrame(old, display: true) }
        let at = mouse ?? NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(at, $0.frame, false) }) ?? NSScreen.main else { return }
        if let mouse { prefs.set(Double(screen.frame.maxX - mouse.x), forKey: "icon") }                 // 단축키로 열 때도 같은 자리에
        let area = screen.visibleFrame, middle = screen.frame.maxX - CGFloat(prefs.object(forKey: "icon") as? Double ?? Double(size.width / 2 + 10))
        let x = min(max(middle - size.width / 2, area.minX + 8), area.maxX - size.width - 8)
        panel.setFrame(NSRect(x: x, y: max(area.minY, area.maxY - size.height - 6), width: size.width, height: size.height), display: true)
    }
    private var slot: String { mini ? "frame.mini" : "frame.full" }
    private func kept() -> NSRect? { prefs.string(forKey: slot).map { NSRectFromString($0) }.flatMap { $0.isEmpty ? nil : $0 } }
    private func keep() { if shown { prefs.set(NSStringFromRect(panel.frame), forKey: slot) } }
    func windowDidMove(_ notification: Notification) { keep() }
    func windowDidResize(_ notification: Notification) { keep(); panel.invalidateShadow() }

    // MARK: 최소화와 투명도

    private func limit() { panel.minSize = mini ? NSSize(width: 150, height: 60) : NSSize(width: 290, height: 260) }

    /// ⌘4. 날짜와 버튼을 숨기고 메모만 남긴다. 다시 부르면 돌아온다. 크기와 투명도는 상태마다 따로 기억한다.
    func minimize() {
        pad.commit(); keep()
        let was = panel.frame
        mini.toggle(); prefs.set(mini, forKey: "mini"); week = false; monday = view.monday
        limit(); refresh(); paint()
        guard shown else { return }
        let size = kept()?.size ?? (mini ? NSSize(width: was.width, height: 180) : NSSize(width: 340, height: 500))
        var f = NSRect(x: was.minX, y: was.maxY - size.height, width: size.width, height: size.height)
        if let a = (panel.screen ?? NSScreen.main)?.visibleFrame { f.origin.x = max(a.minX, min(f.minX, a.maxX - f.width)); f.origin.y = max(a.minY, f.minY) }
        panel.setFrame(f, display: true); panel.makeFirstResponder(pad)
    }
    /// ⌥⇧M. 닫혀 있으면 최소화한 모양으로 연다.
    func minimizeKey() { if shown { minimize() } else { if !mini { minimize() }; open() } }

    private static let levels: [CGFloat] = [0.3, 0.6, 1]          // ⌘1 흐리게(어둡게), ⌘2 중간, ⌘3 진하게(밝게)
    private var opacity: CGFloat {
        get { CGFloat(prefs.object(forKey: mini ? "opacity.mini" : "opacity.full") as? Double ?? (mini ? 0.6 : 1)) }
        set { prefs.set(Double(newValue), forKey: mini ? "opacity.mini" : "opacity.full") }
    }
    private func fade(to v: CGFloat) { opacity = min(1, max(0.15, v)); paint() }
    /// 바탕은 고른 만큼 비치고, 글자는 읽을 수 있게 조금 덜 흐려진다
    private func paint() {
        let v = opacity, ink = v > 0.99 ? 1 : 0.35 + 0.65 * v
        paper.opacity = v
        for x in [header, strip, body, weekly, leftBox] as [NSView] { x.alphaValue = ink }
        header.slider.doubleValue = Double(v)
        panel.hasShadow = v > 0.95; panel.invalidateShadow()
    }

    /// 메모에 커서가 있을 때 듣는 단축키. 다른 앱도 쓰는 키라서 메모 밖에서는 듣지 않는다. 자판 위치로 보아서 한글 상태에서도 듣는다.
    private func key(_ e: NSEvent) -> Bool {
        let m = e.modifierFlags.intersection([.command, .option, .shift, .control])
        if m == [.command, .option], e.keyCode == 126 { fade(to: opacity + 0.1); return true }        // ⌥⌘↑ 진하게
        if m == [.command, .option], e.keyCode == 125 { fade(to: opacity - 0.1); return true }        // ⌥⌘↓ 흐리게
        guard m == [.command] else { return false }
        switch e.keyCode {
        case 18, 83: fade(to: Desk.levels[0])                               // ⌘1 (뒤의 번호는 숫자 키패드)
        case 19, 84: fade(to: Desk.levels[1])                               // ⌘2
        case 20, 85: fade(to: Desk.levels[2])                               // ⌘3
        case 21, 86: if !e.isARepeat { minimize() }                         // ⌘4
        case 35: if !e.isARepeat, !mini { flipPin() }                       // ⌘P. 최소화한 동안은 어차피 닫히지 않는다
        case 13: close()                                                    // ⌘W
        default: return false
        }
        return true
    }
}
