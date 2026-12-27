/// AI 請求走哪條路。2026-12-27 米：「要將自己填金鑰的部分拿掉了，就是轉以正式版了」：一律走芋音伺服器。
/// 以前在設定裡選過自己的金鑰也不看。`ownKey` 只有測試自己注入才走得到。
enum AIRoute: String {
    case ownKey
    case server

    static func stored() -> AIRoute {
        .server
    }
}
