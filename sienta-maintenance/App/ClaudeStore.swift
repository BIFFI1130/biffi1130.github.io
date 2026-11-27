import Foundation
import Security
import SientaMaintenanceCore

/// Claude との会話に必要なもの（APIキー・設定・直近の会話）の保存場所。
/// アプリ画面と Siri（App Intents）の両方から使う。
enum ClaudeStore {
    private static let settingsKey = "claudeSettings"

    static var settings: ClaudeSettings {
        get {
            guard let data = UserDefaults.standard.data(forKey: settingsKey),
                  let value = try? JSONDecoder().decode(ClaudeSettings.self, from: data) else { return ClaudeSettings() }
            return value
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: settingsKey)
        }
    }

    static var hasAPIKey: Bool { Keychain.load() != nil }

    /// 質問して、読み上げ用の返事を返す。直近の会話があればその続きとして聞く。
    static func ask(_ question: String) async throws -> String {
        guard let apiKey = Keychain.load() else { throw ClaudeError.missingAPIKey }
        let client = ClaudeClient(apiKey: apiKey, settings: settings)
        let answer = try await client.ask(question, continuing: loadConversation())
        saveConversation(answer.conversation)
        return answer.spokenText
    }

    static func resetConversation() {
        saveConversation(nil)
    }

    // MARK: 会話の保存（Application Support 内の JSON）

    private static var conversationURL: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("claude-conversation.json")
    }

    private static func loadConversation() -> ClaudeConversation? {
        guard let url = conversationURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ClaudeConversation.self, from: data)
    }

    private static func saveConversation(_ conversation: ClaudeConversation?) {
        guard let url = conversationURL else { return }
        guard let conversation else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        // iPhone がロック中（CarPlay 使用中によくある）でも読み書きできるようにする。
        try? encoder.encode(conversation).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// APIキーはキーチェーンに保存する（このiPhoneだけ、初回ロック解除後はロック中でも読める）。
enum Keychain {
    private static let service = "SientaMaintenance.claude"
    private static let account = "anthropic-api-key"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty else { return nil }
        return key
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = Data(key.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}
