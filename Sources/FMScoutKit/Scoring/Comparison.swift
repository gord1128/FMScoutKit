import Foundation

/// 선수 둘~넷을 나란히 놓고 재는 지표.
///
/// 디자인의 행 목록에서 **잠재 능력은 뺐다** — 이 앱이 절대 보여 주지 않기로 한 값이다.
///
/// 90분당 xG+xA도 오래 빠져 있었는데 그건 경기 데이터가 없어서였다. FMProbe 1.31부터
/// ``Player/season``에 실려 오므로 이제 만들 수 있다 — 아직 이 표에 붙이지 않았을 뿐이다.
/// 붙일 때는 출전이 얇은 선수를 걸러야 한다(``ProductionBenchmark`` 참고).
public struct ComparisonRow: Sendable, Identifiable {
    public let label: String
    /// 선수별 값. 표시 문자열과 0...1 정규화 값을 함께 들고 다닌다 —
    /// 막대는 정규화 값으로, 글자는 표시값으로 그린다.
    public let values: [(display: String, normalized: Double)]
    /// 큰 값이 좋은 지표인가. 나이처럼 반대인 것이 있다.
    public let higherIsBetter: Bool

    public var id: String { label }

    /// 이 줄에서 가장 나은 값의 자리. 여러 명이 동률이면 앞사람.
    public var bestIndex: Int? {
        guard !values.isEmpty else { return nil }
        let target = higherIsBetter
            ? values.map(\.normalized).max()
            : values.map(\.normalized).min()
        guard let target else { return nil }
        return values.firstIndex { abs($0.normalized - target) < 0.0001 }
    }
}

public extension Snapshot {
    /// 같은 역할 기준으로 선수들을 비교한다.
    ///
    /// - Parameter role: 비교 기준 역할. `nil`이면 첫 선수의 최적 역할을 쓴다 —
    ///   서로 다른 역할로 잰 점수를 나란히 놓으면 비교가 아니라 착시다.
    func compare(_ players: [Player], role: Role? = nil) -> (role: Role, rows: [ComparisonRow])? {
        // 기준 역할이 없으면 비교 자체가 성립하지 않는다. 억지 기본값을 만들면
        // 서로 다른 자리로 잰 점수를 나란히 놓게 되고, 그건 비교가 아니라 착시다.
        guard let role = role ?? players.first?.bestRole()?.role else { return nil }
        let scores = players.map { $0.rating(for: role).score }
        let curve = curves.growth

        func row(_ label: String, _ raw: [Double], _ display: [String],
                 higherIsBetter: Bool = true) -> ComparisonRow {
            let lo = raw.min() ?? 0, hi = raw.max() ?? 1
            let span = hi - lo
            let norm = raw.map { span > 0 ? ($0 - lo) / span : 0.5 }
            return ComparisonRow(label: label,
                                 values: Array(zip(display, norm)).map { ($0, $1) },
                                 higherIsBetter: higherIsBetter)
        }

        let ages = players.map { Double(age(of: $0) ?? 0) }
        let growth = players.map { p -> Double in
            guard let a = age(of: p), a <= 23 else { return 0 }
            return max(0, p.projectedRating(for: role, using: curve, age: a).score
                       - p.rating(for: role).score)
        }
        let values = players.map { Double($0.guideValue) }
        // 가성비: 적합도 한 점당 이적 가치. 값이 없으면 비교에서 빠지도록 0으로 둔다.
        let valuePerPoint = zip(scores, values).map { score, v -> Double in
            v > 0 && score > 0 ? score / (v / 1_000_000) : 0
        }

        var rows = [ComparisonRow]()
        rows.append(row("적합도 (\(role.koreanName))", scores,
                        scores.map { String(format: "%.1f", $0) }))
        let abilities: [Double] = players.map { Double($0.currentAbility) }
        rows.append(row("현재 능력", abilities, players.map { "\($0.currentAbility)" }))
        rows.append(row("성장 여지", growth,
                        growth.map { $0 > 0 ? String(format: "+%.1f", $0) : "—" }))
        let ageText: [String] = players.map { age(of: $0).map { "\($0)세" } ?? "—" }
        rows.append(row("나이", ages, ageText, higherIsBetter: false))
        let valueText: [String] = players.map {
            $0.guideValue > 0 ? "£\($0.guideValue / 1_000_000)M" : "—"
        }
        rows.append(row("이적 가치", values, valueText, higherIsBetter: false))
        rows.append(row("가성비 (적합도/£M)", valuePerPoint,
                        valuePerPoint.map { $0 > 0 ? String(format: "%.1f", $0) : "—" }))
        let wages: [Double] = players.map { Double($0.weeklyWage) }
        let wageText: [String] = players.map {
            $0.weeklyWage > 0 ? "£\($0.weeklyWage / 1000)k" : "—"
        }
        rows.append(row("주급", wages, wageText, higherIsBetter: false))
        return (role, rows)
    }
}
