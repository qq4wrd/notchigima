import AppKit
@testable import MemoApp

/// 보기로 적은 메모가 든 앱의 창. 저장 폴더와 설정을 모두 임시 폴더 `tmp`에 두어서, 쓰고 있는 앱과 기록은 건드리지 않는다.
@MainActor func rig(_ pages: [(Int, [Row])], _ size: NSSize, _ tmp: URL) -> Desk {
    UserDefaults.scratch = UserDefaults(suiteName: tmp.appendingPathComponent("settings-" + UUID().uuidString).path)!
    let d = Day(), w = Book(root: tmp, device: "sample00")
    for (n, rows) in pages { w.edit(d + n, rows) }
    w.save(wait: true)
    let desk = Desk(book: Book(root: tmp, device: "view0000"), keyboard: Keyboard())
    desk.panel.setFrame(NSRect(origin: .zero, size: size), display: false)
    spin(0.7)
    return desk
}
@MainActor func plain(_ w: CGFloat, _ h: CGFloat, _ memo: NSRect) -> Stage {
    let s = Stage(w, h, caption: 45) { color(0xECECE7).setFill(); NSRect(x: 0, y: 0, width: w, height: h).fill() }
    s.place = memo
    return s
}

/// 적기: 체크박스, 불릿, 토글
@MainActor func writing(_ tmp: URL) -> Gif {
    let size = NSSize(width: 340, height: 340), a = Show(rig([], size, tmp), plain(420, 458, NSRect(x: 40, y: 88, width: 340, height: 340)))
    a.hold(0.8)
    a.mark(["[", "]"], "체크박스", ["[", "]"]); a.type("발표 자료 고치기"); a.enter(); a.type("메일 답장"); a.enter(); a.enter()
    a.mark(["-", "Space"], "불릿", ["-", " "]); a.type("화분에 물 주기"); a.enter(); a.enter()
    a.mark([">", "Space"], "토글", [">", " "]); a.type("장보기"); a.enter()
    a.mark(["[", "]"], "토글 안에도 체크박스", ["[", "]"]); a.type("우유"); a.enter(); a.type("달걀"); a.hold(0.4)
    a.chord(["⌘", "Enter"], "체크") { precondition(a.desk.panel.keys(Show.key(36))) }; a.hold(0.9)
    a.say([], "눌러서 체크"); a.box("발표 자료"); a.leave(); a.hold(0.6)
    a.say([], "세모를 눌러 접기"); a.box("장보기"); a.hold(0.9)
    a.say([], "다시 눌러 펴기"); a.press(); a.leave(); a.hold(1.6)
    let want = [Row("발표 자료 고치기", .done), Row("메일 답장", .todo), Row("화분에 물 주기", .dot), Row("장보기", .open), Row("우유", .todo, 1), Row("달걀", .done, 1)]
    precondition(a.pad.rows == want, "unexpected rows: \(a.pad.rows)")
    a.s.close()
    return a.s.gif
}

/// 창: 투명도, 최소화. 메모만 크게 보여 준다. 비치는 정도가 보이게 뒤에 풍경을 둔다.
@MainActor func windowing(_ tmp: URL) -> Gif {
    let W: CGFloat = 420, H: CGFloat = 458, full = NSRect(x: 40, y: 102, width: 340, height: 320)
    let s = Stage(W, H, caption: 41) {
        color(0xECECE7).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
        scenery(NSRect(x: 0, y: 66, width: W, height: H - 66), sun: (0.8, 0.69), size: 0.17, tall: 0.8)
        fine("※ 단축키는 원하는 키로 바꿀 수 있습니다.", 9.5, at: NSPoint(x: W / 2, y: 11))
    }
    s.place = full
    let desk = rig([(0, [Row("오후 3시 팀 회의"), Row("발표 자료 고치기", .todo), Row("메일 답장하기", .todo), Row("점심 예약", .done), Row("화분에 물 주기", .dot)])], full.size, tmp), a = Show(desk, s)
    func see() { let v = desk.paper.opacity; s.shade = v > 0.95; s.caretAlpha = v > 0.99 ? 1 : 0.35 + 0.65 * v }
    func fit(_ h: CGFloat) { s.place = NSRect(x: full.minX, y: full.maxY - h, width: full.width, height: h); desk.panel.setFrame(NSRect(origin: .zero, size: s.place.size), display: false); see() }

    a.hold(1)
    for (k, code, n) in [("1", 18, "흐리게"), ("2", 19, "중간"), ("3", 20, "진하게")] as [(String, UInt16, String)] { a.chord(["⌘", k], "투명도 " + n) { precondition(desk.panel.keys(Show.key(code))); see() }; a.hold(0.95) }
    a.chord(["⌘", "4"], "최소화") { precondition(desk.panel.keys(Show.key(21))); fit(180) }; precondition(desk.mini); a.hold(1.2)
    a.say([], "최소화하면 다른 곳을 눌러도 안 닫힘"); a.move(NSPoint(x: 236, y: 172)); s.frame(0.3)
    s.down = true; a.focus = false; a.snap(0.16); s.down = false; a.snap(1.2)
    a.move(NSPoint(x: W + 24, y: 110), 0.4); s.cursor = nil
    a.chord(["⌥", "⇧", "M"], "되돌리기") { desk.minimize(); fit(320) }; precondition(!desk.mini); a.hold(1.2)
    s.close()
    return s.gif
}

/// 날짜: 남은 일 가져오기, 다른 날, 한 주
@MainActor func dating(_ tmp: URL) -> Gif {
    let size = NSSize(width: 340, height: 390)
    let desk = rig([(0, [Row("오후 3시 팀 회의"), Row("발표 자료 고치기", .todo), Row("점심 예약", .done)]), (-1, [Row("운동 30분", .done), Row("택배 보내기", .todo)]), (-3, [Row("주간 계획 세우기", .done), Row("도서관 책 반납", .done)]),
                    (-9, [Row("송년회 장소 정하기", .done)]), (-7, [Row("케이크 찾기", .done), Row("선물 포장지 사기", .done)]), (-6, [Row("사진 정리하기", .dot)])], size, tmp)
    let a = Show(desk, plain(420, 508, NSRect(x: 40, y: 88, width: 340, height: 390)))
    a.hold(1)
    a.say([], "어제 남은 일을 누르면 오늘로 옮겨짐"); a.tap(desk.left.rows[0], x: 70); a.leave(120, -60); a.hold(1.1)
    precondition(a.pad.rows.last == Row("택배 보내기", .todo), "not taken: \(a.pad.rows)")
    a.say([], "날짜를 누르면 그날로 이동"); a.tap(desk.strip.cells[3]); a.leave(10, 60); a.hold(1.1)
    a.focus = false
    a.say([], "주간: 한 주 모아 보기"); a.tap(desk.header.week); a.leave(56, 36); a.hold(1.2)
    a.say([], "< >: 앞뒤 주로 넘기기"); a.tap(desk.strip.cells[0]) { let old = a.shot(); desk.strip.cells[0].act(); a.turn(old, forward: false) }; a.leave(-24, -12); a.hold(1.2)
    a.say([], "오늘: 오늘로 돌아가기"); a.tap(desk.header.today) { desk.header.today.act(); a.focus = true; a.snap(0.04) }; a.leave(56, 36); a.hold(1.3)
    a.s.close()
    return a.s.gif
}

/// make.sh가 장면마다 한 번씩 부른다: maker <장면> <그림 폴더> <확인용 폴더> [따로 남겨서 볼 시각(초)...]
@MainActor func runAll() throws {
    let arg = CommandLine.arguments, scene = arg[1], out = URL(fileURLWithPath: arg[2]), proof = URL(fileURLWithPath: arg[3]), began = Date()
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("memo-gif-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }
    NSApplication.shared.setActivationPolicy(.prohibited); NSApp.appearance = NSAppearance(named: .aqua)
    let g: Gif
    switch scene {
    case "ad": g = advert(tmp, icon: NSImage(contentsOfFile: "Resources/AppIcon.icns")!)
    case "notch": g = opening(tmp)
    case "write": g = writing(tmp)
    case "window": g = windowing(tmp)
    case "days": g = dating(tmp)
    case "stills": try stills(tmp, out); print("stills: today.png, today-dark.png, week.png, opacity.png, keys.png"); return
    case "dmg": try backdrop(URL(fileURLWithPath: "Resources/dmg")); print("dmg: Resources/dmg/background.png, background@2x.png"); return
    default: print("없는 장면: \(scene)"); exit(1)
    }
    let file = out.appendingPathComponent(scene + ".gif"), bytes = try g.write(file), wide = g.w > g.h
    let seen = g.check(file, sheet: proof.appendingPathComponent(scene + ".png"), columns: wide ? 5 : 6, rows: Int(g.seconds / 4), width: wide ? 380 : 300, dump: arg.dropFirst(4).compactMap(Double.init))
    print(scene, "\(g.w)x\(g.h)", String(format: "%.1f초, %.2fMB, \(g.count)장, 만드는 데 %.0f초,", g.seconds, Double(bytes) / 1_000_000, Date().timeIntervalSince(began)), seen)
}
try MainActor.assumeIsolated { try runAll() }
