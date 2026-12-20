import Foundation

/// 每一系現在用哪一版。記在 UserDefaults，只有模型名，不是秘密。
/// 一天最多問一次清單（免費），問不到就照舊用手上那版：整理不等它。
struct ModelCatalog {
    static let refreshIntervalSeconds: TimeInterval = 24 * 60 * 60
    /// 一個請求被拒時最多再換幾版試。
    static let maxReplacements = 2

    private enum Key {
        static let modelPrefix = "claudeModel."
        static let unusable = "claudeUnusableModels"
        static let refreshedAt = "claudeModelsRefreshedAt"
        static let refreshedBuild = "claudeModelsRefreshedBuild"
    }

    private enum Status {
        static let badRequest = 400
        static let notFound = 404
    }

    static var runningBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func current(_ family: ClaudeModelFamily) -> String {
        defaults.string(forKey: Key.modelPrefix + family.rawValue) ?? family.builtInModel
    }

    /// 長稿開工時就定好模型，做到一半那版被換掉了，後面的塊和存檔記的名字都改用換過的。
    func usable(_ model: String) -> String {
        guard unusable.contains(model), let family = ClaudeModelFamily(modelID: model) else {
            return model
        }
        return current(family)
    }

    /// App 打開、回到前景時叫。更新過 App 就重問，以前不能用的那版也再給一次機會。
    func refreshIfDue(
        client: ClaudeClient = ClaudeClient(),
        now: Date = .now,
        build: String = ModelCatalog.runningBuild
    ) async {
        let isNewBuild = defaults.string(forKey: Key.refreshedBuild) != build
        guard isNewBuild || isStale(at: now) else {
            return
        }
        do {
            let models = try await client.listModels()
            if isNewBuild {
                defaults.removeObject(forKey: Key.unusable)
            }
            update(from: models)
            defaults.set(now, forKey: Key.refreshedAt)
            defaults.set(build, forKey: Key.refreshedBuild)
        } catch ClaudeClient.Failure.missingAPIKey {
            // 還沒貼金鑰，不是出錯；貼好之後下次打開再問。
            return
        } catch {
            DiagnosticLog.shared.record("模型清單沒更新，照舊用手上那版：\(error)")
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

    /// 換了一版真的成功才叫：之後這一系都用它，被拒的那版到下次更新 App 前不再挑。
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

    private func isStale(at now: Date) -> Bool {
        guard let last = defaults.object(forKey: Key.refreshedAt) as? Date else {
            return true
        }
        // 手機時間往回調過（last 在未來）也算過期，不然會很久不問。
        return abs(now.timeIntervalSince(last)) >= Self.refreshIntervalSeconds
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
        defaults.set(model, forKey: Key.modelPrefix + family.rawValue)
        if previous != model {
            DiagnosticLog.shared.record("\(family.rawValue) 換版本：\(previous) 換成 \(model)")
        }
    }
}
