import UIKit

/// 메모 화면과 그 안에서 일어나는 일. 맥의 `Desk`와 하는 일이 같고, 창 대신 화면 전체를 쓴다.
final class Desk: UIViewController, UIDocumentPickerDelegate {
    private let book: Book, prefs = UserDefaults.standard
    private let band = UIView(), strip = StripView(), pad = NoteView.make(editable: true), all = NoteView.make(editable: false), leaf = LeafView(), leftBox = UIScrollView()
    private var header: HeaderView!, left: LeftView!

    private var today = Day(), day = Day(), monday = Day().monday, week = false          // day: 보고 있는 날
    private var picks: [Book.Pick] = [], from = Day()
    private var alarm = false
    private var typedAt = Date.distantPast, leftAt = Date.distantPast, owed = false
    private var saving: Timer?, beating: Timer?, looking: Timer?, watch: Watch?
    private var keys: CGFloat = 0                                                       // 자판이 가린 높이

    init(book: Book) { self.book = book; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("쓰지 않음") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Look.paper; band.backgroundColor = Look.band
        left = LeftView(all: { [weak self] in if let s = self { s.take(s.picks) } }, hide: { [weak self] in self?.hideLeft() })
        left.pick = { [weak self] in if let s = self, s.picks.indices.contains($0) { s.take([s.picks[$0]]) } }
        leftBox.addSubview(left); leftBox.backgroundColor = Look.half
        header = HeaderView(today: { [weak self] in self?.home() }, week: { [weak self] in self?.flipWeek() }, menu: { [weak self] in self?.menu() ?? [] })
        for v in [pad, all, leftBox, leaf, strip, band, header] as [UIView] { view.addSubview(v) }

        pad.inputAccessoryView = ToolBar(pad)
        pad.edited = { [weak self] in self?.typed() }
        strip.pick = { [weak self] in self?.show($0) }
        strip.turn = { [weak self] in self?.browse($0) }
        all.swipes { [weak self] in self?.browse($0) }
        NotificationCenter.default.addObserver(self, selector: #selector(keyboard), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)

        book.busy = { [weak self] in self?.typing() ?? false }
        book.changed = { [weak self] in self?.arrived($0) }
        book.trouble = { [weak self] in self?.trouble($0 != nil) }
        pad.show(book.page(day).rows); refresh()
        reload { [weak self] in self?.pad.caretToEnd() }
    }

    // MARK: 배치

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds, safe = view.safeAreaInsets, top = safe.top + Look.size(40), foot = Look.size(50) + safe.bottom
        band.frame = CGRect(x: 0, y: 0, width: b.width, height: top)
        header.frame = CGRect(x: 0, y: safe.top, width: b.width, height: top - safe.top)
        strip.frame = CGRect(x: 0, y: b.height - foot, width: b.width, height: Look.size(50))
        leaf.frame = CGRect(x: 0, y: top, width: b.width, height: max(0, b.height - foot - top))
        let bottom = max(top, min(b.height - foot, b.height - keys))
        var y = top
        if !leftBox.isHidden {
            let full = left.fit(b.width), h = min(full, (bottom - top) * 0.42)
            left.frame = CGRect(x: 0, y: 0, width: b.width, height: full); leftBox.contentSize = left.frame.size
            leftBox.frame = CGRect(x: 0, y: y, width: b.width, height: h); y += h
        }
        for v in [pad, all] { v.frame = CGRect(x: 0, y: y, width: b.width, height: max(0, bottom - y)) }
    }
    /// 자판이 올라오면 메모를 그만큼 줄여서 커서가 가려지지 않게 한다
    @objc private func keyboard(_ n: Notification) {
        guard let end = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        keys = max(0, view.bounds.maxY - view.convert(end, from: nil).minY)
        let time = n.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25, curve = n.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt ?? 7
        UIView.animate(withDuration: time, delay: 0, options: [UIView.AnimationOptions(rawValue: curve << 16), .beginFromCurrentState]) { [self] in
            strip.alpha = keys > 0 && keys < 200 ? 0 : 1                                // 블루투스 자판이면 단추 줄만 떠서 날짜 줄과 겹친다
            view.setNeedsLayout(); view.layoutIfNeeded()
            if pad.isFirstResponder { pad.scrollRangeToVisible(pad.selectedRange) }
        }
    }

    private func refresh() {
        header.title.attributedText = Look.title(day, week: week ? monday : nil, today: today, alarm: alarm)
        header.away = week || day != today; header.week.on = week; header.setNeedsLayout()
        strip.show(monday, today: today, selected: week ? nil : day, marked: { book.page($0).written })
        pad.isHidden = week; all.isHidden = !week
        let l = week || day != today ? nil : book.left(for: today)
        picks = l?.picks ?? []; from = l?.from ?? today; leftBox.isHidden = picks.isEmpty
        left.show("\(from == today + -1 ? "어제" : from.short + "에") 남은 일", picks.map(\.title))
        if week { writeWeek() }
        view.setNeedsLayout()
    }
    /// 한 주에 적은 것을 날짜별로. 하루치를 누르면 그날로 간다.
    private func writeWeek() {
        let w = Look.week(monday, today: today, page: book.page)
        guard !w.text.isEqual(to: all.attributedText) else { return }                   // 그대로면 고르던 글이 풀리지 않게 둔다
        all.show(w.text, w.days.map { d in NoteView.Block(all: d.all) { [weak self] in self?.show(d.day) } })
    }
    private func hideLeft() { book.hideLeft(today); later(); refresh() }
    private func take(_ p: [Book.Pick]) {
        pad.commit()
        book.take(p, from: from, to: today)
        pad.patch(to: book.page(day).rows); pad.caretToEnd()
        later(); refresh()
    }

    // MARK: 장 넘기기

    private func show(_ d: Day) {
        pad.commit()
        if d != day { book.save(); day = d; pad.show(book.page(d).rows) }
        monday = d.monday; week = false
        refresh(); reload()
    }
    private func home() { show(today) }
    /// 앞뒤 주로 넘긴다. 보고 있던 장이 책장처럼 넘어간다.
    private func browse(_ days: Int) {
        let old = leaf.picture()
        monday = monday + days; look()
        leaf.turn(old, forward: days > 0)
    }
    private func flipWeek() { if week { show(day.monday == monday ? day : today) } else { monday = day.monday; look() } }
    /// 한 주 보기로
    private func look() { pad.commit(); pad.resignFirstResponder(); week = true; refresh(); reload() }

    // MARK: 저장과 합치기

    /// 다른 기기의 내용을 합치기 직전에 불린다. 아이폰의 한글 자판은 조합하는 중인지 알려 주지 않으므로, 손이 잠깐 멈출 때까지 기다리게 한다.
    private func typing() -> Bool {
        if pad.markedTextRange != nil || (pad.isFirstResponder && Date().timeIntervalSince(typedAt) < 1.5) { return true }
        if book.edit(day, pad.rows) { later() }
        return false
    }
    private func typed() {
        typedAt = Date()
        if book.edit(day, pad.rows) { later(); refresh() }
    }
    private func later() {
        saving?.invalidate()
        saving = Timer.scheduledTimer(timeInterval: 0.6, target: self, selector: #selector(save), userInfo: nil, repeats: false)
    }
    @objc func save() { book.save() }

    /// 보고 있는 주를 먼저 읽는다. 아직 내려받지 않은 날이 많아도 지금 볼 것이 먼저 나온다.
    private func reload(_ then: @escaping () -> Void = {}) {
        book.load(monday...(monday + 6))
        book.load((today + -31)...(today + 7), then: then)
    }
    private func arrived(_ days: Set<Day>) {
        if days.contains(day) { pad.patch(to: book.page(day).rows) }
        refresh()
    }
    private func trouble(_ on: Bool) { if on != alarm { alarm = on; refresh() } }

    /// 화면에 떠 있는 동안 4초마다. 날이 바뀌면 새 장을 띄우고(한창 적고 있으면 1분 쉴 때까지 기다린다), 다른 기기에서 온 내용을 읽는다.
    @objc private func tick() {
        let now = Day()
        if now != today { owed = owed || (day == today && !week); today = now; refresh(); reload() }
        if owed, !(pad.isFirstResponder && Date().timeIntervalSince(typedAt) < 60) { owed = false; show(today) }
        reload(); if book.pending { book.save() }; book.publish()
    }
    /// 폴더가 달라졌다는 알림은 한꺼번에 여러 번 온다. 잠깐 모았다가 한 번 읽는다.
    private func soon() {
        guard looking == nil else { return }
        looking = Timer.scheduledTimer(timeInterval: 0.3, target: self, selector: #selector(lookNow), userInfo: nil, repeats: false)
    }
    @objc private func lookNow() { looking = nil; reload() }

    // MARK: 켜고 끄기

    /// 앱이 앞으로 나왔을 때. 5분 넘게 나가 있었으면 오늘 장부터 보여 준다.
    func wake() {
        if Date().timeIntervalSince(leftAt) > 300, week || day != today { today = Day(); show(today) }
        observe(); tick()
        beating?.invalidate(); beating = Timer.scheduledTimer(timeInterval: 4, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    }
    /// 앱이 뒤로 갔을 때. 다 적을 때까지만 시간을 얻는다.
    func sleep() {
        leftAt = Date(); beating?.invalidate(); beating = nil; watch?.stop(); watch = nil
        pad.commit()
        let app = UIApplication.shared
        var pass = UIBackgroundTaskIdentifier.invalid
        func done() { if pass != .invalid { app.endBackgroundTask(pass); pass = .invalid } }
        pass = app.beginBackgroundTask { done() }
        book.save(); book.settled { done() }
    }
    private func observe() { watch?.stop(); watch = book.root == Files.local ? nil : Watch(book.root) { [weak self] in self?.soon() } }

    // MARK: 저장 위치

    private func menu() -> [UIMenuElement] {
        [UIAction(title: "저장 위치: " + Files.describe(book.root), attributes: .disabled) { _ in },
         UIAction(title: "저장 위치 바꾸기…", image: UIImage(systemName: "folder")) { [weak self] _ in self?.choose() }]
    }
    /// 처음 켰을 때, 그리고 고른 폴더를 열지 못할 때 한 번 묻는다. 고르지 않아도 메모는 이 아이폰 안에 저장된다.
    func ask(lost: Bool) {
        guard lost || !prefs.bool(forKey: "asked") else { return }
        prefs.set(true, forKey: "asked")
        let a = UIAlertController(title: lost ? "저장 폴더를 열 수 없습니다" : "맥과 연동", message: lost ? "폴더를 다시 골라 주세요. 그때까지 적은 메모는 이 아이폰에 저장했다가 그 폴더로 옮깁니다." : "iCloud Drive에 있는 TodayMemo 폴더를 한 번만 골라 주세요. 그 전에 적은 메모도 그 폴더로 옮깁니다.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "나중에", style: .cancel)); a.addAction(UIAlertAction(title: "폴더 고르기", style: .default) { [weak self] _ in self?.choose() })
        a.preferredAction = a.actions.last; present(a, animated: true)
    }
    private func choose() {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        p.delegate = self; present(p, animated: true)
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        do { move(to: try Files.keep(url)) } catch {
            let a = UIAlertController(title: "이 폴더는 쓸 수 없습니다", message: error.localizedDescription, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "확인", style: .default)); present(a, animated: true)
        }
    }
    /// 고른 폴더로 옮긴다. 처음에는 iCloud에서 내려받느라 걸릴 수 있어서 가져오는 중이라고 보여 준다.
    func move(to folder: URL) {
        pad.commit(); book.move(to: folder); header.wait.startAnimating()
        reload { [weak self] in self?.header.wait.stopAnimating() }
        observe()
    }
}
