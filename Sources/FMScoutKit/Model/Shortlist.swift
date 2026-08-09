import Foundation

/// 지켜보는 선수 목록. 게임이 아니라 **이 앱이 갖는 상태**다.
///
/// FM의 스카우트 지식 수준은 메모리에서 찾지 못했으므로 "스카우팅 진행률"은 없다.
/// 있는 척하는 대신, 이 앱이 실제로 아는 것만 다룬다 — 어느 단계로 분류했는지와 메모.
public struct Shortlist: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var entries: [Entry]

    public init(id: UUID = UUID(), name: String, entries: [Entry] = []) {
        self.id = id
        self.name = name
        self.entries = entries
    }

    public struct Entry: Codable, Sendable, Identifiable, Equatable {
        /// FM의 고유 인물 ID. **이름으로 저장하지 않는다** — 동명이인이 흔하고,
        /// 한글화 여부에 따라 표기가 바뀐다.
        public var playerID: UInt32
        public var stage: Stage
        public var note: String
        public var addedAt: Date

        public var id: UInt32 { playerID }

        public init(playerID: UInt32, stage: Stage = .watching,
                    note: String = "", addedAt: Date = Date()) {
            self.playerID = playerID
            self.stage = stage
            self.note = note
            self.addedAt = addedAt
        }
    }

    public enum Stage: String, Codable, Sendable, CaseIterable {
        case watching, targeted, offering, parked

        public var koreanName: String {
            switch self {
            case .watching: "관찰 중"
            case .targeted: "영입 대상"
            case .offering: "오퍼 준비"
            case .parked: "보류"
            }
        }
    }
}

/// 숏리스트를 디스크에 둔다. 스냅샷과 같은 자리에, 사람이 읽을 수 있는 JSON으로.
public struct ShortlistStore: Sendable {
    public let url: URL

    public init(url: URL? = nil) {
        self.url = url ?? SnapshotStore.defaultDirectory
            .deletingLastPathComponent()
            .appendingPathComponent("shortlists.json")
    }

    public func load() -> [Shortlist] {
        guard let data = try? Data(contentsOf: url),
              let lists = try? JSONDecoder().decode([Shortlist].self, from: data) else {
            return [Shortlist(name: "관심 선수")]
        }
        return lists.isEmpty ? [Shortlist(name: "관심 선수")] : lists
    }

    public func save(_ lists: [Shortlist]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(lists).write(to: url, options: .atomic)
    }
}
