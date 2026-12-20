import Foundation

/// 更新提示記在 UserDefaults 的四件事：開關、上次哪天查過、提示過哪一版、上次打開是哪一版。
struct UpdateNoticeRecords {
    private let defaults: UserDefaults
    private let enabledKey: String
    private let checkedAtKey: String
    private let promptedVersionKey: String
    private let openedVersionKey: String

    init(defaults: UserDefaults, keyPrefix: String) {
        self.defaults = defaults
        enabledKey = keyPrefix + ".isEnabled"
        checkedAtKey = keyPrefix + ".lastCheckedAt"
        promptedVersionKey = keyPrefix + ".promptedVersion"
        openedVersionKey = keyPrefix + ".lastOpenedVersion"
    }

    /// 沒動過開關就是開。
    var isEnabled: Bool {
        get { defaults.object(forKey: enabledKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: enabledKey) }
    }

    var lastCheckedAt: Date? {
        get { defaults.object(forKey: checkedAtKey) as? Date }
        nonmutating set { defaults.set(newValue, forKey: checkedAtKey) }
    }

    var promptedVersion: String? {
        get { defaults.string(forKey: promptedVersionKey) }
        nonmutating set { defaults.set(newValue, forKey: promptedVersionKey) }
    }

    var lastOpenedVersion: String? {
        get { defaults.string(forKey: openedVersionKey) }
        nonmutating set { defaults.set(newValue, forKey: openedVersionKey) }
    }

    /// 測試用的「清除更新提示紀錄」。開關是使用者選的，不清。
    func clear() {
        for key in [checkedAtKey, promptedVersionKey, openedVersionKey] {
            defaults.removeObject(forKey: key)
        }
    }
}
