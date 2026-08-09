import Foundation

/// What changed between two reads of the save.
///
/// This is the payoff for reading live memory instead of exporting a file. A single dump can say
/// who is good; only two dumps can say **who got better**, which is the question that decides
/// whether a nineteen-year-old is worth a place next season. It is also the intake radar: a newgen
/// who did not exist at the last read is, by definition, new.
///
/// Players are matched by FM's unique person ID, never by name. There are two Bremers and four
/// Conceições in this database, and matching on names would silently attribute one player's growth
/// to another.
public struct SnapshotDiff: Sendable {
    public let from: FMDate?
    public let to: FMDate?
    /// In-game days between the two reads. Growth means nothing without knowing over how long.
    public let daysApart: Int?
    /// Whose changes were measured — the club, when scoped to one.
    public let scope: String?

    public let improved: [Change]
    public let declined: [Change]
    /// Players present in the newer read and absent from the older one. At a club, this is the
    /// youth intake; across the database it is every newgen.
    public let arrivals: [Player]
    /// Present before, gone now — retirements, or players the database no longer carries.
    public let departures: [Player]
    public let moves: [Move]

    public struct Change: Sendable {
        public let player: Player
        public let age: Int?
        /// The role measured, taken from the newer read so the comparison is like for like.
        public let role: Role
        public let before: Double
        public let after: Double
        public let currentAbilityBefore: Int
        public let currentAbilityAfter: Int
        /// Which attributes moved, largest first, in displayed 1–20 points.
        public let attributes: [(attribute: Attribute, before: Int, after: Int)]

        public var delta: Double { after - before }
        public var abilityDelta: Int { currentAbilityAfter - currentAbilityBefore }
    }

    public struct Move: Sendable {
        public let player: Player
        public let fromClub: String?
        public let toClub: String?
    }
}

public extension SnapshotDiff {
    /// - Parameters:
    ///   - club: restrict to one club's players. Defaults to the club being managed in the newer
    ///     read — scoring sixty-eight thousand players twice takes seconds and almost nobody wants
    ///     the whole database. Pass `nil` explicitly for everyone.
    ///   - minimumDelta: role-score movement below this is noise from rounding and is dropped.
    init(from older: Snapshot, to newer: Snapshot,
         club: String?? = .some(nil), minimumDelta: Double = 0.1) {
        let scopeClub: String? = {
            if case .some(let inner) = club { return inner ?? newer.me.club }
            return nil
        }()
        self.scope = scopeClub
        self.from = older.date
        self.to = newer.date
        self.daysApart = {
            guard let a = older.date?.date, let b = newer.date?.date else { return nil }
            return Calendar(identifier: .gregorian).dateComponents([.day], from: a, to: b).day
        }()

        func inScope(_ p: Player) -> Bool {
            guard let c = scopeClub else { return true }
            return p.club == c || p.parentClub == c
        }

        let before = Dictionary(older.players.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let after = Dictionary(newer.players.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var changes = [Change]()
        var moves = [Move]()
        for p in newer.players where inScope(p) {
            guard let old = before[p.id] else { continue }
            if old.club != p.club {
                moves.append(Move(player: p, fromClub: old.club, toClub: p.club))
            }
            guard let rating = p.bestRole() else { continue }
            let role = rating.role
            let was = old.rating(for: role).score
            let now = rating.score
            guard abs(now - was) >= minimumDelta || old.currentAbility != p.currentAbility else { continue }

            let moved = Attribute.allCases.compactMap { a -> (Attribute, Int, Int)? in
                let b = old.value(a), n = p.value(a)
                return b == n ? nil : (a, b, n)
            }.sorted { abs($0.2 - $0.1) > abs($1.2 - $1.1) }

            changes.append(Change(player: p, age: newer.age(of: p), role: role,
                                  before: was, after: now,
                                  currentAbilityBefore: old.currentAbility,
                                  currentAbilityAfter: p.currentAbility,
                                  attributes: moved))
        }
        // 클럽을 옮긴 선수는 이전 스냅샷 기준으로도 잡아야 한다 — 나갔으면 지금 소속이 우리가 아니다.
        if scopeClub != nil {
            for old in older.players where inScope(old) {
                guard let now = after[old.id], !inScope(now), old.club != now.club else { continue }
                moves.append(Move(player: now, fromClub: old.club, toClub: now.club))
            }
        }

        self.improved = changes.filter { $0.delta > 0 }.sorted { $0.delta > $1.delta }
        self.declined = changes.filter { $0.delta < 0 }.sorted { $0.delta < $1.delta }
        self.arrivals = newer.players.filter { inScope($0) && before[$0.id] == nil }
            .sorted { $0.currentAbility > $1.currentAbility }
        self.departures = older.players.filter { inScope($0) && after[$0.id] == nil }
            .sorted { $0.currentAbility > $1.currentAbility }
        self.moves = moves
    }

    /// Nothing moved at all — usually because the two reads are the same in-game day.
    var isEmpty: Bool {
        improved.isEmpty && declined.isEmpty && arrivals.isEmpty
            && departures.isEmpty && moves.isEmpty
    }
}
