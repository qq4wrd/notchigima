#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// 한 주를 넘길 때 잠깐 스치는 책장. 보고 있던 장이 한쪽 모서리를 축으로 넘어가면서 옅어지고, 그 밑에 새 장이 드러난다. 맥 앱과 아이폰 앱이 함께 쓴다.
final class LeafView: NSView {
    private var cleaning: Timer?

    // 넘어가는 동안에도 밑의 글을 누를 수 있게 하고, 지금 이 자리에 보이는 모습을 내용이 바뀌기 전에 찍어 둔다
    #if os(macOS)
    private var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func picture() -> CGImage? {
        guard let page = superview, !frame.isEmpty, let shot = page.bitmapImageRepForCachingDisplay(in: frame) else { return nil }
        page.cacheDisplay(in: frame, to: shot)
        return shot.cgImage
    }
    #else
    private var calm: Bool { UIAccessibility.isReduceMotionEnabled }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }
    func picture() -> CGImage? {
        guard let page = superview, !frame.isEmpty else { return nil }
        return UIGraphicsImageRenderer(bounds: frame).image { _ in page.drawHierarchy(in: page.bounds, afterScreenUpdates: false) }.cgImage
    }
    #endif

    /// 다음 주로 가면 왼쪽을 축으로, 지난주로 가면 오른쪽을 축으로 넘긴다
    func turn(_ picture: CGImage?, forward: Bool) {
        clean()
        guard let picture, let layer = layer as CALayer?, !calm else { return }          // '동작 줄이기'를 켜 두었으면 넘기지 않는다
        let time = 0.34, stage = CALayer(), sheet = CALayer(), shadow = CALayer()
        var eye = CATransform3DIdentity; eye.m34 = -1 / 1100                 // 가까운 쪽이 조금 더 커 보이게
        CATransaction.begin(); CATransaction.setDisableActions(true)
        stage.frame = bounds; stage.sublayerTransform = eye; stage.masksToBounds = true
        sheet.anchorPoint = CGPoint(x: forward ? 0 : 1, y: 0.5); sheet.frame = stage.bounds; sheet.contents = picture; sheet.opacity = 0
        shadow.frame = sheet.bounds; shadow.backgroundColor = CGColor(gray: 0, alpha: 1); shadow.opacity = 0
        sheet.addSublayer(shadow); stage.addSublayer(sheet); layer.addSublayer(stage)

        func move(_ on: CALayer, _ key: String, _ from: Double, _ to: Double) {
            let a = CABasicAnimation(keyPath: key)
            a.fromValue = from; a.toValue = to; a.duration = time; a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            on.add(a, forKey: key)
        }
        move(sheet, "transform.rotation.y", 0, forward ? -.pi / 2 : .pi / 2)
        move(sheet, "opacity", 0.95, 0)
        move(shadow, "opacity", 0, 0.14)
        CATransaction.commit()
        cleaning = Timer.scheduledTimer(timeInterval: time + 0.1, target: self, selector: #selector(clean), userInfo: nil, repeats: false)
    }
    @objc private func clean() {
        cleaning?.invalidate(); cleaning = nil
        (layer as CALayer?)?.sublayers?.forEach { $0.removeFromSuperlayer() }
    }
}
