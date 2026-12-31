import UIKit

// `Look.swift`와 `Leaf.swift`는 맥 앱과 함께 쓴다. 그 두 파일이 쓰는 맥의 이름을 아이폰의 것에 이어 준다.
typealias NSColor = UIColor
typealias NSFont = UIFont
typealias NSBezierPath = UIBezierPath
typealias NSView = UIView
typealias NSPoint = CGPoint
typealias NSSize = CGSize
typealias NSRect = CGRect

extension UIColor {
    convenience init(srgbRed r: CGFloat, green g: CGFloat, blue b: CGFloat, alpha a: CGFloat) { self.init(red: r, green: g, blue: b, alpha: a) }
}
extension UIBezierPath {
    convenience init(roundedRect r: CGRect, xRadius: CGFloat, yRadius: CGFloat) { self.init(roundedRect: r, cornerRadius: xRadius) }
    func line(to p: CGPoint) { addLine(to: p) }
}
