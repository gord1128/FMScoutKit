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

    /// 이 영입이 어느 질문에 대한 답인가.
    ///
    /// 한 점수로 줄을 세우면 "지금 누가 제일 나은가"와 "몇 년 뒤 누가 나은가"가 뭉개진다.
    /// 우승을 노리는 시즌에는 서른넷도 맞는 영입이고, 재건 중이면 스물셋이 맞다 —
    /// 어느 쪽인지는 사용자가 알지, 우리가 평균을 내서 정할 일이 아니다.
    public enum Fitness: String, Sendable {
        /// 지금 우리 최고보다 낫다.
        case now
        /// 지금은 아니지만 몇 해 뒤에는 낫다.
        case later
        /// 둘 다. 드물고, 그래서 비싸다.
        case both
        /// 오늘도 몇 해 뒤에도 우리 최고를 넘지 못한다. **주전을 바꾸는 영입이 아니다.**
        ///
        /// 강한 자리를 물어보면 다른 셋은 원천적으로 비어 있다 — 우리 최고가 이미 리그 상위인데
        /// 그보다 나은 선수를 우리 이하 명성 클럽에서 찾을 수는 없다. 그때 남는 진짜 질문은
        /// "주전 뒤가 받쳐지는가"이고, 그 답이 이것이다. 기준선을 낮춰 찾았을 때만 붙는다.
        case depth

        public var koreanName: String {
            switch self {
            case .now: "즉시 전력"
            case .later: "장기 자산"
            case .both: "즉시 전력 · 장기 자산"
            case .depth: "로테이션"
            }
        }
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
        /// How much better than the club's current best in this role — at his best position.
        public let improvement: Double
        /// 덮는 자리 **전부**에서 얻는 개선 폭의 합.
        ///
        /// 순위를 여기서 매긴다. 예전에는 "자리 수 먼저, 그다음 개선 폭"이라 두 자리를 덮는
        /// +5짜리가 한 자리에서 +15인 선수를 **무조건** 이겼다. 자리 수와 개선 폭은 단위가
        /// 달라서 섞으려면 가중치가 필요한데, 자리를 더 덮는 값어치는 이미 개선 폭이라는
        /// 같은 단위로 잴 수 있다 — 그 자리에서 실제로 얻는 만큼이다. 그래서 더한다.
        /// **가중치가 필요 없어진다.**
        public let totalImprovement: Double
        public let projected: Double?
        public let monthsLeftOnContract: Int?
        /// Result of the competition's registration check. `nil` when no rules are known.
        public let registration: SquadRegistration.Verdict?

        /// 어느 질문에 대한 답인가.
        public let fitness: TransferPlan.Fitness
        /// 몇 해 동안 지금 우리 최고보다 나은가. 6을 넘으면 `nil` — 그 너머는 추정이 무의미하다.
        public let usefulYears: Int?
        /// **언제부터** 우리 최고보다 나은가. 0이면 지금부터, `nil`이면 여섯 해 안에는 아니다.
        ///
        /// `usefulYears`가 "언제까지"라면 이쪽은 "언제부터"다. 둘을 함께 봐야 "지금부터 여섯
        /// 해"와 "네 해 뒤부터 여섯 해"가 갈린다 — 예전에는 둘 다 `6년 이상` 한 줄이었다.
        public let betterFromYear: Int?
        /// 이 영입이 자리의 노화를 고치는가. 서른 넘은 주전 자리에 서른 넘은 선수를 넣으면
        /// 같은 문제를 한 번 더 미루는 것이라, 점수와 별개로 말해 준다.
        public let solvesSuccession: Bool
        /// 이 후보가 **약점으로 잡힌 자리**를 메우는가.
        ///
        /// 약점이 아닌 자리에서도 우리 주전보다 나은 선수는 후보가 된다. 둘은 급한 정도가
        /// 다르므로 화면이 갈라 말해야 한다 — 다만 **순위에는 넣지 않는다.** 순위는 덮는
        /// 자리 전부에서 얻는 개선 폭의 합 하나다.
        public let fillsWeakness: Bool

        public var canRegister: Bool { registration?.fits ?? true }

        public init(player: Player, age: Int?, positions: [Position], role: Role,
                    score: Double, percentile: Double, improvement: Double,
                    totalImprovement: Double? = nil,
                    projected: Double?, monthsLeftOnContract: Int?,
                    registration: SquadRegistration.Verdict?,
                    fitness: TransferPlan.Fitness = .now, usefulYears: Int? = nil,
                    betterFromYear: Int? = 0,
                    solvesSuccession: Bool = true,
                    fillsWeakness: Bool = true) {
            self.player = player
            self.age = age
            self.positions = positions
            self.role = role
            self.score = score
            self.percentile = percentile
            self.improvement = improvement
            self.totalImprovement = totalImprovement ?? improvement
            self.projected = projected
            self.monthsLeftOnContract = monthsLeftOnContract
            self.registration = registration
            self.fitness = fitness
            self.usefulYears = usefulYears
            self.betterFromYear = betterFromYear
            self.solvesSuccession = solvesSuccession
            self.fillsWeakness = fillsWeakness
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
        let curves = snapshot.curves
        let curve = curves.growth, aging = curves.aging, careers = curves.careers
        let today = snapshot.date

        let rules = RegistrationRules[me.league]
        let registration = (rules != nil && today != nil)
            ? SquadRegistration(squad: snapshot.squad, rules: rules!, on: today!)
            : nil

        // One benchmark per role: building them per player is the slow path and the numbers
        // must be identical across the whole board anyway. 스냅샷이 들고 있으므로 화면을
        // 다시 열어도 다시 재지 않는다.
        func bench(_ role: Role) -> Benchmark { snapshot.benchmark(role, in: scope) }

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
                        + "지금 이적료를 받거나, 둘 중 하나를 골라야 합니다")
                } else {
                    reasons.append("계약 \(months ?? 0)개월 — 같은 수준으로 대체하기 어려운 선수를 "
                        + "자유계약으로 잃게 됩니다")
                }
            } else if goodEnough {
                verdict = .keep
                // **기준은 계획 전체에 하나뿐이라 줄의 정보가 아니다.** 줄마다 붙이면
                // 스무 줄이 같은 스물세 글자로 시작하고, 눈은 매번 그 앞부분을 지나야
                // 변하는 숫자에 닿는다. 기준은 화면이 카드 머리에 한 번 적는다.
                reasons.append("상위 \(Int(100 - pct))%")
            } else if willBe {
                verdict = .keep
                reasons.append("현재 \(Int(pct))퍼센타일이지만 성장 후 \(Int(projectedPct))퍼센타일에 닿을 전망입니다")
            } else if pct < 35 && (age ?? 30) > 23 {
                verdict = .sell
                reasons.append("\(scope.label) 하위 \(Int(pct))%이고 성장 여지가 없습니다")
            } else if let age, age >= 31, pct < 55 {
                verdict = .sell
                reasons.append("\(age)세 · \(Int(pct))퍼센타일 — 값이 남아 있을 때 정리합니다")
            } else {
                verdict = .fringe
                reasons.append("\(Int(pct))퍼센타일 — 뎁스로는 쓰지만 갈아 끼울 수 있는 자리입니다")
            }

            if expiring && verdict != .extend {
                reasons.append("계약 \(months ?? 0)개월 — 지금이 이적료를 받을 마지막 시점입니다")
            }
            if p.weeklyWage >= 150_000 && pct < 60 {
                reasons.append("주급 £\(p.weeklyWage / 1000)k — 기여에 비해 많습니다")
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

        // **약점이 없는 자리도 본다.**
        //
        // 예전에는 `analysis.concerns` 만 돌았다. 그러면 스쿼드가 좋을수록 화면이 비고,
        // 열한 자리가 다 평균 위인 세이브에서는 후보가 **구조적으로 0명**이다. 발굴이
        // 이 앱의 일인데 잘하고 있을 때 아무 말도 못 하는 셈이었다.
        //
        // 기준선은 그대로다 — 우리 주전보다 `minimumImprovement` 만큼 나아야 후보다.
        // 강한 자리에서는 그 선을 넘는 선수가 애초에 드물어서 목록이 넘치지 않는다.
        // 약점을 메우는 후보인지 아닌지는 **순위가 아니라 표시**로 간다(순위는 개선 폭 합 하나).
        let flagged = Set(analysis.concerns.map(\.position))
        let ordered = analysis.concerns + analysis.reports.filter { !flagged.contains($0.position) }

        // 자리마다 11만 명을 다시 거르지 않는다. 자리와 무관한 조건은 한 번만 본다.
        let eligible = snapshot.players.filter { p in
            !ownIDs.contains(p.id)
                && p.squadNumber != nil
                && p.teamKind?.isFirstTeam != false
                && (allowBiggerClubs || p.clubReputation <= reputation)
        }

        for report in ordered {
            let role = report.role
            let b = bench(role)
            let current = report.starter?.rating.score ?? 0
            let pool = eligible.filter { $0.familiarity(report.position).isPlayable }
            // 오늘 기준으로만 거르면 **장기 자산이 목록에 오르지도 못한다** — 스무 살짜리는
            // 지금 우리 주전보다 못한 것이 정상이다. 오늘이든 성장 후든 한 번이라도 기준을
            // 넘는 선수를 후보에 올리고, 어느 쪽인지는 `fitness`가 말한다.
            let ranked = pool
                .map { p -> (Player, Double) in (p, p.rating(for: role).score) }
                .filter { p, today in
                    if today >= current + minimumImprovement { return true }
                    guard let age = snapshot.age(of: p), age <= 23 else { return false }
                    return p.projectedRating(for: role, using: curve, age: age).score
                        >= current + minimumImprovement
                }
                .sorted { $0.1 > $1.1 }
                .prefix(targetsPerPosition * 4)

            // 이 자리 주전이 몇 살인가 — 서른을 넘겼으면 나이도 함께 고쳐야 할 문제다.
            let starterAge = report.starter.flatMap { snapshot.age(of: $0.player) }

            var kept = 0
            for (p, score) in ranked where kept < targetsPerPosition {
                let age = snapshot.age(of: p)
                var projected: Double?
                if let age, age <= 23 {
                    let then = p.projectedRating(for: role, using: curve, age: age).score
                    if then > score { projected = then }
                }

                // 오늘과 앞으로를 따로 잰다. 평균을 내면 두 질문이 뭉개진다.
                let bar = current + minimumImprovement
                func scoreIn(_ years: Int) -> Double {
                    p.projectedRating(for: role, in: years, age: age,
                                      growth: curve, aging: aging).score
                }
                let nowGood = score >= bar
                // 언제부터 기준선을 넘는가 — 다만 그때까지 뛰고 있어야 뜻이 있다.
                // 3년으로 못 박으면 열여섯 살은 원천적으로 걸러진다(도달점이 스물넷 언저리다).
                let careerYears = careers.expectedRemainingYears(
                    at: age ?? 24, group: PositionGroup(report.position))
                var from: Int? = nowGood ? 0 : nil
                if from == nil {
                    for y in 1...6 where from == nil {
                        if scoreIn(y) >= bar && careerYears >= Double(y) { from = y }
                    }
                }
                let laterGood = (from ?? 0) > 0
                let fitness: Fitness = nowGood && laterGood ? .both : (nowGood ? .now : .later)

                // 몇 해나 쓸 수 있는가 — 우리 최고보다 나은 마지막 해.
                // **커리어가 먼저 끝난다.** 속성만 보면 서른여덟도 여섯 해를 버티는 것으로
                // 나오는데, 그 나이의 기대 잔여 연수는 한 해다. 둘 중 짧은 쪽이 답이다.
                let careerLeft = Int(careerYears.rounded())
                var useful: Int? = nil
                for y in 0...6 where scoreIn(y) >= bar { useful = y }
                useful = useful.map { min($0, careerLeft) }
                if useful == 6 { useful = nil }   // 그 너머는 추정이 무의미하다

                // 서른 넘은 주전 자리에 서른 넘은 선수를 넣으면 문제를 미룬 것이다.
                let solves = !((starterAge ?? 0) >= 30 && (age ?? 0) >= 29)
                let verdict = (registration != nil && today != nil)
                    ? registration!.verdict(signing: p, on: today!)
                    : nil
                let left = today.flatMap { d in p.contractExpiry.map { monthsBetween(d, $0) } }
                targets.append(Target(player: p, age: age, positions: [report.position], role: role,
                                      score: score, percentile: b.percentile(of: score),
                                      improvement: score - current, projected: projected,
                                      monthsLeftOnContract: left, registration: verdict,
                                      fitness: fitness, usefulYears: useful, betterFromYear: from,
                                      solvesSuccession: solves,
                                      fillsWeakness: flagged.contains(report.position)))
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
                    improvement: better.improvement,
                    // 두 자리를 덮으면 두 자리에서 얻는 만큼을 얻는다.
                    totalImprovement: better.totalImprovement + other.improvement,
                    projected: better.projected,
                    monthsLeftOnContract: better.monthsLeftOnContract,
                    registration: better.registration, fitness: better.fitness,
                    usefulYears: better.usefulYears, betterFromYear: better.betterFromYear,
                    solvesSuccession: better.solvesSuccession,
                    // 한 자리라도 약점을 메우면 약점을 메우는 후보다.
                    fillsWeakness: better.fillsWeakness || other.fillsWeakness)
            } else {
                merged[t.player.id] = t
                order.append(t.player.id)
            }
        }
        // 덮는 자리들에서 얻는 개선 폭의 합으로 줄을 세운다. 자리 수는 그 자체로 우선하지
        // 않고, 실제로 가져오는 만큼만 값어치를 갖는다.
        self.incoming = order.compactMap { merged[$0] }
            .sorted { $0.totalImprovement > $1.totalImprovement }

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
