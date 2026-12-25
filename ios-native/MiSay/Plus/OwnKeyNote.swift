import Foundation

/// 提示裡要不要提金鑰。走芋音伺服器用不到 Claude 金鑰，但轉錄選了 OpenAI 的人照樣要自己的 OpenAI 金鑰。
enum OwnKeyNote {
    /// 待轉錄什麼時候會自己整理。
    static func condition(on route: AIRoute, engine: TranscriptionEngine) -> String {
        route == .ownKey || engine == .openAI ? "有網路、有金鑰時" : "有網路時"
    }

    @MainActor static var currentCondition: String {
        condition(
            on: PlusStore.shared.route,
            engine: AppSettings.shared.transcriptionEngine
        )
    }
}
