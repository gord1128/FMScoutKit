import Foundation

/// What a competition lets you register — squad caps, homegrown minimums, foreigner quotas.
///
/// **These are curated, not read out of the game.** The competition object in FM's memory was
/// searched exhaustively for the known values (25-man squads, 8 homegrown, La Liga's 3 non-EU
/// against Ligue 1's 4) at byte, 16-bit and 32-bit width across the whole 0x1B0 record and every
/// object it points at. None of them are there: FM keeps registration rules in a separate
/// subsystem that the competition record does not reach. Deriving them from the dump instead is
/// worse — before a season starts nobody is registered, so La Liga's largest "squad" comes out at
/// 69 because B teams share the competition.
///
/// So the numbers below come from the published rules, and the pipeline treats a league it has no
/// entry for as unconstrained rather than guessing. They change about once a year; a wrong entry
/// costs a bad recommendation, not a crash.
///
/// Sources: FM SquadRules companion (footballmanagerblog.org), fmwonderkid.com squad-registration
/// list, Transfermarkt's foreign-player-rules survey, K League United (2026 quota change).
public struct RegistrationRules: Sendable, Hashable {
    /// FM's competition name, exactly as the dump spells it.
    public let league: String
    /// The nation whose players do not count as foreign.
    public let nation: String

    /// Registered senior squad size. `nil` = no cap.
    public let squadCap: Int?
    /// How many of the cap must be homegrown.
    public let homegrownMin: Int?
    /// Of `homegrownMin`, how many must have been trained at this club specifically.
    public let clubTrainedMin: Int?
    /// Of `homegrownMin`, how many must have been trained anywhere in the association.
    public let associationTrainedMin: Int?

    /// Squad-wide cap on players from outside the EU/EEA. `nil` = none.
    public let nonEULimit: Int?
    /// Cap on *new* non-EU signings in a season. Distinct from ``nonEULimit`` — Serie A lets a
    /// club carry any number of non-EU players it already owns while allowing only one or two in
    /// per year, so treating the two as the same number reports a squad as illegal when it is not.
    public let nonEUSigningsPerSeason: Int?
    /// Squad-wide cap on non-domestic players, for associations that count every foreigner
    /// rather than only non-EU ones. `nil` = none.
    public let foreignLimit: Int?
    /// How many foreigners may be named in a matchday squad.
    public let matchdayForeignLimit: Int?

    /// Players under this age don't consume a registered slot.
    public let exemptUnderAge: Int?

    public let note: String?

    public init(league: String, nation: String, squadCap: Int? = nil, homegrownMin: Int? = nil,
                clubTrainedMin: Int? = nil, associationTrainedMin: Int? = nil,
                nonEULimit: Int? = nil, nonEUSigningsPerSeason: Int? = nil,
                foreignLimit: Int? = nil,
                matchdayForeignLimit: Int? = nil, exemptUnderAge: Int? = nil,
                note: String? = nil) {
        self.league = league
        self.nation = nation
        self.squadCap = squadCap
        self.homegrownMin = homegrownMin
        self.clubTrainedMin = clubTrainedMin
        self.associationTrainedMin = associationTrainedMin
        self.nonEULimit = nonEULimit
        self.nonEUSigningsPerSeason = nonEUSigningsPerSeason
        self.foreignLimit = foreignLimit
        self.matchdayForeignLimit = matchdayForeignLimit
        self.exemptUnderAge = exemptUnderAge
        self.note = note
    }
}

public extension RegistrationRules {
    /// EU/EEA plus Switzerland — who does *not* count against a non-EU quota. The four British
    /// associations are deliberately absent: since Brexit an Englishman is a non-EU player
    /// everywhere on the continent, which is exactly the trap this table exists to catch.
    ///
    /// Names are FM's own Korean nation strings, checked against all 204 nationalities in the
    /// dump so a typo can't silently turn a European into a quota player.
    static let euEEA: Set<String> = [
        "오스트리아", "벨기에", "불가리아", "크로아티아", "키프로스", "체코", "덴마크",
        "에스토니아", "핀란드", "프랑스", "독일", "그리스", "헝가리", "아일랜드", "이탈리아",
        "라트비아", "리투아니아", "룩셈부르크", "몰타", "네덜란드", "폴란드", "포르투갈",
        "루마니아", "슬로바키아", "슬로베니아", "스페인", "스웨덴",
        "노르웨이", "아이슬란드", "리히텐슈타인", "스위스",
    ]

    static func isEU(_ nationality: String?) -> Bool {
        guard let n = nationality else { return false }
        return euEEA.contains(n)
    }

    /// Every league the table covers, keyed by FM's competition name.
    static let table: [String: RegistrationRules] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.league, $0) })

    static subscript(league: String?) -> RegistrationRules? {
        guard let l = league else { return nil }
        return table[l]
    }

    static let all: [RegistrationRules] = [
        RegistrationRules(
            league: "잉글랜드 프리미어 리그", nation: "잉글랜드",
            squadCap: 25, homegrownMin: 8, associationTrainedMin: 8,
            exemptUnderAge: 21,
            note: "홈그로운은 21세 이전 잉글랜드·웨일스 클럽에서 3년. U21은 무제한 등록."),
        RegistrationRules(
            league: "스페인 프리메라 디비전", nation: "스페인",
            squadCap: 25, homegrownMin: 8, associationTrainedMin: 8,
            nonEULimit: 3, exemptUnderAge: 23,
            note: "비EU는 경기 명단 기준 3명. B팀 등록 선수는 별도."),
        RegistrationRules(
            league: "이탈리아 세리에 A", nation: "이탈리아",
            squadCap: 25, homegrownMin: 8, clubTrainedMin: 4, associationTrainedMin: 4,
            nonEUSigningsPerSeason: 2, exemptUnderAge: 22,
            note: "비EU는 스쿼드 상한이 아니라 시즌당 신규 영입 1~2명 제한(방출 여부에 따라)."),
        RegistrationRules(
            league: "프랑스 리그 1 맥도날드", nation: "프랑스",
            squadCap: 25, homegrownMin: 8, associationTrainedMin: 8,
            nonEULimit: 4, exemptUnderAge: 21),
        RegistrationRules(
            league: "독일 분데스리가", nation: "독일",
            homegrownMin: 12, clubTrainedMin: 4, associationTrainedMin: 8,
            exemptUnderAge: 23,
            note: "스쿼드 인원 상한 없음. 독일 국적 12명 + 홈그로운 8명(자체 4)."),
        RegistrationRules(
            league: "포르투갈 프리메라 리가", nation: "포르투갈",
            squadCap: 25, homegrownMin: 10, clubTrainedMin: 4, associationTrainedMin: 6,
            exemptUnderAge: 21),
        RegistrationRules(
            league: "네덜란드 VriendenLoterij 에레디비시", nation: "네덜란드",
            exemptUnderAge: 21,
            note: "인원·외국인 상한 없음. 비EU는 개별 노동허가(연봉 하한) 심사."),
        RegistrationRules(
            league: "한국 하나은행 K리그 1", nation: "대한민국",
            matchdayForeignLimit: 5,
            note: "2026시즌부터 등록 인원 제한 폐지, 경기 명단 5명·동시 출전 4명. "
                + "외국인 골키퍼 등록 27년 만에 허용."),
    ]
}
