import Testing
import Foundation
@testable import FMScoutKit

/// 제공자마다 요청을 싸는 모양. 진짜로 보내지 않고 싼 것만 본다.
@Suite("조언자 요청 모양")
struct AdvisorRequestTests {

    private let schema: [String: Any] = [
        "type": "object",
        "properties": ["kind": ["type": "string"]],
        "required": ["kind"],
    ]

    private func body(_ request: URLRequest) throws -> [String: Any] {
        let data = try #require(request.httpBody)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// 스쿼드 요약이 실린다. 기본값(30일 보관)대로 두면 xAI 쪽에 그대로 남는다.
    @Test("Grok은 응답을 저장하지 않게 하고 스키마를 text.format에 싣는다")
    func grokRequest() throws {
        let r = try RemoteAdvisor.request("질문", schema: schema, model: "grok-4.7",
                                          key: "xai-TEST", provider: .grok)
        #expect(r.url?.absoluteString == "https://api.x.ai/v1/responses")
        #expect(r.value(forHTTPHeaderField: "Authorization") == "Bearer xai-TEST")
        #expect(r.value(forHTTPHeaderField: "x-goog-api-key") == nil)

        let b = try body(r)
        #expect(b["model"] as? String == "grok-4.7")
        #expect(b["input"] as? String == "질문")
        #expect(b["store"] as? Bool == false)
        let format = try #require((b["text"] as? [String: Any])?["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        #expect(format["name"] is String)
        #expect((format["schema"] as? [String: Any])?["required"] as? [String] == ["kind"])
    }

    /// 서술처럼 스키마가 없는 요청에 `text.format`을 싣지 않는다 — 자유 문장을 받는다.
    @Test("스키마가 없으면 Grok에 형식을 걸지 않는다")
    func grokPlainText() throws {
        let r = try RemoteAdvisor.request("질문", schema: nil, model: "grok-4.7",
                                          key: "k", provider: .grok)
        #expect(try body(r)["text"] == nil)
    }

    /// Gemini 쪽이 이번 변경으로 모양이 바뀌지 않았는지.
    @Test("Gemini 요청은 예전 모양 그대로다")
    func geminiRequest() throws {
        let r = try RemoteAdvisor.request("질문", schema: schema, model: "gemini-3.6-flash",
                                          key: "AQ.TEST", provider: .gemini)
        #expect(r.url?.host() == "generativelanguage.googleapis.com")
        #expect(r.value(forHTTPHeaderField: "x-goog-api-key") == "AQ.TEST")
        #expect(r.value(forHTTPHeaderField: "Authorization") == nil)
        let b = try body(r)
        #expect(b["store"] == nil)
        #expect((b["response_format"] as? [String: Any])?["mime_type"] as? String
                == "application/json")
    }

    /// 형식이 어긋나면 원본을 오류에 담아야 하므로, 꺼낼 것이 없을 때는 `nil`이다.
    @Test("다른 제공자의 응답 모양은 꺼내지 않는다")
    func extractionIsPerProvider() {
        let gemini = Data(#"{"steps":[{"type":"model_output","content":[{"type":"text","text":"g"}]}]}"#.utf8)
        let grok = Data(#"{"output":[{"type":"message","content":[{"type":"output_text","text":"x"}]}]}"#.utf8)
        #expect(RemoteAdvisor.extractText(from: gemini, provider: .gemini) == "g")
        #expect(RemoteAdvisor.extractText(from: grok, provider: .grok) == "x")
        #expect(RemoteAdvisor.extractText(from: gemini, provider: .grok) == nil)
        #expect(RemoteAdvisor.extractText(from: grok, provider: .gemini) == nil)
    }
}
