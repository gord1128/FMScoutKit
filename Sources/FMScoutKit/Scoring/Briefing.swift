import Foundation

/// 대시보드 맨 위에 뜨는 몇 줄. **앱이 직접 쓴다.**
///
/// 조언자(AI)에게 맡기지 않는다. 이 카드는 사실을 나열하는 자리라 문장력이 필요 없고,
/// 늘 떠 있어야 하는데 키가 없는 사람에게는 빈 카드가 된다. 그리고 여기 적히는 것은
/// 전부 이미 계산된 값이라, 모델이 다시 말하게 하면 틀릴 여지만 생긴다.
///
/// **근거가 없는 줄은 그리지 않는다.** 보관본이 하나뿐이면 변화 항목이 통째로 빠진다 —
/// 칸을 비워 두는 것이 아니라 없앤다. 숫자가 없는데 자리를 남기면 사용자는 그 자리에
/// 무언가 있어야 한다고 읽는다.
///
/// 여기 없는 것들도 분명히 해 둔다. **경기 기록·평점·다른 구단의 관심은 덤프에 없다.**
/// "최근 6경기", "두 구단이 접촉했다" 같은 문장은 지어내지 않는 한 쓸 수 없다.
/// 잠재 능력(PA)도 화면에 내지 않는다 — 그 규칙은 이 카드에서도 같다.
public struct Briefing: Sendable {

    public enum Kind: Sendable, Hashable {
        /// 계약이 얼마 안 남았다.
        case contractExpiry
        /// 지난 보관본보다 나아졌다.
        case rising
        /// 지난 보관본보다 나빠졌다.
        case falling
        /// 몇 해 뒤 이 자리가 빈다.
        case opening
        /// 우리가 노리던 선수가 이적/임대 명단에 올라 있다.
        case listed

        public var koreanName: String {
            switch self {
            case .contractExpiry: "계약 만료"
            case .rising: "급상승"
            case .falling: "급하락"
            case .opening: "자리 비어 감"
            case .listed: "명단에 올랐음"
            }
        }
    }

    public struct Item: Sendable, Identifiable {
        public let id: String
        public let kind: Kind
        public let text: String
        /// 이 줄이 가리키는 선수. 눌러서 상세로 갈 수 있게 한다.
        public let player: Player?
    }

    public let items: [Item]
    public var isEmpty: Bool { items.isEmpty }

    /// FM에서 계약이 이만큼 남으면 다른 구단과 사전계약을 맺을 수 있다.
    /// 규칙이지 우리가 정한 값이 아니므로 이름을 붙여 둔다.
    static let preContractMonths = 6

    /// 이 정도는 움직여야 "변했다"고 말한다. 적합도는 0–100이라 1점 미만은 반올림 노이즈에
    /// 가깝고, 그런 것까지 알리면 카드가 매번 다른 이름으로 채워져 아무도 읽지 않게 된다.
    static let meaningfulDelta = 1.0

    /// - Parameters:
    ///   - renewals: 계약이 걸린 선수들. 없으면 계약 항목이 빠진다.
    ///   - succession: 몇 해 뒤 비는 자리. 없으면 그 항목이 빠진다.
    ///   - diff: 직전 보관본과의 변화. **보관본이 둘 이상일 때만 있다.**
    ///   - targets: 영입 후보들(`TransferPlan.incoming`). 명단에 오른 선수를 **우리가
    ///     노리던 후보 중에서만** 고르는 데 쓴다.
    public init(renewals: Renewals? = nil,
                succession: Succession? = nil,
                diff: SnapshotDiff? = nil,
                targets: [TransferPlan.Target] = [],
                limit: Int = 5) {
        var out = [Item]()

        // 시간이 정해 버리는 것부터. 계약은 기다리면 선택지가 사라진다.
        for item in (renewals?.toExtend ?? [])
            .sorted(by: { $0.urgency > $1.urgency }).prefix(2) {
            out.append(Item(id: "contract-\(item.player.id)",
                            kind: .contractExpiry,
                            text: Self.contractSentence(item),
                            player: item.player))
        }

        for slot in (succession?.openings ?? []).filter(\.needsSigning).prefix(1) {
            let years = succession?.horizon ?? 3
            out.append(Item(id: "opening-\(slot.position.rawValue)",
                            kind: .opening,
                            text: "\(slot.position.koreanName) 자리가 \(years)년 뒤 빕니다. "
                                + "\(slot.starter.displayName)\(slot.starter.displayName.objectParticle) "
                                + "물려받을 사람이 지금 스쿼드에 없습니다.",
                            player: slot.starter))
        }

        // 명단에 오른 선수는 이 세이브에 423명이다. 전부 알리면 소음이므로, **우리가
        // 이미 노리던 자리의 후보**일 때만 말한다 — 그때는 값이 내려갔다는 뜻이고 지금이
        // 붙어야 할 때라는 뜻이다.
        for target in targets
            .filter({ $0.player.transferStatus != .none }).prefix(1) {
            let status = target.player.transferStatus.koreanName ?? ""
            out.append(Item(id: "listed-\(target.player.id)",
                            kind: .listed,
                            text: "\(target.player.displayName)"
                                + "(\(target.player.club ?? "무소속"))"
                                + "\(target.player.displayName.subjectParticle) \(status)에 올라 있습니다. "
                                + "\(target.role.koreanName) 후보로 보던 선수입니다.",
                            player: target.player))
        }

        // 변화는 보관본이 둘 이상일 때만 말할 수 있다.
        if let diff, let since = diff.from {
            for change in diff.improved.filter({ $0.delta >= Self.meaningfulDelta }).prefix(1) {
                out.append(Item(id: "rising-\(change.player.id)",
                                kind: .rising,
                                text: Self.changeSentence(change, since: since, up: true),
                                player: change.player))
            }
            for change in diff.declined.filter({ -$0.delta >= Self.meaningfulDelta }).prefix(1) {
                out.append(Item(id: "falling-\(change.player.id)",
                                kind: .falling,
                                text: Self.changeSentence(change, since: since, up: false),
                                player: change.player))
            }
        }

        items = Array(out.prefix(limit))
    }

    private static func contractSentence(_ item: Renewals.Item) -> String {
        let name = item.player.displayName
        let months = item.monthsLeft
        if months <= preContractMonths {
            return "\(name)의 계약이 \(months)개월 남았습니다. "
                + "이미 다른 구단과 사전계약할 수 있는 시점입니다."
        }
        let until = months - preContractMonths
        return "\(name)의 계약이 \(months)개월 남았습니다. "
            + "\(until)개월 뒤면 다른 구단이 사전계약을 걸 수 있어 지금이 협상 적기입니다."
    }

    /// **경기 수로 말하지 않는다.** 우리가 아는 축은 보관본과 보관본 사이다.
    private static func changeSentence(_ c: SnapshotDiff.Change,
                                       since: FMDate, up: Bool) -> String {
        let arrow = up ? "↗" : "↘"
        return "\(c.player.displayName), \(since) 스냅샷 이후 "
            + "\(c.role.koreanName) 적합도 "
            + String(format: "%.1f → %.1f", c.before, c.after) + " \(arrow)."
    }
}
