import Foundation

/// One player as read out of FM's live memory.
///
/// **Potential ability is deliberately not public.** The whole reason this project reads
/// memory instead of exporting a CSV is that the user must never see PA while playing, so
/// `potentialAbility` stays `internal`: the scoring engine inside this module can weigh it,
/// and the app — a separate module — cannot render it even by accident. Everything the user
/// reads is derived from it, never the number itself.
public struct Player: Identifiable, Sendable {
    public let id: UInt32                 // FM's unique person ID
    public let firstName: String
    public let lastName: String
    public let commonName: String?
    public let nationality: String?

    public let currentAbility: Int
    let potentialAbility: Int             // internal by design — never render this

    public let heightCM: Int
    public let condition: Int             // 0...10000
    public let currentReputation: Int
    public let worldReputation: Int
    public let homeReputation: Int
    public let guideValue: Int            // GBP
    public let transferValue: Int         // GBP
    public let birthDate: FMDate?
    public let isFemale: Bool

    public let club: String?
    public let clubCode: String?
    public let league: String?
    public let clubReputation: Int
    /// The club that owns his contract, when it is not the club he turns out for — which is
    /// exactly what a loan is. `nil` for everyone else.
    public let parentClub: String?
    public let teamID: UInt32
    /// What kind of side the player's team is. FM records this, so first team, reserves and
    /// youth never have to be inferred from wages or ability. `nil` for dumps written before
    /// FMProbe 1.17, where ``Benchmark/firstTeams(_:size:)`` falls back to wage rank.
    public let teamKind: TeamKind?
    /// Whether the club's own squad list names this player.
    ///
    /// A club whose lower sides play in competitions the save never loaded registers them against
    /// the senior team, so team kind alone puts fifty-three players in Barcelona's first team and
    /// forty in Real Madrid's. Walking the squad list instead answers who is actually in it —
    /// twenty-seven and none. `nil` for dumps written before FMProbe 1.23.
    public let squadListConfirmed: Bool?
    public let weeklyWage: Int            // GBP
    public let contractExpiry: FMDate?
    public let squadNumber: Int?          // nil when unregistered (FM stores 255)

    /// Raw 1...100 values, indexed by ``Attribute``/``HiddenAttribute``/``Foot`` raw values.
    public let rawAttributes: [Int]
    /// Positional familiarity 0...20, indexed by ``Position``.
    public let positionRatings: [Int]
    /// Personality traits 1...20, indexed by ``Personality``.
    public let personalityValues: [Int]

    // ── attribute access ────────────────────────────────────────────────────

    /// Displayed value, 1...20 — what FM shows.
    public func value(_ a: Attribute) -> Int { displayed(rawAttributes[a.rawValue]) }
    public func value(_ a: HiddenAttribute) -> Int { displayed(rawAttributes[a.rawValue]) }
    public func value(_ f: Foot) -> Int { displayed(rawAttributes[f.rawValue]) }
    public func value(_ p: Personality) -> Int { personalityValues[p.rawValue] }

    /// Full precision, 1.0...20.0. FM keeps fifths of a point internally.
    public func precise(_ a: Attribute) -> Double { Double(rawAttributes[a.rawValue]) / 5 }

    public func raw(_ a: Attribute) -> Int { rawAttributes[a.rawValue] }

    private func displayed(_ raw: Int) -> Int {
        raw <= 0 ? 1 : min(20, max(1, Int((Double(raw) / 5).rounded())))
    }

    // ── positions ───────────────────────────────────────────────────────────

    public func familiarity(_ p: Position) -> Familiarity {
        Familiarity(rating: positionRatings[p.rawValue])
    }

    /// Positions the player can actually fill, best first.
    public var playablePositions: [Position] {
        Position.allCases
            .filter { familiarity($0).isPlayable }
            .sorted { positionRatings[$0.rawValue] > positionRatings[$1.rawValue] }
    }

    public var bestPosition: Position? { playablePositions.first }

    public var isGoalkeeper: Bool { familiarity(.gk).isPlayable }

    // ── identity ────────────────────────────────────────────────────────────

    /// What to call the player: FM's common name when it has one, otherwise first + last.
    public var displayName: String {
        if let c = commonName, !c.isEmpty { return c }
        return [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
    }

    public var fullName: String {
        [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
    }

    public func age(on date: FMDate) -> Int? {
        guard let dob = birthDate else { return nil }
        var years = date.year - dob.year
        if date.dayOfYear < dob.dayOfYear { years -= 1 }
        return years
    }

    public var preferredFoot: Foot {
        value(.right) >= value(.left) ? .right : .left
    }

    public var isTwoFooted: Bool { value(.left) >= 16 && value(.right) >= 16 }
}

/// Which side of a club a team is.
///
/// Verified against two Juventus teams: the senior side (id 881, reputation 8450) reports 0,
/// Next Gen (id 17244, reputation 3380) reports 3. Anything from ten upward is an age-group
/// side. Reading this beats every proxy — a wage rule is a cap on squad size, not an answer to
/// "is this a first-team player", and an ability rule is circular when the pool it builds is
/// then used to judge ability.
public enum TeamKind: Sendable, Hashable {
    case firstTeam
    case reserves
    case youth(Int)

    public init?(raw: Int) {
        switch raw {
        case 0: self = .firstTeam
        case 1...9: self = .reserves
        case 10...: self = .youth(raw)
        default: return nil          // -1 = 팀을 못 읽음
        }
    }

    public var isFirstTeam: Bool { self == .firstTeam }

    public var koreanName: String {
        switch self {
        case .firstTeam: "1군"
        case .reserves: "리저브"
        case .youth: "유스"
        }
    }
}

/// FM packs dates as `year << 16 | dayOfYear`, with the day in the low **9** bits —
/// the upper bits of the low half are not part of the day. Verified against Bremer:
/// `0x07CD004D` = 1997 day 77 = 18 March 1997.
public struct FMDate: Sendable, Hashable, Comparable, CustomStringConvertible {
    public let year: Int
    public let dayOfYear: Int

    public init?(packed: UInt32) {
        let y = Int(packed >> 16), d = Int(packed & 0x1FF)
        guard y > 1800, y < 2200, d >= 1, d <= 366 else { return nil }
        self.year = y
        self.dayOfYear = d
    }

    public var dateComponents: DateComponents {
        var c = DateComponents()
        c.year = year
        c.day = dayOfYear
        return c
    }

    public var date: Date? {
        var c = DateComponents(); c.year = year; c.month = 1; c.day = 1
        guard let jan1 = Calendar(identifier: .gregorian).date(from: c) else { return nil }
        return Calendar(identifier: .gregorian).date(byAdding: .day, value: dayOfYear - 1, to: jan1)
    }

    public var description: String {
        guard let d = date else { return "\(year)-\(dayOfYear)" }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = Calendar(identifier: .gregorian)
        return f.string(from: d)
    }

    public static func < (a: FMDate, b: FMDate) -> Bool {
        (a.year, a.dayOfYear) < (b.year, b.dayOfYear)
    }
}
