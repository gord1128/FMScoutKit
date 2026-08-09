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
        // 라리가·리그1에는 국내 홈그로운 쿼터가 없다. UEFA List A 규정과 혼동한 값이었다.
        #expect(RegistrationRules["스페인 프리메라 디비전"]!.homegrownMin == nil)
        #expect(RegistrationRules["프랑스 리그 1 맥도날드"]!.homegrownMin == nil)
        // LFP는 25인 상한을 확인해 주는 출처가 없다 — 없는 제약을 만들어 영입을 막지 않는다.
        #expect(RegistrationRules["프랑스 리그 1 맥도날드"]!.squadCap == nil)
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
        #expect(RegistrationRules["독일 분데스리가"]!.squadCap == nil)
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
        #expect(RegistrationRules["독일 분데스리가"]!.registrationOpen(on: today) == nil)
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

    @Test("면제 연령 미만은 슬롯을 쓰지 않는다")
    func exemption() {
        let rules = RegistrationRules["스페인 프리메라 디비전"]!   // U23 면제
        var squad = laLigaSquad(seniors: 20, nonEU: 0)
        squad.append(makePlayer(id: 99, league: "스페인 프리메라 디비전", birthDate: born(2008)))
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

    @Test("면제 연령 선수는 어떤 쿼터도 쓰지 않는다")
    func youngSigningAlwaysFits() {
        let rules = RegistrationRules["스페인 프리메라 디비전"]!
        let reg = SquadRegistration(squad: laLigaSquad(seniors: 25, nonEU: 3), rules: rules, on: today)
        let wonderkid = makePlayer(id: 700, nationality: "브라질", birthDate: born(2009))  // 17세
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
