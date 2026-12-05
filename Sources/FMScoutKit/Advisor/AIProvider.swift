import Foundation

/// 조언자가 부를 모델의 주인.
///
/// 프롬프트·스키마·재시도는 제공자와 무관하다. 갈리는 것은 **요청을 싸는 모양과 답을
/// 꺼내는 자리, 키, 모델 목록**뿐이라 그것만 여기 둔다 — ``RemoteAdvisor`` 참고.
public enum AIProvider: String, Sendable, CaseIterable, Identifiable, Codable {
    case gemini
    case grok

    public var id: String { rawValue }

    /// 화면에 적는 이름.
    public var displayName: String {
        switch self {
        case .gemini: "Google Gemini"
        case .grok: "xAI Grok"
        }
    }

    /// 데이터가 실제로 가는 곳. "무엇이 어디로 나가는가"를 말할 때 쓴다.
    public var company: String {
        switch self {
        case .gemini: "Google"
        case .grok: "xAI"
        }
    }

    public var key: APIKey {
        switch self {
        case .gemini: .gemini
        case .grok: .xai
        }
    }

    /// 키를 받는 곳.
    public var keyConsoleURL: URL {
        switch self {
        case .gemini: URL(string: "https://aistudio.google.com/apikey")!
        case .grok: URL(string: "https://console.x.ai")!
        }
    }

    /// 시도 순서. 앞의 것이 429를 내면 다음으로 내려간다.
    ///
    /// **Gemini는 무료 한도가 모델마다 따로 있다** — 하나가 429여도 다음 것은 살아 있다
    /// (`gemini-3.6-flash`가 소진된 상태에서 lite 세 종이 전부 200을 냈다).
    /// 그래서 좋은 것부터 쓰고, 막히면 조용히 내려간다.
    /// **품질 우선, 한도는 폴백.** 좋은 모델이 하루 한도를 다 쓰면 그때 lite로 내려간다.
    /// lite는 요청 수는 넉넉하지만 수치를 옆줄에서 끌어오는 일이 있어(정리 2명을 3명으로
    /// 말한 적이 있다) 1순위로 두지 않는다.
    ///
    /// **Grok은 유료 크레딧이라 하루 한도가 아니라 분당 속도 제한이다.** 사다리는 그 제한에
    /// 걸렸을 때 한 칸 내려가는 용도뿐이다. `grok-4.7`이 문서가 권하는 기본이고,
    /// `grok-4.3`은 값이 절반 아래라 내려갈 자리로 둔다(2026-12 docs.grok.com 기준).
    public var defaultModels: [String] {
        switch self {
        case .gemini:
            ["gemini-3.6-flash", "gemini-3.5-flash-lite", "gemini-3.1-flash-lite",
             "gemini-flash-lite-latest"]
        case .grok:
            ["grok-4.7", "grok-4.3"]
        }
    }

    /// 모든 모델이 429를 냈을 때 사람에게 할 말.
    public var quotaNote: String {
        switch self {
        case .gemini: "오늘 무료 한도를 다 씀. 내일 다시 열림."
        case .grok: "요청 한도에 걸림. 잠시 뒤 다시 누르기."
        }
    }

    // ── 고른 제공자 ─────────────────────────────────────────────────────────

    /// `~/.config/fmscout/provider`
    ///
    /// 키와 같은 이유로 파일이다 — CLI와 앱이 **같은 제공자를 봐야 한다.** 앱에서 Grok으로
    /// 바꿨는데 `fmscout --ask`가 여전히 Gemini 키를 찾으면 고장과 구별되지 않는다.
    public static var selectionURL: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".config/fmscout/provider")
    }

    /// 지금 고른 제공자. 고른 적이 없거나 모르는 값이면 Gemini — 이 기능이 처음 생길 때의
    /// 동작 그대로다. 이미 Gemini 키를 넣어 둔 사람이 업데이트 뒤에 꺼진 AI를 보면 안 된다.
    public static func selected(at url: URL? = nil) -> AIProvider {
        APIKey.clean(try? String(contentsOf: url ?? selectionURL, encoding: .utf8))
            .flatMap(AIProvider.init(rawValue:)) ?? .gemini
    }

    public static func select(_ provider: AIProvider, at url: URL? = nil) throws {
        try APIKey.write(provider.rawValue, to: url ?? selectionURL)
    }
}
