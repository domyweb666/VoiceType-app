/// 付費頁現在能不能賣。只有 `selling` 才有方案、時間軸、鈕上面兩行和購買鈕。
enum PaywallStage: Equatable {
    case loading
    /// 已經有訂閱（剛恢復、別支手機買的），不能再出現購買鈕。
    case subscribed
    case noPrice
    /// 價格讀得到，但伺服器的點數讀不到：講不出付了錢會拿到什麼，先不賣。
    case noRules
    case selling

    static func current(
        isSubscribed: Bool,
        isLoading: Bool,
        hasOffers: Bool,
        hasRules: Bool
    ) -> PaywallStage {
        if isSubscribed {
            return .subscribed
        }
        if isLoading {
            return .loading
        }
        guard hasOffers else {
            return .noPrice
        }
        return hasRules ? .selling : .noRules
    }
}
