import Testing
import Foundation
@testable import FMScoutKit

private func day(_ year: Int, _ doy: Int) -> FMDate { FMDate(packed: UInt32(year << 16 | doy))! }

/// A dump small enough to write in a test but shaped exactly like FMProbe's output.
private func dumpJSON(date: UInt32, uids: [UInt32], attrValue: Int = 50) -> Data {
    let players = uids.map { uid in
        """
        {"uid":\(uid),"first":"P\(uid)","last":"L\(uid)","common":"","nat":"이탈리아",\
        "ca":120,"pa":150,"h":180,"cond":9000,"rep":3000,"wrep":2000,"hrep":4000,\
        "gv":1000000,"xv":0,"dob":\(1997 << 16 | 100),"fem":0,"club":"Juventus","code":"JUV",\
        "lg":"이탈리아 세리에 A","clubrep":8450,"wage":50000,"exp":\(2029 << 16 | 181),\
        "sq":10,"cflag":0,"team":881,"tt":0,"sw":1,\
        "at":[\((0..<55).map { _ in String(attrValue) }.joined(separator: ","))],\
        "po":[\((0..<15).map { _ in "20" }.joined(separator: ","))],\
        "pers":[\((0..<8).map { _ in "12" }.joined(separator: ","))]}
        """
    }
    let json = """
    {"my":{"manager":"t","club":"Juventus","league":"이탈리아 세리에 A","team":881,\
    "date":\(date)},"players":[\(players.joined(separator: ","))]}
    """
    return Data(json.utf8)
}

@Suite("스냅샷 보관")
struct SnapshotStoreTests {
    private func tempStore() -> SnapshotStore {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fmscoutkit-test-\(UUID().uuidString)")
        return SnapshotStore(directory: dir)
    }

    /// 인게임 날짜만 뽑아내야 한다. 6.8만 명을 전부 디코딩해서 정수 하나를 읽으면
    /// 실행할 때마다 몇 초가 날아간다.
    @Test("덤프 앞부분만 읽어 인게임 날짜를 뽑는다")
    func dateFromPrefix() throws {
        let data = dumpJSON(date: UInt32(2025 << 16 | 193), uids: [1, 2, 3])
        let d = try SnapshotStore.inGameDate(ofDumpData: data)
        #expect(d == day(2025, 193))
        // 날짜가 없는 옛 덤프는 실패가 아니라 "보관 불가"다.
        let noDate = Data(#"{"my":{"manager":"t","club":"J","league":"L","team":1},"players":[]}"#.utf8)
        #expect(try SnapshotStore.inGameDate(ofDumpData: noDate) == nil)
    }

    /// **`my` 블록이 커져도 날짜를 찾아야 한다.**
    ///
    /// 예전에는 앞 4096바이트만 봤다. 이 블록은 프로브가 필드를 늘릴 때마다 자라 왔고
    /// (처음 다섯 개 → 지금 열다섯 개), 넘는 날 `inGameDate` 가 조용히 `nil` 을 낸다.
    /// 그러면 그 인게임 날짜는 **보관되지 않는다** — 다시 읽을 수 없는 날이 그렇게 사라진다.
    @Test("my 블록이 창보다 커도 날짜를 찾는다")
    func aBigHeaderStillYieldsTheDate() throws {
        // 앞쪽 창(8192)을 확실히 넘긴다. 모르는 열쇠는 `RawDump` 가 그냥 지나친다.
        let padding = String(repeating: "가", count: 9000)
        let data = Data("""
        {"my":{"manager":"보스","club":"J","league":"L","team":1,"메모":"\(padding)",\
        "date":\(UInt32(2025 << 16 | 193))},
        "players":[]}
        """.utf8)
        #expect(try SnapshotStore.inGameDate(ofDumpData: data) == day(2025, 193))

        let store = tempStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        let file = store.directory.appendingPathComponent("dump.json")
        try data.write(to: file)
        guard case .archived = try store.archive(dumpAt: file) else {
            Issue.record("머리가 크다고 보관을 포기했다"); return
        }
    }

    /// 경계표는 **열쇠만** 맞혀야 한다. 구단 이름이 `players` 여도 `my` 가 앞에서 잘리면 안 된다.
    @Test("값에 들어 있는 players 에는 걸리지 않는다")
    func aClubNamedPlayersDoesNotCutTheHeader() throws {
        let data = Data("""
        {"my":{"manager":"보스","club":"players","league":"L","team":1,\
        "date":\(UInt32(2026 << 16 | 200)),"transferBudget":123},
        "players":[]}
        """.utf8)
        #expect(try SnapshotStore.inGameDate(ofDumpData: data) == day(2026, 200))
        #expect(SnapshotStore.hasFinances(inDumpData: data))
    }

    /// 스냅샷은 실제 시각이 아니라 **인게임 날짜**로 묶인다. 같은 날 두 번 읽어도
    /// 같은 스쿼드이므로 하나만 남아야 하고, 그래야 보관함이 무한정 커지지 않는다.
    @Test("같은 인게임 날짜는 한 벌만 두고, 새로 읽은 것으로 갈아끼운다")
    func dedupByInGameDate() throws {
        let store = tempStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let file = store.directory.appendingPathComponent("dump.json")
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try dumpJSON(date: UInt32(2025 << 16 | 193), uids: [1, 2]).write(to: file)

        guard case .archived = try store.archive(dumpAt: file) else {
            Issue.record("첫 보관은 새로 써야 한다"); return
        }
        // 같은 날을 다시 읽으면 갈아끼운다. 하루는 한 순간이 아니라, 낮에 영입하고 저녁에
        // 읽으면 다른 스쿼드다. 첫 읽기를 지키면 새로 읽어도 화면이 그대로다.
        guard case .replaced = try store.archive(dumpAt: file) else {
            Issue.record("같은 날짜를 다시 읽으면 갈아끼워야 한다"); return
        }
        #expect(store.all().count == 1)

        // 하루 지나면 새 시점이다.
        try dumpJSON(date: UInt32(2025 << 16 | 194), uids: [1, 2]).write(to: file)
        guard case .archived = try store.archive(dumpAt: file) else {
            Issue.record("다른 날짜는 새로 보관해야 한다"); return
        }
        #expect(store.all().count == 2)
        #expect(store.all().map(\.date) == [day(2025, 193), day(2025, 194)])   // 오래된 것부터
        #expect(store.latest?.date == day(2025, 194))
    }

    /// 보관은 **지우고 쓰는 것이 아니라 바꿔 끼우는 것**이어야 한다.
    ///
    /// 지나간 인게임 날짜는 다시 읽을 수 없다 — 이 저장소가 있는 이유가 그것이다. 그런데
    /// 예전 코드는 자리를 먼저 비우고 나서 압축했다. 그 사이에 쓰기가 실패하면(디스크가
    /// 찼을 때가 그렇다) 갈아끼우려던 하루가 통째로 사라졌다.
    ///
    /// 임시 파일 자리에 **폴더를 놓아** 쓰기를 실패시킨다. 실패는 던져야 하고, 그때
    /// 이미 보관돼 있던 스냅샷은 열리는 상태 그대로 남아 있어야 한다.
    @Test("쓰기가 실패해도 이미 보관된 날짜는 살아남는다")
    func aFailedWriteKeepsTheDayAlreadyHeld() throws {
        let store = tempStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let file = store.directory.appendingPathComponent("dump.json")
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try dumpJSON(date: UInt32(2025 << 16 | 193), uids: [1, 2]).write(to: file)

        let first = try #require(try store.archive(dumpAt: file).ref)
        #expect(try store.load(first).players.count == 2)

        // 임시 파일이 놓일 자리를 폴더로 막는다.
        let temp = store.directory.appendingPathComponent(".2025-193.partial")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        try dumpJSON(date: UInt32(2025 << 16 | 193), uids: [1, 2, 3]).write(to: file)
        #expect(throws: (any Error).self) { try store.archive(dumpAt: file) }

        // 옛것이 그대로 있고, 여전히 열린다.
        #expect(store.all().count == 1)
        let held = try #require(store.all().first)
        #expect(held.date == day(2025, 193))
        #expect(try store.load(held).players.count == 2)
    }

    @Test("압축해 보관한 스냅샷을 그대로 되읽는다")
    func roundTrip() throws {
        let store = tempStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let file = store.directory.appendingPathComponent("dump.json")
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try dumpJSON(date: UInt32(2025 << 16 | 193), uids: [7, 8, 9]).write(to: file)

        let result = try store.archive(dumpAt: file)
        let ref = try #require(result.ref)
        let restored = try store.load(ref)
        #expect(restored.date == day(2025, 193))
        #expect(restored.players.count == 3)
        #expect(restored.me.club == "Juventus")
        #expect(Set(restored.players.map(\.id)) == [7, 8, 9])
    }
}

@Suite("스냅샷 비교")
struct SnapshotDiffTests {
    private func player(_ id: UInt32, attr: Int, ca: Int = 120, club: String = "Juventus",
                        name: String = "Test") -> Player {
        makePlayer(id: id, firstName: name, lastName: "L\(id)", club: club,
                   currentAbility: ca, rawAttributeValue: attr,
                   positionRatings: [Int](repeating: 20, count: 15))
    }

    private func snap(_ players: [Player], _ doy: Int) -> Snapshot {
        Snapshot(me: ManagedTeam(manager: "t", club: "Juventus",
                                 league: "이탈리아 세리에 A", teamID: 881),
                 date: day(2025, doy), players: players)
    }

    @Test("성장과 하락을 나누고 움직인 속성을 짚는다")
    func growth() {
        let before = snap([player(1, attr: 50, ca: 120), player(2, attr: 60, ca: 140)], 186)
        let after = snap([player(1, attr: 60, ca: 128), player(2, attr: 55, ca: 136)], 193)
        let d = SnapshotDiff(from: before, to: after)
        #expect(d.daysApart == 7)
        #expect(d.improved.count == 1)
        #expect(d.improved.first?.player.id == 1)
        #expect(d.improved.first?.delta ?? 0 > 0)
        #expect(d.improved.first?.abilityDelta == 8)
        #expect(!(d.improved.first?.attributes.isEmpty ?? true))
        #expect(d.declined.count == 1)
        #expect(d.declined.first?.player.id == 2)
    }

    /// 이름으로 맞추면 안 된다 — DB에 브레메르가 둘, 콘세이상이 넷 있다.
    /// 이름 기준 매칭은 한 선수의 성장을 다른 선수 것으로 조용히 갖다 붙인다.
    @Test("동명이인은 UID로 구분한다")
    func matchesByIDNotName() {
        let before = snap([player(1, attr: 50, name: "Bremer"),
                           player(2, attr: 80, name: "Bremer")], 186)
        let after = snap([player(1, attr: 55, name: "Bremer"),
                          player(2, attr: 80, name: "Bremer")], 193)
        let d = SnapshotDiff(from: before, to: after)
        #expect(d.improved.count == 1)
        #expect(d.improved.first?.player.id == 1)      // 2번은 그대로여야 한다
    }

    @Test("신규·이탈·이동을 각각 잡는다")
    func arrivalsAndMoves() {
        let before = snap([player(1, attr: 50), player(2, attr: 50)], 186)
        let after = snap([player(1, attr: 50),
                          player(3, attr: 40),                                  // 뉴젠
                          player(2, attr: 50, club: "Olympique de Marseille")], 193)
        let d = SnapshotDiff(from: before, to: after)
        #expect(d.arrivals.map(\.id) == [3])
        #expect(d.moves.count == 1)
        #expect(d.moves.first?.player.id == 2)
        #expect(d.moves.first?.toClub == "Olympique de Marseille")
    }

    @Test("같은 날짜를 비교하면 변화가 없다")
    func sameDayIsEmpty() {
        let a = snap([player(1, attr: 50)], 193)
        #expect(SnapshotDiff(from: a, to: a).isEmpty)
        #expect(SnapshotDiff(from: a, to: a).daysApart == 0)
    }
}

/// 보관은 지나간 인게임 날짜를 붙잡아 두는 일이라, 같은 날을 다시 떠도 보통 아무 일도
/// 일어나지 않아야 한다. 예외는 프로브가 못 읽던 것을 읽게 됐을 때다.
@Suite("스냅샷 보관 갱신")
struct SnapshotUpgradeTests {

    private func dumpJSON(withFinances: Bool) -> Data {
        let money = withFinances
            ? ",\"balance\":55906655,\"transferBudget\":23333582,\"wageBudget\":2885592" : ""
        return Data("""
        {
        "my":{"manager":"나","club":"Juventus","league":"세리에 A","team":881,"date":132723393\(money)},
        "players":[\(Self.minimalPlayer)]
        }
        """.utf8)
    }

    /// 이 시험이 보는 것은 `my` 블록의 재정이다. 선수는 관문을 넘을 최소치면 된다 —
    /// 선수 0명짜리 덤프는 이제 실패이기 때문이다.
    private static let minimalPlayer = """
    {"uid":1,"first":"한","last":"명","common":"","nat":"잉글랜드","ca":100,"pa":120,"h":180,"cond":9000,"rep":1,"wrep":1,"hrep":1,"gv":1,"xv":1,"dob":131072100,"fem":0,"club":"J","code":"J","lg":"L","clubrep":1,"wage":1,"exp":0,"sq":1,"cflag":0,"team":1,"at":[50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50],"po":[20,20,20,20,20,20,20,20,20,20,20,20,20,20,20],"pers":[10,10,10,10,10,10,10,10]}
    """

    @Test("재정이 붙은 덤프는 같은 날짜의 얇은 보관본을 대체한다")
    func aRicherDumpReplacesTheDayAlreadyHeld() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fmscout-upgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SnapshotStore(directory: dir)
        let file = dir.appendingPathComponent("dump.json")

        try dumpJSON(withFinances: false).write(to: file)
        guard case .archived = try store.archive(dumpAt: file) else {
            Issue.record("첫 보관이 실패했다"); return
        }
        #expect(try store.load(store.all()[0]).me.hasFinances == false)

        try dumpJSON(withFinances: true).write(to: file)
        guard case .replaced = try store.archive(dumpAt: file) else {
            Issue.record("더 많이 담긴 덤프가 보관되지 않았다"); return
        }
        #expect(store.all().count == 1)
        #expect(try store.load(store.all()[0]).me.hasFinances == true)
    }

    @Test("얇아진 덤프는 이미 가진 것을 덮지 않는다")
    func aThinnerDumpNeverOverwrites() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fmscout-upgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SnapshotStore(directory: dir)
        let file = dir.appendingPathComponent("dump.json")

        try dumpJSON(withFinances: true).write(to: file)
        _ = try store.archive(dumpAt: file)
        try dumpJSON(withFinances: false).write(to: file)
        guard case .alreadyHave = try store.archive(dumpAt: file) else {
            Issue.record("얇은 덤프가 보관본을 덮었다"); return
        }
        #expect(try store.load(store.all()[0]).me.hasFinances == true)
    }
}
