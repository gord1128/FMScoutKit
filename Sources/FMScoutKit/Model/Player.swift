import Foundation

/// One player as read out of FM's live memory.
///
/// **Potential ability is deliberately not public.** The whole reason this project reads
/// memory instead of exporting a CSV is that the user must never see PA while playing, so
/// `potentialAbility` stays `internal`: the scoring engine inside this module can weigh it,
/// and the app — a separate module — cannot render it even by accident. Everything the user
/// reads is derived from it, never the number itself.
/// 구단이 선수를 내놓았는지. FM이 계약에 적어 두는 표시다.
///
/// **다른 구단의 관심이나 접촉이 아니다.** 그런 정보는 덤프에 없다 — 이것은 보유 구단이
/// 스스로 "팔겠다 / 빌려주겠다"고 걸어 둔 딱지라, 소문보다 확실하고 협상에 바로 쓰인다.
public enum TransferStatus: Int, Sendable, CaseIterable {
    case none = 0
    case transferListed = 1
    case loanListed = 2

    /// 덤프의 `cflag`에서 읽는다. **아래 두 비트만 본다** — 0x40 자리에 뜻을 모르는 비트가
    /// 하나 더 있고(이 세이브에서 11,904명), 그것까지 함께 읽으면 상태가 엉뚱해진다.
    public init(flags: Int) {
        self = TransferStatus(rawValue: flags & 0b11) ?? .none
    }

    public var koreanName: String? {
        switch self {
        case .none: nil
        case .transferListed: "이적 명단"
        case .loanListed: "임대 명단"
        }
    }
}

public struct Player: Identifiable, Sendable {
    public let id: UInt32                 // FM's unique person ID
    public let firstName: String
    public let lastName: String
    public let commonName: String?
    public let nationality: String?

    public let currentAbility: Int
    let potentialAbility: Int             // internal by design — never render this

    public let heightCM: Int

    /// 경기 감각. 0...10000.
    ///
    /// **예전에 이 값을 `condition`이라 불렀는데 틀렸다.** 갈라 준 것은 실측이다 —
    /// 108,668명 전체에서 최솟값이 2550이고 0 근처가 0.00%다. 한 경기도 안 뛴 선수도
    /// 전원 2550 이상이라 피로도일 수 없고, 다섯 경기 이상 뛴 선수의 81%가 9000 이상,
    /// 17.7%가 정확히 10000으로 상한에 붙는다. 훈련으로 밴드를 유지하고 주전이 100%에
    /// 붙는 경기 감각의 모양이다.
    public let matchSharpness: Int
    /// 피로도. **부호 있는 값**이고 실측 범위는 −500 ~ +577이다(0 기준의 작은 편차).
    ///
    /// 덤프는 원값(u16)을 싣고 부호는 여기서 푼다 — `sb`의 xG를 100으로 나누는 것과 같은
    /// 자리다. 부호를 안 풀면 **선수의 25%가 65,000대**로 나온다.
    ///
    /// 이름의 근거: 출전 분이 늘수록 오른다(0분 0 · 500~800분 58 · 1200분+ 72,
    /// 상관 +0.27). 같은 구간에서 ``condition``은 반대로 내려간다(9910 → 9447, 상관 −0.14).
    /// FMProbe 1.40 이전 덤프에는 없어서 0이다.
    public let fatigue: Int
    /// 컨디션. 0...10000. FMProbe 1.40 이전 덤프에는 없어서 0이다 —
    /// **그 시절 `cond`는 이것이 아니라 ``matchSharpness``였다.**
    public let condition: Int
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
    /// 구단 uid. **엠블럼 팩이 이 번호로 파일 이름을 짓는다.**
    /// 이름이 아니라 번호인 것은 팩이 그렇게 만들어져 있어서다 — 같은 구단 이름이
    /// 여러 나라에 있고, 이름은 언어에 따라 바뀐다. FMProbe 1.41 이전 덤프에는 없다.
    public let clubUid: UInt32?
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
    /// 구단이 이 선수를 내놓았는가. 소문이 아니라 **구단이 실제로 올려 둔 표시**다.
    public let transferStatus: TransferStatus

    /// Raw 1...100 values, indexed by ``Attribute``/``HiddenAttribute``/``Foot`` raw values.
    public let rawAttributes: [Int]
    /// Positional familiarity 0...20, indexed by ``Position``.
    public let positionRatings: [Int]
    /// Personality traits 1...20, indexed by ``Personality``.
    public let personalityValues: [Int]

    /// 선호 플레이. 게임이 비트맵으로 들고 있는 버릇이다. FMProbe 1.32 이전 덤프면 비어 있다.
    public let traits: [PlayerTrait]
    /// A매치 출전과 골.
    public let internationalCaps: Int
    public let internationalGoals: Int
    /// U21 대표 출전과 골.
    public let under21Caps: Int
    public let under21Goals: Int
    /// 재계약할 때 한 번에 나가는 충성 보너스(파운드). 없으면 0.
    public let loyaltyBonus: Int
    /// 계약에 딸린 에이전트 수수료(파운드). 없으면 0.
    public let agentFee: Int
    /// 계약의 종류. 유스·아마추어는 이적료 없이 데려올 수 있는 자리가 많다.
    public let contractKind: ContractKind?

    /// 이번 시즌 **구단 기록**(리그 + 컵 + 대륙, 친선과 국가대표는 빠진다).
    /// 한 경기도 안 뛰었거나 FMProbe 1.31 이전 덤프면 `nil`이다.
    ///
    /// 능력치는 선수가 무엇을 **할 수 있는지**를 말하고, 이쪽은 실제로 무엇을 **했는지**를
    /// 말한다. 둘이 갈리는 선수가 판단이 필요한 선수다.
    ///
    /// ``season(in:)`` 으로 대회별로 갈라 볼 수 있다. 이 값은 ``CompetitionKind/club`` 과 같다.
    public let season: SeasonStats?

    /// 대회 종류별 기록. 뛴 적 없는 대회는 아예 들어 있지 않다 —
    /// 0으로 채우면 "안 뛰었다"가 "못했다"로 읽힌다.
    public let seasonByCompetition: [CompetitionKind: SeasonStats]

    /// 통산 성적. FMProbe 1.36 이전 덤프이거나 기록이 없으면 `nil`.
    public let career: CareerTotals?

    /// 이 대회의 기록. 없으면 `nil`.
    public func season(in kind: CompetitionKind) -> SeasonStats? {
        kind == .club ? (season ?? seasonByCompetition[.club]) : seasonByCompetition[kind]
    }

    /// 화면에 놓을 대회별 줄 — 구단 대회를 리그·컵·대륙 순으로, 뛴 것만.
    public var clubCompetitionLines: [(CompetitionKind, SeasonStats)] {
        CompetitionKind.clubCompetitions.compactMap { k in
            season(in: k).map { (k, $0) }
        }
    }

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

    /// **주 포지션** — 숙련도가 가장 높은 자리들.
    ///
    /// 실제로 어느 자리에서 뛰었는지는 메모리에서 못 읽는다(남의 오프셋 표에도 자리별
    /// 숙련도뿐이고, 게임도 그 값을 잘 안 보여 준다). 그래서 숙련도 최고치를 주 포지션의
    /// 대신으로 쓴다.
    ///
    /// **같은 값이 여럿이면 전부 준다.** 임의로 하나를 고르면 두 자리를 다 보는 선수가
    /// 한쪽 표에서 통째로 사라진다.
    public var mainPositions: [Position] {
        let playable = playablePositions
        guard let top = playable.map({ positionRatings[$0.rawValue] }).max() else { return [] }
        return playable.filter { positionRatings[$0.rawValue] == top }
    }

    public var isGoalkeeper: Bool { familiarity(.gk).isPlayable }

    // ── 어느 풀에 드는 선수인가 ───────────────────────────────────────────────

    /// 1군에 등록된 선수. 벤치마크와 영입 후보의 **기본 경계**다.
    ///
    /// 두 조건이 서로 다른 것을 잡는다. 팀 유형은 아래 팀 자체를 걷어내고, 등번호는 1군
    /// 안에서 등록되지 않은 선수를 걷어낸다. 여섯 군데에 같은 두 줄이 흩어져 있던 것을
    /// 이름 하나로 모았다 — 경계를 옮길 때 한 군데만 고쳐서는 안 되기 때문이다.
    public var isSeniorRegistered: Bool { squadNumber != nil && teamKind?.isFirstTeam != false }

    /// 구단의 아래 팀 선수 — 리저브와 나이대 팀. 등번호는 대개 없다(우리 33명 중 28명).
    ///
    /// 팀 유형을 못 읽은 덤프(FMProbe 1.17 이전)는 `false`다. 모르는 것을 유스로 넣으면
    /// 1군 선수가 유스 목록에 섞인다.
    public var isAcademy: Bool { teamKind.map { !$0.isFirstTeam } ?? false }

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

    /// 나이대 팀인지. **`raw`는 U-나이가 아니다** — 이 세이브에서 10은 중위 20세, 11과 12는
    /// 17세, 18은 19세다. 숫자로 "U21"·"U18"을 지어내면 틀린다. 팀 이름은 덤프에 없다.
    public var isAgeGroup: Bool { if case .youth = self { true } else { false } }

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
