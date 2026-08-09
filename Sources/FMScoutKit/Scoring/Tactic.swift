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

    public struct Slot: Codable, Sendable, Equatable, Identifiable {
        public var id: UUID
        public var position: Position
        /// ``Role/id``. 역할 정의가 바뀌어도 저장본이 깨지지 않도록 문자열로 둔다.
        public var roleID: String

        public init(id: UUID = UUID(), position: Position, roleID: String) {
            self.id = id
            self.position = position
            self.roleID = roleID
        }

        public var role: Role {
            Role.all.first { $0.id == roleID } ?? Role.primary(for: position)
        }
    }

    /// 이 전술이 이 포지션에 시키는 역할. 같은 자리가 둘이면 첫 번째.
    public func role(for position: Position) -> Role? {
        slots.first { $0.position == position }?.role
    }

    /// 전술이 실제로 쓰는 자리들.
    public var positions: [Position] {
        var seen = [Position]()
        for s in slots where !seen.contains(s.position) { seen.append(s.position) }
        return seen
    }

    // ── 흔한 포메이션 ───────────────────────────────────────────────────────

    public static func preset(_ name: String) -> Tactic? { presets.first { $0.name == name } }

    public static let presets: [Tactic] = [
        Tactic(name: "4-2-3-1", slots: [
            .init(position: .gk, roleID: "gk"),
            .init(position: .dl, roleID: "fb"), .init(position: .dc, roleID: "cd"),
            .init(position: .dc, roleID: "bpd"), .init(position: .dr, roleID: "fb"),
            .init(position: .dm, roleID: "dm"), .init(position: .mc, roleID: "dlp"),
            .init(position: .aml, roleID: "if"), .init(position: .amc, roleID: "ap"),
            .init(position: .amr, roleID: "if"),
            .init(position: .st, roleID: "af"),
        ]),
        Tactic(name: "4-3-3", slots: [
            .init(position: .gk, roleID: "gk"),
            .init(position: .dl, roleID: "fb"), .init(position: .dc, roleID: "cd"),
            .init(position: .dc, roleID: "cd"), .init(position: .dr, roleID: "fb"),
            .init(position: .dm, roleID: "dm"), .init(position: .mc, roleID: "b2b"),
            .init(position: .mc, roleID: "ap"),
            .init(position: .aml, roleID: "w"), .init(position: .amr, roleID: "w"),
            .init(position: .st, roleID: "af"),
        ]),
        Tactic(name: "3-5-2", slots: [
            .init(position: .gk, roleID: "gk"),
            .init(position: .dc, roleID: "cd"), .init(position: .dc, roleID: "bpd"),
            .init(position: .dc, roleID: "cd"),
            .init(position: .wbl, roleID: "wb"), .init(position: .wbr, roleID: "wb"),
            .init(position: .dm, roleID: "dm"), .init(position: .mc, roleID: "b2b"),
            .init(position: .amc, roleID: "ap"),
            .init(position: .st, roleID: "af"), .init(position: .st, roleID: "tf"),
        ]),
        Tactic(name: "4-4-2", slots: [
            .init(position: .gk, roleID: "gk"),
            .init(position: .dl, roleID: "fb"), .init(position: .dc, roleID: "cd"),
            .init(position: .dc, roleID: "cd"), .init(position: .dr, roleID: "fb"),
            .init(position: .ml, roleID: "w"), .init(position: .mc, roleID: "b2b"),
            .init(position: .mc, roleID: "dlp"), .init(position: .mr, roleID: "w"),
            .init(position: .st, roleID: "af"), .init(position: .st, roleID: "tf"),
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
