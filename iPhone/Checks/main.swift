import UIKit

// 아이폰 코드를 이 맥에서 움직여 보는 프로그램. run.sh가 빌드해서 띄운다.
let given = ProcessInfo.processInfo.environment, mode = given["MODE"] ?? "", top = URL(fileURLWithPath: given["TOP"] ?? NSTemporaryDirectory(), isDirectory: true), images = URL(fileURLWithPath: given["IMAGES"] ?? NSTemporaryDirectory(), isDirectory: true)
var ran = 0, bad = 0, said = ""

func say(_ s: String) { said += s + "\n"; try? said.write(to: URL(fileURLWithPath: given["OUT"] ?? NSTemporaryDirectory()).appendingPathComponent(mode + ".log"), atomically: true, encoding: .utf8) }
func same<T: Equatable>(_ got: T, _ want: T, _ what: String, file: String = #fileID, line: Int = #line) {
    ran += 1
    if got != want { bad += 1; say("실패 \(file):\(line) \(what)\n   나온 것  \(got)\n   바란 것  \(want)") }
}
func finish() -> Never { say("\(mode): \(ran)개 확인, \(bad)개 실패"); exit(bad == 0 ? 0 : 1) }

/// 사람이 하나씩 누르듯이, 간격을 두고 차례로 한다
@MainActor final class Steps {
    private var list: [(name: String, gap: Double, act: () -> Void)] = []
    /// `gap`: 이것을 하고 나서 쉬는 시간
    func add(_ name: String, _ gap: Double = 0.06, _ act: @escaping () -> Void) { list.append((name, gap, act)) }
    func run(_ i: Int = 0) {
        guard i < list.count else { finish() }
        let was = bad; list[i].act()
        if bad > was { say("   \(i + 1)번째: \(list[i].name)") }
        DispatchQueue.main.asyncAfter(deadline: .now() + list[i].gap) { self.run(i + 1) }
    }
}

final class Start: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { say("너무 오래 걸립니다"); exit(2) }
        DispatchQueue.main.async {
            switch mode {
            case "editor": editor()
            case "undo": undoing()
            case "pictures": pictures()
            default: break                                                  // desk와 launch는 창이 생긴 다음에 시작한다
            }
        }
        return true
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: "Memo", sessionRole: session.role)
        if mode == "launch" { launching() } else { c.delegateClass = Stage.self }          // launch는 앱의 Info.plist에 적힌 것으로 연다
        return c
    }
}
UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Start.self))
