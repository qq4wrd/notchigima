import AppKit

/// 메모가 떠 있는 동안 커서 모양을 메모가 바꿀 수 있게 한다.
///
/// macOS는 맨 앞에 있는 앱이 정한 커서만 보여 준다. 메모는 쓰던 앱을 뒤로 보내지 않으려고 앞으로 나오지 않는다. 그래서 이 설정을 켜지 않으면 손 모양으로 바꿔도 화살표로 보인다.
///
/// 공개된 기능이 아니라서 macOS가 바뀌면 없어질 수 있다. 그때는 아무 일도 하지 않고 넘어가며, 커서 모양만 바뀌지 않는다. App Store에 올리려면 이 파일을 빼야 한다.
enum Pointer {
    private typealias Me = @convention(c) () -> Int32
    private typealias Change = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    static func follow(_ on: Bool) {
        let anywhere = UnsafeMutableRawPointer(bitPattern: -2)              // RTLD_DEFAULT: 이미 불러온 것 가운데서 이름으로 찾는다
        guard let a = dlsym(anywhere, "CGSMainConnectionID"), let b = dlsym(anywhere, "CGSSetConnectionProperty") else { return }
        let me = unsafeBitCast(a, to: Me.self)(), value: CFBoolean = on ? kCFBooleanTrue : kCFBooleanFalse
        _ = unsafeBitCast(b, to: Change.self)(me, me, "SetsCursorInBackground" as CFString, value)
    }
}
