import SwiftUI

/// 設定最下面的測試列：AI 請求走自己的金鑰還是芋音伺服器。正式版整區不出現，一律走伺服器。
/// 換路會收回原本的同意、取消路上的請求，所以有 AI 還在做的時候不給換，那次才不會壞掉。
struct AIRouteTestSection: View {
    static let busyNote = "正在錄音或整理，等它做完才能換。"

    @Environment(TranscriptionQueue.self) private var queue
    @Environment(Recorder.self) private var recorder
    /// 按下去才發現文字稿那頁還有改寫在跑。
    @State private var wasRefused = false

    static func title(of route: AIRoute) -> String {
        switch route {
        case .ownKey: "自己的金鑰"
        case .server: "芋音伺服器"
        }
    }

    var body: some View {
        if TestBuild.isTestBuild {
            Section {
                Picker("AI 走哪條路", selection: selection) {
                    ForEach(AIRoute.allCases, id: \.self) { route in
                        Text(Self.title(of: route)).tag(route)
                    }
                }
                .tint(Token.Colors.link)
                .disabled(isBusy)
                .accessibilityIdentifier("settings-ai-route")
                .onDisappear { wasRefused = false }
            } footer: {
                if isBusy || wasRefused {
                    Text(Self.busyNote)
                        .font(Token.Fonts.footnote)
                }
            }
            .listRowBackground(Token.Colors.rowBackground)
        }
    }

    private var selection: Binding<AIRoute> {
        Binding(
            get: { PlusStore.shared.route },
            set: { newRoute in Task { await change(to: newRoute) } }
        )
    }

    private var isBusy: Bool {
        EraseAllDataSection.isBusy(recorder: recorder, queue: queue)
    }

    private func change(to route: AIRoute) async {
        let hasOpenRequest = await Self.hasOpenTextRequest()
        wasRefused = hasOpenRequest || isBusy
        if !wasRefused {
            PlusStore.shared.setRoute(route)
        }
    }

    /// 改寫、看整篇這些不經過待轉錄流水，要直接看連線。只問點數、註冊手機的不算。
    private static func hasOpenTextRequest() async -> Bool {
        let quietPaths = [
            ServerTransport.statusPath,
            ServerTransport.challengePath,
            ServerTransport.registerPath,
        ]
        let openTasks = await URLSession.shared.allTasks
        return openTasks.contains { task in
            guard let request = task.originalRequest, request.httpMethod == "POST" else {
                return false
            }
            return !quietPaths.contains(request.url?.path() ?? "")
        }
    }
}
