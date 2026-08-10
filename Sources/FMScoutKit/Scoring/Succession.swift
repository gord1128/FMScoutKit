import Foundation

/// 어느 자리가 몇 해 뒤에 비는가.
///
/// 이적 계획은 **지금** 약한 자리를 말한다. 이건 다른 질문이다 — 지금은 멀쩡한데
/// 주전이 서른셋이라 두 해 뒤에는 문제가 되는 자리. FM에서 실제로 놓치기 쉬운 결정이고,
/// 놓치면 같은 해에 여러 자리를 한꺼번에 갈아야 하는 상황이 온다.
///
/// 두 가지가 겹쳐야 문제가 된다. **선수가 그때까지 뛰고 있는가**(커리어 곡선)와
/// **뛰더라도 그때 이 자리를 감당하는가**(나이를 먹인 역할 점수)다. 서른여덟 골키퍼는
/// 점수는 유지해도 그때 은퇴해 있고, 서른셋 윙어는 뛰고 있어도 속도가 남아 있지 않다.
public struct Succession: Sendable {

    public struct Slot: Sendable {
        public let position: Position
        public let role: Role
        /// 지금 이 자리의 주전.
        public let starter: Player
        public let age: Int?
        public let scoreNow: Double
        /// `horizon`년 뒤의 점수. 그때까지 뛰고 있지 않으면 `nil`.
        public let scoreThen: Double?
        /// 그 사이 이 자리를 이어받을 만한 우리 선수. 없으면 `nil`.
        public let heir: (player: Player, age: Int?, scoreThen: Double)?

        /// 지금은 괜찮은데 지평선 너머에서는 아닌 자리.
        public var willOpenUp: Bool {
            guard scoreNow > 0 else { return false }
            guard let then = scoreThen else { return true }   // 그때 은퇴해 있다
            return then < scoreNow - 5
        }

        /// 비는데 물려받을 사람도 없다 — 밖에서 데려와야 한다.
        public var needsSigning: Bool {
            willOpenUp && (heir.map { $0.scoreThen < scoreNow - 5 } ?? true)
        }
    }

    /// 몇 해 앞을 보는가.
    public let horizon: Int
    public let slots: [Slot]

    /// 손봐야 할 자리, 급한 순서대로 — 물려받을 사람이 없는 쪽이 먼저다.
    public var openings: [Slot] {
        slots.filter(\.willOpenUp)
            .sorted { a, b in
                if a.needsSigning != b.needsSigning { return a.needsSigning }
                return (a.scoreThen ?? 0) < (b.scoreThen ?? 0)
            }
    }

    public init(snapshot: Snapshot, tactic: Tactic? = nil, horizon: Int = 3) {
        self.horizon = horizon
        let squad = snapshot.squad
        let growth = DevelopmentCurve(players: snapshot.players)
        let aging = AgeCurve(players: snapshot.players, today: snapshot.date)
        let careers = CareerCurve(players: snapshot.players, today: snapshot.date)

        let positions = tactic?.positions ?? Position.allCases.filter { $0 != .sw }

        slots = positions.compactMap { pos -> Slot? in
            let role = tactic?.role(for: pos) ?? Role.primary(for: pos)
            let able = squad.filter { $0.familiarity(pos).isPlayable }
            guard let starter = able.max(by: { $0.rating(for: role).score < $1.rating(for: role).score })
            else { return nil }

            let age = snapshot.age(of: starter)
            /// 그때까지 뛰고 있어야 점수가 뜻이 있다.
            func scoreLater(_ p: Player) -> Double? {
                let a = snapshot.age(of: p)
                guard careers.expectedRemainingYears(at: a ?? 24, group: PositionGroup(pos)) >= Double(horizon)
                else { return nil }
                return p.projectedRating(for: role, in: horizon, age: a,
                                         growth: growth, aging: aging).score
            }

            // 물려받을 사람은 **주전이 아닌 우리 선수 중** 그때 가장 나은 쪽이다.
            let heir = able
                .filter { $0.id != starter.id }
                .compactMap { p -> (Player, Int?, Double)? in
                    scoreLater(p).map { (p, snapshot.age(of: p), $0) }
                }
                .max { $0.2 < $1.2 }

            return Slot(position: pos, role: role, starter: starter, age: age,
                        scoreNow: starter.rating(for: role).score,
                        scoreThen: scoreLater(starter),
                        heir: heir.map { (player: $0.0, age: $0.1, scoreThen: $0.2) })
        }
    }
}
