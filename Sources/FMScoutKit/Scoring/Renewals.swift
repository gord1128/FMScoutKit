import Foundation

/// 계약이 걸린 선수들을, **먼저 손대야 하는 순서로.**
///
/// 이적 계획은 이미 `재계약`과 `정리`를 나눠 준다. 이건 그 안에서의 순서다 — 여름에
/// 계약 만료가 넷이면 넷을 동시에 붙잡을 수는 없고, 어느 쪽이 더 급한지가 실제 결정이다.
///
/// 급함을 만드는 것은 셋이다. **남은 개월 수**(짧을수록 협상력이 사라진다), **그 선수가
/// 지금 우리에게 얼마나 되는가**(백분위), 그리고 **잃었을 때 대체가 되는가**(우리 안에
/// 그 자리를 볼 사람이 있는가). 값은 여기 안 들어간다 — 비싼 선수라서 급한 게 아니라
/// 대체가 안 돼서 급한 것이고, 값은 그다음 문제다.
public struct Renewals: Sendable {

    public enum Action: String, Sendable {
        /// 지금 붙잡아야 한다.
        case extend
        /// 값이 남아 있을 때 파는 쪽이 낫다.
        case cashIn
        /// 놓아도 된다.
        case letGo

        public var koreanName: String {
            switch self {
            case .extend: "재계약"
            case .cashIn: "지금 매각"
            case .letGo: "놓아줌"
            }
        }
    }

    public struct Item: Sendable {
        public let player: Player
        public let age: Int?
        public let role: Role
        public let percentile: Double
        public let monthsLeft: Int
        public let action: Action
        /// 이 선수를 잃었을 때 그 자리를 볼 우리 선수. 없으면 `nil`.
        public let cover: Player?
        /// 몇 해나 더 이 수준인가 — 서른 넘은 선수를 길게 묶는 것은 그 자체가 부채다.
        public let usefulYears: Int?
        public let reasons: [String]

        /// 급한 정도. 클수록 먼저.
        public var urgency: Double {
            // 여섯 달 남은 90퍼센타일 선수가, 두 해 남은 60퍼센타일보다 급하다.
            let time = max(0, 24 - Double(monthsLeft)) / 24        // 0…1
            let worth = percentile / 100                            // 0…1
            let replaceable = cover == nil ? 1.0 : 0.6
            return time * 0.5 + worth * 0.3 + replaceable * 0.2
        }
    }

    public let items: [Item]

    /// 재계약해야 할 사람, 급한 순서대로.
    public var toExtend: [Item] {
        items.filter { $0.action == .extend }.sorted { $0.urgency > $1.urgency }
    }

    /// 값이 남아 있을 때 정리할 사람.
    public var toCashIn: [Item] {
        items.filter { $0.action == .cashIn }.sorted { $0.urgency > $1.urgency }
    }

    /// - Parameter within: 몇 개월 안에 만료되는 계약까지 볼 것인가. 두 해를 기본으로 두는
    ///   이유는, 한 해가 남았을 때는 이미 협상력이 상당히 사라진 뒤이기 때문이다.
    /// 이미 정해진 항목들로 바로 만든다. 브리핑 문장이 옳은지 시험하려면 계약이 몇 달
    /// 남은 선수를 손으로 세울 수 있어야 하는데, 스냅샷을 통째로 지어내는 것은 그 시험이
    /// 재려는 것과 상관없는 일이다.
    init(items: [Item]) { self.items = items }

    public init(snapshot: Snapshot, plan: TransferPlan, within months: Int = 24) {
        let curves = snapshot.curves
        let growth = curves.growth, aging = curves.aging, careers = curves.careers

        items = plan.entries.compactMap { entry -> Item? in
            guard let left = entry.monthsLeftOnContract, left <= months else { return nil }
            let p = entry.player
            let age = entry.age

            // 이 자리를 볼 다른 우리 선수. 그가 나가면 실제로 누가 서는가.
            let cover = plan.entries
                .filter { $0.player.id != p.id && $0.player.familiarity(entry.role.positions[0]).isPlayable }
                .max { $0.score < $1.score }?
                .player

            let group = PositionGroup(entry.role.positions[0])
            var useful: Int? = nil
            for y in 0...6 {
                let then = p.projectedRating(for: entry.role, in: y, age: age,
                                             growth: growth, aging: aging).score
                let playing = careers.expectedRemainingYears(at: age ?? 24, group: group) >= Double(y)
                if then >= entry.score - 5, playing { useful = y }
            }
            if useful == 6 { useful = nil }

            var reasons = [String]()
            let action: Action

            // **성장 중인 선수를 지금 백분위로 놓아주면 안 된다.** 열아홉 살이 32퍼센타일인
            // 것은 정상이고, 같은 앱의 다른 화면이 그를 "성장 후 81퍼센타일" 이라고 부르고 있다.
            let growing = (age ?? 99) <= 23 && (entry.growth ?? 0) > 2

            if entry.percentile < 40 && !growing {
                action = .letGo
                reasons.append("\(Int(entry.percentile))퍼센타일 — 같은 값이면 밖에서 더 나은 선수를 찾습니다")
            } else if growing && entry.percentile < 40 {
                action = .extend
                reasons.append("\(age ?? 0)세 · 지금 \(Int(entry.percentile))퍼센타일이지만 성장 중입니다 — "
                               + "값이 오르기 전에 묶는 자리입니다")
            } else if let useful, useful <= 1, (age ?? 0) >= 30 {
                action = .cashIn
                reasons.append(useful <= 0
                               ? "\(age ?? 0)세 · 이 수준을 유지할 기간이 남지 않았습니다"
                               : "\(age ?? 0)세 · 이 수준이 \(useful)년 남았습니다 — "
                                 + "값이 남아 있을 때가 지금입니다")
            } else {
                action = .extend
                reasons.append("\(Int(entry.percentile))퍼센타일")
                if cover == nil {
                    reasons.append("이 자리를 볼 다른 선수가 우리 안에 없습니다")
                }
                if left <= 12 {
                    reasons.append("계약 \(left)개월 — 다른 구단과 이야기할 수 있게 되기 전에 끝내야 합니다")
                }
                if let useful, useful <= 2 {
                    reasons.append("다만 이 수준은 \(useful)년쯤 남았으니 길게 묶지 마세요")
                }
            }

            return Item(player: p, age: age, role: entry.role, percentile: entry.percentile,
                        monthsLeft: left, action: action, cover: cover,
                        usefulYears: useful, reasons: reasons)
        }
    }
}
