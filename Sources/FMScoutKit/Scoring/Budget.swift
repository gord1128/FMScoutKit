import Foundation

/// What the club can actually pay, and what that means for a signing.
///
/// Every amount here is in pounds, the unit the game stores, so a guide value and a budget can be
/// compared without converting either. Only the display converts — see `Money`.
///
/// **What this deliberately does not compute: wage headroom.** The game gives a total wage budget,
/// and the wage bill it is measured against includes staff, whose wages the dump does not carry.
/// Subtracting only the players' wages would leave a headroom that is too generous by however much
/// the coaching staff costs, and a number that is quietly wrong is worse than one the screen does
/// not show. What can be said honestly is where a wage would place a player among the ones the club
/// already pays, which is the question behind "can we afford him" anyway.
public struct Budget: Sendable {
    public let transfer: Int
    /// Per week, and total rather than remaining — the game reports the budget, not the headroom.
    public let wage: Int
    public let balance: Int
    /// The wages the club pays its own players, per week. Excludes staff.
    public let playerWageBill: Int
    /// The highest wage on the books, which is what a new top earner would displace.
    public let topWage: Int

    public init?(snapshot: Snapshot) {
        guard snapshot.me.hasFinances else { return nil }
        transfer = snapshot.me.transferBudget
        wage = snapshot.me.wageBudget
        balance = snapshot.me.balance
        let wages = snapshot.squad.map(\.weeklyWage)
        playerWageBill = wages.reduce(0, +)
        topWage = wages.max() ?? 0
    }

    /// How a fee sits against the transfer budget.
    public enum Reach: String, Sendable {
        /// Inside the budget with room to spare.
        case comfortable
        /// Inside it, but most of it.
        case stretch
        /// Over the budget. Not impossible — clubs sell, and the board can be asked — but it is
        /// not a signing the club can make today.
        case beyond
        /// No asking price recorded. Most players have one; some never do.
        case unpriced

        public var koreanName: String {
            switch self {
            case .comfortable: "예산 내"
            case .stretch: "예산 대부분"
            case .beyond: "예산 초과"
            case .unpriced: "이적 가치 미상"
            }
        }
    }

    public func reach(forFee fee: Int) -> Reach {
        guard fee > 0 else { return .unpriced }
        guard transfer > 0 else { return .beyond }
        let share = Double(fee) / Double(transfer)
        if share <= 0.6 { return .comfortable }
        if share <= 1.0 { return .stretch }
        return .beyond
    }

    public func reach(for player: Player) -> Reach { reach(forFee: player.guideValue) }

    /// What share of the transfer budget a fee would take, 0–1 and beyond.
    public func share(ofBudget fee: Int) -> Double? {
        guard transfer > 0, fee > 0 else { return nil }
        return Double(fee) / Double(transfer)
    }

    /// Where a wage would rank among the club's own players — 1 means a new top earner.
    /// `nil` when the club pays nobody, which happens at clubs the save does not simulate.
    public func wageRank(_ weekly: Int, in squad: [Player]) -> Int? {
        guard weekly > 0, !squad.isEmpty else { return nil }
        return squad.filter { $0.weeklyWage > weekly }.count + 1
    }

    /// A sentence for the user, or `nil` when there is nothing worth saying.
    public func note(for player: Player, squad: [Player]) -> String? {
        var parts = [String]()
        if let share = share(ofBudget: player.guideValue) {
            // 「예산의 …%로 예산을 넘습니다」는 한 마디에 '예산'이 두 번이고, 넘는다는 말은
            // 옆의 「예산 초과」 표가 이미 한다. 두 갈래를 같은 꼴로 맞춘다.
            parts.append("이적료가 이적 예산의 \(Int(share * 100))%입니다")
        }
        if player.weeklyWage > 0, let rank = wageRank(player.weeklyWage, in: squad) {
            parts.append(rank == 1
                ? "주급이 우리 최고 연봉자보다 높습니다"
                : "주급이 우리 \(rank)번째 수준입니다")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
