import Foundation

/// What to do with every player at the club, and who to sign.
///
/// The position report says *where* the squad is short. This says *what to do about it*, which is
/// a different question: a weak position with nobody better available is not a transfer, and a
/// strong position whose starter leaves on a free in twelve months is.
///
/// Signings are checked against the competition's registration rules before they are proposed.
/// A striker the club cannot register is not a recommendation, and neither is one who needs a
/// squad place the club does not have.
public struct TransferPlan: Sendable {
    public let team: ManagedTeam
    public let scope: BenchmarkScope
    /// The registration position, when the competition's rules are known.
    public let registration: SquadRegistration?

    public let entries: [Entry]
    public let incoming: [Target]
    /// Players borrowed from elsewhere — not the club's to plan for, and a position they cover
    /// is uncovered the day the loan ends.
    public let borrowed: [Entry]
    /// Players the club owns who are out on loan.
    public let awayOnLoan: [Entry]

    public enum Verdict: String, Sendable, CaseIterable {
        /// Good enough for this level, or on track to be.
        case keep
        /// Good enough, and about to walk. Renew before he can talk to anyone else.
        case extend
        /// Useful depth, replaceable.
        case fringe
        /// Not at this level and not getting there.
        case sell

        public var koreanName: String {
            switch self {
            case .keep: "유지"
            case .extend: "재계약"
            case .fringe: "로테이션"
            case .sell: "정리"
            }
        }
    }

    public struct Entry: Sendable {
        public let player: Player
        public let age: Int?
        public let role: Role
        public let score: Double
        /// Where he sits against the comparison group, 0–100.
        public let percentile: Double
        /// Projected role score if he still has developing to do, else `nil`.
        public let projected: Double?
        public let monthsLeftOnContract: Int?
        public let verdict: Verdict
        /// Why, in the user's language. Never mentions potential ability.
        public let reasons: [String]

        public var growth: Double? { projected.map { $0 - score } }
    }

    /// Someone worth signing, and whether the club could actually register him.
    public struct Target: Sendable {
        public let player: Player
        public let age: Int?
        /// Every flagged position this one player would cover, best first.
        ///
        /// The board used to list him once per position, which read as three separate signings
        /// when it was one. Juventus is short at left back, left midfield and left wing-back —
        /// that is one hole described three ways, and one player closes it.
        public let positions: [Position]
        public let role: Role

        public var position: Position { positions[0] }
        public let score: Double
        public let percentile: Double
        /// How much better than the club's current best in this role.
        public let improvement: Double
        public let projected: Double?
        public let monthsLeftOnContract: Int?
        /// Result of the competition's registration check. `nil` when no rules are known.
        public let registration: SquadRegistration.Verdict?

        public var canRegister: Bool { registration?.fits ?? true }

        public init(player: Player, age: Int?, positions: [Position], role: Role,
                    score: Double, percentile: Double, improvement: Double,
                    projected: Double?, monthsLeftOnContract: Int?,
                    registration: SquadRegistration.Verdict?) {
            self.player = player
            self.age = age
            self.positions = positions
            self.role = role
            self.score = score
            self.percentile = percentile
            self.improvement = improvement
            self.projected = projected
            self.monthsLeftOnContract = monthsLeftOnContract
            self.registration = registration
        }
    }
}

public extension TransferPlan {
    /// - Parameters:
    ///   - scope: who the squad is measured against. Defaults to clubs of comparable standing,
    ///     which is the question a club chasing honours actually has.
    ///   - targetsPerPosition: how many names to propose for each position that needs one.
    ///   - minimumImprovement: how much better a target must be than what the club already has,
    ///     in role-score points. A signing that is a point better is not worth a transfer window.
    ///   - allowBiggerClubs: whether to propose players from clubs of higher standing than this
    ///     one. Off by default — a stronger club does not sell you an upgrade, and filling the
    ///     board with Bellingham and Raphinha is noise dressed up as a shortlist.
    ///   - tactic: 쓰는 전술. 주면 선수를 **그 전술이 시킬 역할**로 재고, 영입 후보도
    ///     그 역할 기준으로 찾는다.
    init(snapshot: Snapshot,
         scope: BenchmarkScope? = nil,
         tactic: Tactic? = nil,
         targetsPerPosition: Int = 3,
         minimumImprovement: Double = 4,
         allowBiggerClubs: Bool = false) {
        let me = snapshot.me
        let reputation = snapshot.squad.first?.clubReputation ?? 0
        let scope = scope ?? .peers(of: me, reputation: reputation)
        let analysis = SquadAnalysis(snapshot: snapshot, scope: scope, tactic: tactic)
        let curve = DevelopmentCurve(players: snapshot.players)
        let today = snapshot.date

        let rules = RegistrationRules[me.league]
        let registration = (rules != nil && today != nil)
            ? SquadRegistration(squad: snapshot.squad, rules: rules!, on: today!)
            : nil

        // One benchmark per role, reused: building them per player is the slow path and the
        // numbers must be identical across the whole board anyway.
        var benches = [String: Benchmark]()
        func bench(_ role: Role) -> Benchmark {
            if let b = benches[role.id] { return b }
            let b = Benchmark(role: role, scope: scope, players: snapshot.players)
            benches[role.id] = b
            return b
        }

        func classify(_ p: Player) -> Entry? {
            // 최적 *포지션*이 아니라 최적 *역할*로 판단한다. 캄비아소처럼 여섯 자리를 보는
            // 선수는 소화 가능한 포지션 중 가장 잘 맞는 역할이 따로 있고, 포지션 적합도만
            // 보고 고른 자리에서 재면 멀쩡한 선수가 정리 대상으로 나온다.
            // 전술이 있으면 그 사람이 실제로 시킬 자리 중 가장 잘 맞는 곳으로 잰다.
            // 없으면 소화 가능한 자리 전체에서 가장 잘 맞는 역할.
            let rating: RoleRating
            if let tactic {
                let candidates = tactic.positions
                    .filter { p.familiarity($0).isPlayable }
                    .compactMap { pos -> RoleRating? in
                        tactic.role(for: pos).map { p.rating(for: $0) }
                    }
                guard let best = candidates.max(by: { $0.score < $1.score })
                        ?? p.bestRole() else { return nil }
                rating = best
            } else {
                guard let best = p.bestRole() else { return nil }
                rating = best
            }
            let role = rating.role
            let pct = bench(role).percentile(of: rating.score)
            let age = snapshot.age(of: p)
            let months = today.flatMap { d in p.contractExpiry.map { monthsBetween(d, $0) } }

            // Growth only counts while there is time left to spend it.
            var projected: Double?
            if let age, age <= 23 {
                let then = p.projectedRating(for: role, using: curve, age: age).score
                if then > rating.score { projected = then }
            }
            let projectedPct = projected.map { bench(role).percentile(of: $0) } ?? pct

            var reasons = [String]()
            let verdict: Verdict

            let goodEnough = pct >= 60
            let willBe = projectedPct >= 65 && (projected ?? 0) > rating.score
            let expiring = (months ?? 99) <= 12

            if expiring && (goodEnough || willBe) {
                verdict = .extend
                if let age, age >= 31 {
                    // 서른을 넘겼으면 장기 연장은 그 자체가 부채다. 갱신이냐 매각이냐를
                    // 사용자가 고르도록 남겨 둔다.
                    reasons.append("계약 \(months ?? 0)개월 · \(age)세 — 단기 연장으로 붙잡거나 "
                        + "지금 이적료를 받거나, 둘 중 하나를 골라야 하는 시점")
                } else {
                    reasons.append("계약 \(months ?? 0)개월 — 같은 수준으로 대체하기 어려운 선수를 "
                        + "자유계약으로 잃게 된다")
                }
            } else if goodEnough {
                verdict = .keep
                reasons.append("\(scope.label) 상위 \(Int(100 - pct))%")
            } else if willBe {
                verdict = .keep
                reasons.append("현재 \(Int(pct))퍼센타일이지만 성장 후 \(Int(projectedPct))퍼센타일 도달 전망")
            } else if pct < 35 && (age ?? 30) > 23 {
                verdict = .sell
                reasons.append("\(scope.label) 하위 \(Int(pct))% · 성장 여지 없음")
            } else if let age, age >= 31, pct < 55 {
                verdict = .sell
                reasons.append("\(age)세 · \(Int(pct))퍼센타일 — 값이 남아 있을 때 정리")
            } else {
                verdict = .fringe
                reasons.append("\(Int(pct))퍼센타일 — 뎁스로는 쓸 수 있으나 대체 가능")
            }

            if expiring && verdict != .extend {
                reasons.append("계약 \(months ?? 0)개월 — 지금이 마지막 이적료 회수 시점")
            }
            if p.weeklyWage >= 150_000 && pct < 60 {
                reasons.append("주급 £\(p.weeklyWage / 1000)k — 기여 대비 과다")
            }
            return Entry(player: p, age: age, role: role, score: rating.score, percentile: pct,
                         projected: projected, monthsLeftOnContract: months,
                         verdict: verdict, reasons: reasons)
        }

        let squad = snapshot.squad
        let borrowedSet = Set(snapshot.loanedIn.map(\.id))
        self.entries = squad.filter { !borrowedSet.contains($0.id) }.compactMap(classify)
            .sorted { rank($0.verdict) < rank($1.verdict) || ($0.verdict == $1.verdict && $0.percentile > $1.percentile) }
        self.borrowed = snapshot.loanedIn.compactMap(classify)
        self.awayOnLoan = snapshot.loanedOut.compactMap(classify)

        // ── incoming ────────────────────────────────────────────────────────
        // Only positions the analysis actually flagged, and only players who beat what is
        // already there by a margin worth a transfer window.
        var targets = [Target]()
        let ownIDs = Set(snapshot.players.filter { $0.club == me.club }.map(\.id))
        for report in analysis.concerns {
            let role = report.role
            let b = bench(role)
            let current = report.starter?.rating.score ?? 0
            let pool = snapshot.players.filter { p in
                !ownIDs.contains(p.id)
                    && p.squadNumber != nil
                    && p.teamKind?.isFirstTeam != false
                    && p.familiarity(report.position).isPlayable
                    && (allowBiggerClubs || p.clubReputation <= reputation)
            }
            let ranked = pool
                .map { p -> (Player, Double) in (p, p.rating(for: role).score) }
                .filter { $0.1 >= current + minimumImprovement }
                .sorted { $0.1 > $1.1 }
                .prefix(targetsPerPosition * 4)

            var kept = 0
            for (p, score) in ranked where kept < targetsPerPosition {
                let age = snapshot.age(of: p)
                var projected: Double?
                if let age, age <= 23 {
                    let then = p.projectedRating(for: role, using: curve, age: age).score
                    if then > score { projected = then }
                }
                let verdict = (registration != nil && today != nil)
                    ? registration!.verdict(signing: p, on: today!)
                    : nil
                let left = today.flatMap { d in p.contractExpiry.map { monthsBetween(d, $0) } }
                targets.append(Target(player: p, age: age, positions: [report.position], role: role,
                                      score: score, percentile: b.percentile(of: score),
                                      improvement: score - current, projected: projected,
                                      monthsLeftOnContract: left, registration: verdict))
                kept += 1
            }
        }
        // 같은 선수가 여러 자리에 걸리면 하나로 합친다 — 세 건의 영입이 아니라 한 건이다.
        var merged = [UInt32: Target]()
        var order = [UInt32]()
        for t in targets {
            if let existing = merged[t.player.id] {
                let better = t.improvement > existing.improvement ? t : existing
                let other = t.improvement > existing.improvement ? existing : t
                merged[t.player.id] = Target(
                    player: better.player, age: better.age,
                    positions: better.positions + other.positions.filter { !better.positions.contains($0) },
                    role: better.role, score: better.score, percentile: better.percentile,
                    improvement: better.improvement, projected: better.projected,
                    monthsLeftOnContract: better.monthsLeftOnContract,
                    registration: better.registration)
            } else {
                merged[t.player.id] = t
                order.append(t.player.id)
            }
        }
        // 여러 자리를 덮는 선수를 먼저, 그다음 개선 폭 순.
        self.incoming = order.compactMap { merged[$0] }
            .sorted { ($0.positions.count, $0.improvement) > ($1.positions.count, $1.improvement) }

        self.team = me
        self.scope = scope
        self.registration = registration
    }

    func players(_ verdict: Verdict) -> [Entry] { entries.filter { $0.verdict == verdict } }

    /// Whether a signing needs someone else to leave first.
    var needsOutgoingBeforeIncoming: Bool {
        (registration?.slotsFree).map { $0 <= 0 } ?? false
    }
}

private func rank(_ v: TransferPlan.Verdict) -> Int {
    switch v {
    case .extend: 0; case .keep: 1; case .fringe: 2; case .sell: 3
    }
}

/// Whole months between two FM dates, floored at zero. Contract length drives half the decisions
/// on this board, and "expiring" is the difference between an asset and a departure.
func monthsBetween(_ from: FMDate, _ to: FMDate) -> Int {
    guard let a = from.date, let b = to.date else { return 0 }
    let m = Calendar(identifier: .gregorian).dateComponents([.month], from: a, to: b).month ?? 0
    return max(0, m)
}
