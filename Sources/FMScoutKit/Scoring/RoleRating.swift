import Foundation

/// How well a player fits a role, on a scale the user can read.
public struct RoleRating: Sendable, Comparable {
    public let role: Role
    /// 0...100. Zero is every relevant attribute at 1, one hundred is every one at 20 —
    /// so the number means the same thing across roles and can be compared directly.
    public let score: Double
    /// How natural the position is for this player; a brilliant fit at a position he cannot
    /// play is not a fit at all, so callers should read the two together.
    public let familiarity: Familiarity

    /// The score after positional familiarity is taken into account. A player who is only
    /// "competent" somewhere gives up some of what the attributes promise.
    public var effectiveScore: Double { score * familiarity.efficiency }

    public static func < (a: RoleRating, b: RoleRating) -> Bool { a.score < b.score }
    public static func == (a: RoleRating, b: RoleRating) -> Bool { a.score == b.score }
}

extension Familiarity {
    /// What share of a player's ability actually survives being played out of position.
    var efficiency: Double {
        switch self {
        case .natural: 1.00
        case .accomplished: 0.95
        case .competent: 0.88
        case .unconvincing: 0.75
        case .awkward: 0.60
        case .none: 0.40
        }
    }
}

public extension Player {
    /// Weighted, normalised fit for one role.
    ///
    /// Uses the raw 1...100 values rather than the displayed 1...20 — FM keeps fifths of a
    /// point and throwing them away costs real resolution when ranking sixty thousand players.
    func rating(for role: Role) -> RoleRating {
        RoleRating(role: role, score: score(for: role), familiarity: familiarity(for: role))
    }

    /// 0...100 점수만. 가중치와 만점은 역할이 만들어질 때 이미 계산돼 있다.
    ///
    /// 이 함수는 검색 한 번에 수백만 번 불린다 — 배열을 만들지 않는다.
    func score(for role: Role) -> Double {
        guard role.possible > 0 else { return 0 }
        var earned = 0.0
        for t in role.terms {
            // raw is 5...100 for a displayed 1...20, so shift to a 0-based scale first
            earned += t.weight * max(0, Double(rawAttributes[t.index]) - 5)
        }
        return (earned / role.possible) * 100
    }

    /// 역할이 요구하는 자리들 중 가장 잘 소화하는 정도.
    func familiarity(for role: Role) -> Familiarity {
        var best = -1
        for i in role.positionIndices where positionRatings[i] > best {
            best = positionRatings[i]
        }
        return best < 0 ? .none : Familiarity(rating: best)
    }

    /// Every role this player is at least competent to fill, best first.
    ///
    /// **In-possession roles by default.** FM26's out-of-possession roles are defined over two or
    /// three attributes, so a player scores near the top of them on very little — asked for a
    /// best role across both sets, half the squad comes back as a Tracking Winger. The defensive
    /// phase is a real question, but it is a *separate* one: ask it with `phase: .outOfPossession`.
    func ratings(minimum: Familiarity = .competent,
                 phase: Role.Phase = .inPossession) -> [RoleRating] {
        Role.all(in: phase)
            .map { rating(for: $0) }
            .filter { $0.familiarity >= minimum }
            .sorted { $0.effectiveScore > $1.effectiveScore }
    }

    /// The role that gets the most out of this player, in one phase of play.
    ///
    /// 가장 나은 하나만 필요하므로 줄을 세우지 않는다. 예전에는 `ratings(...).first`였는데,
    /// 그 한 줄이 선수마다 배열을 넷(거르기·매핑·거르기·정렬) 만들었다. 이 함수는 검색과
    /// 이적 계획이 6만 8천 명에게 부르는 것이라 그 값이 그대로 초 단위로 나온다.
    func bestRole(minimum: Familiarity = .competent,
                  phase: Role.Phase = .inPossession) -> RoleRating? {
        var best: RoleRating?
        for role in Role.all(in: phase) {
            let fam = familiarity(for: role)
            guard fam >= minimum else { continue }
            let rating = RoleRating(role: role, score: score(for: role), familiarity: fam)
            if rating.effectiveScore > (best?.effectiveScore ?? -1) { best = rating }
        }
        return best
    }
}

/// A comparison pool: how good does a score have to be to count as good *here*?
///
/// An absolute score means nothing on its own — 62 is a poor centre-back in Serie A and an
/// excellent one in Serie C. Every judgement in this app is a percentile against the league
/// the user actually plays in.
public struct Benchmark: Sendable {
    public let role: Role
    public let league: String
    /// Sorted ascending, so a percentile is a binary search away.
    private let scores: [Double]

    init(role: Role, league: String, scores: [Double]) {
        self.role = role
        self.league = league
        self.scores = scores
    }

    /// Each club's first-team squad. Two filters, because they catch different things.
    ///
    /// **Team kind** removes reserve and age-group *sides* outright — Juventus Next Gen is its
    /// own team (id 17244, reputation 3380, kind 3) and has no business setting the standard a
    /// Serie A player is judged against. FM records this, so nothing is inferred. Dumps written
    /// before FMProbe 1.17 lack it and skip this step.
    ///
    /// **Wage rank** then caps what remains, because team kind cannot see *inside* a squad:
    /// Newcastle register seventy-five players against their senior team, all of kind 0, most of
    /// them academy. Academies sit at a flat token wage — £305 at several English clubs against
    /// £50,000 to £300,000 in the first team — so the split is stark.
    ///
    /// Rank rather than a share of the top wage: at 5% of Manchester United's top wage, Kobbie
    /// Mainoo fails to qualify for Manchester United's first team. Thirty rather than
    /// twenty-five, because at twenty-five Mainoo and Adžić — young first-teamers on modest
    /// deals — drop out. Across 966 squads this yields 18 to 30 players every time.
    ///
    /// Neither filter is an ability test, deliberately: selecting the pool by ability and then
    /// measuring ability percentiles against it is circular, and it keeps calling a promoted
    /// youngster a youth player no matter how good he gets.
    static func firstTeams(_ players: [Player], size: Int = 30) -> [Player] {
        Dictionary(grouping: players, by: \.teamID)
            .values
            .flatMap { squad -> [Player] in
                if let kind = squad.first?.teamKind, !kind.isFirstTeam { return [] }
                // Team kind is not enough on its own. A club whose B side plays in a competition
                // this save never loaded registers it against the senior team, which is how
                // Barcelona ends up with fifty-three "first teamers" and Real Madrid with forty.
                // The squad list settles it, so prefer it wherever the dump carries one.
                let confirmed = squad.filter { $0.squadListConfirmed == true }
                let squad = confirmed.isEmpty ? squad : confirmed
                // A few competitions carry no wages at all; there, ability is all that is left.
                let ranked = squad.contains { $0.weeklyWage > 0 }
                    ? squad.sorted { $0.weeklyWage > $1.weeklyWage }
                    : squad.sorted { $0.currentAbility > $1.currentAbility }
                return Array(ranked.prefix(size))
            }
    }

    /// - Parameter registeredOnly: keep only players holding a shirt number, before the pool is
    ///   trimmed to each club's first team. Both filters matter: numbers drop the unregistered,
    ///   wage rank drops the academy.
    public init(role: Role, league: String, players: [Player],
                minimumFamiliarity: Familiarity = .competent,
                registeredOnly: Bool = true) {
        let pool = players.filter {
            $0.league == league && (!registeredOnly || $0.squadNumber != nil)
        }
        self.init(role: role, league: league,
                  scores: Self.firstTeams(pool)
                      .map { $0.rating(for: role) }
                      .filter { $0.familiarity >= minimumFamiliarity }
                      .map(\.score)
                      .sorted())
    }

    public var sampleSize: Int { scores.count }

    /// Share of the pool this score beats, 0...100.
    public func percentile(of score: Double) -> Double {
        guard !scores.isEmpty else { return 0 }
        var lo = 0, hi = scores.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if scores[mid] < score { lo = mid + 1 } else { hi = mid }
        }
        return Double(lo) / Double(scores.count) * 100
    }

    /// The score sitting at a given percentile — useful for "what would it take to start here".
    public func score(atPercentile p: Double) -> Double {
        guard !scores.isEmpty else { return 0 }
        let i = min(scores.count - 1, max(0, Int(p / 100 * Double(scores.count))))
        return scores[i]
    }

    public var median: Double { score(atPercentile: 50) }
}
