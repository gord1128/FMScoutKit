import Foundation

/// 질문을 구조로 바꾼 결과.
///
/// 칸이 이 다섯 개인 데는 측정된 이유가 있다. 온디바이스 3B로 실험할 때 칸을 늘릴수록
/// 정확도가 오르지 않고 **오류가 다른 칸으로 옮겨갔다** — "우리 선수 처분"과 "영입 후보"를
/// 나눠 뒀더니 "밀리크 팔아도 됨?"이 영입으로 샜다. 그런데 그 구분은 **보유 여부만 보면
/// 규칙 엔진이 공짜로 안다.** 그래서 모델에게는 모델이 실제로 구분할 수 있는 것만 묻는다.
/// 더 큰 모델을 쓰더라도 이 원칙은 유지한다 — 물어보지 않은 것은 틀릴 수 없다.
public struct QuestionIntent: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        /// 이름이 나온 선수에 대한 질문 — 평가·처분·재계약·비교·영입 무엇이든
        case aboutPlayers
        /// 이름 없이 스쿼드 전체나 포지션의 상태·보강을 묻는 질문
        case squadOrPosition
        /// 등록 규정·인원·비EU 쿼터
        case registration
        /// 이 앱이 못 읽는 데이터. **목록은 시간이 지나면서 줄어든다** —
        /// 경기 평점·출전 기록·이적 예산은 한때 여기였지만 지금은 앱이 읽는다.
        /// 남은 것은 스카우트 진행률, 경기 중 이벤트(패스맵), 다른 구단의 계획 같은 것이다.
        case unsupported
        /// 축구와 무관한 질문
        case other
    }

    public let kind: Kind
    /// 질문에 나온 표기 그대로. 실제 선수로 푸는 것은 ``Snapshot/find(name:limit:)``의 몫이다.
    public let players: [String]

    public init(kind: Kind, players: [String] = []) {
        self.kind = kind
        self.players = players
    }

    /// 모델 출력을 불변식으로 교정한다.
    ///
    /// 남은 오류가 거의 한 패턴이었다 — 이름 없는 포지션 질문이 `aboutPlayers`로 샌다.
    /// 그건 모델에게 물을 필요가 없는 사실이다: **뽑아낸 이름이 없으면 선수 질문이 아니다.**
    /// 이런 교정은 모델을 더 좋게 만드는 것보다 싸고, 확실하고, 회귀하지 않는다.
    public var corrected: QuestionIntent {
        let named = players.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if kind == .aboutPlayers && !named {
            return QuestionIntent(kind: .squadOrPosition, players: [])
        }
        return self
    }
}

/// 질문을 이해하고, 필요하면 서술까지 해 주는 것.
///
/// 프로토콜로 둔 이유는 갈아끼우기 위해서다. 온디바이스 모델은 분류는 되지만 서술에서
/// 수치를 지어내고, 큰 모델은 둘 다 되지만 키와 네트워크가 필요하다.
/// **어느 쪽이 없어도 앱은 계속 동작해야 한다** — 조언은 얹는 층이지 앱의 토대가 아니다.
public protocol Advisor: Sendable {
    /// 이 조언자가 지금 쓸 수 있는 상태인가. 키가 없으면 false.
    var isAvailable: Bool { get }

    func classify(_ question: String) async throws -> QuestionIntent

    /// 계산이 끝난 상태를 사람이 읽을 문장으로 옮긴다.
    /// - Parameter context: 규칙 엔진이 만든 사실. 모델은 여기 없는 것을 말해서는 안 된다.
    func narrate(context: String, question: String) async throws -> String

    /// 해석과 답을 **한 번에** 받는다.
    ///
    /// 나눠 부르면 질문 하나에 요청 두 개가 나가고, 무료 한도에서는 그게 그대로 절반이다.
    /// 기본 구현은 나눠 부르므로, 한 번에 할 수 있는 조언자는 이걸 재정의한다.
    func ask(context: String, question: String) async throws -> Answer
}

public struct Answer: Sendable {
    public let intent: QuestionIntent
    /// `unsupported`·`other`일 때는 비어 있다 — 모델이 답하게 두면 없는 데이터를 지어낸다.
    public let text: String

    public init(intent: QuestionIntent, text: String) {
        self.intent = intent
        self.text = text
    }
}

public extension Advisor {
    func ask(context: String, question: String) async throws -> Answer {
        let intent = try await classify(question)
        guard intent.kind != .unsupported, intent.kind != .other else {
            return Answer(intent: intent, text: "")
        }
        return Answer(intent: intent,
                      text: try await narrate(context: context, question: question))
    }
}

public enum AdvisorError: LocalizedError {
    case noAPIKey(searched: [String])
    case http(status: Int, body: String)
    case unexpectedResponse(body: String)
    case blocked(reason: String)
    /// 모든 모델이 한도에 걸렸다. 무엇이 한도인지는 제공자마다 다르다 — ``AIProvider/quotaNote``.
    case quotaExhausted(provider: AIProvider, tried: [String])

    public var errorDescription: String? {
        switch self {
        case .noAPIKey(let searched):
            "API 키를 찾지 못함. 다음 중 한 곳에 두기:\n" + searched.map { "  · \($0)" }
                .joined(separator: "\n")
        // **응답 원문을 화면에 쏟지 않는다.** 400~600자짜리 JSON 이 그대로 나갔는데,
        // 사용자가 그걸로 할 수 있는 일이 없다. 앱의 문구 기준이 「행동으로 이어지지 않는
        // 원인은 적지 않는다」인 이유가 이것이다.
        case .http(let status, _):
            "요청 실패 (HTTP \(status)). 잠시 뒤 다시 누르기."
        case .unexpectedResponse:
            "응답을 알아보지 못함. 잠시 뒤 다시 누르기."
        case .blocked(let reason):
            "모델이 응답을 거부함: \(reason)"
        case .quotaExhausted(let provider, _):
            provider.quotaNote
        }
    }
}

/// 조언자가 없을 때 쓰는 자리. 앱이 조언 기능을 조용히 접고 계속 돌게 한다.
public struct UnavailableAdvisor: Advisor {
    public init() {}
    public var isAvailable: Bool { false }
    public func classify(_ question: String) async throws -> QuestionIntent {
        QuestionIntent(kind: .other)
    }
    public func narrate(context: String, question: String) async throws -> String { "" }
}
