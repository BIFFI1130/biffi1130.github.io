import AppIntents
import Foundation
import SientaMaintenanceCore

/// CarPlay 接続時のオートメーション用。読み上げるテキストを返すだけで、自分では話さない。
/// ショートカットで「テキストを読み上げる」と組み合わせて使う。知らせることがなければ空文字を返す。
struct GetMaintenanceAnnouncementIntent: AppIntent {
    static var title: LocalizedStringResource = "メンテナンス案内を取得"
    static var description = IntentDescription(
        "期限が近い・過ぎたメンテナンス項目の案内文を返します。CarPlay接続時のオートメーションで「テキストを読み上げる」と組み合わせて使います。"
    )

    @Parameter(title: "何もない時も案内する", default: false)
    var includeWhenNothingDue: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("メンテナンス案内を取得") {
            \.$includeWhenNothingDue
        }
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let data = try MaintenanceRepository.app.load()
        let text = AnnouncementBuilder().build(for: data, now: .now, includeWhenNothingDue: includeWhenNothingDue)
        return .result(value: text)
    }
}

/// Siri で「シエンタメンテでメンテナンス確認」と話しかけたとき用。Siri が結果を話す。
struct CheckMaintenanceIntent: AppIntent {
    static var title: LocalizedStringResource = "メンテナンスを確認"
    static var description = IntentDescription("期限が近い・過ぎたメンテナンス項目をSiriが読み上げます。")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let data = try MaintenanceRepository.app.load()
        let text = AnnouncementBuilder().build(for: data, now: .now, includeWhenNothingDue: true)
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

/// 運転の前後に Siri で走行距離を更新する用。
struct UpdateOdometerIntent: AppIntent {
    static var title: LocalizedStringResource = "走行距離を更新"
    static var description = IntentDescription("現在の走行距離（オドメーター）を記録し、期限が近い項目があれば案内します。")

    @Parameter(title: "走行距離(km)", requestValueDialog: "今の走行距離は何キロですか？")
    var km: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard km > 0 else {
            throw $km.needsValueError("走行距離をキロで教えてください。")
        }
        let repository = MaintenanceRepository.app
        var data = try repository.load()
        data.updateOdometer(km, at: .now)
        try repository.save(data)

        let announcement = AnnouncementBuilder().build(for: data, now: .now)
        return .result(dialog: IntentDialog(stringLiteral: "走行距離を\(km)キロに更新しました。" + announcement))
    }
}

struct SientaMaintenanceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskClaudeIntent(),
            phrases: [
                "\(.applicationName)でClaudeに聞く",
                "\(.applicationName)でクロードに聞く",
                "\(.applicationName)に質問",
            ],
            shortTitle: "Claudeに聞く",
            systemImageName: "bubble.left.and.text.bubble.right"
        )
        AppShortcut(
            intent: ResetClaudeConversationIntent(),
            phrases: [
                "\(.applicationName)でClaudeとの会話をリセット",
            ],
            shortTitle: "会話をリセット",
            systemImageName: "arrow.counterclockwise"
        )
        AppShortcut(
            intent: CheckMaintenanceIntent(),
            phrases: [
                "\(.applicationName)でメンテナンス確認",
                "\(.applicationName)のメンテナンスを確認",
            ],
            shortTitle: "メンテナンス確認",
            systemImageName: "wrench.and.screwdriver"
        )
        AppShortcut(
            intent: UpdateOdometerIntent(),
            phrases: [
                "\(.applicationName)の走行距離を更新",
                "\(.applicationName)で走行距離を記録",
            ],
            shortTitle: "走行距離を更新",
            systemImageName: "speedometer"
        )
    }
}
