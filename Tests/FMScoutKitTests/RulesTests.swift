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
        #expect(serieA.nonEUSigningsPerSeason == 2)

        let laLiga = RegistrationRules["스페인 프리메라 디비전"]!
        #expect(laLiga.nonEULimit == 3)
        #expect(laLiga.nonEUSigningsPerSeason == nil)

        // 리그 1이 라리가보다 한 자리 많다 — 두 값을 가르는 기준점.
        #expect(RegistrationRules["프랑스 리그 1 맥도날드"]!.nonEULimit == 4)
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

    @Test("K리그는 인원 상한이 없다")
    func kLeagueUncapped() {
        let rules = RegistrationRules["한국 하나은행 K리그 1"]!
        #expect(rules.squadCap == nil)
        #expect(rules.matchdayForeignLimit == 5)
        let squad = (0..<30).map { i in
            makePlayer(id: UInt32(i), league: "한국 하나은행 K리그 1",
                       nationality: i < 6 ? "브라질" : "대한민국", birthDate: born(1996))
        }
        let reg = SquadRegistration(squad: squad, rules: rules, on: today)
        #expect(reg.slotsFree == nil)
        #expect(reg.verdict(signing: makePlayer(id: 800, nationality: "브라질",
                                                birthDate: born(1996)), on: today).fits)
    }
}
