import AppKit
@testable import MemoApp

/// README 맨 위의 광고. 겪어 본 불편을 묻고, 그 사이에 잊어버린 다음, 이 앱으로 푼다.
/// 메모, 할 일 챙기기, 단축키, 분리와 가벼움만 다룬다. 부가 기능(여러 맥 연동, 한 주 보기, 최소화 등)은 README의 기능 목록에 맡긴다.
@MainActor func advert(_ tmp: URL, icon: NSImage) -> Gif {
    let f = Film(800, 450, scale: 1.6)
    questions(f); forgetting(f)
    answer(f, tmp); let memo = tracking(f, tmp); apart(f, memo); light(f); ending(f, icon)
    f.close()
    return f.gif
}

private let white: UInt32 = 0xF5F5F7, gray: UInt32 = 0x98989D, ink: UInt32 = 0x1D1D1F, soft: UInt32 = 0x6E6E73, sun: UInt32 = 0xFFD84D, day: UInt32 = 0xF5F5F7

// MARK: 겪어 본 불편

/// 위쪽에 두 줄로 묻는다
@MainActor private func ask(_ a: String, _ b: String, _ t: Double, then: Double = 0.4) {
    rise(a, 44, gray, at: NSPoint(x: 400, y: 396), t, 0); rise(b, 44, white, at: NSPoint(x: 400, y: 338), t, then)
}

private let said = ["초안은 수요일까지 보내 주세요.", "참고문헌도 세 편 더 찾아보고,", "아, 학회 등록도 잊지 말고요."]
/// 교수님의 말풍선. 하나씩 나타나고, `fog`(0~1)만큼 기억에서 흐려진다.
@MainActor private func professor(_ t: Double = 9, fog: (Int) -> CGFloat = { _ in 0 }) {
    group(alpha: glide(t, 0.1, 0.3)) { disc(NSPoint(x: 224, y: 168), 38, 0x3A3A3C); glyph("graduationcap.fill", 30, white, at: NSPoint(x: 224, y: 168)); write("교수님", 17, gray, at: NSPoint(x: 224, y: 108), .semibold) }
    for (i, s) in said.enumerated() {
        let r = NSRect(x: 286, y: 206 - CGFloat(i) * 62, width: width(s, 23, .semibold) + 48, height: 50), q = fog(i)
        guard q < 1 else { continue }
        let edge: CGFloat = 36, words = still(r.size, edge: edge) { box(NSRect(origin: .zero, size: r.size), 25, 0xE9E9EB); write(s, 23, ink, at: NSPoint(x: r.width / 2, y: 25), .semibold) }
        pop(t, 0.3 + Double(i) * 0.4, about: NSPoint(x: r.minX, y: r.midY)) { group(alpha: 1 - q * q) { photo(blurred(words, q * 13), r.insetBy(dx: -edge, dy: -edge)) } }
    }
}

/// 미뤄 둔 할 일들
private let owed: [(String, String, CGFloat, CGFloat, CGFloat)] = [
    ("장학금 서류 내기", "3일 지남", 70, 222, -1), ("세미나 발표 준비", "어제까지", 428, 232, 1), ("실험 노트 정리", "지난주", 120, 146, 1), ("조교 메일 답장", "5일 지남", 456, 154, -1), ("도서관 책 반납", "2주 지남", 262, 72, 1),
]

/// Dock. 커서 둘레의 아이콘이 부푼다.
@MainActor private enum Dock {
    static let icons: [(String, UInt32)] = [("bubble.left.fill", 0x34C759), ("envelope.fill", 0x0A84FF), ("calendar", 0xFF453A), ("photo.fill", 0xFF9F0A), ("music.note", 0xFF375F), ("map.fill", 0x30B0C7), ("cart.fill", 0x5E5CE6), ("doc.text.fill", 0xBF5AF2), ("gamecontroller.fill", 0x8E8E93), ("chart.bar.fill", 0x28A745), ("gearshape.fill", 0x636366)]
    static let target = 7, side: CGFloat = 52, gap: CGFloat = 10, floor: CGFloat = 40, step = side + gap, left: CGFloat = (800 + gap - step * CGFloat(icons.count)) / 2
    static func center(_ i: Int) -> CGFloat { left + side / 2 + CGFloat(i) * step }
    static func draw(x: CGFloat, swell: CGFloat, hop: CGFloat = 0) {
        let z = icons.indices.map { i -> CGFloat in
            let d: CGFloat = min(1, abs(center(i) - x) / 135), c: CGFloat = cos(d * .pi / 2)
            return side * (1 + swell * 0.85 * c * c)
        }
        var edge: [CGFloat] = [0]; for w in z { edge.append(edge.last! + w + gap) }
        // 커서 아래에 있던 곳은 부풀어도 커서 아래에 남는다
        let u: CGFloat = (x - left) / step, k = min(max(Int(u), 0), icons.count - 1), rest: CGFloat = (u - CGFloat(k)) * (z[k] + gap), start: CGFloat = x - edge[k] - rest
        box(NSRect(x: start - 12, y: floor - 11, width: edge.last! - gap + 24, height: side + 22), 21, 0x2C2C2E)
        for (i, (name, c)) in icons.enumerated() {
            let r = NSRect(x: start + edge[i], y: floor + (i == target ? hop : 0), width: z[i], height: z[i])
            box(r, z[i] * 0.23, c); glyph(name, z[i] * 0.46, 0xFFFFFF, at: NSPoint(x: r.midX, y: r.midY))
        }
    }
}

/// 다른 기록들. 늘 같은 자리에 흩어 둔다.
private struct Card { let title: String, when: String, at: NSPoint, turn: CGFloat, tint: UInt32 }
private let titles: [(String, String)] = [("회의록_최종", "지난주"), ("논문 요약 12", "3월"), ("제목 없음", "어제"), ("여행 계획", "작년"), ("독서 기록", "5월"), ("회의록_진짜최종", "지난주"), ("강의 노트 7주차", "10월"), ("제목 없음 (2)", "그저께"), ("김치찜 레시피", "8월"), ("프로젝트 로그", "11월"), ("링크 모음", "2년 전"), ("영수증 정리", "9월"), ("일기", "7월"), ("아이디어", "작년"), ("제목 없음 (14)", "오늘"), ("이사 체크리스트", "2월"), ("운동 기록", "6월"), ("면접 준비", "4월"), ("자료 스크랩", "작년"), ("임시 메모", "언젠가")]
private let cards: [Card] = scatter()
private func scatter() -> [Card] {
    var seed: UInt32 = 11
    func some() -> CGFloat { seed = seed &* 1_664_525 &+ 1_013_904_223; return CGFloat(seed >> 16 & 0x7FFF) / 32767 }
    var spots: [NSPoint] = []
    for i in 0..<20 { let x: CGFloat = 62 + CGFloat(i % 5) * 154 + some() * 60, y: CGFloat = 33 + CGFloat(i / 5) * 68 + some() * 26; spots.append(NSPoint(x: x, y: y)) }
    for i in spots.indices.reversed() { spots.swapAt(i, Int(some() * CGFloat(i))) }
    let tints: [UInt32] = [0xF2F2F7, 0xDCE9FF, 0xFFE1DD, 0xDDF3E0, 0xEBE1FF, 0xFFE9CC]
    var out: [Card] = []
    for (i, t) in titles.enumerated() { let turn: CGFloat = some() * 0.3 - 0.15; out.append(Card(title: t.0, when: t.1, at: spots[i], turn: turn, tint: tints[i % tints.count])) }
    return out
}
@MainActor private func card(_ c: Card, dx: CGFloat = 0, dy: CGFloat = 0, spin: CGFloat = 0) {
    group(turn: c.turn + spin, about: c.at, dx: dx, dy: dy) {
        let r = NSRect(x: c.at.x - 98, y: c.at.y - 34, width: 196, height: 68)
        box(r.insetBy(dx: -1, dy: -1), 13, 0x8E8E93); box(r, 12, c.tint); write(c.title, 18, ink, at: NSPoint(x: r.minX + 16, y: r.midY + 11), .bold, align: 0); write(c.when, 13, soft, at: NSPoint(x: r.minX + 16, y: r.midY - 14), .medium, align: 0)
    }
}

@MainActor private func questions(_ f: Film) {
    f.scene(2.9, 0) { t in
        ask("교수님과 미팅 중,", "급하게 적을 일, 없으셨나요?", t, then: 1.1)
        professor(t)
    }
    f.scene(2.5, 0) { t in
        ask("할 일을 적고, 추적하고,", "관리하고 싶지 않으셨나요?", t)
        for (i, (s, late, x, y, way)) in owed.enumerated() {
            let g = max(0, t - 1.4 - Double(i) * 0.1), r = NSRect(x: x, y: y, width: width(s, 21, .semibold) + 152, height: 54), c = NSPoint(x: r.midX, y: r.midY)          // 챙기지 못한 채 흘러내린다
            pop(t, 0.2 + Double(i) * 0.08, about: c) { group(turn: way * CGFloat(g * g) * 0.7, about: c, dy: -CGFloat(g * g) * 760) {
                box(r, 14, 0x2C2C2E); color(gray).setStroke(); let b = NSBezierPath(roundedRect: NSRect(x: r.minX + 17, y: r.midY - 10, width: 20, height: 20), xRadius: 5.5, yRadius: 5.5); b.lineWidth = 2; b.stroke()
                write(s, 21, white, at: NSPoint(x: r.minX + 49, y: r.midY), .semibold, align: 0); write(late, 15, 0xFF6961, at: NSPoint(x: r.maxX - 16, y: r.midY), .semibold, align: 1)
            } }
        }
    }
    let goal = Dock.center(Dock.target)
    f.scene(2.4, 0) { t in
        ask("적으려고 할 때마다,", "Dock에서 앱을 찾지 않으셨나요?", t)
        let x = path(t, [(0.1, 170), (0.75, 650), (1.35, 230), (1.95, goal)])
        Dock.draw(x: x, swell: glide(t, 0.1, 0.25)); arrow(at: NSPoint(x: x, y: 62), down: t > 2.15 && t < 2.35)
    }
    f.scene(2.2, 0) { t in
        ask("무거워서,", "여는 데 오래 걸리지 않으셨나요?", t, then: 0.25)
        Dock.draw(x: goal, swell: 1 - glide(t, 0, 0.2), hop: t < 1.35 ? abs(sin(CGFloat(t) / 0.45 * .pi)) * 46 : 0)
        let p = glide(t, 0.45, 0.3), full: CGFloat = 214
        group(alpha: p, scale: mix(0.88, 1, p), about: NSPoint(x: 400, y: 212)) {
            box(NSRect(x: 214, y: 154, width: 372, height: 116), 18, 0x3A3A3C); box(NSRect(x: 238, y: 180, width: 64, height: 64), 15, 0xBF5AF2); glyph("doc.text.fill", 30, 0xFFFFFF, at: NSPoint(x: 270, y: 212))
            write(t < 1.6 ? "불러오는 중…" : "동기화하는 중…", 20, white, at: NSPoint(x: 326, y: 228), .semibold, align: 0)
            box(NSRect(x: 326, y: 192, width: full, height: 9), 4.5, 0x636366); box(NSRect(x: 326, y: 192, width: full * path(t, [(0.6, 0.05), (1.0, 0.52), (1.6, 0.6), (2.4, 0.66)]), height: 9), 4.5, 0xF5F5F7)
        }
    }
    f.scene(2.4, 0) { t in
        let mine = Card(title: "할 일", when: "오늘", at: NSPoint(x: 400, y: 150), turn: -0.05, tint: 0xFDE47F)
        pop(t, 0.05, about: mine.at) { group(scale: 1.25, about: mine.at) { card(mine) } }
        for (i, c) in cards.enumerated() { pop(t, 0.4 + 1.25 * pow(Double(i) / 20, 0.62), 0.2, about: c.at) { card(c) } }          // 점점 빨리 쌓인다
        ask("다른 메모와 뒤섞여,", "찾기 어렵지 않으셨나요?", t)
    }
}

@MainActor private func forgetting(_ f: Film) {
    f.scene(2.3, 0) { t in
        ask("그 사이,", "‘…뭐라고 하셨더라?’", t, then: 0.95)
        professor { i in (span(t, 0.2 + Double(i) * 0.26, 0.75) * 8).rounded(.down) / 8 }          // 여덟 단계로 흐려진다
    }
    f.scene(2.1, 0) { t in
        rise("잊기 전에 열려야,", 62, white, at: NSPoint(x: 400, y: 268), t, 0.1); rise("메모입니다.", 62, sun, at: NSPoint(x: 400, y: 186), t, 0.65)
    }
}

// MARK: 이 앱

private let tasks = ["초안 수요일까지", "참고문헌 3편", "학회 등록"]
@MainActor private func shoot(_ pages: [(Int, [Row])], _ z: NSSize, _ tmp: URL) -> Show { Show(rig(pages, z, tmp.appendingPathComponent(UUID().uuidString)), plain(10, 10, NSRect(origin: .zero, size: z))) }
@MainActor private func title(_ a: String, _ b: String, _ t: Double, _ from: Double = 0, _ v: UInt32 = ink) { rise(a, 54, v, at: NSPoint(x: 54, y: 286), t, from, align: 0); rise(b, 54, v, at: NSPoint(x: 54, y: 216), t, from + 0.12, align: 0) }

/// 검은 화면이 노치로 줄어들고, 단축키 한 번에 메모가 열린다. 들은 말을 그 자리에서 다 적는다.
@MainActor private func answer(_ f: Film, _ tmp: URL) {
    let z = NSSize(width: 340, height: 300), a = shoot([], z, tmp)
    var typed: [(CGImage, NSRect?)] = []
    a.mark(["[", "]"], "", ["[", "]"]); a.taken = { typed.append(($0, $1)) }; a.snap(0)
    for (i, s) in tasks.enumerated() { a.type(s); if i + 1 < tasks.count { a.enter() } }
    precondition(a.pad.rows == tasks.map { Row($0, .todo) }, "unexpected rows: \(a.pad.rows)")

    let press = 1.0, write = 1.55, pace = 0.036, done = write + Double(typed.count) * pace, move = CGPoint(x: 400 - Screen.size.width / 2, y: 450 - Screen.size.height)
    f.scene(done + 1.3, 0, shades: 255) { t in
        var icon = NSPoint.zero
        pen.saveGState(); pen.translateBy(x: move.x, y: move.y); icon = Screen.desktop(); Screen.notch(); pen.restoreGState()
        icon.x += move.x; icon.y += move.y
        let r = Screen.place(z, under: NSPoint(x: icon.x - move.x, y: 0)).offsetBy(dx: move.x, dy: move.y)
        if t < done { rise("누르면,", 66, ink, at: NSPoint(x: 48, y: 316), t, 0.45, align: 0); rise("바로.", 66, ink, at: NSPoint(x: 48, y: 236), t, press + 0.05, align: 0) }
        else { rise("적으면,", 66, ink, at: NSPoint(x: 48, y: 316), t, done, align: 0); rise("끝.", 66, ink, at: NSPoint(x: 48, y: 236), t, done + 0.3, align: 0) }
        for (i, k) in ["⌥", "⇧", "T"].enumerated() { pop(t, 0.5 + Double(i) * 0.06, about: NSPoint(x: 80 + CGFloat(i) * 76, y: 132)) { keycap(k, NSRect(x: 48 + CGFloat(i) * 76, y: 100, width: 64, height: 64), down: t >= press && t < press + 0.28, .systemFont(ofSize: 29, weight: .semibold)) } }
        fine("※ 본 광고의 단축키는 기본값이며, 원하는 키로 바꿀 수 있습니다.", 11, at: NSPoint(x: 48, y: 28.5), align: 0, span(t, 0.6, 0.3))
        let q = span(t, press, 0.7); if q > 0, q < 1 { color(0x2F6FDE, 1 - q * q).setStroke(); let e = 9 + 26 * q, o = NSBezierPath(ovalIn: NSRect(x: icon.x - e, y: icon.y - e, width: e * 2, height: e * 2)); o.lineWidth = 3.5 - q * 2; o.stroke() }
        let n = min(max(Int((t - write) / pace), 0), typed.count - 1), fade = span(t, press + 0.04, 0.16)          // 앱과 같은 0.16초
        group(alpha: fade) {
            photo(typed[n].0, r, shadow: 34)
            if let c = typed[n].1, t < write || n < typed.count - 1 || Int((t - done) / 0.5) % 2 == 0 { box(c.offsetBy(dx: r.minX, dy: r.minY), 0.5, 0x2C2814) }
        }
        // 검은 화면은 노치가 된다
        let p = sway(t, 0, 0.5); if p < 1 { let w = mix(860, Screen.hole.width, p), h = mix(484, Screen.hole.height, p); color(p > 0.7 ? 0x17181A : 0).setFill(); slab(NSRect(x: 400 - w / 2, y: 450 - h, width: w, height: h + 30), top: 1, bottom: 9 + 30 * sin(p * .pi)).fill() }
    }
}

/// 체크하고, 못 끝낸 일은 다음 날로 이어 간다. 마지막에 보인 메모를 돌려준다.
@MainActor private func tracking(_ f: Film, _ tmp: URL) -> CGImage {
    let z = NSSize(width: 340, height: 330), r = NSRect(x: 412, y: 60, width: 340, height: 330)
    let ticks = (0...2).map { n in shoot([(0, tasks.enumerated().map { Row($1, $0 < n ? .done : .todo) })], z, tmp).shot() }
    f.scene(1.8, day, shades: 128) { t in
        title("할 일은,", "체크하고.", t)
        let p = glide(t, 0, 0.3), n = t < 0.6 ? 0 : t < 1.0 ? 1 : 2
        group(alpha: p, dx: (1 - p) * 50) { photo(ticks[n], r, shadow: 30) }
        for (i, at) in [0.6, 1.0].enumerated() { let q = span(t, at, 0.4); if q > 0, q < 1 { color(0x6F6430, 0.8 * (1 - q)).setStroke(); let c = NSPoint(x: r.minX + 23, y: r.maxY - 62 - CGFloat(i) * 25), e = 9 + 13 * q, o = NSBezierPath(ovalIn: NSRect(x: c.x - e, y: c.y - e, width: e * 2, height: e * 2)); o.lineWidth = 2.5; o.stroke() } }
    }
    // 다음 날의 장: 앱에게 오늘이 하루 뒤라고 알려 준다
    let b = shoot([(0, tasks.enumerated().map { Row($1, $0 < 2 ? .done : .todo) }), (1, [Row("세미나 발표 준비", .todo)])], z, tmp), next = Day() + 1
    b.desk.today = next; b.desk.show(next); spin(0.2)
    let before = b.shot(), plus = b.desk.left.rows[0], w = plus.convert(NSPoint(x: 20, y: plus.bounds.midY), to: nil), hit = NSPoint(x: r.minX + w.x, y: r.minY + w.y)
    plus.act(); let after = b.shot()
    precondition(b.pad.rows.last == Row(tasks[2], .todo), "not taken: \(b.pad.rows)")
    f.scene(2.3, day, shades: 128) { t in
        title("못 끝낸 일은,", "다음 날로.", t)
        let p = glide(t, 0, 0.3), q = glide(t, 0.55, 0.5), took = t >= 1.3
        group(dx: (1 - p) * 60) { photo(took ? after : before, r, shadow: 30) }
        arrow(at: NSPoint(x: mix(r.maxX + 20, hit.x + 4, q) + sway(t, 1.45, 0.4) * 60, y: mix(r.minY - 10, hit.y - 5, q) - sway(t, 1.45, 0.4) * 150), down: t > 1.18 && t < 1.34)
    }
    return after
}

/// 다른 메모를 쓸어 내고, 할 일만 하루에 한 장씩 남긴다
@MainActor private func apart(_ f: Film, _ memo: CGImage) {
    f.scene(2.3, day, shades: 128) { t in
        photo(memo, NSRect(x: 412, y: 60, width: 340, height: 330), shadow: 30)
        title("다른 메모와", "섞이지 않게.", t, 0.55)
        rise("할 일만, 하루에 한 장", 25, soft, at: NSPoint(x: 56, y: 156), t, 0.95, .semibold, align: 0)
        for (i, c) in cards.enumerated() {
            let q = pow(span(t, 0.2 + Double(i % 5) * 0.03, 0.5), 2), way: CGFloat = c.at.x < 400 ? -1 : 1
            if q < 1 { card(c, dx: way * q * 760, dy: q * 60, spin: way * -q) }
        }
    }
}

/// 재어 본 값: 설치 파일(DMG) 0.86MB, 단축키를 누르고 메모가 다 나타날 때까지 0.17~0.2초
@MainActor private func light(_ f: Film) {
    f.scene(2.2, day) { t in
        rise("가벼워서, 기다림 없이.", 46, ink, at: NSPoint(x: 400, y: 356), t, 0)
        for (i, (n, s)) in [("1MB", "설치 파일 크기"), ("0.2초", "여는 시간")].enumerated() {
            let x: CGFloat = 220 + CGFloat(i) * 360
            pop(t, 0.35 + Double(i) * 0.3, about: NSPoint(x: x, y: 180)) { write(n, 112, ink, at: NSPoint(x: x, y: 206)); write(s, 25, soft, at: NSPoint(x: x, y: 112), .semibold) }
        }
    }
}

@MainActor private func ending(_ f: Film, _ icon: NSImage) {
    f.scene(2.8, 0xFDF2B0) { t in
        pop(t, 0.05, 0.4, about: NSPoint(x: 400, y: 318)) { pen.saveGState(); pen.setShadow(offset: CGSize(width: 0, height: -6), blur: 22, color: CGColor(gray: 0, alpha: 0.2)); icon.draw(in: NSRect(x: 325, y: 243, width: 150, height: 150)); pen.restoreGState() }
        rise("노치지마", 72, 0x2C2814, at: NSPoint(x: 400, y: 186), t, 0.25)
        rise("노치기 전에 노치에 적는 메모", 29, 0x6F6430, at: NSPoint(x: 400, y: 116), t, 0.55, .bold)
    }
}
