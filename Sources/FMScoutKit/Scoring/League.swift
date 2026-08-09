import Foundation

/// What a competition is actually like to play in.
///
/// Measured per **club** rather than per player. Aggregating over players silently weights a
/// league by squad size — reserve and youth sides register under the same competition, so the
/// Premier League shows up with a thousand "registered" players and a median ability of 96,
/// which describes its academies rather than its football.
public struct LeagueProfile: Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public let clubCount: Int
    /// Prestige: the median reputation of the clubs in it.
    public let medianClubReputation: Double
    public let topClubReputation: Double
    /// Playing standard: median ability of the strongest quarter of its players. The median of
    /// *everyone* is diluted by academy squads; the top quarter is who actually takes the field.
    public let standard: Double

    /// Standard relative to another league — 1.10 means "about ten percent stronger".
    public func strength(relativeTo other: LeagueProfile) -> Double {
        other.standard > 0 ? standard / other.standard : 1
    }
}

/// Every competition in the loaded database, profiled.
public struct LeagueTable: Sendable {
    private let byName: [String: LeagueProfile]

    /// - Parameter minimumClubs: competitions below this are regional or amateur tiers whose
    ///   numbers say more about how many teams got loaded than about their level.
    public init(players: [Player], minimumClubs: Int = 8) {
        var reps = [String: [String: Double]]()      // league → club → reputation
        var abilities = [String: [Int]]()
        for p in players {
            guard let lg = p.league, let club = p.club else { continue }
            reps[lg, default: [:]][club] = Double(p.clubReputation)
            abilities[lg, default: []].append(p.currentAbility)
        }
        var out = [String: LeagueProfile]()
        for (lg, clubs) in reps where clubs.count >= minimumClubs {
            let r = clubs.values.sorted()
            let ca = (abilities[lg] ?? []).sorted(by: >)
            let core = Array(ca.prefix(max(20, ca.count / 4)))
            guard !core.isEmpty else { continue }
            out[lg] = LeagueProfile(
                name: lg,
                clubCount: clubs.count,
                medianClubReputation: r[r.count / 2],
                topClubReputation: r.last ?? 0,
                standard: Double(core[core.count / 2]))
        }
        self.byName = out
    }

    public subscript(league: String) -> LeagueProfile? { byName[league] }
    public var all: [LeagueProfile] { Array(byName.values) }

    /// Strongest first, by playing standard.
    public func ranked() -> [LeagueProfile] {
        all.sorted { $0.standard > $1.standard }
    }

    /// The strongest `n` competitions — a sensible scouting horizon for a big club.
    public func top(_ n: Int) -> [LeagueProfile] { Array(ranked().prefix(n)) }
}

/// Who a player is being measured against.
///
/// The default used to be "everyone in my league", which quietly answers the wrong question.
/// A title-chasing side is not deciding whether it is better than a relegation candidate; it is
/// deciding whether it is better than the clubs it is actually racing. Comparing Juventus to all
/// of Serie A puts it in the ninetieth percentile nearly everywhere and hides the one position
/// worth fixing.
public struct BenchmarkScope: Sendable {
    public let label: String
    let includes: @Sendable (Player) -> Bool

    public init(label: String, includes: @escaping @Sendable (Player) -> Bool) {
        self.label = label
        self.includes = includes
    }

    /// Everyone registered in one competition.
    public static func league(_ name: String) -> BenchmarkScope {
        BenchmarkScope(label: name) { $0.league == name && $0.squadNumber != nil }
    }

    /// Clubs of comparable standing, wherever they play — the sides you are actually competing
    /// with for a place in the table and for signatures.
    public static func peers(of team: ManagedTeam, reputation: Int,
                             band: Double = 0.15) -> BenchmarkScope {
        let lo = Double(reputation) * (1 - band), hi = Double(reputation) * (1 + band)
        return BenchmarkScope(label: "명성 \(Int(lo))~\(Int(hi)) 클럽") { p in
            p.squadNumber != nil && Double(p.clubReputation) >= lo
                && Double(p.clubReputation) <= hi
        }
    }

    public static func leagues(_ names: Set<String>, label: String) -> BenchmarkScope {
        BenchmarkScope(label: label) { p in
            p.squadNumber != nil && p.league.map(names.contains) == true
        }
    }

    /// The strongest competitions in the database.
    public static func elite(_ table: LeagueTable, count: Int = 8) -> BenchmarkScope {
        let names = Set(table.top(count).map(\.name))
        return .leagues(names, label: "상위 \(count)개 리그")
    }
}

public extension Benchmark {
    /// Build against an explicit scope rather than a bare league name.
    init(role: Role, scope: BenchmarkScope, players: [Player],
         minimumFamiliarity: Familiarity = .competent) {
        self.init(role: role, league: scope.label,
                  scores: Benchmark.firstTeams(players.filter(scope.includes))
                      .map { $0.rating(for: role) }
                      .filter { $0.familiarity >= minimumFamiliarity }
                      .map(\.score)
                      .sorted())
    }
}
