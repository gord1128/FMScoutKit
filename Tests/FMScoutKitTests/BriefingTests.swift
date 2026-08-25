import Testing
import Foundation
@testable import FMScoutKit

/// 대시보드 브리핑.
///
/// 이 카드의 위험은 틀린 계산이 아니라 **지어낸 문장**이다. 원안에는 "최근 6경기에서"와
/// "두 구단이 접촉했다"가 있었는데 둘 다 덤프에 없는 데이터였다. 그래서 여기 테스트는
/// 대부분 "무엇을 말하지 않는가"를 지킨다.
@Suite("대시보드 브리핑")
struct BriefingTests {

    // ── 근거가 없으면 줄이 없다 ──────────────────────────────────────────────

    @Test("재료가 하나도 없으면 카드가 비어 있다")
    func nothingToSay() {
        let briefing = Briefing()
        #expect(briefing.isEmpty)
        #expect(briefing.items.isEmpty)
    }

    /// 보관본이 하나뿐이면 비교 대상이 없다. 그때 "변화 없음" 같은 줄을 그리면 사용자는
    /// 변화를 쟀는데 없었다고 읽는다 — 재 보지도 못했다는 뜻인데.
    @Test("보관본이 하나면 변화 항목이 아예 없다")
    func noDiffNoChangeLines() {
        let briefing = Briefing(diff: nil)
        #expect(!briefing.items.contains { $0.kind == .rising || $0.kind == .falling })
    }

    // ── 말하지 않는 것 ──────────────────────────────────────────────────────

    /// 경기 기록과 평점은 메모리에서 찾지 못했다. 앱이 사용자에게 이미 그렇게 말하고 있다.
    @Test("경기 수로 말하지 않는다")
    func neverCitesMatches() {
        for item in Self.fullBriefing().items {
            #expect(!item.text.contains("경기"), Comment(rawValue: item.text))
            #expect(!item.text.contains("평점"), Comment(rawValue: item.text))
        }
    }

    /// 잠재 능력은 어느 화면에도 내지 않는다. 브리핑도 화면이다.
    @Test("잠재 능력을 입에 담지 않는다")
    func neverMentionsPotential() {
        for item in Self.fullBriefing().items {
            #expect(!item.text.contains("잠재"), Comment(rawValue: item.text))
            #expect(!item.text.contains("PA"), Comment(rawValue: item.text))
        }
    }

    /// 다른 구단의 관심·접촉은 덤프에 없는 데이터다.
    @Test("다른 구단이 접촉했다고 하지 않는다")
    func neverClaimsInterest() {
        for item in Self.fullBriefing().items {
            #expect(!item.text.contains("접촉"), Comment(rawValue: item.text))
            #expect(!item.text.contains("관심을"), Comment(rawValue: item.text))
        }
    }

    // ── 계약 만료 ───────────────────────────────────────────────────────────

    @Test("사전계약이 열리기까지 남은 개월을 센다")
    func countsDownToPreContract() {
        let sentence = Briefing(renewals: Self.renewals(monthsLeft: 11)).items.first!.text
        #expect(sentence.contains("11개월 남음"))
        #expect(sentence.contains("5개월 뒤 사전계약이 열림"))       // 11 − 6
    }

    /// 이미 열려 있는데 "몇 개월 뒤면 열립니다"라고 하면 거짓이다.
    @Test("이미 사전계약이 가능하면 그렇다고 말한다")
    func saysWhenTheWindowIsAlreadyOpen() {
        let sentence = Briefing(renewals: Self.renewals(monthsLeft: 4)).items.first!.text
        #expect(sentence.contains("이미"))
        #expect(!sentence.contains("뒤면"))
    }

    @Test("급한 것부터, 그리고 두 명까지만")
    func mostUrgentFirstAndCapped() {
        let items = Briefing(renewals: Self.renewals(monthsLeft: 3, 9, 20)).items
        #expect(items.count == 2)
        #expect(items[0].text.contains("3개월"))
        #expect(items[1].text.contains("9개월"))
    }

    // ── 변화 ────────────────────────────────────────────────────────────────

    /// 0.4점 움직인 것까지 알리면 카드가 매번 다른 이름으로 채워져 아무도 읽지 않는다.
    @Test("반올림 수준의 움직임은 알리지 않는다")
    func ignoresNoise() {
        #expect(Briefing(diff: Self.diff(delta: 0.4)).items.isEmpty)
        #expect(!Briefing(diff: Self.diff(delta: 2.5)).items.isEmpty)
    }

    @Test("변화는 스냅샷을 축으로 말한다")
    func speaksInSnapshots() {
        let text = Briefing(diff: Self.diff(delta: 2.5)).items.first!.text
        #expect(text.contains("스냅샷 이후"))
        #expect(text.contains("58.0 → 60.5"))
    }

    @Test("줄마다 그 선수를 달고 있다")
    func carriesThePlayer() {
        let items = Briefing(renewals: Self.renewals(monthsLeft: 5),
                             diff: Self.diff(delta: 2.5)).items
        #expect(items.allSatisfy { $0.player != nil })
        #expect(Set(items.map(\.id)).count == items.count)   // id가 겹치면 목록이 깨진다
    }

    // ── 명단에 오름 ─────────────────────────────────────────────────────────

    /// `cflag` 아래 두 비트만 상태다. 0x40 자리에 뜻을 모르는 비트가 하나 더 있고,
    /// 그것까지 읽으면 멀쩡한 선수가 이적 명단으로 둔갑한다.
    @Test("cflag의 윗비트에 속지 않는다")
    func readsOnlyTheLowBits() {
        #expect(TransferStatus(flags: 0) == .none)
        #expect(TransferStatus(flags: 1) == .transferListed)
        #expect(TransferStatus(flags: 2) == .loanListed)
        #expect(TransferStatus(flags: 64) == .none)            // 0x40 만 — 상태 아님
        #expect(TransferStatus(flags: 65) == .transferListed)  // 0x40 | 1
    }

    /// 이 세이브에 이적 명단 선수가 423명이다. 전부 알리면 카드가 소음이 된다.
    @Test("우리가 노리던 후보가 아니면 말하지 않는다")
    func onlySpeaksOfOurTargets() {
        #expect(Briefing(targets: []).items.isEmpty)
    }

    @Test("명단에 오른 후보는 어디 소속이고 어느 자리 후보였는지 말한다")
    func namesClubAndRole() {
        let listed = makePlayer(id: 55, lastName: "Ramos", club: "Paris Saint-Germain",
                                transferStatus: .transferListed)
        let text = Briefing(targets: Self.targets(listed)).items.first!.text
        #expect(text.contains("Ramos"))
        #expect(text.contains("Paris Saint-Germain"))
        #expect(text.contains("이적 명단"))
        #expect(text.contains("후보로 보던"))
    }

    @Test("명단에 안 오른 후보는 이 줄에 나오지 않는다")
    func ignoresUnlistedTargets() {
        let plain = makePlayer(id: 56, lastName: "Plain", transferStatus: .none)
        #expect(Briefing(targets: Self.targets(plain)).items.isEmpty)
    }

    // ── 재료 ────────────────────────────────────────────────────────────────

    private static func fullBriefing() -> Briefing {
        Briefing(renewals: renewals(monthsLeft: 11, 4), diff: diff(delta: 2.5))
    }

    private static func targets(_ player: Player) -> [TransferPlan.Target] {
        [TransferPlan.Target(player: player, age: 24, positions: [.st], role: .centreForward,
                             score: 70, percentile: 80, improvement: 5, totalImprovement: 5,
                             projected: nil, monthsLeftOnContract: 24, registration: nil,
                             fitness: .now, usefulYears: 4, solvesSuccession: false)]
    }

    private static func renewals(monthsLeft: Int...) -> Renewals {
        Renewals(items: monthsLeft.enumerated().map { i, months in
            Renewals.Item(player: makePlayer(id: UInt32(100 + i), lastName: "L\(i)"),
                          age: 27, role: .centreBack, percentile: 80,
                          monthsLeft: months, action: .extend,
                          cover: nil, usefulYears: 4, reasons: [])
        })
    }

    private static func diff(delta: Double) -> SnapshotDiff {
        let p = makePlayer(id: 7, lastName: "Fillon")
        let change = SnapshotDiff.Change(
            player: p, age: 19, role: .centreBack,
            before: 58.0, after: 58.0 + delta,
            currentAbilityBefore: 120, currentAbilityAfter: 126, attributes: [])
        return SnapshotDiff(from: FMDate(packed: 0x07E9_00C1), to: FMDate(packed: 0x07E9_00E0),
                            daysApart: 31, scope: nil,
                            improved: delta > 0 ? [change] : [],
                            declined: delta < 0 ? [change] : [],
                            arrivals: [], departures: [], moves: [])
    }
}
