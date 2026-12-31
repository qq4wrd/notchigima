import UIKit

@main
final class App: UIResponder, UIApplicationDelegate {}

/// 화면 하나. 메모를 열고, 앱이 앞으로 나오고 뒤로 가는 때를 알려 준다.
final class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var desk: Desk!, lost = false

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        var root = Files.local
        switch Files.open() { case .folder(let url): root = url; case .lost: lost = true; case .none: break }
        let book = Book(root: root, device: Files.device, outbox: Files.local)
        book.read = Files.read; book.write = Files.write; book.list = Files.list
        desk = Desk(book: book)
        let w = UIWindow(windowScene: scene)
        w.rootViewController = desk; w.makeKeyAndVisible(); window = w
        book.recover()
    }
    func sceneDidBecomeActive(_ scene: UIScene) { desk.wake(); if desk.presentedViewController == nil { desk.ask(lost: lost); lost = false } }
    func sceneWillResignActive(_ scene: UIScene) { desk.save() }
    func sceneDidEnterBackground(_ scene: UIScene) { desk.sleep() }
}
