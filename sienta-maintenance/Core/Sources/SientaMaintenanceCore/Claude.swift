import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - 設定

public enum ClaudeModel: String, Codable, CaseIterable, Sendable {
    case opus = "claude-opus-5-5"
    case haiku = "claude-haiku-5-5"

    public var displayName: String {
        switch self {
        case .opus: "Claude Opus 5.5（標準）"
        case .haiku: "Claude Haiku 5.5（速い・安い）"
        }
    }
}

public struct ClaudeSettings: Codable, Hashable, Sendable {
    public var model: ClaudeModel
    /// 天気・お店・道路情報など最新情報が必要な質問でウェブ検索を使う。
    public var webSearchEnabled: Bool
    /// よく走る地域（例: 愛知県）。答えの前提として Claude に伝える。空なら伝えない。
    public var region: String

    public init(model: ClaudeModel = .opus, webSearchEnabled: Bool = true, region: String = "") {
        self.model = model
        self.webSearchEnabled = webSearchEnabled
        self.region = region
    }

    /// 会話の途中でこれが変わると、以前の応答（thinking ブロック）が使えなくなるので会話をリセットする。
    var conversationKey: String {
        "v1|\(model.rawValue)|\(webSearchEnabled)|\(region)"
    }
}

// MARK: - 会話の履歴

/// 続けて質問できるように、短い時間だけ会話の履歴を保存する。
/// 履歴は API に送ったとおり追記のみで保持する（途中を削ったり書き換えたりしない）。
public struct ClaudeConversation: Codable, Hashable, Sendable {
    public var messages: [JSONValue]
    public var updatedAt: Date
    public var settingsKey: String
    public var turnCount: Int

    /// 最後の会話からこの時間が過ぎたら新しい会話にする。
    public static let timeout: TimeInterval = 10 * 60
    /// 長くなりすぎたら新しい会話にする（費用と応答時間を抑えるため）。
    public static let maxTurns = 10

    public func canContinue(settings: ClaudeSettings, now: Date) -> Bool {
        settingsKey == settings.conversationKey
            && now.timeIntervalSince(updatedAt) < Self.timeout
            && turnCount < Self.maxTurns
    }
}

// MARK: - リクエスト

public enum ClaudeRequest {
    public static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    public static let apiVersion = "2026-10-21"
    public static let fallbackBeta = "server-side-fallback-2026-07-01"

    public static func systemPrompt(settings: ClaudeSettings) -> String {
        var prompt = """
        あなたは、車を運転中のユーザーと音声で会話するアシスタントです。あなたの返事はSiriが読み上げます。
        耳で聞いて分かるように、結論から2〜3文の短い話し言葉で答えてください。箇条書き、記号、URL、絵文字、マークダウンは使わないでください。
        運転中なので、画面を見たり操作したりすることを求めないでください。安全運転の妨げになる提案はしないでください。
        天気、営業時間、道路状況など最新の情報が必要な質問では、ウェブ検索を使ってから答えてください。
        """
        let region = settings.region.trimmingCharacters(in: .whitespacesAndNewlines)
        if !region.isEmpty {
            prompt += "\nユーザーはおもに\(region)周辺を車で走っています。場所の指定がない質問はこの地域を前提にしてください。"
        }
        return prompt
    }

    public static func body(messages: [JSONValue], settings: ClaudeSettings) -> JSONValue {
        var body: [String: JSONValue] = [
            "model": .string(settings.model.rawValue),
            "max_tokens": 4000,
            "output_config": ["effort": "low"],
            "system": .string(systemPrompt(settings: settings)),
            "messages": .array(messages),
        ]
        if settings.model == .opus {
            // 安全分類器が誤って断った場合に、別モデルで自動的に答え直してもらう。
            body["fallbacks"] = "default"
        }
        if settings.webSearchEnabled {
            body["tools"] = [webSearchTool(for: settings.model)]
        }
        return .object(body)
    }

    static func webSearchTool(for model: ClaudeModel) -> JSONValue {
        let type: String = switch model {
        case .opus: "web_search_20260209"
        case .haiku: "web_search_20250305"
        }
        return [
            "type": .string(type),
            "name": "web_search",
            "max_uses": 3,
            "user_location": ["type": "approximate", "country": "JP", "timezone": "Asia/Tokyo"],
        ]
    }

    public static func urlRequest(body: JSONValue, apiKey: String, settings: ClaudeSettings) throws -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        if settings.model == .opus {
            request.setValue(fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    /// 「今日」「今から」に答えられるよう、質問に現在日時を添える（system に入れると会話の途中で変わってしまうため）。
    public static func userMessage(_ question: String, now: Date, calendar: Calendar) -> JSONValue {
        [
            "role": "user",
            "content": .string("（現在: \(dateText(now, calendar: calendar))）\(question)"),
        ]
    }

    static func dateText(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .weekday, .hour, .minute], from: date)
        let weekdays = ["日", "月", "火", "水", "木", "金", "土"]
        let w = weekdays[((c.weekday ?? 1) - 1) % 7]
        return "\(c.year!)年\(c.month!)月\(c.day!)日(\(w)) \(c.hour!)時\(String(format: "%02d", c.minute!))分"
    }
}

// MARK: - レスポンス

public struct ClaudeResponse: Sendable {
    public var content: [JSONValue]
    public var stopReason: String?

    public var text: String {
        content
            .filter { $0["type"]?.stringValue == "text" }
            .compactMap { $0["text"]?.stringValue }
            .joined()
    }

    public static func parse(_ data: Data) throws -> ClaudeResponse {
        let json = try JSONDecoder().decode(JSONValue.self, from: data)
        return ClaudeResponse(content: json["content"]?.arrayValue ?? [], stopReason: json["stop_reason"]?.stringValue)
    }
}

public enum ClaudeError: LocalizedError, Equatable {
    case missingAPIKey
    case http(status: Int, message: String?)
    case network

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "APIキーが設定されていません。シエンタメンテの設定画面で登録してください。"
        case .http(401, _), .http(403, _):
            "APIキーが正しくないようです。設定画面で確認してください。"
        case .http(429, _):
            "利用の上限に達しました。少し時間をおいてから聞いてください。"
        case .http(let status, _) where status >= 500:
            "Claudeが混み合っているようです。少し時間をおいてから聞いてください。"
        case .http:
            "Claudeに質問を送れませんでした。"
        case .network:
            "通信できませんでした。電波の良い場所でもう一度聞いてください。"
        }
    }

    static func apiMessage(from data: Data) -> String? {
        (try? JSONDecoder().decode(JSONValue.self, from: data))?["error"]?["message"]?.stringValue
    }
}

// MARK: - クライアント

public struct ClaudeClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, Int)

    public var apiKey: String
    public var settings: ClaudeSettings
    public var calendar: Calendar
    var transport: Transport

    /// pause_turn（サーバー側の検索が長引いたとき）で続きを求める最大回数。
    static let maxContinuations = 3

    public init(apiKey: String, settings: ClaudeSettings, calendar: Calendar = .current, transport: Transport? = nil) {
        self.apiKey = apiKey
        self.settings = settings
        self.calendar = calendar
        self.transport = transport ?? Self.urlSessionTransport
    }

    public static let urlSessionTransport: Transport = { request in
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw ClaudeError.network
        }
    }

    public struct Answer: Sendable {
        /// 読み上げ用に整えた返事。
        public var spokenText: String
        /// 次の質問に使う会話。断られた場合などは nil（次は新しい会話）。
        public var conversation: ClaudeConversation?
    }

    /// 質問して返事を受け取る。続けられる会話があれば、その続きとして質問する。
    public func ask(_ question: String, continuing previous: ClaudeConversation?, now: Date = Date()) async throws -> Answer {
        guard !apiKey.trimmingCharacters(in: .whitespaces).isEmpty else { throw ClaudeError.missingAPIKey }

        let base = previous.flatMap { $0.canContinue(settings: settings, now: now) ? $0 : nil }
        var messages = base?.messages ?? []
        messages.append(ClaudeRequest.userMessage(question, now: now, calendar: calendar))

        var texts: [String] = []
        var stopReason: String?
        for _ in 0...Self.maxContinuations {
            let response = try await send(messages)
            // 応答はブロックごとそのまま履歴に残す（thinking ブロックなどは変更せずに戻す必要がある）。
            messages.append(["role": "assistant", "content": .array(response.content)])
            texts.append(response.text)
            stopReason = response.stopReason
            if stopReason != "pause_turn" { break }
        }

        if stopReason == "refusal" {
            return Answer(spokenText: "すみません、その質問にはお答えできません。", conversation: nil)
        }

        let spoken = SpeechText.clean(texts.joined())
        let conversation = ClaudeConversation(
            messages: messages,
            updatedAt: now,
            settingsKey: settings.conversationKey,
            turnCount: (base?.turnCount ?? 0) + 1
        )
        if spoken.isEmpty {
            return Answer(spokenText: "うまく答えられませんでした。もう一度聞いてください。", conversation: conversation)
        }
        return Answer(spokenText: spoken, conversation: conversation)
    }

    func send(_ messages: [JSONValue]) async throws -> ClaudeResponse {
        let body = ClaudeRequest.body(messages: messages, settings: settings)
        let request = try ClaudeRequest.urlRequest(body: body, apiKey: apiKey, settings: settings)
        let (data, status) = try await transport(request)
        guard (200..<300).contains(status) else {
            throw ClaudeError.http(status: status, message: ClaudeError.apiMessage(from: data))
        }
        return try ClaudeResponse.parse(data)
    }
}

// MARK: - 読み上げ用の整形

public enum SpeechText {
    /// マークダウン記号や URL など、読み上げると邪魔になるものを取り除く。
    public static func clean(_ text: String) -> String {
        var s = text
        s = replace(#"https?://\S+"#, in: s, with: "")
        s = replace(#"(?m)^\s*(?:[-*・•]|\d+[.)])\s+"#, in: s, with: "")
        s = replace(#"[*#`|>_~]"#, in: s, with: "")
        s = replace(#"\s*\n+\s*"#, in: s, with: " ")
        s = replace(#" {2,}"#, in: s, with: " ")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
