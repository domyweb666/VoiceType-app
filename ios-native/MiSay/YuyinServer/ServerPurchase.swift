/// 連線層要問訂閱的四件事。App 裡接 `PlusStore`，測試傳假的，不碰 StoreKit。
struct ServerPurchase: Sendable {
    /// 打開 App 第一次問 Apple 問完：沒等的話，買過的人會被當成免費。
    let ready: @Sendable () async -> Void
    let current: @Sendable () async -> String?
    /// 重問這支手機上的交易，不會跳登入。
    let refresh: @Sendable () async -> Void
    /// 扣了點數或免費字數，畫面上剩多少要重讀。
    let spent: @Sendable () async -> Void

    static let live = ServerPurchase(
        ready: { await PlusStore.shared.ready() },
        current: { await PlusStore.shared.jws },
        refresh: { _ = await PlusStore.shared.refresh() },
        spent: { await PlusStore.shared.refreshStatus() }
    )
}
