import Foundation
import Observation
import os

/// 更新提示的判斷與狀態：App 一啟動叫 `launch`，畫面出來後叫 `checkForUpdate`。
/// 畫面在 `UpdateNoticeHost`，設定頁的開關綁 `isEnabled`。
@MainActor
@Observable
final class UpdateNoticeModel {
    struct Notice: Equatable {
        let version: String
        let storeURL: URL?
        /// 測試區按出來的：不記成提示過，真的出到那一版時照樣會跳。
        let isSimulated: Bool
    }

    private static let logger = Logger(subsystem: "UpdateNotice", category: "UpdateNotice")

    let config: UpdateNoticeConfig
    private(set) var notice: Notice?
    private(set) var whatsNew: WhatsNew?
    /// 設定頁「產品更新」。關掉就完全不連網、不跳提示；「新功能」頁照常。
    var isEnabled: Bool {
        didSet {
            records.isEnabled = isEnabled
            if !isEnabled {
                notice = nil
            }
        }
    }

    @ObservationIgnored private let records: UpdateNoticeRecords
    @ObservationIgnored private let contents: [String: [String]]
    @ObservationIgnored private let fetch: StoreLookup.Fetch
    @ObservationIgnored private var hasLaunched = false

    init(
        config: UpdateNoticeConfig,
        defaults: UserDefaults = .standard,
        contents: [String: [String]] = WhatsNewContent.items,
        fetch: @escaping StoreLookup.Fetch = StoreLookup.fetch
    ) {
        self.config = config
        self.contents = contents
        self.fetch = fetch
        let records = UpdateNoticeRecords(defaults: defaults, keyPrefix: config.keyPrefix)
        self.records = records
        isEnabled = records.isEnabled
    }

    // MARK: - 純判斷

    /// 沒有「上次打開哪一版」的紀錄：以前用過的是從沒有這個模組的舊版更新上來的，要顯示；其他當全新安裝。
    static func showsWhatsNew(
        lastOpened: String?,
        current: String,
        hasUsedBefore: Bool
    ) -> Bool {
        guard let lastOpened else {
            return hasUsedBefore
        }
        return isNewer(current, than: lastOpened)
    }

    /// 同一天（使用者所在時區的日曆日）只查一次。
    static func canCheck(lastCheckedAt: Date?, now: Date, calendar: Calendar) -> Bool {
        guard let lastCheckedAt else {
            return true
        }
        return !calendar.isDate(lastCheckedAt, inSameDayAs: now)
    }

    /// 比手上的新、也比提示過的新才跳。
    static func shouldPrompt(latest: String, current: String, prompted: String?) -> Bool {
        guard isNewer(latest, than: current) else {
            return false
        }
        return prompted.map { isNewer(latest, than: $0) } ?? true
    }

    /// 任何一邊比不了就當作沒有比較新。
    private static func isNewer(_ version: String, than other: String) -> Bool {
        guard let version = AppVersion(version), let other = AppVersion(other) else {
            return false
        }
        return version > other
    }

    // MARK: - 啟動與查詢

    /// 要在 App 寫入任何資料之前叫，`hasUsedBefore` 才分得出全新安裝和舊使用者。
    func launch(hasUsedBefore: @MainActor () -> Bool) {
        guard !hasLaunched else {
            return
        }
        hasLaunched = true
        let lastOpened = records.lastOpenedVersion
        let shows = Self.showsWhatsNew(
            lastOpened: lastOpened,
            current: config.currentVersion,
            hasUsedBefore: lastOpened == nil && hasUsedBefore()
        )
        let items = contents[config.currentVersion] ?? []
        guard shows, !items.isEmpty else {
            records.lastOpenedVersion = config.currentVersion
            return
        }
        // 等真的顯示了才記成看過：還沒輪到它就被關掉的話，下次打開再顯示。
        whatsNew = WhatsNew(version: config.currentVersion, items: items)
    }

    /// 查不到、沒網路、回應不對都不講，也算今天查過。
    func checkForUpdate(now: Date = .now, calendar: Calendar = .current) async {
        guard isEnabled else {
            Self.logger.info("產品更新關著，不查")
            return
        }
        guard Self.canCheck(lastCheckedAt: records.lastCheckedAt, now: now, calendar: calendar)
        else {
            Self.logger.info("今天查過了，不查")
            return
        }
        guard let request = StoreLookup.request(
            bundleID: config.bundleID,
            country: config.country
        ) else {
            Self.logger.error("查詢網址組不出來")
            return
        }
        records.lastCheckedAt = now
        Self.logger.info("查 App Store 最新版本")
        do {
            let (data, response) = try await fetch(request)
            let listing = try StoreLookup.listing(
                from: data,
                response: response,
                country: config.country
            )
            receive(listing)
        } catch {
            Self.logger.info("這次沒查成：\(String(describing: type(of: error)), privacy: .public)")
        }
    }

    private func receive(_ listing: StoreLookup.Listing?) {
        // 等回應的時候開關可能被關掉。
        guard isEnabled, let listing, Self.shouldPrompt(
            latest: listing.version,
            current: config.currentVersion,
            prompted: records.promptedVersion
        ) else {
            return
        }
        notice = Notice(version: listing.version, storeURL: listing.storeURL, isSimulated: false)
    }

    // MARK: - 畫面用

    /// 新功能頁在等或開著時不跳提示，一次只講一件事。
    var visibleNotice: Notice? {
        whatsNew == nil ? notice : nil
    }

    /// 提示真的出現在畫面上：這一版不再跳。
    func noticeShown(_ shown: Notice) {
        if !shown.isSimulated {
            records.promptedVersion = shown.version
        }
    }

    func dismissNotice() {
        notice = nil
    }

    func whatsNewShown() {
        records.lastOpenedVersion = config.currentVersion
    }

    func dismissWhatsNew() {
        whatsNew = nil
    }

    // MARK: - 測試區

    func simulateNewVersion() {
        notice = Notice(
            version: AppVersion.next(after: config.currentVersion),
            storeURL: StoreLookup.storefrontURL(country: config.country),
            isSimulated: true
        )
    }

    func simulateJustUpdated() {
        let items = contents[config.currentVersion] ?? []
        whatsNew = WhatsNew(
            version: config.currentVersion,
            items: items.isEmpty ? WhatsNewContent.sample : items,
            isSimulated: true
        )
    }

    func clearRecords() {
        records.clear()
    }
}
