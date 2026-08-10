import Foundation

/// 사용자가 실제로 쓰는 전술.
///
/// 이게 없을 때는 포지션마다 **기본 역할** 하나로만 재고 있었다. 왼쪽 미드를 늘 윙어로 보는
/// 식이라, 인버티드 윙어를 쓰는 사람에게는 계속 엉뚱한 자리에서 점수를 매긴 셈이다.
/// 전술을 알려 주면 **그 사람이 실제로 시킬 역할**로 재고, 영입 후보도 그 역할 기준으로 찾는다.
///
/// FM 안의 전술을 읽어 오지는 않는다 — 메모리에서 찾지 못했고, 찾더라도 사용자가 경기마다
/// 바꾸는 것을 따라가기 어렵다. 대신 **직접 적게** 한다. 틀리면 사용자가 고칠 수 있고,
/// 그게 조용히 틀린 기본값보다 낫다.
public struct Tactic: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// 열한 자리. 순서는 뒤에서 앞으로 두는 편이 읽기 쉽다.
    public var slots: [Slot]

    public init(id: UUID = UUID(), name: String, slots: [Slot]) {
        self.id = id
        self.name = name
        self.slots = slots
    }

    /// 한 사람이 맡는 자리. FM26은 공격 시와 수비 시에 **포메이션이 다를 수 있어서**,
    /// 같은 선수가 두 국면에서 다른 자리에 서고 다른 역할을 맡는다 — 윙어가 공격 시에는
    /// 앞에 서다가 공을 잃으면 미드필드로 내려오는 식이다. 그래서 슬롯이 두 벌을 들고 있다.
    ///
    /// 수비 쪽을 안 적으면 공격 쪽과 같은 자리로 보고, 역할은 그 자리의 기본 수비 역할로 본다.
    /// 대부분의 사용자가 처음에는 공격 형태만 적을 것이므로, **그 상태로도 답이 나와야 한다.**
    public struct Slot: Codable, Sendable, Equatable, Identifiable {
        public var id: UUID
        public var position: Position
        /// ``Role/id``. 역할 정의가 바뀌어도 저장본이 깨지지 않도록 문자열로 둔다.
        public var roleID: String
        /// 수비 시 자리. `nil`이면 공격 시와 같다.
        public var oopPosition: Position?
        /// 수비 시 역할. `nil`이면 그 자리의 기본 수비 역할.
        public var oopRoleID: String?

        public init(id: UUID = UUID(), position: Position, roleID: String,
                    oopPosition: Position? = nil, oopRoleID: String? = nil) {
            self.id = id
            self.position = position
            self.roleID = roleID
            self.oopPosition = oopPosition
            self.oopRoleID = oopRoleID
        }

        public func position(in phase: Role.Phase) -> Position {
            phase == .inPossession ? position : (oopPosition ?? position)
        }

        public func role(in phase: Role.Phase) -> Role {
            let at = position(in: phase)
            let id = phase == .inPossession ? roleID : oopRoleID
            if let id, let found = Role.byID(id), found.phase == phase { return found }
            return Role.primary(for: at, phase: phase)
        }

        public var role: Role { role(in: .inPossession) }
    }

    /// 이 전술이 이 자리에 시키는 역할. 같은 자리가 둘이면 첫 번째.
    public func role(for position: Position, phase: Role.Phase = .inPossession) -> Role? {
        slots.first { $0.position(in: phase) == position }?.role(in: phase)
    }

    /// 전술이 실제로 쓰는 자리들. 국면마다 다를 수 있다.
    public func positions(in phase: Role.Phase = .inPossession) -> [Position] {
        var seen = [Position]()
        for s in slots {
            let p = s.position(in: phase)
            if !seen.contains(p) { seen.append(p) }
        }
        return seen
    }

    public var positions: [Position] { positions(in: .inPossession) }

    /// 두 국면에서 쓰는 자리 전부. 스쿼드를 진단할 때는 이쪽을 봐야 한다 —
    /// 공격 형태에만 나오는 자리도, 수비 형태에만 나오는 자리도 사람이 필요하다.
    public var allPositions: [Position] {
        var seen = positions(in: .inPossession)
        for p in positions(in: .outOfPossession) where !seen.contains(p) { seen.append(p) }
        return seen
    }

    // ── 흔한 포메이션 ───────────────────────────────────────────────────────

    public static func preset(_ name: String) -> Tactic? { presets.first { $0.name == name } }

    public static let presets: [Tactic] = [
        Tactic(name: "4-2-3-1", slots: [
            .init(position: .gk, roleID: "goalkeeper"),
            .init(position: .dl, roleID: "fullBack"), .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "ballPlayingCentreBack"), .init(position: .dr, roleID: "fullBack"),
            .init(position: .dm, roleID: "defensiveMidfielder"), .init(position: .mc, roleID: "deepLyingPlaymaker"),
            .init(position: .aml, roleID: "insideForward"), .init(position: .amc, roleID: "advancedPlaymaker"),
            .init(position: .amr, roleID: "insideForward"),
            .init(position: .st, roleID: "centreForward"),
        ]),
        Tactic(name: "4-3-3", slots: [
            .init(position: .gk, roleID: "goalkeeper"),
            .init(position: .dl, roleID: "fullBack"), .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "centreBack"), .init(position: .dr, roleID: "fullBack"),
            .init(position: .dm, roleID: "defensiveMidfielder"), .init(position: .mc, roleID: "boxToBoxMidfielder"),
            .init(position: .mc, roleID: "advancedPlaymaker"),
            .init(position: .aml, roleID: "winger"), .init(position: .amr, roleID: "winger"),
            .init(position: .st, roleID: "centreForward"),
        ]),
        Tactic(name: "3-5-2", slots: [
            .init(position: .gk, roleID: "goalkeeper"),
            .init(position: .dc, roleID: "centreBack"), .init(position: .dc, roleID: "ballPlayingCentreBack"),
            .init(position: .dc, roleID: "centreBack"),
            .init(position: .wbl, roleID: "wingBack"), .init(position: .wbr, roleID: "wingBack"),
            .init(position: .dm, roleID: "defensiveMidfielder"), .init(position: .mc, roleID: "boxToBoxMidfielder"),
            .init(position: .amc, roleID: "advancedPlaymaker"),
            .init(position: .st, roleID: "centreForward"), .init(position: .st, roleID: "targetForward"),
        ]),
        Tactic(name: "4-4-2", slots: [
            .init(position: .gk, roleID: "goalkeeper"),
            .init(position: .dl, roleID: "fullBack"), .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "centreBack"), .init(position: .dr, roleID: "fullBack"),
            .init(position: .ml, roleID: "winger"), .init(position: .mc, roleID: "boxToBoxMidfielder"),
            .init(position: .mc, roleID: "deepLyingPlaymaker"), .init(position: .mr, roleID: "winger"),
            .init(position: .st, roleID: "centreForward"), .init(position: .st, roleID: "targetForward"),
        ]),
    ]
}

/// 전술을 디스크에 둔다. 숏리스트와 같은 자리.
public struct TacticStore: Sendable {
    public let url: URL

    public init(url: URL? = nil) {
        self.url = url ?? SnapshotStore.defaultDirectory
            .deletingLastPathComponent()
            .appendingPathComponent("tactic.json")
    }

    /// 저장된 전술. 없으면 `nil` — **기본 전술을 지어내지 않는다.**
    /// 사용자가 4-2-3-1을 쓰지 않는데 그렇게 가정하면 모든 판정이 조용히 틀어진다.
    public func load() -> Tactic? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Tactic.self, from: data)
    }

    public func save(_ tactic: Tactic?) throws {
        guard let tactic else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(tactic).write(to: url, options: .atomic)
    }
}

// ── 두 국면에서의 적합도 ────────────────────────────────────────────────────

/// 한 자리에서 한 선수가 두 국면에 각각 얼마나 맞는지.
///
/// FM26은 두 역할을 따로 별점으로 매긴다. 우리도 따로 낸다 — 하나로 합치지 않는 이유는,
/// 수비 역할이 속성 두셋으로만 정의돼 있어서 평균을 내면 그 거친 점수가 공격 쪽 판단까지
/// 흔들기 때문이다. **순위는 공격 시 점수로 매기고, 수비 시 점수는 함께 보여 준다.**
public struct SlotFit: Sendable {
    public let slot: Tactic.Slot
    public let inPossession: RoleRating
    public let outOfPossession: RoleRating

    /// 수비 시 적합도가 공격 시보다 확연히 떨어지는가 — 공을 잃었을 때 구멍이 되는 자리다.
    public var defensivelyExposed: Bool {
        outOfPossession.score + 10 < inPossession.score
    }
}

public extension Player {
    /// 이 전술의 한 자리에 이 선수를 뒀을 때, 두 국면에서의 적합도.
    func fit(in slot: Tactic.Slot) -> SlotFit {
        SlotFit(slot: slot,
                inPossession: rating(for: slot.role(in: .inPossession)),
                outOfPossession: rating(for: slot.role(in: .outOfPossession)))
    }
}
