import Testing
import Foundation
@testable import FMScoutKit

/// 시즌 아카이브 — 지나간 시즌의 기록을 우리가 붙잡아 둔다.
///
/// **게임은 시즌이 끝나면 상세를 안 남긴다.** 커리어 화면에 남는 것은 출장·득점·도움·평점뿐이고,
/// xG·패스·압박·스프린트는 새 시즌이 시작되면 사라진다. 그런데 우리는 이미 인게임 날짜마다
/// 덤프를 통째로 보관하고 있으므로, **한 시즌의 마지막 스냅샷이 곧 그 시즌의 최종 기록**이다.
/// 새로 읽을 것이 없다 — 이미 갖고 있던 것을 시즌으로 묶기만 하면 된다.
@Suite("시즌 아카이브")
struct SeasonArchiveTests {

    private static func dump(date: FMDate, players: [(uid: Int, minutes: Int, goals: Int)]) -> Data {
        let rows = players.map { p in
            """
            {"uid":\(p.uid),"first":"티노","last":"리브라멘토","common":"","nat":"잉글랜드",\
            "ca":161,"pa":170,"h":178,"cond":10000,"rep":3000,"wrep":2000,"hrep":4000,\
            "gv":1,"xv":1,"dob":\(2002 << 16 | 300),"fem":0,\
            "club":"Newcastle","code":"NEW","lg":"EPL","clubrep":8000,\
            "wage":1,"exp":\(2030 << 16 | 181),"sq":2,"cflag":0,"team":514,"tt":0,"sw":1,\
            "ss":[\(p.minutes),8,7,1,\(p.goals),0,0,0,0,1,0,2,0,571],\
            "at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],\
            "po":[\(Array(repeating: "20", count: 15).joined(separator: ","))],\
            "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}
            """
        }.joined(separator: ",")
        return """
        {"my":{"manager":"보스","club":"Newcastle","league":"EPL","team":514,\
        "date":\(date.year << 16 | date.dayOfYear),"balance":0,"transferBudget":0,"wageBudget":0},
        "players":[\(rows)]}
        """.data(using: .utf8)!
    }

    /// 스냅샷 몇 개를 실제로 보관한 임시 저장소.
    private static func store(_ snaps: [(FMDate, [(uid: Int, minutes: Int, goals: Int)])])
        throws -> (SnapshotStore, URL) {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("arch-\(UUID().uuidString)")
        let store = SnapshotStore(directory: root.appendingPathComponent("snapshots"))
        let tmp = root.appendingPathComponent("dump.json")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for (date, players) in snaps {
            try dump(date: date, players: players).write(to: tmp)
            try store.archive(dumpAt: tmp)
        }
        return (store, root)
    }

    private static func date(_ y: Int, _ d: Int) -> FMDate {
        FMDate(packed: UInt32(y << 16 | d))!
    }

    @Test("시즌 경계는 7월 1일이다")
    func seasonBoundary() {
        // 유럽 시즌은 해를 걸친다. 6월 30일과 7월 1일은 **다른 시즌**이고,
        // 이걸 틀리면 시즌 마지막 경기와 다음 시즌 프리시즌이 한 줄에 섞인다.
        #expect(SeasonArchive.season(of: Self.date(2027, 181)).label == "2026/27")
        #expect(SeasonArchive.season(of: Self.date(2027, 182)).label == "2027/28")
        #expect(SeasonArchive.season(of: Self.date(2027, 1)).label == "2026/27")
        #expect(SeasonArchive.season(of: Self.date(2027, 366)).label == "2027/28")
    }

    @Test("시즌마다 마지막 스냅샷이 그 시즌의 기록이 된다")
    func lastSnapshotWins() throws {
        let (store, root) = try Self.store([
            (Self.date(2026, 300), [(1, 900, 2)]),     // 2026/27 도중
            (Self.date(2027, 150), [(1, 2400, 9)]),    // 2026/27 끝물 ← 이게 남아야 한다
            (Self.date(2027, 262), [(1, 500, 1)]),     // 2027/28 도중
        ])
        let archive = SeasonArchive(store: store, directory: root.appendingPathComponent("seasons"))
        try archive.rebuild()

        let rows = archive.history(of: 1)
        #expect(rows.map(\.season.label) == ["2027/28", "2026/27"])   // 최근이 위
        #expect(rows.first?.stats.minutes == 500)
        #expect(rows.last?.stats.minutes == 2400)
        #expect(rows.last?.stats.goals == 9)
    }

    @Test("같은 스냅샷으로 다시 만들면 아무 일도 안 한다")
    func rebuildIsIdempotent() throws {
        let (store, root) = try Self.store([(Self.date(2027, 150), [(1, 2400, 9)])])
        let dir = root.appendingPathComponent("seasons")
        let archive = SeasonArchive(store: store, directory: dir)
        try archive.rebuild()
        let file = dir.appendingPathComponent("2026-27.json.z")
        let first = try #require(try? file.resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate)

        try archive.rebuild()
        let second = try #require(try? file.resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate)
        // 스냅샷 하나가 18MB다. 볼 때마다 다시 푸는 것은 몇 초짜리 일이라,
        // "이미 이 스냅샷으로 만들었다"를 기억하지 않으면 화면이 그만큼 늦어진다.
        #expect(first == second)
    }

    @Test("기록이 없는 선수는 줄을 만들지 않는다")
    func noRowWithoutStats() throws {
        let (store, root) = try Self.store([(Self.date(2027, 150), [(1, 2400, 9)])])
        let archive = SeasonArchive(store: store, directory: root.appendingPathComponent("seasons"))
        try archive.rebuild()
        #expect(archive.history(of: 99).isEmpty)
    }

    /// 시즌 기록을 못 읽던 프로브로 뜬 스냅샷. `ss` 가 아예 없다.
    private static func statlessDump(date: FMDate, uid: Int) -> Data {
        """
        {"my":{"manager":"보스","club":"Newcastle","league":"EPL","team":514,\
        "date":\(date.year << 16 | date.dayOfYear)},
        "players":[{"uid":\(uid),"first":"옛","last":"덤프","common":"","nat":"잉글랜드",\
        "ca":100,"pa":100,"h":178,"cond":10000,"rep":1,"wrep":1,"hrep":1,\
        "gv":1,"xv":1,"dob":\(2002 << 16 | 300),"fem":0,\
        "club":"Newcastle","code":"NEW","lg":"EPL","clubrep":8000,\
        "wage":1,"exp":\(2030 << 16 | 181),"sq":2,"cflag":0,"team":514,\
        "at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],\
        "po":[\(Array(repeating: "20", count: 15).joined(separator: ","))],\
        "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}]}
        """.data(using: .utf8)!
    }

    private static func storeRaw(_ dumps: [Data]) throws -> (SnapshotStore, URL) {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("arch-\(UUID().uuidString)")
        let store = SnapshotStore(directory: root.appendingPathComponent("snapshots"))
        let tmp = root.appendingPathComponent("dump.json")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for d in dumps {
            try d.write(to: tmp)
            try store.archive(dumpAt: tmp)
        }
        return (store, root)
    }

    /// **한 명도 못 뽑은 시즌도 장부에 적는다.**
    ///
    /// 예전에는 그냥 넘어갔다. 파일이 안 생기니 다음 `rebuild()` 가 또 같은 시즌을 골랐고,
    /// 25MB 스냅샷을 처음부터 다시 풀어 또 0명을 얻었다 — 영원히. 앱은 `rebuild()` 를 다시
    /// 읽을 때마다 부르므로, 보스의 보관함에서 이것이 시즌 하나에 8초씩이었다.
    @Test("한 명도 못 뽑은 시즌도 두 번 캐지 않는다")
    func afruitlessSeasonIsRecorded() throws {
        let (store, root) = try Self.storeRaw([Self.statlessDump(date: Self.date(2027, 150), uid: 1)])
        let dir = root.appendingPathComponent("seasons")
        let archive = SeasonArchive(store: store, directory: dir)
        try archive.rebuild()

        // 줄이 없으니 파일은 안 만든다 — 그건 그대로다.
        #expect(archive.seasons().isEmpty)
        // 그런데 **해 봤다는 사실은 남아 있어야 한다.**
        let ledger = try #require(try? String(contentsOf: dir.appendingPathComponent("index.json"),
                                              encoding: .utf8))
        #expect(ledger.contains("2026-27"))

        try archive.rebuild()
        #expect(archive.seasons().isEmpty)
    }

    /// 장부가 일을 막아서는 안 된다. **더 새 스냅샷이 생기면 다시 해 본다** —
    /// 프로브를 갱신하고 같은 시즌을 다시 뜨는 것이 정확히 이 경우다.
    @Test("더 새 스냅샷이 오면 빈 시즌도 다시 캔다")
    func aNewerSnapshotRetriesAFruitlessSeason() throws {
        let (store, root) = try Self.storeRaw([Self.statlessDump(date: Self.date(2027, 150), uid: 1)])
        let dir = root.appendingPathComponent("seasons")
        let archive = SeasonArchive(store: store, directory: dir)
        try archive.rebuild()
        #expect(archive.seasons().isEmpty)

        // 같은 시즌(2026/27), 더 나중 날짜, 이번엔 기록이 있다.
        let tmp = root.appendingPathComponent("dump2.json")
        try Self.dump(date: Self.date(2027, 160), players: [(1, 2400, 9)]).write(to: tmp)
        try store.archive(dumpAt: tmp)

        try archive.rebuild()
        #expect(archive.seasons().map(\.label) == ["2026/27"])
        #expect(archive.history(of: 1).first?.stats.minutes == 2400)
    }

    /// 장부만 믿으면 안 된다. 사람이 시즌 파일을 지웠으면 **다시 만들어야** 한다.
    @Test("시즌 파일을 지우면 다시 만든다")
    func aDeletedSeasonFileIsRebuilt() throws {
        let (store, root) = try Self.store([(Self.date(2027, 150), [(1, 2400, 9)])])
        let dir = root.appendingPathComponent("seasons")
        let archive = SeasonArchive(store: store, directory: dir)
        try archive.rebuild()
        #expect(archive.history(of: 1).count == 1)

        try FileManager.default.removeItem(at: dir.appendingPathComponent("2026-27.json.z"))
        #expect(archive.history(of: 1).isEmpty)

        try archive.rebuild()
        #expect(archive.history(of: 1).first?.stats.minutes == 2400)
    }

    @Test("보관한 시즌이 없으면 빈 목록이다")
    func emptyStore() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("arch-\(UUID().uuidString)")
        let archive = SeasonArchive(store: SnapshotStore(directory: root),
                                    directory: root.appendingPathComponent("seasons"))
        try archive.rebuild()
        #expect(archive.history(of: 1).isEmpty)
    }
}
