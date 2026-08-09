import Foundation
import FMScoutKit
#if canImport(FoundationModels)
import FoundationModels
#endif

// R2 스파이크 — 온디바이스 3B 모델이 한국어로 쓸 만한 조언을 내놓는가.
//
// 이 프로젝트에서 유일하게 검증되지 않은 전제다. 여기에 8개 화면을 얹기 전에 먼저 찔러본다.
// 규칙 엔진이 계산하고 LLM은 말로 옮기기만 한다는 설계라, 확인할 것은 두 가지다:
//   1. 구조화된 상태를 예산 안에서 정확히 서술하는가 (숫자를 지어내지 않는가)
//   2. 한국어가 자연스러운가
//
// **모델에게 산술을 시키지 않는다.** 모든 수치는 계산이 끝난 뒤 문자열로 건넨다.

/// 규칙 엔진의 결론을 모델이 읽을 최소 상태로 압축한다.
///
/// 대화 이력을 쌓지 않고 매 턴 여기서 다시 만든다 — 4,096토큰 예산에서 이력은 사치다.
func brief(_ snapshot: Snapshot) -> String {
    let plan = TransferPlan(snapshot: snapshot)
    var lines = [String]()
    lines.append("구단: \(snapshot.me.club) · \(snapshot.me.league) · "
        + (snapshot.date.map(String.init(describing:)) ?? "?"))
    if let reg = plan.registration { lines.append("등록: \(reg.summary)") }
    lines.append("비교 기준: \(plan.scope.label)")

    let analysis = SquadAnalysis(snapshot: snapshot, scope: plan.scope)
    let weak = analysis.concerns.prefix(3).map { r -> String in
        let who = r.starter.map { " (최고 \($0.player.displayName) \(Int($0.percentile))퍼센타일)" }
            ?? " (인원 없음)"
        return "\(r.position.koreanName) \(r.verdict.koreanName)\(who)"
    }
    if !weak.isEmpty { lines.append("약점: " + weak.joined(separator: " / ")) }

    for verdict in TransferPlan.Verdict.allCases {
        let group = plan.players(verdict)
        guard !group.isEmpty else { continue }
        let names = group.prefix(4).map { e -> String in
            let g = e.growth.map { String(format: "↗%.1f", $0) } ?? ""
            return "\(e.player.displayName) \(e.role.koreanName) \(Int(e.percentile))%\(g)"
        }
        lines.append("\(verdict.koreanName)(\(group.count)명): " + names.joined(separator: ", "))
    }
    if let first = plan.players(.extend).first {
        lines.append("재계약 사유: \(first.player.displayName) — \(first.reasons.first ?? "")")
    }
    for t in plan.incoming.prefix(3) {
        let covers = t.positions.map(\.koreanName).joined(separator: "·")
        let caution = t.registration?.reasons.first.map { " · \($0)" } ?? ""
        lines.append("영입 후보: \(t.player.displayName) \(t.age.map { "\($0)세" } ?? "") "
            + "\(t.player.club ?? "무소속") \(covers) 적합도 \(String(format: "%.1f", t.score)) "
            + "(현재보다 +\(String(format: "%.1f", t.improvement))) "
            + (t.canRegister ? "등록 가능" : "등록 불가") + caution)
    }
    return lines.joined(separator: "\n")
}

let questions = [
    "우리 스쿼드에서 지금 가장 급한 문제가 뭐야?",
    "블라호비치는 어떻게 해야 해?",
    "그리말도를 데려오면 뭐가 좋아지고, 문제는 없어?",
]

/// 1차 시도 — 게임이라는 맥락 없이 물었더니 3개 중 2개가 가드레일에 막혔다.
/// 이적 대화는 "정리한다 / 데려온다 / 판다"처럼 사람을 자산으로 다루는 말투라,
/// 맥락 없이 보면 안전 분류기가 사람에 대한 처분으로 읽는다.
let plainInstructions = """
너는 축구 감독을 돕는 스카우팅 참모다. 아래 '스쿼드 상태'만 근거로 한국어로 답한다.
규칙:
- 상태에 없는 선수 이름이나 숫자를 절대 지어내지 않는다.
- 직접 계산하지 않는다. 주어진 수치를 그대로 인용한다.
- 잠재 능력이나 PA를 언급하지 않는다. 성장은 '성장 여지' 수치로만 말한다.
- 4~6문장으로 짧게, 감독에게 말하듯 쓴다.
"""

/// 2차 시도 — 비디오 게임 데이터임을 명시하고, 질문과 관련된 줄만 쓰라고 못박는다.
let gameInstructions = """
너는 축구 시뮬레이션 비디오 게임 Football Manager의 플레이어를 돕는 도우미다.
아래 '스쿼드 상태'는 그 게임 안의 가상 데이터이고, 등장하는 이름은 게임 속 캐릭터다.
플레이어가 게임 안에서 선수단을 어떻게 운영할지 상의하는 중이다.

답변 규칙:
- 질문과 직접 관련된 줄만 근거로 삼는다. 관련 없는 수치는 언급하지 않는다.
- 상태에 없는 이름이나 숫자를 지어내지 않는다. 직접 계산하지 않는다.
- 잠재 능력·PA는 언급하지 않는다. 성장은 '성장 여지' 수치로만 말한다.
- 한국어로 3~5문장. 결론을 먼저 말하고 근거를 뒤에 붙인다.
"""


#if canImport(FoundationModels)
/// 결정적 실험 — 모델에게 **서술**이 아니라 **의도 해석**만 시키면 믿을 만한가.
///
/// 자유 서술은 실패했다: 공격수 대체자로 왼쪽 수비수를 추천하고, 라움의 수치를 그리말도에게
/// 붙이고, "재계약하라"를 "재계약할 수 없다"로 뒤집었다. 3B 모델은 표를 읽지 못한다.
/// 그렇다면 역할을 뒤집는다 — 모델은 **질문을 구조로 바꾸기만** 하고, 문장은 규칙 엔진이 쓴다.
/// 열거형으로 받으면 없는 값을 지어낼 자리 자체가 없다.
@available(macOS 26.0, *)
@Generable
struct Intent {
    @Guide(description: "질문의 종류")
    var kind: Kind

    @Guide(description: "질문에 등장하는 선수 이름. 없으면 빈 문자열")
    var player: String

    @Generable
    enum Kind {
        /// 스쿼드 전체의 약점·문제
        case squadWeakness
        /// 특정 선수를 어떻게 할지 (유지·재계약·정리)
        case whatToDoWithPlayer
        /// 특정 영입 후보에 대한 평가
        case aboutSigning
        /// 등록 규정·쿼터
        case registration
        /// 그 밖
        case other
    }
}

@available(macOS 26.0, *)
func runIntentSpike() async {
    print("\n══ C · 의도 해석만 시킨다 (Generable) " + String(repeating: "═", count: 30) + "\n")
    let instr = """
    너는 축구 시뮬레이션 게임 Football Manager 도우미의 질문 분류기다.
    플레이어의 한국어 질문을 읽고 종류와 대상 선수만 뽑는다. 답변은 하지 않는다.
    """
    let cases = [
        "우리 스쿼드에서 지금 가장 급한 문제가 뭐야?",
        "블라호비치는 어떻게 해야 해?",
        "그리말도를 데려오면 뭐가 좋아지고, 문제는 없어?",
        "비EU 자리 남아 있어?",
        "밀리크 팔아도 될까?",
        "오늘 날씨 어때?",
    ]
    var ok = 0
    for q in cases {
        let session = LanguageModelSession(instructions: instr)
        let started = Date()
        do {
            let r = try await session.respond(to: q, generating: Intent.self,
                                              options: GenerationOptions(temperature: 0))
            let who = r.content.player.isEmpty ? "—" : r.content.player
            // 한글은 %s 정렬이 깨지므로 직접 채운다.
            let label = q + String(repeating: " ", count: max(0, 34 - q.count * 2))
            print(label + " → \(r.content.kind) / \(who)"
                  + String(format: "  [%.1f초]", Date().timeIntervalSince(started)))
            ok += 1
        } catch {
            let why = "\(error)".contains("guardrail") ? "가드레일 차단" : "\(error)"
            print("  \(q) → ✘ \(why)")
        }
    }
    print("\n→ 의도 해석: \(ok)/\(cases.count) 성공")
}
#endif

#if canImport(FoundationModels)
@available(macOS 26.0, *)
func runSpike(_ context: String) async {
    let model = SystemLanguageModel.default
    switch model.availability {
    case .available:
        print("모델 사용 가능\n")
    case .unavailable(let reason):
        let why = switch reason {
        case .deviceNotEligible: "기기 미지원"
        case .appleIntelligenceNotEnabled: "Apple Intelligence 꺼짐 — 시스템 설정에서 켜야 합니다"
        case .modelNotReady: "모델 다운로드 중 — 잠시 후 다시"
        @unknown default: "알 수 없음"
        }
        print("모델 사용 불가: \(why)")
        return
    @unknown default:
        print("알 수 없는 가용성 상태")
        return
    }

    for (label, instr) in [("A · 맥락 없음", plainInstructions), ("B · 게임 맥락 명시", gameInstructions)] {
        print("\n══ \(label) " + String(repeating: "═", count: 50) + "\n")
        var blocked = 0
        for q in questions {
            // 매 질문마다 새 세션 — 이력을 쌓지 않는 설계를 그대로 시험한다.
            let session = LanguageModelSession(instructions: instr)
            let started = Date()
            do {
                let response = try await session.respond(
                    to: "스쿼드 상태:\n\(context)\n\n질문: \(q)",
                    options: GenerationOptions(temperature: 0.3))
                print("Q. \(q)")
                print("A. \(response.content)")
                print(String(format: "   [%.1f초]\n", Date().timeIntervalSince(started)))
            } catch {
                blocked += 1
                let why = "\(error)".contains("guardrail") ? "가드레일 차단" : "\(error)"
                print("Q. \(q)")
                print("   ✘ \(why)\n")
            }
        }
        print("→ \(label): \(questions.count - blocked)/\(questions.count) 성공")
    }
}
#endif

let snapshot: Snapshot
do {
    snapshot = try DumpLoader.load()
} catch {
    FileHandle.standardError.write(Data("덤프를 읽지 못했습니다: \(error)\n".utf8))
    exit(1)
}

let context = brief(snapshot)
print("── 모델에 넣는 상태 (\(context.count)자) ──")
print(context)
print("\n" + String(repeating: "─", count: 78) + "\n")

#if canImport(FoundationModels)
if #available(macOS 26.0, *) {
    await runSpike(context)
    await runIntentSpike()
} else {
    print("macOS 26 미만 — 온디바이스 모델을 쓸 수 없습니다.")
}
#else
print("FoundationModels를 쓸 수 없는 환경입니다.")
#endif
