import AppIntents
import Foundation
import SientaMaintenanceCore

/// 「Hey Siri、シエンタメンテでClaudeに聞く」→「何を聞きますか？」→ 質問 → Siri が返事を読み上げる。
/// 10分以内に続けて聞けば、前の話の続きとして答える。
struct AskClaudeIntent: AppIntent {
    static var title: LocalizedStringResource = "Claudeに聞く"
    static var description = IntentDescription("Claudeに音声で質問し、短い返事をSiriが読み上げます。10分以内の質問は前の会話の続きになります。")

    @Parameter(title: "質問", requestValueDialog: "何を聞きますか？")
    var question: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer: String
        do {
            answer = try await ClaudeStore.ask(question)
        } catch {
            answer = (error as? LocalizedError)?.errorDescription ?? "Claudeに質問できませんでした。"
        }
        return .result(value: answer, dialog: IntentDialog(stringLiteral: answer))
    }
}

struct ResetClaudeConversationIntent: AppIntent {
    static var title: LocalizedStringResource = "Claudeとの会話をリセット"
    static var description = IntentDescription("Claudeとの会話の履歴を消して、次の質問を新しい話題として始めます。")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        ClaudeStore.resetConversation()
        return .result(dialog: "会話をリセットしました。")
    }
}
