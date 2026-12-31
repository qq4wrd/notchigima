import UIKit

// 화면: 저장, 합치기, 장 넘기기, 폴더 옮기기. 진짜 창에서, 임시 폴더에 적는다.

/// 앱의 `Scene` 대신, 임시 폴더를 쓰는 화면을 연다
@MainActor final class Stage: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard mode == "desk", let scene = scene as? UIWindowScene else { return }
        UIView.setAnimationsEnabled(false)
        let w = UIWindow(windowScene: scene); window = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { desk(w) }
    }
}

@MainActor func desk(_ window: UIWindow) {
    let fm = FileManager.default, d = Day(), local = top.appendingPathComponent("local"), cloud = top.appendingPathComponent("com~apple~CloudDocs/TodayMemo")
    func files(_ u: URL) -> [String] { ((fm.enumerator(atPath: u.path)?.allObjects as? [String]) ?? []).filter { $0.hasSuffix(".json") || $0.hasSuffix(".md") }.sorted() }
    func md(_ u: URL, _ d: Day) -> String? { try? String(contentsOf: u.appendingPathComponent("\(d.month)/\(d.key).md"), encoding: .utf8) }
    func lock(_ on: Bool) { try! fm.setAttributes([.posixPermissions: on ? 0o500 : 0o700], ofItemAtPath: cloud.appendingPathComponent(".todaymemo/\(d.month)").path) }
    let s = Steps()

    // 맥이 먼저 적어 둔 폴더가 있고, 아이폰은 아직 자기 안에만 적는다
    let mac = Book(root: cloud, device: "macmacma")
    for n in -5 ... -2 { mac.edit(d + n, [Row("맥 \(n)일", .todo), Row("끝", .done)]) }
    mac.edit(d + -1, [Row("장보기", .todo), Row("우유", .dot, 1), Row("전화", .todo), Row("끝낸 것", .done)]); mac.save(wait: true)
    let book = Book(root: local, device: "phonepho", outbox: local); book.read = Files.read; book.write = Files.write; book.list = Files.list
    let desk = Desk(book: book), pad = desk.pad; window.rootViewController = desk; window.makeKeyAndVisible(); desk.wake()

    s.add("자판 띄우기") { same(pad.becomeFirstResponder(), true, "메모에 커서를 둔다") }
    s.add("적기", 1.2) { for c in ["우", "유", "\n", "[", "]", "빵"] { pad.insertText(c) } }
    s.add("아이폰 안에 저장") { same(files(local), [".todaymemo/\(d.month)/\(d.key).phonepho.json", "\(d.month)/\(d.key).md"], "아이폰 안의 파일"); same(md(local, d), "우유\n- [ ] 빵\n", "md") }
    s.add("폴더 고르기", 1.5) { desk.move(to: cloud); same(desk.header.wait.isAnimating, true, "가져오는 중이라고 보여 준다") }
    s.add("옮긴 뒤") {
        same(desk.header.wait.isAnimating, false, "다 가져왔다"); same(files(local), [], "아이폰 안에 남은 것이 없다"); same(md(cloud, d), "우유\n- [ ] 빵\n", "고른 폴더에 있다"); same(pad.rows.map(\.text), ["우유", "빵"], "화면은 그대로다")
        same(desk.picks.map(\.title), ["장보기", "전화"], "맥에서 어제 남긴 일"); same(desk.leftBox.isHidden, false, "위에 보인다")
    }
    s.add("하나 가져오기", 0.8) { desk.left.pick(1); same(pad.rows, [Row("우유"), Row("빵", .todo), Row("전화", .todo)], "오늘로 옮겨진다"); same(desk.picks.map(\.title), ["장보기"], "하나 남는다") }
    s.add("맥이 읽기", 0.2) { mac.load(d + -1...d) }
    s.add("맥에서도") { same(mac.page(d).rows.last, Row("전화", .todo), "오늘"); same(mac.page(d + -1).rows[2].kind, .moved, "어제 장의 화살표") }
    // 적는 동안 맥의 내용이 도착하면 손이 멈출 때까지 기다렸다가 합친다
    s.add("적는 중에 맥이 고침", 0.5) { pad.insertText("!"); mac.edit(d, [Row("우유 2개"), Row("빵", .done), Row("전화", .todo), Row("맥에서", .dot)]); mac.save(wait: true) }
    s.add("계속 적기", 0.7) { same(pad.rows.map(\.text), ["우유", "빵", "전화!"], "적는 동안은 그대로다"); pad.insertText("?") }
    s.add("쉬기", 2.6) { same(pad.rows.map(\.text), ["우유", "빵", "전화!?"], "아직 그대로다") }
    s.add("합친 뒤", 0.9) { same(pad.rows, [Row("우유 2개"), Row("빵", .done), Row("전화!?", .todo), Row("맥에서", .dot)], "합쳐진다"); pad.insertText("~") }
    s.add("저장") { same(md(cloud, d), "우유 2개\n- [x] 빵\n- [ ] 전화!?~\n- 맥에서\n", "커서는 적던 줄에 남고, 합친 글이 저장된다") }
    // 다른 장
    s.add("어제", 0.3) { desk.strip.pick(d + -1); desk.view.layoutIfNeeded(); same(desk.day, d + -1, "어제"); same(pad.rows.map(\.text), ["장보기", "우유", "전화", "끝낸 것"], "어제의 글"); same(desk.header.today.isHidden, false, "오늘로 돌아가는 단추"); pad.press(CGPoint(x: pad.textContainerInset.left + 8, y: pad.textContainerInset.top + 10)); same(pad.rows[0].kind, .done, "거기서 체크") }
    s.add("오늘", 0.3) { desk.home(); same(desk.day, d, "오늘"); same(desk.leftBox.isHidden, true, "이제 남은 일이 없다") }
    s.add("한 주", 0.3) { desk.flipWeek(); same(desk.week, true, "한 주 보기"); same(pad.isFirstResponder, false, "자판은 내려간다"); same(desk.all.text.contains("우유 2개"), true, "그 주의 글") }
    s.add("지난주", 0.5) { desk.strip.turn(-7); same(desk.monday, d.monday + -7, "지난주") }
    s.add("그중 하루", 0.4) { desk.strip.pick(desk.monday + 2); same(desk.day, d.monday + -5, "그날"); same(desk.week, false, "한 장으로"); pad.insertText("새 글") }
    s.add("돌아오기", 0.5) { desk.home() }
    s.add("떠날 때 저장") { same(md(cloud, d.monday + -5)?.contains("새 글"), true, "장을 떠날 때 저장된다") }
    s.add("남은 일이 생김", 0.9) { mac.edit(d + -1, [Row("또 남은 일", .todo)]); mac.save(wait: true); desk.tick() }
    s.add("숨기기", 0.9) { same(desk.leftBox.isHidden, false, "남은 일"); desk.hideLeft(); same(desk.leftBox.isHidden, true, "숨긴다") }
    // 자정
    s.add("자정", 0.4) { desk.today = d + -1; desk.show(d + -1); desk.typedAt = .distantPast; desk.tick(); same(desk.day, d, "새 장이 저절로 뜬다") }
    s.add("적는 중의 자정", 0.2) { desk.today = d + -1; desk.show(d + -1); pad.becomeFirstResponder(); pad.insertText("늦은 밤"); desk.tick(); same(desk.day, d + -1, "적고 있으면 넘기지 않는다"); desk.typedAt = Date().addingTimeInterval(-61); desk.tick(); same(desk.day, d, "1분 쉬면 넘어간다") }
    // 저장하지 못할 때
    s.add("폴더 잠그기", 1.0) { lock(true); pad.caretToEnd(); pad.insertText("못 쓴 글") }
    s.add("알리기", 0.6) { same(desk.header.title.attributedText?.string.hasSuffix("저장 안 됨"), true, "제목에 알린다"); same(files(local).contains(".todaymemo/\(d.month)/\(d.key).phonepho.json"), true, "아이폰 안에 둔다"); lock(false); desk.tick() }
    s.add("다시 저장") { same(desk.alarm, false, "다시 된다"); same(files(local), [], "아이폰 안에 둔 것은 치운다"); same(md(cloud, d)?.contains("못 쓴 글"), true, "저장되었다") }
    // 앱을 나갔다가 돌아오기
    s.add("나가기", 0.5) { pad.insertText(" 마지막"); desk.sleep(); same(desk.watch == nil && desk.beating == nil, true, "지켜보기를 멈춘다") }
    s.add("나간 뒤") { same(md(cloud, d)?.contains("마지막"), true, "나가면서 저장된다") }
    s.add("오래 있다가 돌아오기", 0.3) { desk.show(d + -2); desk.leftAt = Date().addingTimeInterval(-301); desk.wake(); same(desk.day, d, "오늘 장부터 보인다") }
    s.add("폴더 이름") {
        same(Files.describe(cloud), "iCloud Drive/TodayMemo", "이름"); same(Files.describe(Files.local), "이 아이폰에만 저장", "고르기 전"); same(Files.inside(cloud).path, cloud.path, "메모 폴더를 고르면 그대로"); same(Files.inside(cloud.deletingLastPathComponent()).path, cloud.path, "iCloud Drive를 통째로 고르면 그 안의 메모 폴더")
        let x = top.appendingPathComponent("다른 폴더"); try! fm.createDirectory(at: x, withIntermediateDirectories: true); same(Files.inside(x).path, x.path, "다른 폴더")
    }
    s.run()
}

/// 앱을 그대로 켰을 때. 집 폴더만 임시 폴더로 바꿔 둔다.
@MainActor func launching() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene, desk = scene?.windows.first?.rootViewController as? Desk
        guard let scene, let desk, let app = scene.delegate as? Scene else { same("\(String(describing: scene?.delegate))", "Scene", "Info.plist에 적힌 화면"); finish() }
        let ask = desk.presentedViewController as? UIAlertController
        same(ask?.title, "맥과 연동", "처음 켜면 폴더를 묻는다"); same(ask?.actions.map(\.title), ["나중에", "폴더 고르기"], "고를 수 있는 것"); desk.dismiss(animated: false)
        same(Files.local.path.hasPrefix(top.path) || Files.local.path.hasPrefix("/private" + top.path), true, "임시 폴더에 적는다: \(Files.local.path)")
        desk.pad.becomeFirstResponder(); same(desk.pad.inputAccessoryView is ToolBar, true, "자판 위의 단추 줄")
        for s in ["처", "음", "\n", "[", "]", "할", " ", "일"] { desk.pad.insertText(s) }
        app.sceneWillResignActive(scene); app.sceneDidEnterBackground(scene)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            let d = Day(); same(try? String(contentsOf: Files.local.appendingPathComponent("\(d.month)/\(d.key).md"), encoding: .utf8), "처음\n- [ ] 할 일\n", "나가면서 저장한다")
            app.sceneDidBecomeActive(scene); same(desk.presentedViewController == nil, true, "두 번 묻지 않는다"); finish()
        }
    }
}
