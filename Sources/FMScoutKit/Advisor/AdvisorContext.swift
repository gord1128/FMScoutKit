import Foundation

/// 규칙 엔진의 결론을 조언자가 읽을 최소 상태로 압축한다.
///
/// 대화 이력을 쌓지 않고 매 턴 여기서 다시 만든다. **모델에게 산술을 시키지 않는다** —
/// 모든 수치는 계산이 끝난 뒤 문자열로 건넨다.
public enum AdvisorContext {
    /// 질문에 맞춰 컨텍스트를 만든다.
    ///
    /// 고정 요약만 넘기면 물어보지 않은 것만 답할 수 있다 — "스트라이커 추천해줘"에
    /// "후보가 없다"고 답한 것이 그래서였다. 질문에 포지션이 있으면 **그 자리를 DB 전체에서
    /// 직접 뒤져** 후보를 실어 준다. 포지션 추출은 사전 조회라 모델을 부를 필요가 없고,
    /// 그래서 호출은 여전히 한 번이다.
    public static func brief(snapshot: Snapshot, plan: TransferPlan,
                             question: String? = nil) -> String {
        var text = base(snapshot: snapshot, plan: plan)
        guard let question else { return text }

        let asked = PositionQuery.positions(in: question)
        guard !asked.isEmpty else { return text }

        var blocks = [String]()
        for position in asked.prefix(4) {
            let found = snapshot.candidates(for: position, limit: 5)
            if found.isEmpty {
                blocks.append("\(position.koreanName): 지금 우리 최고보다 나은 선수를 "
                    + "(우리 이하 명성 클럽 중에서) 찾지 못함")
                continue
            }
            let rows = found.map { t -> String in
                let caution = t.canRegister ? "" : " · 등록 불가"
                let growth = t.projected.map { String(format: " ↗%.1f", $0 - t.score) } ?? ""
                let left = t.monthsLeftOnContract.map { $0 <= 12 ? " · 계약 \($0)개월" : "" } ?? ""
                return "  - \(t.player.displayName) \(t.age.map { "\($0)세" } ?? "") "
                    + "\(t.player.club ?? "무소속") \(t.player.nationality ?? "") "
                    + "적합도 \(String(format: "%.1f", t.score))"
                    + "(현재 최고보다 +\(String(format: "%.1f", t.improvement)))\(growth)\(left)\(caution)"
            }
            blocks.append("\(position.koreanName) 후보:\n" + rows.joined(separator: "\n"))
        }
        text += "\n\n[질문한 포지션을 데이터베이스 전체에서 찾은 결과]\n"
            + blocks.joined(separator: "\n")
        return text
    }

    private static func base(snapshot: Snapshot, plan: TransferPlan) -> String {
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
            let names = group.prefix(6).map { e -> String in
                let g = e.growth.map { String(format: "↗%.1f", $0) } ?? ""
                return "\(e.player.displayName) \(e.role.koreanName) \(Int(e.percentile))%\(g)"
            }
            // 집계 수는 넣지 않는다. 화면이 이미 보여 주고, 모델은 셀 필요가 없으며,
            // 숫자가 하나 늘 때마다 옆줄에서 끌어다 붙일 거리가 하나 늘어난다 —
            // 실제로 "로테이션 3명"을 "정리 3명"으로 옮겨 말한 적이 있다.
            lines.append("\(verdict.koreanName): " + names.joined(separator: ", "))
        }
        for e in plan.players(.extend) {
            lines.append("\(e.player.displayName) 사유: \(e.reasons.joined(separator: " / "))")
        }
        for e in plan.players(.sell) {
            lines.append("\(e.player.displayName) 사유: \(e.reasons.joined(separator: " / "))")
        }
        for t in plan.incoming.prefix(5) {
            let covers = t.positions.map(\.koreanName).joined(separator: "·")
            let caution = t.registration?.reasons.first.map { " · \($0)" } ?? ""
            lines.append("영입 후보: \(t.player.displayName) \(t.age.map { "\($0)세" } ?? "") "
                + "\(t.player.club ?? "무소속") \(covers) 적합도 \(String(format: "%.1f", t.score)) "
                + "(현재보다 +\(String(format: "%.1f", t.improvement))) "
                + (t.canRegister ? "등록 가능" : "등록 불가") + caution)
        }
        return lines.joined(separator: "\n")
    }
}
