import AppKit
import Carbon.HIToolbox
import MemoCore

/// 지금 쓰는 단축키. 이 맥의 설정에 기억하고, 어느 앱에서나 듣는 키를 macOS에 등록한다.
@MainActor
final class Keyboard {
    private(set) var keys: Shortcuts
    /// 화면에 보이는 이름. 쓰지 않는 것은 없다.
    private(set) var names: [Act: String] = [:]
    /// 눌러도 들어오지 않는 키를 누가 쓰고 있는지
    private(set) var stuck: [Act: String] = [:]
    /// 어느 앱에서나 듣는 키를 눌렀을 때, 단축키가 바뀌었을 때
    var press: (Act) -> Void = { _ in }, changed: [() -> Void] = []
    private var ears: [HotKey] = [], deaf = false
    private let prefs = UserDefaults.standard

    init() {
        keys = Shortcuts(saved: (prefs.dictionary(forKey: "keys") ?? [:]).compactMapValues { $0 as? [Int] })
        name()
    }
    private func name() { names = Dictionary(uniqueKeysWithValues: Act.allCases.compactMap { a in keys[a].map { (a, Keyboard.text($0)) } }) }

    /// `act`의 키를 바꾸고 바로 쓴다. nil이면 쓰지 않는다. 다른 일과 서로 바꿨으면 그 일을 돌려준다.
    @discardableResult func set(_ act: Act, _ k: Keys?) -> Act? { let other = keys.set(act, k); keep(); return other }
    func reset() { keys = Shortcuts(); keep() }
    private func keep() {
        if keys.isFirst { prefs.removeObject(forKey: "keys") } else { prefs.set(keys.saved, forKey: "keys") }
        listen(); changed.forEach { $0() }
    }

    /// 어느 앱에서나 듣는 키를 다시 등록하고, 들어오지 않는 키를 찾는다. 듣던 것을 먼저 그만두어야 다른 앱이 쓰는지 알 수 있다.
    func listen() {
        ears = []; deaf = false; name()
        let system = Keyboard.system
        stuck = Dictionary(uniqueKeysWithValues: Act.allCases.compactMap { a in keys[a].flatMap { system.contains($0) ? "macOS가" : HotKey.taken($0) ? "다른 앱이" : nil }.map { (a, $0) } })
        ears = Act.allCases.filter(\.anywhere).compactMap { a in keys[a].map { HotKey($0) { [weak self] in self?.press(a) } } }
    }
    /// 새 키를 고르는 동안에는 듣지 않는다. 지금 쓰는 키도 고를 수 있어야 한다.
    func mute() { ears = []; deaf = true }
    /// 그사이에 달라진 것이 있는지 다시 본다
    func check() { if !deaf { listen() } }
    func unmute() { if deaf { listen() } }
    /// 들어오지 않는 키를 새로 알게 되었는지. 같은 것은 한 번만 알린다.
    func news() -> Bool {
        let now = stuck.keys.compactMap { names[$0] }.sorted()
        guard !now.isEmpty, now != prefs.stringArray(forKey: "keys.told") else { return false }
        prefs.set(now, forKey: "keys.told"); return true
    }

    // MARK: 보여 주기

    /// 키의 이름. 글자는 이 맥에서 쓰는 자판을 따른다.
    static func text(_ k: Keys) -> String { k.text(letter) }

    /// "최소화 (⌘4)"처럼. 단축키가 없으면 이름만
    func tip(_ text: String, _ act: Act) -> String { tip(text, [(act, "")]) }
    func tip(_ text: String, _ acts: [(Act, String)]) -> String {
        let all = acts.compactMap { a, note in names[a].map { note.isEmpty ? $0 : $0 + " " + note } }
        return all.isEmpty ? text : text + " (" + all.joined(separator: ", ") + ")"
    }
    /// 메뉴 항목 오른쪽에 보이게 한다
    func show(_ act: Act, on item: NSMenuItem) {
        guard let k = keys[act] else { return }
        item.keyEquivalent = Keyboard.signs[k.code] ?? Keyboard.letter(k.code)?.lowercased() ?? ""
        item.keyEquivalentModifierMask = k.mods.flags
    }
    /// 글자가 없는 키를 메뉴에 적을 때 쓰는 글자. 뒤의 것은 macOS가 정해 둔 번호다.
    private static let signs: [Int: String] = [36: "\r", 48: "\t", 49: " ", 51: "\u{8}", 53: "\u{1B}", 126: "\u{F700}", 125: "\u{F701}", 123: "\u{F702}", 124: "\u{F703}", 117: "\u{F728}", 115: "\u{F729}", 119: "\u{F72B}", 116: "\u{F72C}", 121: "\u{F72D}"]
        .merging(Keys.functions.enumerated().map { ($0.element, String(UnicodeScalar(UInt16(0xF704 + $0.offset))!)) }) { a, _ in a }
    /// 글자 키의 이름. 한글 자판을 쓰는 중이어도 함께 쓰는 영문 자판의 글자로 보여 준다.
    private static func letter(_ code: Int) -> String? {
        guard let board = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(), let raw = TISGetInputSourceProperty(board, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        var dead: UInt32 = 0, count = 0, out = [UniChar](repeating: 0, count: 4)
        let bad = CFDataGetBytePtr(layout).withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate($0, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, out.count, &count, &out)
        }
        let s = String(utf16CodeUnits: out, count: count).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).uppercased()
        return bad != noErr || s.isEmpty ? nil : s
    }

    // MARK: macOS가 쓰는 키

    /// 시스템 설정의 단축키 가운데 켜 둔 것
    static var system: Set<Keys> {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let all = list?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return Set(all.compactMap { d in
            guard d[kHISymbolicHotKeyEnabled] as? Bool == true, let code = d[kHISymbolicHotKeyCode] as? Int, let mods = d[kHISymbolicHotKeyModifiers] as? Int, (0...127).contains(code) else { return nil }
            // Fn(지구본)과 함께 누르는 키는 뺀다. F1이나 화살표 같은 키에는 누르지 않아도 Fn이 붙어 있다.
            let fn = mods & Int(kEventKeyModifierFnMask) != 0, always = Keys.functions.contains(code) || Keys.arrows.contains(code) || code == kVK_ForwardDelete
            return fn && !always ? nil : Keys(code, Keys.Mods(carbon: mods))
        })
    }
}

extension Keys { init(_ e: NSEvent) { self.init(Int(e.keyCode), Mods(e.modifierFlags)) } }
extension Keys.Mods {
    private static let table: [(Keys.Mods, NSEvent.ModifierFlags, Int)] = [(.control, .control, controlKey), (.option, .option, optionKey), (.shift, .shift, shiftKey), (.command, .command, cmdKey)]
    init(_ flags: NSEvent.ModifierFlags) { self.init(Keys.Mods.table.filter { flags.contains($0.1) }.map(\.0)) }
    init(carbon: Int) { self.init(Keys.Mods.table.filter { carbon & $0.2 != 0 }.map(\.0)) }
    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(Keys.Mods.table.filter { contains($0.0) }.map(\.1)) }
    var carbon: UInt32 { UInt32(Keys.Mods.table.filter { contains($0.0) }.reduce(0) { $0 | $1.2 }) }
}

/// 어느 앱을 쓰고 있든 듣는 키 하나. 없어지면 그만 듣는다.
final class HotKey {
    private static var acts: [UInt32: () -> Void] = [:], count: UInt32 = 0
    private let id: UInt32, refs: [EventHotKeyRef]

    init(_ k: Keys, act: @escaping () -> Void) {
        if HotKey.count == 0 {
            var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
                var hit = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hit)
                HotKey.acts[hit.id]?()
                return noErr
            }, 1, &kind, nil, nil)
        }
        HotKey.count += 1
        let id = HotKey.count
        HotKey.acts[id] = act
        self.id = id; refs = k.places.compactMap { HotKey.register($0, k.mods, id) }
    }
    deinit { refs.forEach { UnregisterEventHotKey($0) }; HotKey.acts[id] = nil }

    private static func register(_ code: Int, _ mods: Keys.Mods, _ id: UInt32, alone: Bool = false) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(code), mods.carbon, EventHotKeyID(signature: 0x4D454D4F, id: id), GetEventDispatcherTarget(), OptionBits(alone ? kEventHotKeyExclusive : 0), &ref)
        return ref
    }
    /// 다른 앱이 혼자 쓰기로 한 키인지. 혼자 쓰겠다고 해 보면 알 수 있다. 함께 쓰는 키로 등록한 앱은 macOS가 알려 주지 않는다. 그때는 두 앱이 함께 움직인다.
    static func taken(_ k: Keys) -> Bool {
        guard let ref = register(k.code, k.mods, 0, alone: true) else { return true }
        UnregisterEventHotKey(ref); return false
    }
}
