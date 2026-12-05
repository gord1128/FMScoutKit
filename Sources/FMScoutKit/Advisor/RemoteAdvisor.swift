import Foundation
import OSLog

/// 원격 모델을 쓰는 조언자. 제공자는 ``AIProvider``로 고른다 — Gemini 또는 Grok.
///
/// 프롬프트·스키마·사다리·재시도는 제공자와 무관하게 하나다. 같은 질문에 같은 지시가
/// 나가야 두 제공자의 답을 견줄 수 있고, 규칙을 한쪽만 고치는 날이 오지 않는다.
/// 갈리는 것은 요청을 싸는 모양(``request(_:schema:model:key:provider:)``)과 답을 꺼내는
/// 자리(``extractText(from:provider:)``)뿐이다.
///
/// 키는 ``APIKey``가 맡는다. 이 타입은 **읽어서 헤더에 실을 뿐** 들고 있지 않으며,
/// 로그·오류 메시지 어디에도 키가 실려 나가지 않게 한다.
///
/// 응답에서 결과가 어느 필드에 들어가는지는 문서에 늘 명시돼 있지 않아, **알 만한 자리를
/// 훑고 실패하면 원본을 그대로 오류에 담는다** — 형식이 바뀌었을 때 추측 대신 사실을 보고
/// 고치기 위해서다.
public struct RemoteAdvisor: Advisor {
    public let provider: AIProvider
    public let models: [String]
    public var model: String { models[0] }
    private let session: URLSession

    /// 키를 찾는 자리. 앞에서부터 먼저 잡히는 것을 쓴다.
    public var keyLocations: [String] { provider.key.locations }

    public init(provider: AIProvider = .selected(), models: [String] = [],
                session: URLSession = .shared) {
        self.provider = provider
        self.models = models.isEmpty ? provider.defaultModels : models
        self.session = session
    }

    /// **만들 때가 아니라 보낼 때 읽는다.** 붙잡아 두면 설정에서 키를 바꿔도 앱을 껐다
    /// 켜기 전까지 옛 키로 나간다. 40바이트짜리 파일이라 매번 읽어도 값이 없다.
    private var key: String? { provider.key.find() }

    public var isAvailable: Bool { key != nil }

    // ── 키 확인 ─────────────────────────────────────────────────────────────

    public enum Check: Sendable, Equatable {
        case ok
        /// 키는 살아 있는데 오늘 몫을 다 썼다.
        case quotaExhausted
    }

    /// 키가 실제로 먹는지 한 번 물어본다.
    ///
    /// 형식만 그럴듯하고 죽은 키를 저장해 두면 리포트를 뽑는 순간에야 알게 된다.
    /// 그래서 넣는 자리에서 확인할 수 있게 한다.
    ///
    /// 429는 **통과로 본다** — 키가 거부된 것이 아니라 오늘 한도를 다 쓴 것이고,
    /// 둘을 같이 묶으면 고칠 수 없는 것을 고치라고 말하게 된다. 200이 온 뒤의 형식
    /// 문제도 통과다 — 여기서 묻는 것은 키가 받아들여지는가지 응답이 예쁜가가 아니다.
    /// 사다리를 타지 않고 **첫 모델만** 부른다. 확인 한 번에 요청 넷을 쓰지 않는다.
    public func check() async throws -> Check {
        guard isAvailable else {
            throw AdvisorError.noAPIKey(searched: keyLocations)
        }
        do {
            _ = try await sendRetrying("'ok'이라고만 답하라.", schema: nil, model: models[0])
            return .ok
        } catch AdvisorError.http(let status, _) where status == 429 {
            return .quotaExhausted
        } catch AdvisorError.unexpectedResponse {
            return .ok
        }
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
        \(RemoteAdvisor.gameFraming)

        아래 질문을 분류하고 등장한 선수 이름만 뽑아라. 답변은 하지 않는다.

        - 선수 이름이 하나라도 나오면 aboutPlayers. 평가든 매각이든 재계약이든 영입이든 같다.
        - 이름 없이 포지션이나 스쿼드를 물으면 squadOrPosition.
        - 등록 인원·비EU 쿼터는 registration.
        - 경기 평점·골·도움·기대 득점·압박·스프린트 같은 **시즌 기록은 이 앱이 읽는다.**
          컨텍스트에 실려 있으면 그것으로 답하고, 안 실려 있으면 자리·지표를 좁혀 다시
          물어보라고 말한다. unsupported 가 아니다.
        - 구단 재정(이적 예산·주급 예산·잔고)도 이 앱이 읽는다 → unsupported 가 아니다.
        - 스카우트 진행률, 패스맵 같은 경기 중 이벤트, 다른 구단의 속마음은 없다 → unsupported.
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
        \(RemoteAdvisor.gameFraming)

        아래 '스쿼드 상태'만 근거로 한국어로 답한다.
        - 상태에 없는 선수 이름이나 숫자를 절대 지어내지 않는다.
        - 직접 계산하지 않는다. 주어진 수치를 그대로 인용한다.
        - 잠재 능력이나 PA는 언급하지 않는다. 성장은 '성장 여지' 수치로만 말한다.
        - 질문과 관련된 줄만 근거로 삼는다. 관련 없는 수치는 언급하지 않는다.
        - 나이 든 선수를 추천할 때는 '쓸 수 있는 기간'을 반드시 함께 말한다.
          적합도가 가장 높은 선수가 늘 최선은 아니다 — 한 시즌짜리인지 오래 쓸 사람인지가 갈린다.
        - 값을 말할 때는 주어진 금액과 '이적 예산의 몇 %'를 그대로 쓴다. 환율을 계산하지 않는다.
        - '승계 안 됨'이나 '등록 불가'가 붙은 후보는 그 사실을 빠뜨리지 않는다.
        - '덜 알려진 후보'가 실려 있으면 **적어도 한 명은 함께 말한다.** 이미 아는 이름만
          되풀이하면 스카우팅이 아니다. 다만 이름값이 낮다는 것 자체를 근거로 삼지는 않는다 —
          적합도·나이·이적 가치로 말한다.
        - 이적 가치가 이적 예산을 크게 넘는 후보만 늘어놓지 않는다. 살 수 있는 선택지를 함께 낸다.
        - '로테이션'이 붙은 후보는 주전을 바꾸는 영입이 아니다. 업그레이드라고 말하지 않는다.
          그 자리가 약점이 아니라는 것을 먼저 말하고, 뒤를 받칠 선수로 소개한다.
        - '아래 팀(리저브·유스)' 줄이 있으면 판정('지금 1군 수준' 같은 말)을 그대로 옮긴다.
          1군 수준이 아닌 유망주를 지금 쓸 수 있는 대안처럼 말하지 않는다.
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

    // ── 해석 + 답을 한 번에 ─────────────────────────────────────────────────

    /// 질문 하나에 요청 하나. 나눠 부르면 무료 한도가 그대로 절반이 된다.
    ///
    /// `unsupported`·`other`면 **모델에게 답을 쓰게 하지 않는다** — 없는 데이터를 물었을 때
    /// 답을 쓰라고 하면 지어낸다. 그 경우 문구는 앱이 정한다.
    public func ask(context: String, question: String) async throws -> Answer {
        let schema: [String: Any] = [
            "type": "object",
            "properties": [
                "kind": ["type": "string",
                         "enum": QuestionIntent.Kind.allCases.map(\.rawValue)],
                "players": ["type": "array", "items": ["type": "string"]],
                "answer": ["type": "string"],
            ],
            "required": ["kind", "players", "answer"],
        ]
        let prompt = """
        \(RemoteAdvisor.gameFraming)

        아래 '스쿼드 상태'를 근거로 질문에 답한다. 동시에 질문의 종류와 등장한 선수 이름을 뽑는다.

        kind 판단:
        - 선수 이름이 하나라도 나오면 aboutPlayers. 평가든 매각이든 재계약이든 영입이든 같다.
        - 이름 없이 포지션이나 스쿼드를 물으면 squadOrPosition.
        - 등록 인원·비EU 쿼터는 registration.
        - unsupported는 **스카우트 진행률·경기 중 이벤트(패스맵)·다른 구단의 계획**처럼
          이 앱이 정말로 못 읽는 것을 물었을 때만이다. 시즌 기록과 재정은 읽는다.
        - 축구와 무관하면 other.

        **중요**: 스쿼드 상태에 답이 없다는 이유로 unsupported를 쓰지 마라.
        그건 데이터 종류의 문제가 아니라 그 순간 해당 후보가 없다는 뜻일 뿐이다.
        그런 경우에도 질문 내용대로 분류하고, answer에서 "해당하는 후보가 없다"고 말한다.

        players: 질문에 나온 표기를 그대로 옮긴다. 성을 덧붙이거나 고치지 않는다.

        answer 규칙:
        - kind가 unsupported나 other면 answer를 빈 문자열로 둔다.
        - 그 외에는 한국어 3~5문장. 결론을 먼저, 근거를 뒤에.
        - **상태에 없는 선수 이름이나 숫자를 절대 지어내지 않는다.** 직접 계산하지 않는다.
        - 물어본 것이 상태에 없으면 없다고 말한다. 비슷한 것으로 대신하지 않는다.
        - 잠재 능력이나 PA는 언급하지 않는다. 성장은 '성장 여지' 수치로만 말한다.
        - '덜 알려진 후보'가 실려 있으면 **적어도 한 명은 함께 말한다.** 이미 아는 이름만
          되풀이하면 스카우팅이 아니다. 다만 이름값이 낮다는 것 자체를 근거로 삼지는 않는다 —
          적합도·나이·이적 가치로 말한다.
        - 이적 가치가 이적 예산을 크게 넘는 후보만 늘어놓지 않는다. 살 수 있는 선택지를 함께 낸다.

        스쿼드 상태:
        \(context)

        질문: \(question)
        """
        let text = try await send(prompt, schema: schema)
        struct Wire: Decodable { let kind: QuestionIntent.Kind; let players: [String]; let answer: String }
        guard let data = text.data(using: .utf8),
              let wire = try? JSONDecoder().decode(Wire.self, from: data) else {
            throw AdvisorError.unexpectedResponse(body: text)
        }
        let intent = QuestionIntent(kind: wire.kind, players: wire.players).corrected
        return Answer(intent: intent, text: wire.answer)
    }

    // ── 전송 ────────────────────────────────────────────────────────────────

    /// 모델을 순서대로 시도한다. 429(한도 소진)만 다음으로 넘어가고, 다른 오류는 즉시 던진다 —
    /// 형식 오류를 한도 문제로 착각해 사다리를 다 태우면 진짜 원인이 가려진다.
    private func send(_ prompt: String, schema: [String: Any]?) async throws -> String {
        guard key != nil else { throw AdvisorError.noAPIKey(searched: keyLocations) }
        for candidate in models {
            do {
                return try await sendRetrying(prompt, schema: schema, model: candidate)
            } catch AdvisorError.http(let status, _) where status == 429 {
                continue
            }
        }
        // 전부 429였으니 한도가 맞다. 다른 이유였다면 위에서 이미 던졌다.
        throw AdvisorError.quotaExhausted(provider: provider, tried: models)
    }

    /// 한 모델에 묻되, **잠깐 어긋난 것은 다시 물어본다.**
    ///
    /// 와이파이가 한 번 끊기거나 서버가 잠시 5xx를 내는 것은 다시 물으면 되는 일이다.
    /// 그런데 그 한 번이 요청 전체를 죽였고, 사용자에게는 AI 기능이 고장 난 것과
    /// 구별되지 않았다. 못 나간 요청은 한도를 쓰지 않으므로 다시 묻는 값도 싸다.
    ///
    /// 두 번까지, 0.5초 → 1.5초. 기다리는 동안 취소되면 밖으로 나간다.
    private func sendRetrying(_ prompt: String, schema: [String: Any]?,
                              model: String) async throws -> String {
        for wait in [Duration.milliseconds(500), .milliseconds(1500)] {
            do {
                return try await send(prompt, schema: schema, model: model)
            } catch let e where RemoteAdvisor.isTransient(e) {
                Log.advisor.notice("""
                    잠깐 어긋남 — 다시 물어봄 (\(String(describing: type(of: e)), privacy: .public))
                    """)
                try await Task.sleep(for: wait)
            }
        }
        return try await send(prompt, schema: schema, model: model)
    }

    /// 다시 물어서 답이 달라질 수 있는 실패인가.
    ///
    /// **타임아웃은 뺀다.** 60초를 기다린 끝에 나오는 실패라, 다시 물으면 사용자가 도는
    /// 동그라미를 2분 본다. 여기 남긴 것들은 전부 1초 안에 실패하는 것이라 다시 묻는 값이
    /// 거의 0이다. 키가 틀렸다거나(4xx) 형식이 어긋난 것은 다시 물어도 같은 답이므로 뺀다.
    /// **연결이 아예 없는 것도 뺀다** — 2초 기다렸다 같은 말을 하느니 바로 말하는 편이 낫다.
    static func isTransient(_ error: Error) -> Bool {
        if case AdvisorError.http(let status, _) = error { return (500..<600).contains(status) }
        guard let url = error as? URLError else { return false }
        switch url.code {
        case .networkConnectionLost, .cannotConnectToHost, .cannotFindHost,
             .dnsLookupFailed, .badServerResponse:
            return true
        default:
            return false
        }
    }

    private func send(_ prompt: String, schema: [String: Any]?,
                      model: String) async throws -> String {
        guard let key else { throw AdvisorError.noAPIKey(searched: keyLocations) }
        let request = try RemoteAdvisor.request(prompt, schema: schema, model: model,
                                                key: key, provider: provider)

        // **여기서 남기는 것에 본문이 섞이면 안 된다.** 프롬프트에는 스쿼드가 통째로 들어
        // 있고 헤더에는 키가 있다. 남기는 것은 모델 이름·상태 코드·걸린 시간뿐이다 —
        // 로그를 첨부하는 순간 함께 나갈 것을 여기서 만들지 않는다.
        let began = ContinuousClock.now
        let (data, response) = try await session.data(for: request)
        let took = Int((ContinuousClock.now - began).components.seconds)
        let text = String(data: data, encoding: .utf8) ?? ""
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            Log.advisor.error("""
                요청 실패 — 모델 \(model, privacy: .public) · HTTP \
                \(http.statusCode, privacy: .public) · \(took, privacy: .public)초
                """)
            throw AdvisorError.http(status: http.statusCode, body: text)
        }
        Log.advisor.info("""
            요청 됨 — 모델 \(model, privacy: .public) · \(took, privacy: .public)초 · \
            \(data.count, privacy: .public)바이트
            """)
        guard let extracted = RemoteAdvisor.extractText(from: data, provider: provider) else {
            throw AdvisorError.unexpectedResponse(body: text)
        }
        return extracted
    }

    // ── 제공자마다 갈리는 것 ─────────────────────────────────────────────────

    /// 요청을 싼다. 키는 헤더에만 실린다.
    static func request(_ prompt: String, schema: [String: Any]?, model: String,
                        key: String, provider: AIProvider) throws -> URLRequest {
        var body: [String: Any] = ["model": model, "input": prompt]
        var request: URLRequest
        switch provider {
        case .gemini:
            // 2026년 8월 기준 공식 문서의 `/v1beta/interactions`.
            if let schema {
                body["response_format"] = [
                    "type": "text",
                    "mime_type": "application/json",
                    "schema": schema,
                ]
            }
            request = URLRequest(
                url: URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions")!)
            request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        case .grok:
            // 2026년 12월 기준 공식 문서의 Responses API. 스키마는 `text.format`에 싣는다 —
            // 문서가 지원하는 키워드 안에서만 쓰면 **응답이 스키마를 지키는 것이 보장된다.**
            // 여기서 쓰는 것은 `type`·`enum`·`properties`·`required`·`items`뿐이다.
            //
            // **저장하지 않는다.** 기본값은 30일 보관인데, 실리는 것이 스쿼드 요약이고
            // 이 앱은 이전 응답을 이어 부르지 않으므로 남겨 둘 이유가 없다.
            body["store"] = false
            if let schema {
                body["text"] = ["format": [
                    "type": "json_schema",
                    "name": "fmscout_answer",
                    "schema": schema,
                ]]
            }
            request = URLRequest(url: URL(string: "https://api.x.ai/v1/responses")!)
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 60
        return request
    }

    /// 응답에서 생성된 텍스트를 꺼낸다. **모델의 사고는 답이 아니다** — 두 제공자 모두
    /// 사고와 답을 같은 배열에 섞어 내므로 타입을 반드시 확인한다.
    ///
    /// - Gemini (2026-08 확인): 최상위 `steps` 배열에 `type`이 `thought`인 것과
    ///   `model_output`인 것이 함께 들어오고, 답은 **`model_output`의 `content[].text`**에 있다.
    ///   이 응답에서 사고 토큰이 349개로 출력 20개보다 훨씬 많았다.
    /// - Grok (2026-12 문서): 최상위 `output` 배열에 `reasoning`과 `message`가 함께 들어오고,
    ///   답은 **`message`의 `content[]` 중 `type`이 `output_text`인 것의 `text`**에 있다.
    static func extractText(from data: Data, provider: AIProvider) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let (list, itemType, partType) = switch provider {
        case .gemini: ("steps", "model_output", "text")
        case .grok: ("output", "message", "output_text")
        }
        guard let items = root[list] as? [[String: Any]] else { return nil }
        let text = items
            .filter { $0["type"] as? String == itemType }
            .flatMap { ($0["content"] as? [[String: Any]]) ?? [] }
            .filter { $0["type"] as? String == partType }
            .compactMap { $0["text"] as? String }
            .joined()
        return text.isEmpty ? nil : text
    }
}
