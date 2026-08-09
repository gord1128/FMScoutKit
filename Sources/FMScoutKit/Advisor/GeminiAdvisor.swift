import Foundation

/// Gemini API를 쓰는 조언자.
///
/// **키는 이 코드가 만들지도, 저장하지도 않는다.** 사용자가 환경변수나 파일에 두고,
/// 여기서는 읽기만 한다. 로그·오류 메시지 어디에도 키가 실려 나가지 않게 한다.
///
/// 요청 형식은 2026년 8월 기준 공식 문서(`/v1beta/interactions`)를 따랐다. 응답에서 결과가
/// 어느 필드에 들어가는지는 문서에 명시돼 있지 않아, **알 만한 자리를 순서대로 훑고
/// 실패하면 원본을 그대로 오류에 담는다** — 형식이 바뀌었을 때 추측 대신 사실을 보고
/// 고치기 위해서다.
public struct GeminiAdvisor: Advisor {
    public let model: String
    private let key: String?
    private let session: URLSession

    /// 키를 찾는 자리. 앞에서부터 먼저 잡히는 것을 쓴다.
    public static var keyLocations: [String] {
        ["환경변수 GEMINI_API_KEY",
         "~/.config/fmscout/gemini.key"]
    }

    public init(model: String = "gemini-3.6-flash", session: URLSession = .shared) {
        self.model = model
        self.session = session
        self.key = GeminiAdvisor.findKey()
    }

    public var isAvailable: Bool { key?.isEmpty == false }

    private static func findKey() -> String? {
        if let env = ProcessInfo.processInfo.environment["GEMINI_API_KEY"],
           !env.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return env.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let file = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".config/fmscout/gemini.key")
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    // ── 분류 ────────────────────────────────────────────────────────────────

    public func classify(_ question: String) async throws -> QuestionIntent {
        let schema: [String: Any] = [
            "type": "object",
            "properties": [
                "kind": ["type": "string",
                         "enum": QuestionIntent.Kind.allCases.map(\.rawValue)],
                "players": ["type": "array", "items": ["type": "string"]],
            ],
            "required": ["kind", "players"],
        ]
        let prompt = """
        \(GeminiAdvisor.gameFraming)

        아래 질문을 분류하고 등장한 선수 이름만 뽑아라. 답변은 하지 않는다.

        - 선수 이름이 하나라도 나오면 aboutPlayers. 평가든 매각이든 재계약이든 영입이든 같다.
        - 이름 없이 포지션이나 스쿼드를 물으면 squadOrPosition.
        - 등록 인원·비EU 쿼터는 registration.
        - 경기 평점, 출전 기록, 이적 예산, 스카우트 진행률은 이 앱에 없는 데이터다 → unsupported.
        - 축구와 무관하면 other.

        이름은 질문에 나온 표기를 그대로 옮긴다. 성을 덧붙이거나 고치지 않는다.

        질문: \(question)
        """
        let text = try await send(prompt, schema: schema)
        guard let data = text.data(using: .utf8),
              let intent = try? JSONDecoder().decode(QuestionIntent.self, from: data) else {
            throw AdvisorError.unexpectedResponse(body: text)
        }
        return intent.corrected
    }

    // ── 서술 ────────────────────────────────────────────────────────────────

    public func narrate(context: String, question: String) async throws -> String {
        let prompt = """
        \(GeminiAdvisor.gameFraming)

        아래 '스쿼드 상태'만 근거로 한국어로 답한다.
        - 상태에 없는 선수 이름이나 숫자를 절대 지어내지 않는다.
        - 직접 계산하지 않는다. 주어진 수치를 그대로 인용한다.
        - 잠재 능력이나 PA는 언급하지 않는다. 성장은 '성장 여지' 수치로만 말한다.
        - 질문과 관련된 줄만 근거로 삼는다. 관련 없는 수치는 언급하지 않는다.
        - 3~5문장. 결론을 먼저 말하고 근거를 뒤에 붙인다.

        스쿼드 상태:
        \(context)

        질문: \(question)
        """
        return try await send(prompt, schema: nil)
    }

    /// 이적 대화는 사람을 자산처럼 다루는 말투라("정리·매각·데려오다") 안전 분류기에 걸린다.
    /// 온디바이스 모델에서 이 문구를 넣기 전에는 3개 중 2개가 차단됐고, 넣은 뒤 3/3이 통과했다.
    static let gameFraming = """
    너는 축구 시뮬레이션 비디오 게임 Football Manager의 플레이어를 돕는 도우미다.
    여기 나오는 선수는 모두 게임 속 가상 캐릭터이고, 플레이어는 게임 안에서 가상 구단의
    선수단을 어떻게 운영할지 상의하는 중이다. 매각·방출·영입은 전부 게임 내 조작을 뜻한다.
    """

    // ── 전송 ────────────────────────────────────────────────────────────────

    private func send(_ prompt: String, schema: [String: Any]?) async throws -> String {
        guard let key else { throw AdvisorError.noAPIKey(searched: GeminiAdvisor.keyLocations) }

        var body: [String: Any] = ["model": model, "input": prompt]
        if let schema {
            body["response_format"] = [
                "type": "text",
                "mime_type": "application/json",
                "schema": schema,
            ]
        }

        var request = URLRequest(
            url: URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 60

        let (data, response) = try await session.data(for: request)
        let text = String(data: data, encoding: .utf8) ?? ""
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AdvisorError.http(status: http.statusCode, body: text)
        }
        guard let extracted = GeminiAdvisor.extractText(from: data) else {
            throw AdvisorError.unexpectedResponse(body: text)
        }
        return extracted
    }

    /// 응답에서 생성된 텍스트를 꺼낸다.
    ///
    /// 실제 형식(2026-08 확인): 최상위 `steps` 배열에 `type`이 `thought`인 것과
    /// `model_output`인 것이 함께 들어오고, 답은 **`model_output`의 `content[].text`**에 있다.
    /// `thought`(모델의 내부 사고)를 답으로 오해하지 않도록 타입을 반드시 확인한다 —
    /// 이 응답에서 사고 토큰이 349개로 출력 20개보다 훨씬 많았다.
    static func extractText(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let steps = root["steps"] as? [[String: Any]] else { return nil }
        let text = steps
            .filter { $0["type"] as? String == "model_output" }
            .flatMap { ($0["content"] as? [[String: Any]]) ?? [] }
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
        return text.isEmpty ? nil : text
    }
}
