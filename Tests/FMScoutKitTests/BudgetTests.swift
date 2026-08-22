import Testing
@testable import FMScoutKit

/// Budgets arrive in pounds, the same unit as wages and guide values, so nothing here converts.
/// What is worth pinning down is the boundary between "we can do this" and "we cannot", and that
/// an old dump — which carries no finances at all — refuses to answer rather than answering zero.
struct BudgetTests {

    private func team(transfer: Int = 20_000_000, wage: Int = 3_000_000,
                      balance: Int = 50_000_000) -> ManagedTeam {
        ManagedTeam(manager: "나탈리아 윤", club: "Juventus", league: "이탈리아 세리에 A",
                    teamID: 881, balance: balance, transferBudget: transfer, wageBudget: wage)
    }

    private func player(_ id: UInt32, wage: Int, value: Int = 0) -> Player {
        makePlayer(id: id, weeklyWage: wage, guideValue: value)
    }

    @Test func oldDumpsHaveNoBudgetRatherThanAnEmptyOne() {
        let old = ManagedTeam(manager: "나", club: "Juventus", league: "세리에 A", teamID: 881)
        #expect(old.hasFinances == false)
        #expect(Budget(snapshot: Snapshot(me: old, date: nil, players: [])) == nil)
    }

    @Test func aFeeIsReadAgainstTheTransferBudget() {
        let snap = Snapshot(me: team(transfer: 20_000_000), date: nil, players: [])
        let b = Budget(snapshot: snap)!
        #expect(b.reach(forFee: 5_000_000) == .comfortable)
        #expect(b.reach(forFee: 12_000_000) == .comfortable) // 60%는 아직 여유 쪽
        #expect(b.reach(forFee: 12_000_001) == .stretch)
        #expect(b.reach(forFee: 20_000_000) == .stretch)   // 예산을 꽉 채우는 것은 아직 가능
        #expect(b.reach(forFee: 20_000_001) == .beyond)
        #expect(b.reach(forFee: 0) == .unpriced)
    }

    @Test func aClubWithNoTransferBudgetCanSignNobodyForAFee() {
        let snap = Snapshot(me: team(transfer: 0, wage: 1000, balance: 5), date: nil, players: [])
        let b = Budget(snapshot: snap)!
        #expect(b.reach(forFee: 1) == .beyond)
        #expect(b.share(ofBudget: 1) == nil)
    }

    @Test func wageRankSaysWhereANewSignignWouldSit() {
        let squad = [player(1, wage: 300_000),
                     player(2, wage: 100_000),
                     player(3, wage: 50_000)]
        let snap = Snapshot(me: team(), date: nil, players: squad)
        let b = Budget(snapshot: snap)!
        #expect(b.wageRank(400_000, in: squad) == 1)
        #expect(b.wageRank(200_000, in: squad) == 2)
        #expect(b.wageRank(10_000, in: squad) == 4)
        #expect(b.wageRank(0, in: squad) == nil)
    }

    @Test func theWageBillCountsOnlyTheClubsOwnPlayers() {
        let mine = [player(1, wage: 300_000), player(2, wage: 100_000)]
        let snap = Snapshot(me: team(), date: nil, players: mine)
        let b = Budget(snapshot: snap)!
        #expect(b.playerWageBill == 400_000)
        #expect(b.topWage == 300_000)
    }

    @Test func moneyReadsTheWayTheGameWritesIt() {
        // **이 줄들은 자릿수를 재는 시험이지 환율을 재는 시험이 아니다.** 금액은 옛
        // 유벤투스 세이브에서 가져온 것이라 지금 화면과 대조할 수 없다. 환율이 맞는지는
        // ExchangeRateTests 가 이번 세이브의 실측으로 따로 본다.
        #expect(Money.short(23_333_582, in: .won) == "₩438억")
        // 억 단위를 넘으면 소수점을 버린다.
        #expect(Money.short(2_885_592, in: .won) == "₩54억")
        #expect(Money.weekly(369_282, in: .won) == "₩6.9억/주")
        #expect(Money.short(5_000, in: .won) == "₩938만")
        #expect(Money.short(23_333_582, in: .pound) == "£23M")
        #expect(Money.short(-1_000_000, in: .pound) == "-£1.0M")
    }
}
