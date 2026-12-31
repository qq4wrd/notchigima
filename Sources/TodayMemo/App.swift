import AppKit
import Carbon.HIToolbox
import MemoCore
import ServiceManagement

@main
enum Main {
    @MainActor static var app: App?          // NSApplication은 delegate를 붙잡아 두지 않는다
    @MainActor static func main() {
        app = App()
        NSApplication.shared.delegate = app
        NSApplication.shared.setActivationPolicy(.accessory)         // Dock에 나타나지 않는다
        NSApplication.shared.run()
    }
}

/// 메뉴바 아이콘, 단축키, 오른쪽 클릭 메뉴
@MainActor
final class App: NSObject, NSApplicationDelegate {
    private var desk: Desk!, item: NSStatusItem!, keys: [HotKey] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        takeOver()
        let book = Book(root: Files.root, device: Files.device, outbox: Files.local)
        book.read = Files.read; book.write = Files.write
        desk = Desk(book: book)
        book.recover(); book.adopt()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "TodayMemo"
        item.button?.image = App.icon
        item.button?.toolTip = "노치지마 (⌥⇧T)"
        item.button?.target = self; item.button?.action = #selector(pressed)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        // 단축키를 바꾸려면 여기를 고친다
        keys = [HotKey(1, kVK_ANSI_T, optionKey | shiftKey) { [weak self] in self?.desk.toggle() },
                HotKey(2, kVK_ANSI_M, optionKey | shiftKey) { [weak self] in self?.desk.minimizeKey() }]

        if !UserDefaults.standard.bool(forKey: "opened") { UserDefaults.standard.set(true, forKey: "opened"); desk.open() }      // 처음 한 번은 메모를 바로 보여 준다
        startAtLogin()
    }
    /// 메뉴바 아이콘. 네모 한 변이 14pt이다. 색은 macOS가 메뉴바에 맞춰 정한다.
    private static let icon: NSImage = {
        let i = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setStroke()
            let box = NSBezierPath(roundedRect: NSRect(x: 2.75, y: 2.75, width: 12.5, height: 12.5), xRadius: 3, yRadius: 3)
            let check = NSBezierPath(); check.move(to: NSPoint(x: 5.9, y: 9.3)); check.line(to: NSPoint(x: 8.1, y: 11.5)); check.line(to: NSPoint(x: 12.2, y: 6.8))
            for p in [box, check] { p.lineWidth = 1.5; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke() }
            return true
        }
        i.isTemplate = true; i.accessibilityDescription = "노치지마"
        return i
    }()
    func applicationWillTerminate(_ notification: Notification) { desk.finish() }
    /// 이미 켜져 있는데 앱을 다시 열면 메모를 띄운다
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { desk.open(); return false }

    @objc private func pressed() {
        let e = NSApp.currentEvent
        guard e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true else { return desk.toggle(at: NSEvent.mouseLocation) }
        let menu = NSMenu()
        func add(_ title: String, _ act: Selector?, key: String = "", on: Bool = false) {
            let i = NSMenuItem(title: title, action: act, keyEquivalent: key)
            i.target = self; i.keyEquivalentModifierMask = [.option, .shift]; i.state = on ? .on : .off; menu.addItem(i)
        }
        add("메모 열기", #selector(openNote), key: "t"); add("최소화", #selector(minimize), key: "m", on: desk.mini)
        menu.addItem(.separator())
        add("저장 위치: " + Files.describe(Files.root), nil); add("저장 위치 바꾸기…", #selector(chooseFolder))
        add("로그인할 때 열기", #selector(flipLogin), on: SMAppService.mainApp.status == .enabled)
        if keys.contains(where: { !$0.works }) { add("다른 앱이 쓰고 있어서 켜지 못한 단축키가 있습니다", nil) }
        menu.addItem(.separator())
        add("끝내기", #selector(quit))
        item.menu = menu; item.button?.performClick(nil); item.menu = nil
    }
    @objc private func openNote() { desk.open() }
    @objc private func minimize() { desk.minimizeKey() }
    @objc private func quit() { NSApp.terminate(nil) }
    /// 이 앱이 다른 곳에서 또 켜져 있으면 끝내고, 적던 것을 저장할 때까지 기다린다. 둘이 함께 켜져 있으면 같은 기록에 쓴다.
    /// 1.2까지는 이름이 "오늘 할 일"이었다. 그 앱이 옆에 남아 있으면 휴지통에 넣고, 로그인할 때 열기를 새 이름으로 다시 등록하게 한다.
    private func takeOver() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0 != .current }, limit = Date() + 3
        others.forEach { $0.terminate() }
        while others.contains(where: { !$0.isTerminated }), Date() < limit { RunLoop.current.run(until: Date() + 0.05) }

        let folder = Bundle.main.bundleURL.deletingLastPathComponent(), old = folder.appendingPathComponent("오늘 할 일.app")
        guard folder.lastPathComponent == "Applications", Bundle(url: old)?.bundleIdentifier == id else { return }
        UserDefaults.standard.removeObject(forKey: "login")
        do { try FileManager.default.trashItem(at: old, resultingItemURL: nil) }
        catch { tell("예전 이름의 앱이 남아 있습니다.", "응용 프로그램 폴더에서 '오늘 할 일'을 휴지통에 넣어 주세요. 그대로 두면 로그인할 때 둘 다 켜집니다. 적어 둔 기록은 지워지지 않습니다.") }
    }
    /// 로그인할 때 열기는 처음 한 번만 켜 둔다. 그 뒤에 메뉴나 시스템 설정에서 끈 것은 되돌리지 않는다. 응용 프로그램 폴더 밖에서 시험 삼아 실행한 것은 등록하지 않는다.
    private func startAtLogin() {
        let app = SMAppService.mainApp, prefs = UserDefaults.standard
        guard prefs.object(forKey: "login") == nil, Bundle.main.bundleURL.deletingLastPathComponent().lastPathComponent == "Applications" else { return }
        do { if app.status != .enabled { try app.register() }; prefs.set(true, forKey: "login") } catch { NSLog("로그인 항목을 등록하지 못했습니다: %@", error.localizedDescription) }
    }
    @objc private func flipLogin() {
        do { if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }; UserDefaults.standard.set(true, forKey: "login") } catch { tell("로그인 항목을 바꾸지 못했습니다.", error.localizedDescription) }
    }
    /// OneDrive나 Google Drive 폴더처럼 다른 곳에 저장하고 싶을 때. 세 대에서 같은 폴더를 고르면 된다.
    @objc private func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        p.prompt = "여기에 저장"; p.message = "기록을 저장할 폴더를 고르세요. 맥마다 같은 폴더를 고르면 서로 연동됩니다."
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let folder = p.url else { return }
        UserDefaults.standard.set(folder.path, forKey: "folder")
        desk.move(to: folder)
    }
    private func tell(_ title: String, _ text: String) {
        let a = NSAlert(); a.messageText = title; a.informativeText = text
        NSApp.activate(ignoringOtherApps: true); a.runModal()
    }
}

/// 어느 앱을 쓰고 있든 듣는 단축키
final class HotKey {
    private static var acts: [UInt32: () -> Void] = [:]
    private var ref: EventHotKeyRef?
    let works: Bool

    init(_ id: UInt32, _ code: Int, _ modifiers: Int, act: @escaping () -> Void) {
        if HotKey.acts.isEmpty {
            var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
                var hit = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hit)
                HotKey.acts[hit.id]?()
                return noErr
            }, 1, &kind, nil, nil)
        }
        HotKey.acts[id] = act
        works = RegisterEventHotKey(UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x4D454D4F, id: id), GetEventDispatcherTarget(), 0, &ref) == noErr
    }
}
