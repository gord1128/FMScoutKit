import Testing
import Foundation
@testable import FMScoutKit

/// 네트워크가 한 번 어긋났을 때.
///
/// 와이파이가 잠깐 끊기거나 서버가 5xx를 한 번 내는 것으로 AI 기능이 통째로 죽으면,
/// 사용자에게는 고장과 구별되지 않는다. 반대로 **무엇이든 다시 묻는 것도 옳지 않다** —
/// 60초를 기다린 타임아웃을 다시 물으면 도는 동그라미를 2분 보게 된다.
@Suite("조언자 재시도", .serialized)
struct AdvisorRetryTests {

    /// 진짜 요청을 내보내지 않는다. 짜 둔 답을 앞에서부터 하나씩 돌려준다.
    final class Stub: URLProtocol, @unchecked Sendable {
        nonisolated(unsafe) static var script: [Result<(Int, String), any Error>] = []
        nonisolated(unsafe) static var attempts = 0

        static let ok = #"{"steps":[{"type":"model_output","content":[{"type":"text","text":"됐다"}]}]}"#

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
        override func stopLoading() {}

        override func startLoading() {
            Stub.attempts += 1
            let next = Stub.script.isEmpty
                ? Result<(Int, String), any Error>.success((200, Stub.ok))
                : Stub.script.removeFirst()
            switch next {
            case .failure(let e):
                client?.urlProtocol(self, didFailWithError: e)
            case .success(let (status, body)):
                guard let url = request.url,
                      let res = HTTPURLResponse(url: url, statusCode: status,
                                                httpVersion: nil, headerFields: nil) else {
                    client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                    return
                }
                client?.urlProtocol(self, didReceive: res, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
        }
    }

    /// 키는 **환경변수로 심는다.** 파일을 건드리면 시험이 보스의 진짜 키를 밟는다
    /// (`APIKeyTests` 가 같은 이유로 임시 폴더를 명시적으로 넘긴다).
    private func advisor(provider: AIProvider = .gemini, models: [String] = ["m1"],
                         _ script: [Result<(Int, String), any Error>]) -> RemoteAdvisor {
        setenv(provider.key.environmentVariable, "테스트-전용-키", 1)
        Stub.script = script
        Stub.attempts = 0
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Stub.self]
        return RemoteAdvisor(provider: provider, models: models,
                             session: URLSession(configuration: config))
    }

    private func http(_ status: Int) -> Result<(Int, String), any Error> {
        .success((status, #"{"error":"…"}"#))
    }

    @Test("끊긴 연결은 다시 물어본다")
    func aDroppedConnectionIsRetried() async throws {
        let a = advisor([.failure(URLError(.networkConnectionLost))])
        #expect(try await a.check() == .ok)
        #expect(Stub.attempts == 2)
    }

    @Test("서버가 잠시 5xx를 내면 다시 물어본다")
    func serverErrorsAreRetried() async throws {
        let a = advisor([http(503), http(500)])
        #expect(try await a.check() == .ok)
        #expect(Stub.attempts == 3)
    }

    /// **타임아웃은 뺀다.** 60초를 기다린 끝에 나오는 실패라, 다시 물으면 사용자가 더 오래
    /// 기다릴 뿐이다. 여기서 지키는 것은 "다시 묻는다"가 아니라 "고르게 다시 묻는다"이다.
    @Test("타임아웃은 다시 묻지 않는다")
    func timeoutsAreNotRetried() async {
        let a = advisor([.failure(URLError(.timedOut))])
        await #expect(throws: (any Error).self) { try await a.check() }
        #expect(Stub.attempts == 1)
    }

    /// 키가 거부된 것(4xx)은 다시 물어도 같은 답이다.
    @Test("키가 거부되면 다시 묻지 않는다")
    func rejectedKeysAreNotRetried() async {
        let a = advisor([http(403)])
        await #expect(throws: (any Error).self) { try await a.check() }
        #expect(Stub.attempts == 1)
    }

    /// 429는 재시도가 아니라 **사다리**다 — 한도는 모델마다 따로 있다.
    @Test("429는 다시 묻지 않고 다음 모델로 넘어간다")
    func quotaWalksTheLadderWithoutRetrying() async {
        let a = advisor(models: ["m1", "m2", "m3"], [http(429), http(429), http(429)])
        await #expect(throws: AdvisorError.self) {
            try await a.narrate(context: "없음", question: "누구?")
        }
        #expect(Stub.attempts == 3)   // 모델당 한 번씩. 재시도가 끼면 아홉이 된다.
    }

    /// Grok의 답은 `output` 안의 `message`에 있고, 사고(`reasoning`)가 앞에 함께 온다.
    /// 스키마를 실은 요청이 끝까지 풀려 나오는지 — 분류와 답이 한 번에.
    @Test("Grok 응답에서 사고를 건너뛰고 답을 꺼낸다")
    func grokAnswerSkipsReasoning() async throws {
        let answer = #"{"kind":"aboutPlayers","players":["밀리크"],"answer":"팔아도 됨."}"#
        let body = """
        {"output":[
          {"type":"reasoning","summary":[{"type":"summary_text","text":"생각 중"}]},
          {"type":"message","role":"assistant",
           "content":[{"type":"output_text","text":\(String(reflecting: answer))}]}
        ],"status":"completed"}
        """
        let a = advisor(provider: .grok, [.success((200, body))])
        let result = try await a.ask(context: "없음", question: "밀리크 팔아도 됨?")
        #expect(result.intent == QuestionIntent(kind: .aboutPlayers, players: ["밀리크"]))
        #expect(result.text == "팔아도 됨.")
        #expect(Stub.attempts == 1)
    }

    /// Grok의 429는 하루 한도가 아니라 속도 제한이다. "내일 다시"라고 말하면 틀린 안내다.
    @Test("Grok이 한도에 걸리면 Grok의 말로 알린다")
    func grokQuotaSpeaksForGrok() async {
        let a = advisor(provider: .grok, models: ["m1", "m2"], [http(429), http(429)])
        do {
            _ = try await a.narrate(context: "없음", question: "누구?")
            Issue.record("한도에 걸렸는데 던지지 않음")
        } catch {
            #expect(error.localizedDescription == AIProvider.grok.quotaNote)
        }
        #expect(Stub.attempts == 2)
    }
}
