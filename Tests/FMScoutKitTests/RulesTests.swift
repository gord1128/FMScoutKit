import Testing
import Foundation
@testable import FMScoutKit

/// Birthdays chosen so ages land either side of each competition's exemption line, measured
/// against a fixed "today" of 2026-07-11 (day 192).
private let today = FMDate(packed: 2026 << 16 | 192)!
private func born(_ year: Int) -> UInt32 { UInt32(year << 16 | 100) }

@Suite("등록 규정")
struct RegistrationRulesTests {
    @Test("EU 판정 — 브렉시트 이후 영국 4개 협회는 비EU")
    func brexit() {
        #expect(RegistrationRules.isEU("스페인"))
        #expect(RegistrationRules.isEU("아일랜드"))
        #expect(RegistrationRules.isEU("노르웨이"))       // EEA
        #expect(RegistrationRules.isEU("스위스"))
        #expect(!RegistrationRules.isEU("잉글랜드"))
        #expect(!RegistrationRules.isEU("웨일스"))
        #expect(!RegistrationRules.isEU("스코틀랜드"))
        #expect(!RegistrationRules.isEU("브라질"))
        #expect(!RegistrationRules.isEU(nil))
    }

    @Test("수록되지 않은 리그는 제약 없음으로 취급한다")
    func unknownLeague() {
        #expect(RegistrationRules["에스토니아 아마추어 리그"] == nil)
        #expect(RegistrationRules[nil] == nil)
        #expect(RegistrationRules["이탈리아 세리에 A"] != nil)
    }

    /// 세리에 A의 1~2명은 보유 상한이 아니라 시즌당 신규 영입 한도다. 둘을 한 필드로 합치면
    /// 비EU 9명을 보유한 유벤투스가 규정 위반으로 잘못 보고된다.
    @Test("보유 상한과 시즌 영입 한도는 다른 필드다")
    func quotaKinds() {
        let serieA = RegistrationRules["이탈리아 세리에 A"]!
        #expect(serieA.nonEULimit == nil)
        #expect(serieA.nonEUSignings != nil)

        let laLiga = RegistrationRules["스페인 프리메라 디비전"]!
        #expect(laLiga.nonEULimit == 3)
        #expect(laLiga.nonEUSignings == nil)

        // 리그 1이 라리가보다 한 자리 많다 — 두 값을 가르는 기준점.
        #expect(RegistrationRules["프랑스 리그 1 맥도날드"]!.nonEULimit == 4)
    }

    /// 1차 테이블이 단일 FM 커뮤니티 목록만 보고 만든 탓에 네 리그가 틀렸다. 외부 교차
    /// 검증(Transfermarkt·리그 공식·Goal)으로 잡은 값들을 여기에 고정해 되돌아가지 않게 한다.
    @Test("교차 검증으로 정정된 항목")
    func crossChecked() {
        // 라리가·리그1에는 국내 홈그로운 쿼터가 없다 — 게임 화면으로도 확인됐다.
        #expect(RegistrationRules["스페인 프리메라 디비전"]!.homegrownMin == nil)
        #expect(RegistrationRules["프랑스 리그 1 맥도날드"]!.homegrownMin == nil)
        // 다만 "정원 없음"은 틀렸다 — 게임은 99명으로 적어 둔다.
        #expect(RegistrationRules["프랑스 리그 1 맥도날드"]!.squadCap == 99)
        // 포르투갈은 경기 명단 기준 8명이고, 25인 리스트 규정이 아니다.
        let porto = RegistrationRules["포르투갈 프리메라 리가"]!
        #expect(porto.homegrownMin == 8)
        #expect(porto.homegrownIsMatchday)
        #expect(porto.squadCap == nil)
        // 세리에 A는 8명 중 4명이 자체 유스 — 4+4가 아니라 부분집합이다.
        let serieA = RegistrationRules["이탈리아 세리에 A"]!
        #expect(serieA.homegrownMin == 8)
        #expect(serieA.clubTrainedMin == 4)
        // 분데스리가만 국적 자체를 요구한다 (DFL 공식 확인).
        #expect(RegistrationRules["독일 분데스리가"]!.nationalMin == 12)
        #expect(RegistrationRules["독일 분데스리가"]!.squadCap == 99)
    }

    /// 게임 내 규정 화면(2026-08-09 세이브)에서 직접 읽은 값. 바깥 자료 요약은 비EU를
    /// "시즌 2명 고정"으로 적었지만 실제로는 보유 인원별 차등이었고, 면제도 "22세 이하"라
    /// 23 미만이 맞다. 게임이 심판이므로 이 값이 최우선이다.
    @Test("세리에 A는 게임 화면 값과 일치한다")
    func serieAMatchesTheGame() {
        let r = RegistrationRules["이탈리아 세리에 A"]!
        #expect(r.confidence == .inGame)
        #expect(r.squadCap == 25)
        #expect(r.homegrownMin == 8)
        #expect(r.clubTrainedMin == 4)
        #expect(r.exemptUnderAge == 23)          // "22세 이하 자동 출전"
        #expect(r.foreignLoansInMax == 6)
        #expect(r.loansAbroadMax == 6)

        let rule = r.nonEUSignings!
        #expect(rule.tier(existingNonEU: 0)?.slots == 3)
        #expect(rule.tier(existingNonEU: 1)?.slots == 2)
        #expect(rule.tier(existingNonEU: 2)?.slots == 2)
        #expect(rule.tier(existingNonEU: 3)?.slots == 2)
        #expect(rule.tier(existingNonEU: 2)?.requiresInternationalCaps == false)
        #expect(rule.tier(existingNonEU: 9)?.requiresInternationalCaps == true)
        // 브렉시트 일반론이 통하지 않는 예외 — 세리에 A는 영국·알바니아에 첫 영입 면제를 준다.
        #expect(rule.firstSigningExemptNations.contains("잉글랜드"))
        #expect(rule.firstSigningExemptNations.contains("알바니아"))
        #expect(!rule.firstSigningExemptNations.contains("브라질"))
    }

    @Test("세리에 A 등록 기간")
    func registrationWindow() {
        let r = RegistrationRules["이탈리아 세리에 A"]!
        #expect(r.registrationOpen(on: FMDate(packed: 2026 << 16 | 200)!) == true)   // 7월 19일
        #expect(r.registrationOpen(on: FMDate(packed: 2026 << 16 | 300)!) == false)  // 10월 27일
        #expect(r.registrationOpen(on: FMDate(packed: 2026 << 16 | 20)!) == true)    // 1월 20일
        // 규정을 안 적어둔 리그는 판단하지 않는다.
        #expect(RegistrationRules["네덜란드 VriendenLoterij 에레디비시"]!
            .registrationOpen(on: today) == nil)
    }

    /// 리그마다 "EU 대우 국가" 목록이 다르다. 이걸 하나로 합치면 세네갈 공격수가 라리가에서
    /// 쿼터를 쓰는 것으로 잘못 계산되고, 실제로는 쓰지 않는다.
    @Test("EU 대우 목록은 리그마다 다르다")
    func euTreatmentIsPerLeague() {
        let laLiga = RegistrationRules["스페인 프리메라 디비전"]!
        let ligue1 = RegistrationRules["프랑스 리그 1 맥도날드"]!

        // ACP는 두 리그 모두 EU 대우 — 코토누 협정.
        for n in ["세네갈", "나이지리아", "가나", "코트디부아르", "자메이카"] {
            #expect(laLiga.isEUEquivalent(n), "라리가에서 \(n)")
            #expect(ligue1.isEUEquivalent(n), "리그1에서 \(n)")
        }
        // 남미는 어느 쪽에서도 EU가 아니다 — 이게 진짜 쿼터 대상이다.
        for n in ["브라질", "아르헨티나", "우루과이", "콜롬비아"] {
            #expect(!laLiga.isEUEquivalent(n))
            #expect(!ligue1.isEUEquivalent(n))
        }
        // 갈리는 지점: 리그1만 벨라루스와 프랑스 해외영토를 넣고,
        // 라리가만 튀르크어 사용국기구를 통째로 넣어 투르크메니스탄이 포함된다.
        #expect(ligue1.isEUEquivalent("벨라루스"))
        #expect(!laLiga.isEUEquivalent("벨라루스"))
        #expect(ligue1.isEUEquivalent("마르티니크"))
        #expect(laLiga.isEUEquivalent("투르크메니스탄"))
        #expect(!ligue1.isEUEquivalent("투르크메니스탄"))
        // 브렉시트는 두 리그 모두에 적용된다.
        #expect(!laLiga.isEUEquivalent("잉글랜드"))
        #expect(!ligue1.isEUEquivalent("잉글랜드"))
        // 목록을 읽지 않은 리그는 좁은 EU/EEA로 되돌아간다.
        #expect(RegistrationRules["이탈리아 세리에 A"]!.euEquivalent == nil)
        #expect(!RegistrationRules["이탈리아 세리에 A"]!.isEUEquivalent("세네갈"))
    }

    /// 프리미어 리그는 아일랜드와 영국 해외영토까지 국내로 친다.
    @Test("프리미어 리그의 국내 인정 범위와 면제 연령")
    func premierLeagueDomestic() {
        let r = RegistrationRules["잉글랜드 프리미어 리그"]!
        #expect(r.confidence == .inGame)
        #expect(r.exemptUnderAge == 22)          // "21세 이하 자동 출전"
        #expect(r.isDomestic("아일랜드"))
        #expect(r.isDomestic("웨일스"))
        #expect(r.isDomestic("지브롤터"))
        #expect(!r.isDomestic("프랑스"))
    }

    /// 리그 1의 연령 규정은 면제가 아니라 하한이다. 둘을 헷갈리면 유망주를 통째로 놓친다.
    @Test("리그 1은 면제가 아니라 출전 연령 하한을 둔다")
    func ligue1HasFloorNotExemption() {
        let r = RegistrationRules["프랑스 리그 1 맥도날드"]!
        #expect(r.minimumAge == 17)
        #expect(r.exemptUnderAge == nil)
    }

    @Test("라리가는 필드 선수 상한을 따로 둔다")
    func laLigaOutfieldCap() {
        let r = RegistrationRules["스페인 프리메라 디비전"]!
        #expect(r.squadCap == 25)
        #expect(r.outfieldMax == 23)
    }

    /// 유럽 대회는 국내 리그와 별개의 명단을 쓴다. 세리에 A 25인을 통과한 선수가 A리스트에
    /// 자리가 없을 수 있고, 골키퍼 최소 2명은 "너무 많아서"가 아니라 "너무 적어서" 깨지는
    /// 유일한 규정이다.
    @Test("UEFA 세 대회는 같은 등록 규정을 쓴다")
    func uefaCompetitions() {
        #expect(RegistrationRules.continental.count == 3)
        for r in RegistrationRules.continental {
            #expect(r.confidence == .inGame)
            #expect(r.squadCap == 25)
            #expect(r.homegrownMin == 8)
            #expect(r.clubTrainedMin == 4)
            #expect(r.goalkeeperMin == 2)
        }
        // 리그 이름으로는 찾히지 않아야 한다 — player.league 값이 아니기 때문이다.
        #expect(RegistrationRules["UEFA 챔피언스 리그"] == nil)
        #expect(RegistrationRules.uefaChampionsLeague.league == "UEFA 챔피언스 리그")
        // 유럽 대회 판정 대상에서 비유럽 리그는 빠진다.
        #expect(RegistrationRules.europeanLeagues.contains("이탈리아 세리에 A"))
        #expect(!RegistrationRules.europeanLeagues.contains("한국 하나은행 K리그 1"))
    }

    @Test("골키퍼가 모자라면 부족분으로 보고한다")
    func goalkeeperShortfall() {
        var gk = [Int](repeating: 1, count: 15)
        gk[Position.gk.rawValue] = 20
        let outfield = (0..<20).map { i in makePlayer(id: UInt32(i), birthDate: born(1996)) }
        let one = outfield + [makePlayer(id: 90, birthDate: born(1996), positionRatings: gk)]
        let reg = SquadRegistration(squad: one, rules: .uefaChampionsLeague, on: today)
        #expect(reg.goalkeeperCount == 1)
        #expect(reg.shortfalls.contains { $0.contains("골키퍼") })
        // 협회 육성은 국적으로 근사할 수 없으므로 0명이라고 단정하지 않는다.
        #expect(reg.summary.contains("판정 불가"))

        let two = one + [makePlayer(id: 91, birthDate: born(1996), positionRatings: gk)]
        let ok = SquadRegistration(squad: two, rules: .uefaChampionsLeague, on: today)
        #expect(ok.shortfalls.isEmpty)
    }

    @Test("모든 항목은 출처를 갖는다")
    func everyEntryIsSourced() {
        for r in RegistrationRules.all {
            #expect(!r.sources.isEmpty, "\(r.league)에 출처가 없다")
        }
    }

    /// FM이 다르게 모델링한다고 보고된 리그는 경고만 하고 영입을 막지 않는다.
    @Test("출처가 불확실한 리그는 영입을 막지 못한다")
    func uncertainNeverBlocks() {
        // 게임에서 직접 확인한 리그는 이제 막을 수 있다. 남은 불확실 항목은 MLS 뿐이다.
        #expect(RegistrationRules["미국 메이저 리그 사커"]!.confidence == .uncertain)
        #expect(!RegistrationRules["미국 메이저 리그 사커"]!.mayBlock)
        #expect(RegistrationRules["한국 하나은행 K리그 1"]!.mayBlock)
        #expect(RegistrationRules["잉글랜드 프리미어 리그"]!.mayBlock)
    }
}

@Suite("스쿼드 등록")
struct SquadRegistrationTests {
    private func laLigaSquad(seniors: Int, nonEU: Int) -> [Player] {
        (0..<seniors).map { i in
            makePlayer(id: UInt32(i), league: "스페인 프리메라 디비전",
                       nationality: i < nonEU ? "브라질" : "스페인",
                       birthDate: born(1996))          // 30세 — 면제 대상 아님
        }
    }

    /// 라리가는 게임 화면에서 면제 연령을 확인하지 못해 비워 뒀으므로, 면제 동작은 실제로
    /// 면제가 확인된 프리미어 리그(21세 이하)로 검증한다.
    @Test("면제 연령 미만은 슬롯을 쓰지 않는다")
    func exemption() {
        let rules = RegistrationRules["잉글랜드 프리미어 리그"]!   // 21세 이하 면제
        var squad = (0..<20).map { i in
            makePlayer(id: UInt32(i), league: "잉글랜드 프리미어 리그",
                       nationality: "잉글랜드", birthDate: born(1996))
        }
        squad.append(makePlayer(id: 99, league: "잉글랜드 프리미어 리그",
                                nationality: "잉글랜드", birthDate: born(2008)))
        let reg = SquadRegistration(squad: squad, rules: rules, on: today)
        #expect(reg.slotsUsed == 20)
        #expect(reg.exempt.count == 1)
        #expect(reg.slotsFree == 5)
    }

    @Test("정원이 차면 영입이 막힌다")
    func squadFull() {
        let rules = RegistrationRules["스페인 프리메라 디비전"]!
        let reg = SquadRegistration(squad: laLigaSquad(seniors: 25, nonEU: 0), rules: rules, on: today)
        #expect(reg.slotsFree == 0)
        let target = makePlayer(id: 500, league: "잉글랜드 프리미어 리그",
                                nationality: "스페인", birthDate: born(1996))
        let v = reg.verdict(signing: target, on: today)
        #expect(!v.fits)
        #expect(v.reasons.contains { $0.contains("등록 인원") })
    }

    @Test("비EU 쿼터가 차면 비EU 선수만 막힌다")
    func nonEUQuota() {
        let rules = RegistrationRules["스페인 프리메라 디비전"]!
        let reg = SquadRegistration(squad: laLigaSquad(seniors: 20, nonEU: 3), rules: rules, on: today)
        #expect(reg.nonEUCount == 3)
        #expect(reg.nonEUFree == 0)

        let brazilian = makePlayer(id: 500, league: "브라질 세리에 A",
                                   nationality: "브라질", birthDate: born(1996))
        #expect(!reg.verdict(signing: brazilian, on: today).fits)

        // 같은 자리를 노리는 EU 선수는 통과해야 한다 — 쿼터는 국적에만 걸린다.
        let french = makePlayer(id: 501, league: "프랑스 리그 1 맥도날드",
                                nationality: "프랑스", birthDate: born(1996))
        #expect(reg.verdict(signing: french, on: today).fits)
    }

    /// 브렉시트 이후 잉글랜드 선수는 라리가에서 비EU다. 이걸 놓치면 영입 불가 선수를 추천한다.
    @Test("잉글랜드 선수는 라리가에서 비EU 자리를 쓴다")
    func englishIsNonEU() {
        let rules = RegistrationRules["스페인 프리메라 디비전"]!
        let reg = SquadRegistration(squad: laLigaSquad(seniors: 20, nonEU: 3), rules: rules, on: today)
        let english = makePlayer(id: 502, league: "잉글랜드 프리미어 리그",
                                 nationality: "잉글랜드", birthDate: born(1996))
        #expect(!reg.verdict(signing: english, on: today).fits)
    }

    /// 세리에 A는 보유 9명이어도 위반이 아니다 — 경고만 남고 영입 자체는 통과해야 한다.
    @Test("세리에 A 비EU 보유는 영입을 막지 않는다")
    func serieACarriesNonEU() {
        let rules = RegistrationRules["이탈리아 세리에 A"]!
        let squad = (0..<20).map { i in
            makePlayer(id: UInt32(i), nationality: i < 9 ? "브라질" : "이탈리아",
                       birthDate: born(1996))
        }
        let reg = SquadRegistration(squad: squad, rules: rules, on: today)
        #expect(reg.nonEUCount == 9)
        let target = makePlayer(id: 600, nationality: "아르헨티나", birthDate: born(1996))
        let v = reg.verdict(signing: target, on: today)
        #expect(v.fits)                                        // 막히지 않는다
        #expect(v.reasons.contains { $0.contains("시즌") })     // 다만 경고는 남는다
    }

    @Test("면제 연령 선수는 정원이 차 있어도 들어간다")
    func youngSigningAlwaysFits() {
        let rules = RegistrationRules["잉글랜드 프리미어 리그"]!
        let squad = (0..<25).map { i in
            makePlayer(id: UInt32(i), league: "잉글랜드 프리미어 리그",
                       nationality: "잉글랜드", birthDate: born(1996))
        }
        let reg = SquadRegistration(squad: squad, rules: rules, on: today)
        #expect(reg.slotsFree == 0)
        let senior = makePlayer(id: 700, nationality: "브라질", birthDate: born(1996))
        #expect(!reg.verdict(signing: senior, on: today).fits)
        let wonderkid = makePlayer(id: 701, nationality: "브라질", birthDate: born(2009))  // 17세
        #expect(reg.verdict(signing: wonderkid, on: today).fits)
    }

    /// 게임 화면 실측(2026-08-09). FM26은 현실의 2026년 쿼터 폐지를 반영하지 않고
    /// 옛 규정을 쓴다 — 외국인 6명 등록, 외국인 골키퍼 금지, 북한 국적은 국내 취급.
    /// 웹 자료만 믿었으면 전부 틀렸을 항목들이다.
    @Test("K리그는 게임 화면 값과 일치한다")
    func kLeagueMatchesTheGame() {
        let rules = RegistrationRules["한국 하나은행 K리그 1"]!
        #expect(rules.confidence == .inGame)
        #expect(rules.squadCap == 99)
        #expect(rules.foreignLimit == 6)
        #expect(rules.foreignGoalkeeperMax == 0)
        #expect(rules.isDomestic("북한"))
        #expect(rules.isDomestic("대한민국"))
        #expect(!rules.isDomestic("브라질"))
        #expect(rules.sameLeagueLoansInMax == 3)
        #expect(rules.otherLeagueLoansInMax == 3)
        let squad = (0..<30).map { i in
            makePlayer(id: UInt32(i), league: "한국 하나은행 K리그 1",
                       nationality: i < 6 ? "브라질" : "대한민국", birthDate: born(1996))
        }
        let reg = SquadRegistration(squad: squad, rules: rules, on: today)
        #expect(reg.foreignCount == 6)
        #expect(reg.foreignFree == 0)
        // 외국인 6명이 찼으니 일곱 번째는 막힌다.
        #expect(!reg.verdict(signing: makePlayer(id: 800, nationality: "브라질",
                                                 birthDate: born(1996)), on: today).fits)
        // 북한 국적은 국내 선수라 쿼터를 쓰지 않는다.
        #expect(reg.verdict(signing: makePlayer(id: 801, nationality: "북한",
                                                birthDate: born(1996)), on: today).fits)
    }

    /// 아무리 좋은 골키퍼라도 K리그에는 등록할 수 없다. 순위만 잘 매기고 이걸 놓치면
    /// 추천 자체가 쓸모없어진다.
    @Test("K리그는 외국인 골키퍼를 등록할 수 없다")
    func kLeagueBansForeignKeepers() {
        let rules = RegistrationRules["한국 하나은행 K리그 1"]!
        var ratings = [Int](repeating: 1, count: 15)
        ratings[Position.gk.rawValue] = 20
        let squad = (0..<20).map { i in
            makePlayer(id: UInt32(i), league: "한국 하나은행 K리그 1",
                       nationality: "대한민국", birthDate: born(1996))
        }
        let reg = SquadRegistration(squad: squad, rules: rules, on: today)
        let keeper = makePlayer(id: 900, nationality: "브라질", birthDate: born(1996),
                                positionRatings: ratings)
        #expect(keeper.isGoalkeeper)
        let v = reg.verdict(signing: keeper, on: today)
        #expect(!v.fits)
        #expect(v.reasons.contains { $0.contains("골키퍼") })
        // 같은 골키퍼라도 국내 선수면 통과한다.
        let korean = makePlayer(id: 901, nationality: "대한민국", birthDate: born(1996),
                                positionRatings: ratings)
        #expect(reg.verdict(signing: korean, on: today).fits)
    }
}
