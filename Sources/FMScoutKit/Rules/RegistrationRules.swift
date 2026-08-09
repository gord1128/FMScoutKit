import Foundation

/// What a competition lets you register — squad caps, homegrown minimums, foreigner quotas.
///
/// **Curated, because reading them out of memory has not worked yet.** The competition record was
/// searched for the known values at byte, 16- and 32-bit width across its whole 0x1B0 body, across
/// all 79 objects holding a pointer to it, and across every object it points at — including a
/// Serie A/K League differential with 25 against 99 as the answer key, which is the technique that
/// pinned every player field. Nothing. The rules screen is titled "competition stage", so they
/// almost certainly hang off a stage object that is reached some other way. Deriving them from the
/// dump instead is worse — before a season starts nobody is registered, so La Liga's largest
/// "squad" comes out at 69 because B teams share the competition.
///
/// So every entry carries the sources it was checked against and how far they agree. A first pass
/// built from a single FM-community list got four leagues wrong — La Liga and Ligue 1 were given
/// homegrown quotas neither competition has, and Portugal's matchday rule was written as a
/// squad-list rule — so an entry no independent source confirms is marked ``Confidence/single``
/// and the check softens accordingly.
///
/// **FM is its own referee, and it publishes its ruling.** The game has a competition-rules screen,
/// and what it says outranks every outside source: where the two differ the game is what the save
/// actually enforces. Serie A has been read off that screen and is marked ``Confidence/inGame``.
/// Doing so confirmed the squad numbers and corrected two things no outside summary had right —
/// the non-EU allowance is a sliding scale keyed on the squad you already have, not a flat two a
/// season, and the exemption is "22 and under", not "under 22".
///
/// K League proved the point twice over: the game ignores the real 2026 abolition of the foreign
/// quota and still enforces six registered foreigners and a ban on foreign goalkeepers, and it
/// counts North Koreans as domestic — none of which any outside source says. Everything not yet
/// checked in game stays at ``Confidence/confirmed`` or below.
public struct RegistrationRules: Sendable, Hashable {
    /// How well sourced the entry is.
    public enum Confidence: Sendable, Hashable {
        /// Read off the game's own competition-rules screen. The only tier that is authoritative:
        /// FM is the referee here, not the real association, and where the two differ the game
        /// wins. Serie A's screen turned out to agree with the published squad numbers and to be
        /// far more specific about non-EU signings than any outside source.
        case inGame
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
    /// Extra nationalities the competition treats as domestic. K League counts North Koreans as
    /// local players, which no outside summary mentions and which nationality alone gets wrong.
    public let alsoDomestic: Set<String>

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

    /// Outfield players allowed inside ``squadCap``. La Liga's 25 includes at most 23 of them,
    /// which is how it forces you to register goalkeepers.
    public let outfieldMax: Int?
    /// Youngest a player may be to appear at all. Ligue 1 bars anyone 16 or under — a floor, the
    /// opposite of ``exemptUnderAge``, and the two must not be confused.
    public let minimumAge: Int?
    /// Which nationalities this competition treats as EU. Defaults to EU/EEA when `nil`, but most
    /// leagues publish their own wider list and the difference decides real signings.
    public let euEquivalent: Set<String>?
    /// Squad-wide cap on players from outside the EU/EEA. `nil` = none.
    public let nonEULimit: Int?
    /// How many non-EU players may be signed from abroad this season, which is not a fixed number
    /// in every competition. Distinct from ``nonEULimit`` — a club may carry non-EU players it
    /// already owns while being limited in how many it brings in.
    public let nonEUSignings: NonEUSigningRule?

    /// Foreign players over 22 the club may hold on loan at once. `nil` = no rule known.
    public let foreignLoansInMax: Int?
    /// Players over 22 the club may have out on loan at foreign clubs at once.
    public let loansAbroadMax: Int?
    /// When the competition lets you register players at all.
    public let registrationWindows: [Window]
    /// Squad-wide cap on non-domestic players, for associations that count every foreigner
    /// rather than only non-EU ones. `nil` = none.
    public let foreignLimit: Int?
    /// How many foreigners may be named in a matchday squad.
    public let matchdayForeignLimit: Int?
    /// Goalkeepers the squad must contain. UEFA demands two, which is a floor rather than a cap
    /// and the only rule here that can be broken by having too few players rather than too many.
    public let goalkeeperMin: Int?
    /// Foreign goalkeepers the club may register. K League's is zero — a hard ban, and the kind of
    /// rule that makes a perfectly ranked recommendation useless.
    public let foreignGoalkeeperMax: Int?
    /// Players the club may hold on loan from clubs in the same competition, and from others.
    public let sameLeagueLoansInMax: Int?
    public let otherLeagueLoansInMax: Int?

    /// Players under this age don't consume a registered slot.
    public let exemptUnderAge: Int?

    public let confidence: Confidence
    public let sources: [String]
    public let note: String?

    public init(league: String, nation: String, alsoDomestic: Set<String> = [],
                squadCap: Int? = nil, homegrownMin: Int? = nil,
                clubTrainedMin: Int? = nil, homegrownIsMatchday: Bool = false,
                nationalMin: Int? = nil,
                outfieldMax: Int? = nil, minimumAge: Int? = nil,
                euEquivalent: Set<String>? = nil,
                nonEULimit: Int? = nil, nonEUSignings: NonEUSigningRule? = nil,
                foreignLimit: Int? = nil, matchdayForeignLimit: Int? = nil,
                goalkeeperMin: Int? = nil, foreignGoalkeeperMax: Int? = nil,
                sameLeagueLoansInMax: Int? = nil, otherLeagueLoansInMax: Int? = nil,
                exemptUnderAge: Int? = nil,
                foreignLoansInMax: Int? = nil, loansAbroadMax: Int? = nil,
                registrationWindows: [Window] = [],
                confidence: Confidence, sources: [String], note: String? = nil) {
        self.league = league
        self.nation = nation
        self.alsoDomestic = alsoDomestic
        self.squadCap = squadCap
        self.homegrownMin = homegrownMin
        self.clubTrainedMin = clubTrainedMin
        self.homegrownIsMatchday = homegrownIsMatchday
        self.nationalMin = nationalMin
        self.outfieldMax = outfieldMax
        self.minimumAge = minimumAge
        self.euEquivalent = euEquivalent
        self.nonEULimit = nonEULimit
        self.nonEUSignings = nonEUSignings
        self.foreignLoansInMax = foreignLoansInMax
        self.loansAbroadMax = loansAbroadMax
        self.registrationWindows = registrationWindows
        self.foreignLimit = foreignLimit
        self.matchdayForeignLimit = matchdayForeignLimit
        self.goalkeeperMin = goalkeeperMin
        self.foreignGoalkeeperMax = foreignGoalkeeperMax
        self.sameLeagueLoansInMax = sameLeagueLoansInMax
        self.otherLeagueLoansInMax = otherLeagueLoansInMax
        self.exemptUnderAge = exemptUnderAge
        self.confidence = confidence
        self.sources = sources
        self.note = note
    }

    /// Whether this competition gives the nationality EU treatment. Falls back to the bare EU/EEA
    /// set for competitions whose own list has not been read off the game.
    public func isEUEquivalent(_ nationality: String?) -> Bool {
        guard let n = nationality else { return false }
        return (euEquivalent ?? RegistrationRules.euEEA).contains(n)
    }

    /// Whether the competition counts this nationality as one of its own.
    public func isDomestic(_ nationality: String?) -> Bool {
        guard let n = nationality else { return false }
        return n == nation || alsoDomestic.contains(n)
    }

    /// Only a well-sourced rule is allowed to stop a signing outright.
    public var mayBlock: Bool { confidence != .uncertain }

    /// A stretch of the calendar during which players can be registered.
    public struct Window: Sendable, Hashable {
        public let fromMonth: Int, fromDay: Int, toMonth: Int, toDay: Int
        public init(_ fromMonth: Int, _ fromDay: Int, _ toMonth: Int, _ toDay: Int) {
            self.fromMonth = fromMonth; self.fromDay = fromDay
            self.toMonth = toMonth; self.toDay = toDay
        }

        public func contains(_ date: FMDate) -> Bool {
            guard let c = date.date.map({
                Calendar(identifier: .gregorian).dateComponents([.month, .day], from: $0)
            }), let m = c.month, let d = c.day else { return false }
            let now = m * 100 + d, lo = fromMonth * 100 + fromDay, hi = toMonth * 100 + toDay
            // A window that wraps the new year (December into February) still reads correctly.
            return lo <= hi ? (lo...hi).contains(now) : now >= lo || now <= hi
        }
    }

    /// Whether the registration window is open, when the competition publishes one.
    public func registrationOpen(on date: FMDate) -> Bool? {
        registrationWindows.isEmpty ? nil : registrationWindows.contains { $0.contains(date) }
    }
}

/// How many non-EU players a club may bring in from abroad this season.
///
/// Serie A does not use a flat number, which is what an outside summary of "one or two per season"
/// suggests and what the first version of this table encoded. The game's own rules screen makes it
/// a sliding scale keyed on how many non-EU players the club already held at the end of last
/// season, with a caps requirement on the hardest tier — so a squad already carrying non-EU
/// players gets *fewer* slots, and an empty one gets the most.
public struct NonEUSigningRule: Sendable, Hashable {
    public struct Tier: Sendable, Hashable {
        /// Upper bound on non-EU players already held, loans excluded. `nil` = everything above.
        public let existingAtMost: Int?
        /// Signings from abroad that may play for the club this season.
        public let slots: Int
        /// Whether those signings must also clear an international-caps test.
        public let requiresInternationalCaps: Bool

        public init(existingAtMost: Int?, slots: Int, requiresInternationalCaps: Bool = false) {
            self.existingAtMost = existingAtMost
            self.slots = slots
            self.requiresInternationalCaps = requiresInternationalCaps
        }
    }

    public let tiers: [Tier]
    /// Nationalities whose *first* signing from abroad does not consume a slot. Serie A grants
    /// this to British and Albanian players — which is why "Brexit made every Englishman a quota
    /// player" is too blunt a rule to apply everywhere.
    public let firstSigningExemptNations: Set<String>

    public init(tiers: [Tier], firstSigningExemptNations: Set<String> = []) {
        self.tiers = tiers
        self.firstSigningExemptNations = firstSigningExemptNations
    }

    /// The tier that applies to a club already holding this many non-EU players.
    public func tier(existingNonEU: Int) -> Tier? {
        tiers.first { $0.existingAtMost.map { existingNonEU <= $0 } ?? true }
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

    /// European club competitions, which register a squad of their own.
    ///
    /// These are not leagues, so they are keyed separately: a player can be perfectly registered
    /// for Serie A and still not fit the A-list. All three run identical registration rules — 25
    /// players, eight association-trained of whom four are club-trained, and at least two
    /// goalkeepers — differing only in their financial limits and their single registration date.
    static let continental: [RegistrationRules] = [
        uefa(name: "UEFA 챔피언스 리그", registeredOn: (7, 4)),
        uefa(name: "UEFA 유로파 리그", registeredOn: (7, 5)),
        uefa(name: "UEFA 컨퍼런스 리그", registeredOn: (7, 5)),
    ]

    static let uefaChampionsLeague = continental[0]

    private static func uefa(name: String, registeredOn day: (Int, Int)) -> RegistrationRules {
        RegistrationRules(
            league: name, nation: "",
            squadCap: 25, homegrownMin: 8, clubTrainedMin: 4,
            goalkeeperMin: 2,
            registrationWindows: [.init(day.0, day.1, day.0, day.1)],
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (\(name), 2026-08-09 확인)"],
            note: "A리스트 최대 25명, 골키퍼 최소 2명, 같은 국가에서 3년 훈련한 15~21세 선수 8명, "
                + "그중 자체 육성 4명. 국내 리그 등록과 별개라 세리에 A 명단을 통과한 선수도 "
                + "여기서는 자리가 없을 수 있다. 재정 페어 플레이 위반 시 한 시즌 출장 금지.")
    }

    /// Nations whose clubs can end up in a European competition, for deciding whether the A-list
    /// check is worth showing at all.
    static let europeanLeagues: Set<String> = Set(all.map(\.league)).subtracting([
        "한국 하나은행 K리그 1", "일본 J1 리그", "미국 메이저 리그 사커",
    ])

    static let all: [RegistrationRules] = [
        // 게임 화면 실측. 면제는 "21세 이하"이므로 경계는 22이지 21이 아니다. 아일랜드와
        // 영국 해외영토가 국내 취급이라는 것도 화면에서만 알 수 있다.
        RegistrationRules(
            league: "잉글랜드 프리미어 리그", nation: "잉글랜드",
            alsoDomestic: Nations.britishAssociations.subtracting(["잉글랜드"])
                .union(["아일랜드"]).union(Nations.britishOverseasTerritories),
            squadCap: 25, homegrownMin: 8,
            sameLeagueLoansInMax: 2,
            exemptUnderAge: 22,
            foreignLoansInMax: 6, loansAbroadMax: 6,
            registrationWindows: [.init(6, 16, 9, 1), .init(1, 1, 2, 2)],
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (프리미어 리그, 2026-08-09 확인)",
                      "premierleague.com 스쿼드 리스트 안내"],
            note: "선수단 최대 25명, 같은 국가에서 3년 훈련한 21세 이하 선수 최소 8명. "
                + "21세 이하는 등록 없이 자동 출전. 국내로 인정하는 지역은 영국·아일랜드 "
                + "전체와 영국 해외영토이며, 2021년 1월 1일 이전 계약 시작한 EU 선수도 "
                + "비외국인으로 본다. 외국인 영입에는 취업 비자 점수제(국가대표 출전·리그 명성 "
                + "등)가 걸리므로 등록 여유가 있어도 영입 자체가 막힐 수 있다. "
                + "자국 리그 선수 장기 임대는 동시 2명·시즌 4명, 같은 팀에서는 시즌 1명."),

        // 홈그로운 8명은 넣지 않는다. Transfermarkt와 Goal 모두 라리가에 국내 홈그로운
        // 쿼터가 없다고 하며, FM 커뮤니티 목록의 "8명"은 UEFA List A 규정과 혼동된 값이다.
        // 게임 화면 실측. 홈그로운 항목이 없다는 것이 화면으로 확인됐다 — 웹 근거로 지웠던
        // 판단이 맞았다. 면제 연령은 화면에서 확인하지 못해 비워 둔다(있다면 더 여유로워진다).
        RegistrationRules(
            league: "스페인 프리메라 디비전", nation: "스페인",
            squadCap: 25, outfieldMax: 23,
            euEquivalent: Nations.laLigaEUEquivalent,
            nonEULimit: 3,
            foreignLoansInMax: 6, loansAbroadMax: 6,
            registrationWindows: [.init(7, 1, 9, 1), .init(12, 30, 1, 29)],
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (라리가, 2026-08-09 확인)",
                      "LaLiga 규정 제22조 (Cholismo Lab 정리)"],
            note: "선수단 최대 25명(필드 선수 23명), 비EU 최대 3명. 국내 홈그로운 쿼터 없음. "
                + "'EU 대우 국가'가 EU·EFTA를 훨씬 넘어 ACP(아프리카·카리브·태평양) 전체와 "
                + "러시아·세르비아·모로코·튀니지·알제리·우크라이나·튀르크어권 등을 포함하므로 "
                + "국적만으로 비EU를 세면 크게 과대 계상된다. 장기 부상(150일 이상) 등록 선수는 "
                + "대체 가능하고 FA는 언제든 등록된다. 면제 연령은 화면에서 확인하지 못했다."),

        // 게임 내 대회 규정 화면에서 직접 읽었다 (2026-08-09 세이브). 25/8/4는 공개 자료와
        // 일치했지만 비EU는 "시즌 2명 고정"이 아니라 보유 인원별 차등이었고, 면제 연령도
        // 22가 아니라 "22세 이하"(=23 미만)였다.
        RegistrationRules(
            league: "이탈리아 세리에 A", nation: "이탈리아",
            squadCap: 25, homegrownMin: 8, clubTrainedMin: 4,
            nonEUSignings: NonEUSigningRule(
                tiers: [.init(existingAtMost: 0, slots: 3),
                        .init(existingAtMost: 2, slots: 2),
                        .init(existingAtMost: nil, slots: 2, requiresInternationalCaps: true)],
                firstSigningExemptNations: ["잉글랜드", "스코틀랜드", "웨일스", "북아일랜드", "알바니아"]),
            exemptUnderAge: 23,
            foreignLoansInMax: 6, loansAbroadMax: 6,
            registrationWindows: [.init(7, 1, 9, 1), .init(1, 2, 2, 2)],
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (세리에 A, 2026-08-09 확인)",
                      "Lega Serie A 25인 리스트 규정 (SempreMilan/Yahoo Sports 정리)",
                      "Transfermarkt 외국인 규정 조사"],
            note: "선수단 최대 25명. 같은 국가에서 3년 훈련한 15~21세 선수 8명, "
                + "그중 구단이 직접 3년 훈련시킨 선수 4명. 22세 이하는 등록 없이 자동 출전. "
                + "비EU는 지난 시즌 말 보유 인원(임대 제외)에 따라 차등 — 0명이면 3장, "
                + "1~2명이면 2장, 3명 이상이면 2장이지만 A대표 5경기 이상 등 조건이 붙는다. "
                + "영국·알바니아 선수는 해외에서 처음 영입하는 한 명에 한해 쿼터에서 빠진다. "
                + "22세 초과 외국 리그 선수 임대 영입 6명, 해외 임대 방출 6명."),

        // 홈그로운·정원 상한은 넣지 않는다. LFP는 2016년에 홈그로운 쿼터 도입을 "검토"했을
        // 뿐 시행하지 않았고, 25인 상한을 확인해 주는 독립 출처가 없다.
        // 게임 화면 실측. 비EU 4명은 맞았고 홈그로운이 없다는 것도 맞았지만, 정원은 "없음"이
        // 아니라 99명이었고 연령 규정은 면제가 아니라 하한(16세 이하 출전 불가)이었다.
        RegistrationRules(
            league: "프랑스 리그 1 맥도날드", nation: "프랑스",
            squadCap: 99, minimumAge: 17,
            euEquivalent: Nations.ligue1EUEquivalent,
            nonEULimit: 4,
            sameLeagueLoansInMax: 2,
            foreignLoansInMax: 6, loansAbroadMax: 6,
            registrationWindows: [.init(7, 1, 2, 2)],
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (리그 1, 2026-08-09 확인)",
                      "Transfermarkt 외국인 규정 조사"],
            note: "비EU 최대 4명, 선수단 최대 99명, 홈그로운 쿼터 없음. 16세 이하는 출전 불가. "
                + "'EU 대우 국가'에 ACP 전체·프랑스 해외영토 전체·벨라루스·오세아니아"
                + "(뉴질랜드 제외)가 들어가 라리가 목록과도 다르다 — 국적만으로 비EU를 세면 "
                + "안 된다. 임대는 시즌 5명까지 영입, 같은 팀에서 시즌 2명, 국내 임대 방출 7명."),

        // 게임 화면 실측. DFL 공식 값(독일 국적 12 / 로컬 8 / 자체 4)이 그대로 들어가 있고,
        // 정원은 "없음"이 아니라 99명이었다.
        RegistrationRules(
            league: "독일 분데스리가", nation: "독일",
            squadCap: 99, homegrownMin: 8, clubTrainedMin: 4, nationalMin: 12,
            foreignLoansInMax: 6, loansAbroadMax: 6,
            registrationWindows: [.init(7, 1, 9, 1), .init(1, 1, 2, 2)],
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (분데스리가, 2026-08-09 확인)",
                      "DFL 공식 'Local Player Rule' (dfl.de)"],
            note: "선수단 최대 99명, 외국인 상한 없음. 독일 국적 선수 최소 12명, "
                + "같은 국가에서 3년 훈련한 15~21세 선수 8명, 그중 자체 육성 4명. "
                + "로컬 플레이어는 국적이 아니라 15~21세 사이 클럽 등록 3년 기준이다."),

        // 첫 판에서 25인 리스트 + 홈그로운 10명으로 적었는데 둘 다 틀렸다. 포르투갈 규정은
        // 경기 명단 기준이고, 10명은 B팀을 운영하는 클럽에만 해당한다.
        RegistrationRules(
            league: "포르투갈 프리메라 리가", nation: "포르투갈",
            homegrownMin: 8, homegrownIsMatchday: true,
            confidence: .single,
            sources: ["Transfermarkt 외국인 규정 조사"],
            note: "외국인 상한 없음. 경기 명단에 국내 육성 선수 8명 — B팀을 운영하는 클럽은 10명. "
                + "등록 정원 상한은 확인되지 않았다."),

        // 게임 화면에 "선수 명단 등록" 블록이 아예 없다 — 값이 비어서가 아니라 규정 자체가
        // 없다는 뜻이다. 없음을 확인한 것도 확인이다.
        RegistrationRules(
            league: "네덜란드 VriendenLoterij 에레디비시", nation: "네덜란드",
            foreignLoansInMax: 6, loansAbroadMax: 6,
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (에레디비시, 2026-08-09 확인 — 등록 규정 항목 없음)",
                      "Transfermarkt 외국인 규정 조사"],
            note: "등록 인원·외국인·홈그로운 상한이 모두 없다 — 규정 화면에 '선수 명단 등록' "
                + "항목 자체가 나오지 않는다. 이적 시장은 6/9~9/1(국내 이적만), 7/1~9/1, "
                + "1/1~2/2이며 이는 등록 기간이 아니라 이적 기간이다."),

        // 게임 내 규정 화면에서 직접 읽었다 (2026-08-09 세이브). SI 버그 리포트가 맞았다:
        // FM26은 2026년 쿼터 폐지를 반영하지 않고 옛 규정(외국인 6명 등록, 외국인 GK 금지)을
        // 쓴다. 게임이 심판이므로 현실 규정이 아니라 이 값으로 판정한다.
        RegistrationRules(
            league: "한국 하나은행 K리그 1", nation: "대한민국", alsoDomestic: ["북한"],
            squadCap: 99,
            foreignLimit: 6, foreignGoalkeeperMax: 0,
            sameLeagueLoansInMax: 3, otherLeagueLoansInMax: 3,
            foreignLoansInMax: 6, loansAbroadMax: 6,
            registrationWindows: [.init(1, 17, 3, 27), .init(6, 13, 7, 24)],
            confidence: .inGame,
            sources: ["FM26 인게임 대회 규정 화면 (K리그 1, 2026-08-09 확인)",
                      "SI 버그트래커: FM26 K리그 외국인 규정 오류 (게임이 옛 규정을 쓴다는 근거)"],
            note: "외국인 선수 최대 6명 등록, 외국인 골키퍼 0명(금지). 선수단 최대 99명. "
                + "북한 국적은 국내 선수로 친다. 유소년·아마추어 계약 선수는 보유 불가. "
                + "임대 영입은 같은 리그 3명·다른 리그 3명, 22세 초과 외국 리그 6명. "
                + "현실에서는 2026시즌부터 등록 제한이 폐지되고 외국인 GK가 허용되지만 "
                + "FM26은 그 개정을 반영하지 않았다 — 게임 값을 따른다."),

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
