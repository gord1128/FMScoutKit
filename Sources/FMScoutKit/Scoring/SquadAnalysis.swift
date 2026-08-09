import Foundation

/// What the squad looks like at one position, measured against the league.
public struct PositionReport: Sendable {
    public let position: Position
    public let role: Role
    /// Squad members who can fill it, best first.
    public let options: [(player: Player, rating: RoleRating, percentile: Double)]
    /// Where the league's own median sits, so "weak" means weak *here*.
    public let leagueMedian: Double
    public let sampleSize: Int

    public var starter: (player: Player, rating: RoleRating, percentile: Double)? { options.first }
    public var depth: Int { options.count }

    /// A position is a problem when the best available player is below the league's median —
    /// the user would be fielding someone a typical rival would drop.
    public var isWeak: Bool { (starter?.percentile ?? 0) < 50 }

    /// Thin cover is its own risk even when the starter is good.
    public var isThin: Bool { depth < 2 }

    /// Set by ``SquadAnalysis`` once every position is known: this slot is well below the
    /// standard the rest of the squad sets. A club whose weakest link is the league's 54th
    /// percentile while everything else is above the 90th does not have a "fine" left-back —
    /// it has its next signing. League median alone cannot see that.
    public internal(set) var isRelativeWeakness = false

    public var verdict: Verdict {
        guard let s = starter else { return .missing }
        if s.percentile < 50 { return .weak }
        if isRelativeWeakness { return .lagging }
        switch s.percentile {
        case 80...: return isThin ? .strongButThin : .strong
        default: return isThin ? .adequateButThin : .adequate
        }
    }

    public enum Verdict: String, Sendable {
        case strong, strongButThin, adequate, adequateButThin, lagging, weak, missing
        public var koreanName: String {
            switch self {
            case .strong: "강점"
            case .strongButThin: "강하지만 얇음"
            case .adequate: "무난"
            case .adequateButThin: "무난하지만 얇음"
            case .lagging: "스쿼드 대비 처짐"
            case .weak: "약점"
            case .missing: "공백"
            }
        }
        public var needsAttention: Bool {
            self == .weak || self == .missing || self == .lagging
                || self == .strongButThin || self == .adequateButThin
        }
    }
}

/// The whole squad, position by position, benchmarked against the league it plays in.
public struct SquadAnalysis: Sendable {
    public let team: ManagedTeam
    /// Who these percentiles are against — a report is meaningless without it.
    public let scope: BenchmarkScope
    public let reports: [PositionReport]

    /// Everything worth raising with the user, most urgent first: gaps before weaknesses,
    /// weaknesses before thin cover.
    public var concerns: [PositionReport] {
        reports.filter { $0.verdict.needsAttention }
               .sorted { rank($0.verdict) < rank($1.verdict) }
    }

    public var strengths: [PositionReport] {
        reports.filter { $0.verdict == .strong }
               .sorted { ($0.starter?.percentile ?? 0) > ($1.starter?.percentile ?? 0) }
    }

    private func rank(_ v: PositionReport.Verdict) -> Int {
        switch v {
        case .missing: 0; case .weak: 1; case .lagging: 2
        case .adequateButThin: 3; case .strongButThin: 4
        case .adequate: 5; case .strong: 6
        }
    }

    /// Build the report. Benchmarks come from the same league the squad competes in, which is
    /// the only comparison that answers "should I sign someone".
    ///
    /// - Parameter positions: which slots to judge. Sweeper is excluded by default because
    ///   nobody fields one, and it would otherwise show up as a permanent gap.
    /// - Parameter scope: who to measure against. Defaults to the user's own league, which is
    ///   the honest baseline; ``BenchmarkScope/peers(of:reputation:band:)`` answers the sharper
    ///   question a club chasing honours actually has.
    /// - Parameter tactic: 사용자가 실제로 쓰는 전술. 주면 **그 전술이 그 자리에 시키는
    ///   역할**로 재고, 전술이 쓰지 않는 자리는 아예 보지 않는다 — 스리백을 쓰는 사람에게
    ///   풀백이 비었다고 말하는 건 진단이 아니라 잡음이다.
    public init(snapshot: Snapshot,
                scope: BenchmarkScope? = nil,
                tactic: Tactic? = nil,
                positions: [Position]? = nil) {
        self.team = snapshot.me
        let squad = snapshot.squad
        let scope = scope ?? .league(snapshot.me.league)
        self.scope = scope
        let positions = positions
            ?? tactic?.positions
            ?? Position.allCases.filter { $0 != .sw }
        var out = [PositionReport]()

        for pos in positions {
            let role = tactic?.role(for: pos) ?? Role.primary(for: pos)
            let bench = Benchmark(role: role, scope: scope, players: snapshot.players)
            let options = squad
                .filter { $0.familiarity(pos).isPlayable }
                .map { p -> (Player, RoleRating, Double) in
                    let r = p.rating(for: role)
                    return (p, r, bench.percentile(of: r.score))
                }
                .sorted { $0.1.effectiveScore > $1.1.effectiveScore }
            out.append(PositionReport(position: pos, role: role, options: options,
                                      leagueMedian: bench.median, sampleSize: bench.sampleSize))
        }
        // A position lags when it sits far below what the rest of this squad manages. Twenty
        // percentile points is wide enough that ordinary variation does not trip it, and narrow
        // enough to catch the one slot a title-chasing side actually needs to fix.
        let filled = out.compactMap { $0.starter?.percentile }.sorted()
        if filled.count >= 4 {
            let squadMedian = filled[filled.count / 2]
            for i in out.indices {
                guard let p = out[i].starter?.percentile else { continue }
                out[i].isRelativeWeakness = p < squadMedian - 20 && p < 80
            }
        }
        self.reports = out
    }
}
