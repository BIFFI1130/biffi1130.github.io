import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import SientaMaintenanceCore

/// 送られたリクエストを記録し、用意した応答を順番に返すダミーの通信。
final class MockTransport: @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [(String, Int)]
    private(set) var requests: [URLRequest] = []

    init(_ responses: [(String, Int)]) { self.responses = responses }

    var transport: ClaudeClient.Transport {
        { [self] request in
            let (body, status) = lock.withLock {
                requests.append(request)
                return responses.removeFirst()
            }
            return (Data(body.utf8), status)
        }
    }

    func body(_ index: Int) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: requests[index].httpBody!)
    }
}

final class ClaudeTests: XCTestCase {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }()
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 14, minute: 5))! }

    func textResponse(_ text: String, stop: String = "end_turn", extraBlocks: String = "") -> String {
        let escaped = String(data: try! JSONEncoder().encode(text), encoding: .utf8)!
        return #"{"type":"message","role":"assistant","content":[\#(extraBlocks){"type":"text","text":\#(escaped)}],"stop_reason":"\#(stop)"}"#
    }

    func testRequestShapeForOpus() async throws {
        let mock = MockTransport([(textResponse("晴れです。"), 200)])
        let client = ClaudeClient(apiKey: "test-key", settings: ClaudeSettings(region: "愛知県"), calendar: calendar, transport: mock.transport)
        let answer = try await client.ask("今日の天気は？", continuing: nil, now: now)
        XCTAssertEqual(answer.spokenText, "晴れです。")

        let req = mock.requests[0]
        XCTAssertEqual(req.url, ClaudeRequest.endpoint)
        XCTAssertEqual(req.value(forHTTPHeaderField: "x-api-key"), "test-key")
        XCTAssertEqual(req.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertEqual(req.value(forHTTPHeaderField: "anthropic-beta"), "server-side-fallback-2026-07-01")

        let body = try mock.body(0)
        XCTAssertEqual(body["model"], "claude-opus-5-5")
        XCTAssertEqual(body["fallbacks"], "default")
        XCTAssertEqual(body["output_config"]?["effort"], "low")
        XCTAssertEqual(body["tools"]?.arrayValue?.first?["type"], "web_search_20260209")
        XCTAssertTrue(body["system"]?.stringValue?.contains("愛知県") ?? false)
        XCTAssertEqual(body["messages"]?.arrayValue?.first?["content"], "（現在: 2026年11月27日(金) 14時05分）今日の天気は？")
    }

    func testRequestShapeForHaikuWithoutSearch() async throws {
        let mock = MockTransport([(textResponse("はい。"), 200)])
        let settings = ClaudeSettings(model: .haiku, webSearchEnabled: false)
        _ = try await ClaudeClient(apiKey: "k", settings: settings, calendar: calendar, transport: mock.transport)
            .ask("こんにちは", continuing: nil, now: now)
        let body = try mock.body(0)
        XCTAssertEqual(body["model"], "claude-haiku-5-5")
        XCTAssertNil(body["fallbacks"])
        XCTAssertNil(body["tools"])
        XCTAssertNil(mock.requests[0].value(forHTTPHeaderField: "anthropic-beta"))
    }

    func testFollowUpReplaysHistoryUnchanged() async throws {
        let thinking = #"{"type":"thinking","thinking":"","signature":"sig123"},"#
        let mock = MockTransport([(textResponse("道の駅があります。", extraBlocks: thinking), 200), (textResponse("10時からです。"), 200)])
        let client = ClaudeClient(apiKey: "k", settings: ClaudeSettings(), calendar: calendar, transport: mock.transport)

        let first = try await client.ask("近くに休憩所ある？", continuing: nil, now: now)
        let second = try await client.ask("何時から？", continuing: first.conversation, now: now.addingTimeInterval(120))
        XCTAssertEqual(second.spokenText, "10時からです。")
        XCTAssertEqual(second.conversation?.turnCount, 2)

        let messages = try XCTUnwrap(mock.body(1)["messages"]?.arrayValue)
        XCTAssertEqual(messages.map { $0["role"]?.stringValue }, ["user", "assistant", "user"])
        let replayed = try XCTUnwrap(messages[1]["content"]?.arrayValue)
        XCTAssertEqual(replayed[0], ["type": "thinking", "thinking": "", "signature": "sig123"])
    }

    func testConversationExpiresOrResetsWhenSettingsChange() async throws {
        let mock = MockTransport([(textResponse("A"), 200), (textResponse("B"), 200), (textResponse("C"), 200)])
        let first = try await ClaudeClient(apiKey: "k", settings: ClaudeSettings(), calendar: calendar, transport: mock.transport)
            .ask("1", continuing: nil, now: now)

        _ = try await ClaudeClient(apiKey: "k", settings: ClaudeSettings(), calendar: calendar, transport: mock.transport)
            .ask("2", continuing: first.conversation, now: now.addingTimeInterval(11 * 60))
        XCTAssertEqual(try mock.body(1)["messages"]?.arrayValue?.count, 1)

        _ = try await ClaudeClient(apiKey: "k", settings: ClaudeSettings(webSearchEnabled: false), calendar: calendar, transport: mock.transport)
            .ask("3", continuing: first.conversation, now: now.addingTimeInterval(60))
        XCTAssertEqual(try mock.body(2)["messages"]?.arrayValue?.count, 1)
    }

    func testPauseTurnContinuesWithoutExtraUserMessage() async throws {
        let mock = MockTransport([(textResponse("調べています。", stop: "pause_turn"), 200), (textResponse("雨の予報です。"), 200)])
        let answer = try await ClaudeClient(apiKey: "k", settings: ClaudeSettings(), calendar: calendar, transport: mock.transport)
            .ask("明日の天気", continuing: nil, now: now)
        XCTAssertEqual(answer.spokenText, "調べています。雨の予報です。")
        let messages = try XCTUnwrap(mock.body(1)["messages"]?.arrayValue)
        XCTAssertEqual(messages.map { $0["role"]?.stringValue }, ["user", "assistant"])
    }

    func testRefusalDropsConversation() async throws {
        let mock = MockTransport([(#"{"content":[],"stop_reason":"refusal"}"#, 200)])
        let answer = try await ClaudeClient(apiKey: "k", settings: ClaudeSettings(), calendar: calendar, transport: mock.transport)
            .ask("?", continuing: nil, now: now)
        XCTAssertEqual(answer.spokenText, "すみません、その質問にはお答えできません。")
        XCTAssertNil(answer.conversation)
    }

    func testErrors() async {
        do {
            _ = try await ClaudeClient(apiKey: " ", settings: ClaudeSettings(), transport: MockTransport([]).transport).ask("?", continuing: nil)
            XCTFail("should throw")
        } catch {
            XCTAssertEqual(error as? ClaudeError, .missingAPIKey)
        }

        let mock = MockTransport([(#"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#, 401)])
        do {
            _ = try await ClaudeClient(apiKey: "bad", settings: ClaudeSettings(), transport: mock.transport).ask("?", continuing: nil)
            XCTFail("should throw")
        } catch let error as ClaudeError {
            XCTAssertEqual(error, .http(status: 401, message: "invalid x-api-key"))
            XCTAssertEqual(error.errorDescription, "APIキーが正しくないようです。設定画面で確認してください。")
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testSpeechTextCleaning() {
        XCTAssertEqual(
            SpeechText.clean("**おすすめ**は2つです。\n- 道の駅A\n- 道の駅B\n詳しくは https://example.com を見てください。"),
            "おすすめは2つです。 道の駅A 道の駅B 詳しくは を見てください。"
        )
    }

    func testJSONValueRoundTripKeepsTypes() throws {
        let json = #"{"a":1,"b":1.5,"c":true,"d":null,"e":["x"],"f":{"g":"h"}}"#
        let value = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
        XCTAssertEqual(value, ["a": 1, "b": .double(1.5), "c": true, "d": .null, "e": ["x"], "f": ["g": "h"]])
        let again = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
        XCTAssertEqual(again, value)
    }
}
