import XCTest
@testable import MemoCore

final class KeysTests: XCTestCase {
    private let t = 17, m = 46, one = 18, three = 20, four = 21, space = 49

    func testFirstKeysAreTheOnesInTheReadme() {
        let s = Shortcuts()
        XCTAssertEqual(Act.allCases.map { s[$0]!.text() }, ["⌥⇧T", "⌥⇧M", "⌘1", "⌘2", "⌘3", "⌘4", "⌘P", "⌘Enter"])
        XCTAssertEqual(Set(Act.allCases.map(\.first)).count, Act.allCases.count)
        for a in Act.allCases { XCTAssertNil(s.problem(a.first, for: a), a.rawValue) }
        XCTAssertTrue(s.isFirst); XCTAssertTrue(s.saved.isEmpty)
    }
    /// 설정에 저장된 이름이 바뀌면 바꿔 둔 단축키를 잃는다
    func testSavedNamesNeverChange() {
        XCTAssertEqual(Act.allCases.map(\.rawValue), ["open", "shrink", "faint", "middle", "solid", "mini", "pin", "check"])
        var s = Shortcuts(); s.set(.open, Keys(space, [.control, .option])); s.set(.pin, nil)
        XCTAssertEqual(s.saved, ["open": [49, 3], "pin": []])
    }
    func testChangingAndKeeping() {
        var s = Shortcuts()
        XCTAssertNil(s.set(.open, Keys(space, [.option, .command])))
        XCTAssertNil(s.set(.pin, nil))
        XCTAssertEqual(s[.open]?.text(), "⌥⌘Space"); XCTAssertNil(s[.pin]); XCTAssertFalse(s.isFirst)
        XCTAssertEqual(s.act(Keys(space, [.option, .command]), anywhere: true), .open)
        XCTAssertNil(s.act(Keys(space, [.option, .command]), anywhere: false))
        XCTAssertNil(s.act(Keys(t, [.option, .shift]), anywhere: true), "예전 키는 더 듣지 않는다")
        XCTAssertNil(s.act(Keys(35, .command), anywhere: false), "쓰지 않기로 한 키는 듣지 않는다")
        XCTAssertEqual(Shortcuts(saved: s.saved), s)
        s.set(.open, Act.open.first); s.set(.pin, Act.pin.first)
        XCTAssertTrue(s.isFirst, "처음 값으로 되돌리면 바꾼 것이 없다")
    }
    func testKeysThatCannotBeUsed() {
        let s = Shortcuts(), system: Set = [Keys(space, .command), Keys(103, [])]
        func why(_ code: Int, _ mods: Keys.Mods, _ act: Act = .mini) -> Shortcuts.Problem? { s.problem(Keys(code, mods), for: act, system: system) }
        XCTAssertEqual(why(t, []), .bare); XCTAssertEqual(why(t, .shift), .bare); XCTAssertEqual(why(36, []), .bare)
        for code in [51, 117, 48, 53, 123, 126, 115, 121] { XCTAssertEqual(why(code, []), .editing); XCTAssertEqual(why(code, .shift), .editing); XCTAssertEqual(why(code, [.option, .command]), .editing) }
        for code in [0, 6, 7, 8, 9, 13] { for a in Act.allCases { XCTAssertEqual(why(code, .command, a), .editing) } }
        XCTAssertEqual(why(6, [.command, .shift]), .editing)
        XCTAssertEqual(why(space, .command), .system); XCTAssertEqual(why(103, []), .system)
        XCTAssertEqual(why(t, .command, .open), .commandOnly); XCTAssertEqual(why(36, .command, .shrink), .commandOnly); XCTAssertEqual(why(space, .command, .open), .system)
        for k in [Keys(t, .command), Keys(t, .option), Keys(t, .control), Keys(96, []), Keys(96, .shift), Keys(124, [.control, .option]), Keys(space, [.option, .command])] { XCTAssertNil(why(k.code, k.mods), k.text()) }
        for k in [Keys(t, [.shift, .command]), Keys(t, .control), Keys(96, []), Keys(96, .command)] { XCTAssertNil(why(k.code, k.mods, .open), k.text()) }
    }
    func testTakingAKeyOfAnotherActSwapsThem() {
        var s = Shortcuts()
        XCTAssertNil(s.problem(Keys(three, .command), for: .faint))
        XCTAssertEqual(s.set(.faint, Keys(three, .command)), .solid)
        XCTAssertEqual(s[.faint], Keys(three, .command)); XCTAssertEqual(s[.solid], Keys(one, .command))
        XCTAssertEqual(s.set(.open, Keys(m, [.option, .shift])), .shrink)
        XCTAssertEqual(s[.shrink], Keys(t, [.option, .shift]))
        XCTAssertEqual(Shortcuts(saved: s.saved), s)
        XCTAssertNil(s.set(.faint, s[.faint]), "같은 키를 다시 골라도 그대로다")
        // ⌘4를 어느 앱에서나 듣게 할 수는 없으므로 서로 바꿀 수 없다
        XCTAssertEqual(s.problem(Keys(t, [.option, .shift]), for: .mini), .used(.shrink))
        // 쓰지 않던 일이 가져가면 그쪽이 쓰지 않는 것이 된다
        s.set(.pin, nil)
        XCTAssertNil(s.problem(Keys(four, .command), for: .pin)); XCTAssertEqual(s.set(.pin, Keys(four, .command)), .mini); XCTAssertNil(s[.mini])
        XCTAssertEqual(Shortcuts(saved: s.saved), s)
    }
    func testBrokenSettingsAreIgnored() {
        let bad: [String: [Int]] = ["open": [17], "shrink": [500, 6], "faint": [18, 99], "middle": [0, 8], "solid": [-1, 8], "mini": [36, 0], "nothing": [1, 8], "pin": [35, 3]]
        let s = Shortcuts(saved: bad)
        for a in Act.allCases where a != .pin { XCTAssertEqual(s[a], a.first, a.rawValue) }
        XCTAssertEqual(s[.pin], Keys(35, [.control, .option]))
        XCTAssertEqual(Shortcuts(saved: ["open": [17, 8]])[.open], Act.open.first, "어느 앱에서나 듣는 키로는 쓸 수 없는 것")
        XCTAssertTrue(Shortcuts(saved: ["faint": [19, 8]]).isFirst, "'투명도 중간'과 겹친다")
        XCTAssertTrue(Shortcuts(saved: ["faint": [49, 3], "mini": [49, 3]]).isFirst)
    }
    func testNumberPadIsTheSameKey() {
        XCTAssertEqual(Keys(83, .command), Keys(one, .command)); XCTAssertEqual(Keys(76, .command), Keys(36, .command))
        XCTAssertEqual(Shortcuts().act(Keys(86, .command), anywhere: false), .mini)
        XCTAssertEqual(Keys(one, .command).places, [18, 83]); XCTAssertEqual(Keys(t, .command).places, [17])
    }
    func testNames() {
        XCTAssertEqual(Keys(t, [.command, .shift, .option, .control]).text(), "⌃⌥⇧⌘T")
        XCTAssertEqual(Keys(t, .command).text { _ in "Y" }, "⌘Y", "글자는 지금 쓰는 자판을 따른다")
        XCTAssertEqual(Keys(space, .command).text { _ in " " }, "⌘Space")
        XCTAssertEqual(Keys.functions.map { Keys($0, []).text() }, (1...20).map { "F\($0)" })
        XCTAssertEqual([0, 11, 12, 27, 31, 37, 41, 42, 45, 47, 50].map { Keys($0, []).text() }, ["A", "B", "Q", "-", "O", "L", ";", "\\", "N", ".", "`"])
        XCTAssertEqual(Keys(87, .option).text(), "⌥5"); XCTAssertEqual(Keys(10, []).text(), "키 10")
    }
}
