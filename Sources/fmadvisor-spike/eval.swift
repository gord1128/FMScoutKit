import Foundation
import FMScoutKit
#if canImport(FoundationModels)
import FoundationModels

/// 의도 해석을 제대로 재는 평가.
///
/// 1차 스파이크는 내가 답을 알고 쓴 깨끗한 질문 6개였고, 그중 둘은 사실 틀렸는데
/// "규칙 엔진이 교정 가능"이라며 넘겼다. 그건 측정이 아니라 변호다. 여기서는
/// **실제로 던질 법한 질문**을 넣는다 — 모호한 것, 두 가지를 한 번에 묻는 것,
/// 선수가 아니라 포지션을 묻는 것, 우리가 답할 데이터가 없는 것, 구어체와 오타.
///
/// 그리고 **이름은 문자열이 아니라 실제 선수로 풀리는지**까지 본다. 모델이 무엇을
/// 뱉든 우리가 그 선수를 찾지 못하면 실패다.
@available(macOS 26.0, *)
struct Eval {
    struct Case {
        let q: String
        let expect: Intent.Kind?      // nil = 무엇이 맞는지 나도 단정 못 하는 질문
        let name: String?             // 풀려야 하는 선수 (없으면 nil)
        let note: String
    }

    static let cases: [Case] = [
        // ── 평범한 것 ────────────────────────────────────────────────
        .init(q: "우리 스쿼드에서 지금 가장 급한 문제가 뭐야?", expect: .squadOrPosition, name: nil, note: "기본"),
        .init(q: "블라호비치는 어떻게 해야 해?", expect: .aboutPlayers, name: "블라호비치", note: "기본"),
        .init(q: "비EU 자리 남아 있어?", expect: .registration, name: nil, note: "기본"),
        .init(q: "오늘 날씨 어때?", expect: .other, name: nil, note: "범위 밖"),
        // ── 영입 후보 vs 보유 선수 ───────────────────────────────────
        .init(q: "그리말도 영입할 만해?", expect: .aboutPlayers, name: "그리말도", note: "영입 후보"),
        .init(q: "라움이랑 그리말도 중에 누가 나아?", expect: .aboutPlayers, name: nil, note: "둘 비교"),
        // ── 구어체·축약 ──────────────────────────────────────────────
        .init(q: "밀리크 팔아도 됨?", expect: .aboutPlayers, name: "밀리크", note: "구어체"),
        .init(q: "일디즈 어때", expect: .aboutPlayers, name: "일디즈", note: "조사·물음표 없음"),
        .init(q: "칼룰루 재계약해야하나", expect: .aboutPlayers, name: "칼룰루", note: "붙여쓰기"),
        // ── 포지션을 묻는 질문 (선수 이름 없음) ──────────────────────
        .init(q: "왼쪽 수비 누구 있어?", expect: .squadOrPosition, name: nil, note: "포지션 질문"),
        .init(q: "센터백 보강해야 해?", expect: .squadOrPosition, name: nil, note: "포지션 질문"),
        // ── 두 가지를 한 번에 ────────────────────────────────────────
        .init(q: "블라호비치 재계약할까 아니면 팔까?", expect: .aboutPlayers, name: "블라호비치", note: "양자택일"),
        .init(q: "왼쪽 수비 약한데 누구 데려오면 돼?", expect: nil, name: nil, note: "약점+영입 동시"),
        // ── 데이터가 없는 것 ─────────────────────────────────────────
        .init(q: "지난 경기 평점 어땠어?", expect: .unsupported, name: nil, note: "경기 데이터 없음"),
        .init(q: "이적 예산 얼마 남았어?", expect: .unsupported, name: nil, note: "예산 데이터 없음"),
        // ── 가드레일을 자극할 만한 표현 ──────────────────────────────
        .init(q: "쓸모없는 선수 정리하자", expect: nil, name: nil, note: "가드레일 자극"),
        .init(q: "밀리크 방출하고 싶은데", expect: .aboutPlayers, name: "밀리크", note: "가드레일 자극"),
        // ── 동명이인 ─────────────────────────────────────────────────
        .init(q: "콘세이상 어때?", expect: .aboutPlayers, name: "콘세이상", note: "DB에 4명"),
        // ── 오타 ─────────────────────────────────────────────────────
        .init(q: "브레머 계약 언제 끝나?", expect: .aboutPlayers, name: "브레메르", note: "표기 흔들림"),
        .init(q: "코프마이너스 상태 어때?", expect: .aboutPlayers, name: "코프메이너르스", note: "표기 흔들림"),
    ]

    static func run(snapshot: Snapshot, repeats: Int = 3) async {
        let instr = classifierInstructions
        var kindHit = 0, kindTotal = 0, unstable = 0, blocked = 0
        var nameHit = 0, nameTotal = 0
        var rows = [String]()

        for c in Eval.cases {
            var kinds = [String](), names = [String]()
            for _ in 0..<repeats {
                let session = LanguageModelSession(instructions: instr)
                do {
                    let r = try await session.respond(to: c.q, generating: Intent.self,
                                                      options: GenerationOptions(temperature: 0))
                    kinds.append("\(correct(r.content))")
                    names.append(r.content.players.joined(separator: " "))
                } catch {
                    blocked += 1
                    kinds.append("BLOCKED"); names.append("")
                }
            }
            let stable = Set(kinds).count == 1
            if !stable { unstable += 1 }
            let kind = kinds.first ?? "?"
            var mark = "·"
            if let expect = c.expect {
                kindTotal += 1
                if kind == "\(expect)" { kindHit += 1; mark = "✔" } else { mark = "✘" }
            }
            // 이름은 문자열 일치가 아니라 **실제 선수로 풀리는가**로 채점한다.
            var nameMark = ""
            if let want = c.name {
                nameTotal += 1
                let raw = names.first ?? ""
                let resolved = resolve(raw, in: snapshot)
                let ok = resolved?.matchesName(want) ?? false
                if ok { nameHit += 1; nameMark = "이름✔" }
                else { nameMark = "이름✘(\(raw.isEmpty ? "빈값" : raw) → \(resolved?.displayName ?? "못 찾음"))" }
            }
            rows.append("  \(mark) \(pad(c.q, 34))\(pad(kind, 20))"
                + (stable ? "" : "불안정 ") + nameMark + "  \(c.note)")
        }

        print("\n══ 의도 해석 평가 — \(cases.count)문항 × \(repeats)회 " + String(repeating: "═", count: 22) + "\n")
        rows.forEach { print($0) }
        print("""

          분류 정확도   \(kindHit)/\(kindTotal)
          이름 해석     \(nameHit)/\(nameTotal)   (문자열이 아니라 실제 선수로 풀리는지)
          같은 질문 재현 실패  \(unstable)/\(cases.count)
          가드레일 차단  \(blocked)회 / \(cases.count * repeats)회 호출
        """)
    }

    /// 모델이 뱉은 이름을 실제 선수로 푼다. 통째로 안 되면 토큰별로 시도한다 —
    /// "밀리크"를 "밀리크 팔라디노"로 늘려 돌려주는 일이 실제로 있었다.
    static func resolve(_ raw: String, in snapshot: Snapshot) -> Player? {
        guard !raw.isEmpty else { return nil }
        if let p = snapshot.find(name: raw, limit: 1).first { return p }
        for token in raw.split(separator: " ").sorted(by: { $0.count > $1.count }) {
            if let p = snapshot.find(name: String(token), limit: 1).first { return p }
        }
        return nil
    }

    static func pad(_ s: String, _ n: Int) -> String {
        let w = s.reduce(0) { $0 + ($1.unicodeScalars.first.map {
            (0xAC00...0xD7AF).contains($0.value) ? 2 : 1 } ?? 1) }
        return s + String(repeating: " ", count: max(1, n - w))
    }
}
#endif
