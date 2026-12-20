import Foundation

/// 每一系現在用哪一版。記在 UserDefaults，只有模型名，不是秘密。
/// 2026-12-20 米：「呼叫頻次不要太高…幾個月一次就好」：三個月問一次清單，平常完全不問。
/// 中間那版退役了也不會卡住：送出去被拒的當下才另外問（`replacements`）。
struct ModelCatalog {
    static let refreshIntervalSeconds: TimeInterval = 90 * 24 * 60 * 60
    /// 該問的那次沒問成（沒網路、金鑰不對），隔多久再試。
    static let retryIntervalSeconds: TimeInterval = 24 * 60 * 60
    /// 一個請求被拒時最多再換幾版試。
    static let maxReplacements = 2

    private enum Key {
        static let modelPrefix = "claudeModel."
        static let unusable = "claudeUnusableModels"
        static let nextRefreshAt = "claudeModelsNextRefreshAt"
    }

    private enum Status {
        static let badRequest = 400
        static let notFound = 404
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func current(_ family: ClaudeModelFamily) -> String {
        defaults.string(forKey: modelKey(family)) ?? family.builtInModel
    }

    /// 長稿開工時就定好模型，做到一半那版被換掉了，後面的塊和存檔記的名字都改用換過的。
    func usable(_ model: String) -> String {
        guard unusable.contains(model), let family = ClaudeModelFamily(modelID: model) else {
            return model
        }
        return current(family)
    }

    /// App 打開、回到前景時叫，沒到期就什麼都不做。問到了，以前不能用的那版也再給一次機會。
    func refreshIfDue(client: ClaudeClient = ClaudeClient(), now: Date = .now) async {
        guard isDue(at: now) else {
            return
        }
        do {
            let models = try await client.listModels()
            defaults.removeObject(forKey: Key.unusable)
            update(from: models)
            setNextRefresh(now.addingTimeInterval(Self.refreshIntervalSeconds))
        } catch ClaudeClient.Failure.missingAPIKey {
            // 還沒貼金鑰，不是出錯；貼好之後下次打開再問。
            return
        } catch {
            DiagnosticLog.shared.record("模型清單沒更新，照舊用手上那版：\(error)")
            setNextRefresh(now.addingTimeInterval(Self.retryIntervalSeconds))
        }
    }

    /// 這個模型被拒之後可以改試哪幾版，照順序。空的代表換版本也沒用，照原本的錯講。
    /// 404 是那版退役了；400 是新版不收我們這種請求，先退回測過的那版。
    /// 測過的那版回 400 是內容的問題，不換。
    func replacements(
        for model: String,
        after failure: ClaudeClient.Failure,
        client: ClaudeClient
    ) async -> [String] {
        guard let family = ClaudeModelFamily(modelID: model) else {
            return []
        }
        let builtIn = family.builtInModel
        let isRetired = failure == .rejected(statusCode: Status.notFound)
        let isRefusedByNewer = failure == .rejected(statusCode: Status.badRequest)
            && model != builtIn
        guard isRetired || isRefusedByNewer else {
            return []
        }
        var listed: [String] = []
        do {
            listed = try await family.candidates(in: client.listModels())
        } catch {
            DiagnosticLog.shared.record("\(model) 被拒，清單也問不到：\(error)")
        }
        let others = listed.filter { $0 != builtIn }
        let ordered = isRetired ? others + [builtIn] : [builtIn] + others
        let skipped = unusable + [model]
        return Array(ordered.filter { !skipped.contains($0) }.prefix(Self.maxReplacements))
    }

    /// 換了一版真的成功才叫：之後這一系都用它，被拒的那版到下次問清單前不再挑。
    func replace(_ model: String, with replacement: String) {
        guard let family = ClaudeModelFamily(modelID: model) else {
            return
        }
        if !unusable.contains(model) {
            defaults.set(unusable + [model], forKey: Key.unusable)
        }
        choose(replacement, for: family)
    }

    private var unusable: [String] {
        defaults.stringArray(forKey: Key.unusable) ?? []
    }

    private func isDue(at now: Date) -> Bool {
        guard let next = defaults.object(forKey: Key.nextRefreshAt) as? Date else {
            return true
        }
        // 手機時間往回調過，下次會落在三個月以後更遠的地方：當作到期，不然會很久不問。
        return now >= next || next.timeIntervalSince(now) > Self.refreshIntervalSeconds
    }

    private func setNextRefresh(_ date: Date) {
        defaults.set(date, forKey: Key.nextRefreshAt)
    }

    /// 名字裡帶著內建那版：App 更新換了內建的，就從新的內建開始，不會卡在三個月前挑的舊版。
    private func modelKey(_ family: ClaudeModelFamily) -> String {
        Key.modelPrefix + family.builtInModel
    }

    private func update(from models: [ClaudeModel]) {
        for family in ClaudeModelFamily.allCases {
            let newest = family.candidates(in: models).first { !unusable.contains($0) }
            if let newest {
                choose(newest, for: family)
            }
        }
    }

    private func choose(_ model: String, for family: ClaudeModelFamily) {
        let previous = current(family)
        defaults.set(model, forKey: modelKey(family))
        if previous != model {
            DiagnosticLog.shared.record("\(family.rawValue) 換版本：\(previous) 換成 \(model)")
        }
    }
}
