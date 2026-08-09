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
/// So every entry carries the sources it was checked against and how far they agree. A first pass
/// built from a single FM-community list got four leagues wrong — La Liga and Ligue 1 were given
/// homegrown quotas neither competition has, Portugal's matchday rule was written as a squad-list
/// rule, and Serie A's per-season signing limit was stored as a squad ceiling — so an entry no
/// independent source confirms is marked ``Confidence/single`` and the check softens accordingly.
///
/// **These are the real-world rules, and FM is its own referee.** Where the two disagree the game
/// wins, and there is no way to read the game's version; K League is a known case, with an open SI
/// bug report saying FM26 models the 2026 quota change incorrectly. Entries like that are marked
/// ``Confidence/uncertain`` and never block a recommendation.
public struct RegistrationRules: Sendable, Hashable {
    /// How well sourced the entry is.
    public enum Confidence: Sendable, Hashable {
        /// The competition's own rules or two independent outlets agree.
        case confirmed
        /// One source only, and nothing contradicts it.
        case single
        /// Sources conflict, or FM is reported to model it differently.
        case uncertain
    }

    /// FM's competition name, exactly as the dump spells it.
    public let league: String
    /// The nation whose players do not count as foreign.
    public let nation: String

    /// Registered senior squad size. `nil` = no cap.
    public let squadCap: Int?
    /// How many locally trained players the competition requires.
    public let homegrownMin: Int?
    /// Of ``homegrownMin``, how many must have been trained at this club — a subset, not an
    /// addition. Serie A's "eight Italian-trained of whom four are club-trained" and UEFA's
    /// "eight locally trained of whom four club-trained" are the same shape.
    public let clubTrainedMin: Int?
    /// Whether ``homegrownMin`` applies to each matchday squad rather than to a season-long
    /// registration list. Portugal's requirement is a matchday one and reads as a squad rule only
    /// by mistake.
    public let homegrownIsMatchday: Bool
    /// Minimum players holding the association's nationality, where a league requires it outright
    /// rather than through a training rule. Only Germany does this.
    public let nationalMin: Int?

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

    public let confidence: Confidence
    public let sources: [String]
    public let note: String?

    public init(league: String, nation: String, squadCap: Int? = nil, homegrownMin: Int? = nil,
                clubTrainedMin: Int? = nil, homegrownIsMatchday: Bool = false,
                nationalMin: Int? = nil,
                nonEULimit: Int? = nil, nonEUSigningsPerSeason: Int? = nil,
                foreignLimit: Int? = nil, matchdayForeignLimit: Int? = nil,
                exemptUnderAge: Int? = nil,
                confidence: Confidence, sources: [String], note: String? = nil) {
        self.league = league
        self.nation = nation
        self.squadCap = squadCap
        self.homegrownMin = homegrownMin
        self.clubTrainedMin = clubTrainedMin
        self.homegrownIsMatchday = homegrownIsMatchday
        self.nationalMin = nationalMin
        self.nonEULimit = nonEULimit
        self.nonEUSigningsPerSeason = nonEUSigningsPerSeason
        self.foreignLimit = foreignLimit
        self.matchdayForeignLimit = matchdayForeignLimit
        self.exemptUnderAge = exemptUnderAge
        self.confidence = confidence
        self.sources = sources
        self.note = note
    }

    /// Only a well-sourced rule is allowed to stop a signing outright.
    public var mayBlock: Bool { confidence != .uncertain }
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
            squadCap: 25, homegrownMin: 8, exemptUnderAge: 21,
            confidence: .confirmed,
            sources: ["premierleague.com 스쿼드 리스트 안내", "Transfermarkt 외국인 규정 조사",
                      "Wikipedia: Homegrown Player Rule (England)"],
            note: "실제 제약은 '홈그로운 8명 의무'가 아니라 '비홈그로운 17명 상한'이다 — "
                + "홈그로운이 5명뿐이면 25명이 아니라 22명만 등록된다. "
                + "U21(시즌 1월 1일 기준)은 무제한 추가 등록. 홈그로운은 국적이 아니라 "
                + "21세 이전 잉글랜드·웨일스 클럽 등록 3년."),

        // 홈그로운 8명은 넣지 않는다. Transfermarkt와 Goal 모두 라리가에 국내 홈그로운
        // 쿼터가 없다고 하며, FM 커뮤니티 목록의 "8명"은 UEFA List A 규정과 혼동된 값이다.
        RegistrationRules(
            league: "스페인 프리메라 디비전", nation: "스페인",
            squadCap: 25, nonEULimit: 3, exemptUnderAge: 23,
            confidence: .confirmed,
            sources: ["LaLiga 규정 제22조 (Cholismo Lab 정리)", "Transfermarkt 외국인 규정 조사",
                      "Goal.com 라리가 비EU 해설"],
            note: "비EU 3명은 1군 등록 기준이고 3명이 동시에 뛸 수 있다 — 경기 명단 제한이 아니다. "
                + "국내 홈그로운 쿼터는 없다. 23세 면제는 필리알(B팀) 등록 선수 규정의 근사치."),

        RegistrationRules(
            league: "이탈리아 세리에 A", nation: "이탈리아",
            squadCap: 25, homegrownMin: 8, clubTrainedMin: 4,
            nonEUSigningsPerSeason: 2, exemptUnderAge: 22,
            confidence: .confirmed,
            sources: ["Lega Serie A 25인 리스트 규정 (SempreMilan/Yahoo Sports 정리)",
                      "Transfermarkt 외국인 규정 조사", "Cholismo Lab 빅5 비EU 정리"],
            note: "25인 중 8명은 이탈리아 유스에서 성장한 선수, 그중 4명은 자체 유스 출신. "
                + "비EU는 보유 상한이 아니라 시즌당 신규 등록 최대 2명(방출 여부에 따라 조건 변동)."),

        // 홈그로운·정원 상한은 넣지 않는다. LFP는 2016년에 홈그로운 쿼터 도입을 "검토"했을
        // 뿐 시행하지 않았고, 25인 상한을 확인해 주는 독립 출처가 없다.
        RegistrationRules(
            league: "프랑스 리그 1 맥도날드", nation: "프랑스",
            nonEULimit: 4,
            confidence: .confirmed,
            sources: ["Transfermarkt 외국인 규정 조사", "Cholismo Lab 빅5 비EU 정리"],
            note: "비EU 4명. 단 코토누 협정에 따라 ACP(아프리카·카리브·태평양) 국적 선수는 "
                + "쿼터에서 빠지므로 국적만으로 센 수치는 과대 계상된다. "
                + "국내 홈그로운 쿼터·등록 정원 상한은 확인되지 않았다."),

        RegistrationRules(
            league: "독일 분데스리가", nation: "독일",
            homegrownMin: 8, clubTrainedMin: 4, nationalMin: 12,
            confidence: .confirmed,
            sources: ["DFL 공식 'Local Player Rule' (dfl.de)", "Transfermarkt 외국인 규정 조사"],
            note: "등록 정원·외국인 상한 없음. 독일 국적 계약 선수 최소 12명, "
                + "로컬 플레이어 8명(그중 자체 육성 4명). 로컬 플레이어는 국적이 아니라 "
                + "15~21세 사이 해당 클럽 등록 3년 기준."),

        // 첫 판에서 25인 리스트 + 홈그로운 10명으로 적었는데 둘 다 틀렸다. 포르투갈 규정은
        // 경기 명단 기준이고, 10명은 B팀을 운영하는 클럽에만 해당한다.
        RegistrationRules(
            league: "포르투갈 프리메라 리가", nation: "포르투갈",
            homegrownMin: 8, homegrownIsMatchday: true,
            confidence: .single,
            sources: ["Transfermarkt 외국인 규정 조사"],
            note: "외국인 상한 없음. 경기 명단에 국내 육성 선수 8명 — B팀을 운영하는 클럽은 10명. "
                + "등록 정원 상한은 확인되지 않았다."),

        RegistrationRules(
            league: "네덜란드 VriendenLoterij 에레디비시", nation: "네덜란드",
            confidence: .confirmed,
            sources: ["Transfermarkt 외국인 규정 조사", "네덜란드 노동허가 규정 (Everaert Advocaten)"],
            note: "인원·외국인·홈그로운 상한 모두 없음. 비EU 선수는 쿼터가 아니라 "
                + "최저 연봉 기준을 충족해야 노동허가가 나온다."),

        // FM26이 2026 시즌 규정을 잘못 반영한다는 SI 버그 리포트가 열려 있다. 실제 규정을
        // 적어두되 영입을 막지는 않는다.
        RegistrationRules(
            league: "한국 하나은행 K리그 1", nation: "대한민국",
            matchdayForeignLimit: 5,
            confidence: .uncertain,
            sources: ["K League United (2025-10 쿼터 개정)", "Korea Times",
                      "SI 버그트래커: FM26 K리그 외국인 규정 오류"],
            note: "2026시즌부터 등록 인원 제한 폐지, 경기 명단 5명·동시 출전 4명, "
                + "외국인 골키퍼 27년 만에 허용. 다만 FM26이 이 개정을 잘못 반영한다는 "
                + "버그 리포트가 있어 게임 내 규정 화면을 직접 확인할 것."),

        RegistrationRules(
            league: "일본 J1 리그", nation: "일본",
            matchdayForeignLimit: 5,
            confidence: .confirmed,
            sources: ["Transfermarkt 외국인 규정 조사", "Wikipedia: List of foreign J.League players"],
            note: "2019년부터 등록 인원 제한 없음. 경기 명단 외국인 5명. "
                + "제휴국(태국·베트남·미얀마·캄보디아·싱가포르·인도네시아·말레이시아) 국적은 제외."),

        RegistrationRules(
            league: "미국 메이저 리그 사커", nation: "미국",
            foreignLimit: 8,
            confidence: .uncertain,
            sources: ["Transfermarkt 외국인 규정 조사"],
            note: "인터내셔널 슬롯은 구단당 약 8개지만 리그 전체 배분(30팀 241개)이고 "
                + "구단끼리 거래할 수 있어 실제 수는 팀마다 다르다. 영주권자·시민권자는 "
                + "국내 선수로 친다. 캐나다 연고 구단은 캐나다 선수 최소 3명."),
    ]
}
