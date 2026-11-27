import SientaMaintenanceCore
import SwiftUI

struct ClaudeSettingsView: View {
    @State private var apiKeyInput = ""
    @State private var hasAPIKey = ClaudeStore.hasAPIKey
    @State private var settings = ClaudeStore.settings
    @State private var testQuestion = "今日の運転で気をつけることを一言で教えて"
    @State private var testAnswer: String?
    @State private var isAsking = false

    var body: some View {
        Form {
            Section {
                if hasAPIKey {
                    LabeledContent("APIキー", value: "登録済み")
                    Button("APIキーを削除", role: .destructive) {
                        Keychain.delete()
                        hasAPIKey = false
                    }
                } else {
                    SecureField("sk-ant-...", text: $apiKeyInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("保存") {
                        hasAPIKey = Keychain.save(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines))
                        apiKeyInput = ""
                    }
                    .disabled(apiKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Claude APIキー")
            } footer: {
                Text("Claude Console（platform.claude.com）で発行したAPIキーを入れてください。キーはこのiPhoneのキーチェーンにだけ保存されます。API利用料は質問ごとにかかります（Claudeの月額プランとは別です）。")
            }

            Section {
                Picker("モデル", selection: $settings.model) {
                    ForEach(ClaudeModel.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Toggle("ウェブ検索を使う", isOn: $settings.webSearchEnabled)
                TextField("よく走る地域（例: 愛知県）", text: $settings.region)
            } header: {
                Text("答え方")
            } footer: {
                Text("ウェブ検索をオンにすると、天気やお店の営業時間など最新の情報も調べて答えます（そのぶん返事に時間がかかります）。設定を変えると会話はリセットされます。")
            }

            Section {
                TextField("質問", text: $testQuestion, axis: .vertical)
                Button {
                    Task { await runTest() }
                } label: {
                    if isAsking {
                        ProgressView()
                    } else {
                        Label("聞いて読み上げる", systemImage: "speaker.wave.2")
                    }
                }
                .disabled(!hasAPIKey || isAsking || testQuestion.isEmpty)
                if let testAnswer {
                    Text(testAnswer)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Button("会話をリセット") { ClaudeStore.resetConversation() }
            } header: {
                Text("テスト")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("「Hey Siri、シエンタメンテでClaudeに聞く」と話しかけ、「何を聞きますか？」と聞かれたら質問します。")
                    Text("10分以内に同じように聞くと、前の話の続きとして答えます。")
                    Text("新しい話題にしたいときは「Hey Siri、シエンタメンテでClaudeとの会話をリセット」。")
                }
                .font(.callout)
            } header: {
                Text("CarPlayでの使い方")
            }
        }
        .navigationTitle("Claudeに聞く")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) { _, newValue in
            ClaudeStore.settings = newValue
        }
    }

    @MainActor
    private func runTest() async {
        isAsking = true
        defer { isAsking = false }
        do {
            let answer = try await ClaudeStore.ask(testQuestion)
            testAnswer = answer
            Speaker.shared.speak(answer)
        } catch {
            testAnswer = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
