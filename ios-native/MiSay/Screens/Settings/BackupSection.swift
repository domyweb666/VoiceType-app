import SwiftUI
import VeggieKit

/// 設定 →「資料」（片 G1、G2）：匯出、匯入備份。2026-11-26 照蔬菜家族規格從進階搬到設定頁第一層，
/// 列名改用全家共用的「匯出資料」「匯入資料」；「清除所有資料」是這區最後一列（`EraseAllDataSection`）。
/// 自動備份那幾列在 `AutoBackupRows`。
/// 匯入合併不覆蓋：同一篇（同 id）已經在手機上就跳過；先講清楚會加幾篇，按了才寫（安全標準六）。
struct BackupSection: View {
    @State private var transcriptCount = 0
    @State private var unreadableCount = 0
    @State private var loadFailed = false
    @State private var isImporting = false
    @State private var pendingImport: [Transcript] = []
    @State private var skippedCount = 0
    /// 備份裡有、現在在垃圾桶的篇數。
    @State private var trashedCount = 0
    @State private var isConfirmingImport = false
    @State private var resultMessage: String?
    @AppStorage(BackupHistory.lastExportedKey)
    private var exportedSeconds = BackupHistory.neverExported
    private let autoBackup = AutoBackup.shared

    var body: some View {
        Section {
            ShareLink(
                item: BackupFile(),
                preview: SharePreview(BackupFile.fileName)
            ) {
                VeggieRow(icon: "square.and.arrow.up", title: VeggieText.exportData)
            }
            .buttonStyle(.plain)
            .disabled(isExportDisabled)
            // 自己畫的列不會跟著停用變淡，要自己淡下去，不然看不出按不了。
            .opacity(isExportDisabled ? Token.Motion.disabledOpacity : 1)
            // 讀篇數、選檔、確認框掛在這顆鈕上：掛在 Section 上，SwiftUI 可能每一列各套一次。
            Button {
                resultMessage = nil
                isImporting = true
            } label: {
                VeggieRow(icon: "square.and.arrow.down", title: VeggieText.importData)
            }
            .buttonStyle(.plain)
            .task { reloadCount() }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                prepareImport(result)
            }
            .confirmationDialog(
                Self.confirmTitle(
                    adding: pendingImport.count,
                    skipping: skippedCount,
                    inTrash: trashedCount
                ),
                isPresented: $isConfirmingImport,
                titleVisibility: .visible
            ) {
                Button("加入 \(pendingImport.count) 篇") { commitImport() }
                Button("取消", role: .cancel) { pendingImport = [] }
            }
            if let resultMessage {
                Text(resultMessage)
                    .font(Token.Fonts.secondary)
                    .foregroundStyle(Token.Colors.textPrimary)
            }
            LabeledContent("上次產生備份", value: lastBackupText)
            AutoBackupRows()
        } header: {
            Text(VeggieText.data)
        } footer: {
            if let footerText {
                Text(footerText)
                    .font(Token.Fonts.footnote)
            }
        }
        .font(Token.Fonts.body)
        .listRowBackground(Token.Colors.rowBackground)
    }

    private var isExportDisabled: Bool {
        transcriptCount == 0 || loadFailed
    }

    /// 2026-11-26 米（QC-0014）：進階的說明都拿掉。只在出狀況時講一句（讀不到、按鈕變灰的原因、有幾篇讀不到）。
    private var footerText: String? {
        if loadFailed {
            return "文字稿一時讀不到，檔案都還在，等一下再打開這頁。"
        }
        guard transcriptCount == 0 || unreadableCount > 0 else {
            return nil
        }
        return Self.lead(
            count: transcriptCount,
            unreadable: unreadableCount,
            route: PlusStore.shared.route
        )
    }

    /// 沒東西時按鈕變灰，這裡說為什麼。
    static func lead(count: Int, unreadable: Int, route: AIRoute = .ownKey) -> String {
        guard count > 0 else {
            return unreadable > 0
                ? "有 \(unreadable) 篇文字稿讀不到，原檔已保留，現在沒有可以備份的。"
                : "還沒有文字稿可以備份。"
        }
        let scope = unreadable > 0 ? "讀得到的" : "全部"
        let content = "備份是一個檔，裡面是\(scope) \(count) 篇文字稿，"
        return route == .server
            ? content + "不含錄音和垃圾桶。"
            : content + "不含金鑰、錄音和垃圾桶；新手機要重貼金鑰。"
    }

    private var lastBackupText: String {
        let latest = BackupHistory.latest(
            exportedSeconds: exportedSeconds,
            autoWrittenAt: autoBackup.lastWrittenAt
        )
        return latest?.formatted(date: .abbreviated, time: .shortened) ?? "還沒有過"
    }

    static func confirmTitle(
        adding newCount: Int,
        skipping skipped: Int,
        inTrash: Int = 0
    ) -> String {
        let skippedText = skipped > 0 ? "手機上已經有的 \(skipped) 篇跳過，" : ""
        return "會加入 \(newCount) 篇，\(skippedText)現有的文字稿不會被改。" + trashNote(inTrash: inTrash)
    }

    static func trashNote(inTrash: Int) -> String {
        inTrash > 0 ? "垃圾桶裡有 \(inTrash) 篇一樣的，要的話先去放回。" : ""
    }

    /// 匯入擋下來時講是哪一關，最後都說「沒有匯入」：手機上的東西沒動。
    static func message(for failure: Backup.Failure) -> String {
        switch failure {
        case .tooLarge:
            "沒有匯入：這個檔超過 50 MB，不像芋音的備份。"
        case .notABackup:
            "沒有匯入：這不是芋音的備份檔。"
        case .newerVersion:
            "沒有匯入：這個備份是新版芋音做的，先更新芋音。"
        case .unreadable:
            "沒有匯入：備份檔裡面壞了，讀不出文字稿。"
        }
    }

    private func reloadCount() {
        do {
            let loaded = try TranscriptStore().loadAll()
            transcriptCount = loaded.transcripts.count
            unreadableCount = loaded.unreadableCount
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }

    /// 讀檔、驗格式、算要加幾篇；這一步不寫任何東西。
    private func prepareImport(_ result: Result<URL, Error>) {
        guard case let .success(url) = result else {
            // 使用者在選檔畫面按取消也會走這裡，不報錯。
            return
        }
        let backup: Backup
        do {
            backup = try Backup.decode(Self.readSelectedFile(at: url))
        } catch let failure as Backup.Failure {
            resultMessage = Self.message(for: failure)
            return
        } catch {
            resultMessage = "沒有匯入：讀不到這個檔。"
            return
        }
        let listedIDs: Set<UUID>
        let trashedIDs: Set<UUID>
        do {
            let store = TranscriptStore()
            // 一時讀不到的那幾篇只看得到檔名，也算手機上已經有的。
            listedIDs = try Set(store.loadAll().transcripts.map(\.id)).union(store.listedIDs())
            trashedIDs = try store.trashedIDs()
        } catch {
            // 不知道手機上有哪些，就不知道會不會重複，寧可不匯。
            resultMessage = "沒有匯入：手機上的文字稿讀不到，不知道會不會重複。"
            return
        }
        pendingImport = backup.newTranscripts(existingIDs: listedIDs.union(trashedIDs))
        trashedCount = backup.trashedCount(trashedIDs: trashedIDs, listedIDs: listedIDs)
        skippedCount = max(backup.transcripts.count - pendingImport.count - trashedCount, 0)
        guard !pendingImport.isEmpty else {
            resultMessage = "這個備份裡的文字稿手機上都有了，沒有要加的。"
                + Self.trashNote(inTrash: trashedCount)
            return
        }
        isConfirmingImport = true
    }

    /// 一篇一篇存；中途存不進去就停，已經加的留著（再匯入一次會跳過它們接著加）。
    private func commitImport() {
        let store = TranscriptStore()
        var addedCount = 0
        for transcript in pendingImport {
            do {
                try store.save(Backup.importable(transcript))
                addedCount += 1
            } catch {
                resultMessage = "加了 \(addedCount) 篇，之後的存不進去。再匯入一次會接著加。"
                pendingImport = []
                reloadCount()
                return
            }
        }
        resultMessage = "加好了，多了 \(addedCount) 篇。"
        pendingImport = []
        reloadCount()
    }

    /// 「檔案」選回來的是別的 App 的位置，要先拿到存取權；大小在讀之前就先看，太大的不讀進記憶體。
    private static func readSelectedFile(at url: URL) throws -> Data {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= Backup.maxImportBytes else {
            throw Backup.Failure.tooLarge
        }
        return try Data(contentsOf: url)
    }
}
