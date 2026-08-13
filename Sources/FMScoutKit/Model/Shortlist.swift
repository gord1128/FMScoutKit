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

public extension Array where Element == Shortlist {
    /// 목록을 지울 수 있는가.
    ///
    /// 마지막 하나는 남긴다. ``ShortlistStore/load()``가 목록이 없으면 기본 목록을 만들어
    /// 돌려주므로, 지워 봐야 다음에 열 때 같은 자리에 빈 목록이 다시 서 있다 — 목록은
    /// 지워지지 않으면서 담아 둔 선수만 사라지는 셈이다. 그 규칙이 저기 있으니 여기도 같다.
    var canDeleteShortlist: Bool { count > 1 }

    /// 겹치지 않는 목록 이름. 이미 있으면 뒤에 번호를 붙인다.
    ///
    /// 이름이 목록을 가리키는 유일한 표시다 — 선수를 담을 때 고르는 메뉴에도, 사이드바에도
    /// 이름만 뜬다. 같은 이름이 둘이면 어느 쪽에 담기는지 알 수 없고, 이름 없이 계속
    /// 만들면 `새 목록`이 여럿 서는 일이 실제로 일어난다.
    func uniqueShortlistName(_ desired: String) -> String {
        let wanted = desired.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = wanted.isEmpty ? "새 목록" : wanted
        let taken = Set(map(\.name))
        guard taken.contains(base) else { return base }
        var n = 2
        while taken.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    /// 이 선수를 담고 있는 목록들. 목록이 여럿이면 한 선수가 여러 곳에 있을 수 있다.
    func containing(_ playerID: UInt32) -> [Shortlist] {
        filter { $0.entries.contains { $0.playerID == playerID } }
    }

    /// 한 목록에 담거나 뺀다. **어느 목록인지 말해야 한다** — 목록이 여럿일 때
    /// "그냥 담기"는 어디에 담긴 것인지 알 수 없는 담기가 된다.
    ///
    /// 이미 담긴 선수를 다시 담지 않는다. 같은 선수가 한 목록에 두 줄로 서면 개수도
    /// 합계도 두 번 세어진다.
    func togglingShortlist(_ playerID: UInt32, in listID: UUID) -> [Shortlist] {
        guard let i = firstIndex(where: { $0.id == listID }) else { return self }
        var out = self
        if let j = out[i].entries.firstIndex(where: { $0.playerID == playerID }) {
            out[i].entries.remove(at: j)
        } else {
            out[i].entries.append(Shortlist.Entry(playerID: playerID))
        }
        return out
    }

    /// 목록 하나를 뺀다. **되돌릴 수 없다** — 묻는 것은 화면의 몫이다.
    ///
    /// - Parameter active: 지금 보고 있는 목록. 그것을 지웠으면 자리를 메운 목록으로
    ///   옮겨 간다. 아무 데도 가지 않으면 화면이 빈 채로 남아, 지운 것인지 고장 난 것인지
    ///   알 수 없다.
    /// - Returns: 남은 목록과, 이제 보고 있어야 할 목록의 id.
    func removingShortlist(_ id: UUID, active: UUID?) -> (lists: [Shortlist], active: UUID?) {
        guard canDeleteShortlist, let i = firstIndex(where: { $0.id == id }) else {
            return (self, active)
        }
        var out = self
        out.remove(at: i)
        return (out, active == id ? out[Swift.min(i, out.count - 1)].id : active)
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
