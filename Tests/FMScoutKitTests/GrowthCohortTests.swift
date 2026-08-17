import Testing
import Foundation
@testable import FMScoutKit

/// 같은 선수를 두 시점에서 견주는 측정.
///
/// 이 값으로 성장 모델을 고칠 것이므로, **측정이 틀리면 모델이 틀린다.** 그래서 여기 테스트는
/// 자료의 모양이 아니라 셈법을 잠근다: 나이를 언제 기준으로 세는지, 생일을 보는지, 구간 길이로
/// 나누는지, 겹치는 구간을 고르지 않는지.
@Suite("성장 코호트")
struct GrowthCohortTests {

    private let team = ManagedTeam(manager: "나", club: "Juventus",
                                   league: "이탈리아 세리에 A", teamID: 881)

    private func player(_ id: UInt32, born: (year: Int, day: Int),
                        ca: Int, pa: Int) -> Player {
        makePlayer(id: id, currentAbility: ca, potentialAbility: pa,
                   birthDate: UInt32(born.year << 16 | born.day))
    }

    private func snapshot(_ date: (year: Int, day: Int), _ players: [Player]) -> Snapshot {
        Snapshot(me: team, date: FMDate(packed: UInt32(date.year << 16 | date.day)),
                 players: players)
    }

    /// 연 환산이 실제로 구간 길이로 나뉘는가. 반년 동안 4점 오른 선수는 한 해에 8점이다 —
    /// 나누지 않으면 짧은 구간이 성장이 느린 것처럼 보인다.
    @Test("구간 길이로 나눈다")
    func annualises() {
        let born = (year: 2005, day: 10)          // 2026년 초에 이미 스물한 살
        var before = [Player](), after = [Player]()
        for i in 1...40 {                          // 나이대마다 최소 표본이 있어야 줄이 선다
            before.append(player(UInt32(i), born: born, ca: 100, pa: 200))
            after.append(player(UInt32(i), born: born, ca: 104, pa: 200))
        }
        let a = snapshot((2026, 100), before)
        let b = snapshot((2026, 282), after)
        guard let cohort = GrowthCohort(from: a, to: b) else {
            return #expect(Bool(false), "코호트를 만들지 못했다")
        }

        #expect(cohort.days == 182)
        #expect(cohort.matched == 40)
        let row = cohort.rows.first { $0.age == 21 }
        #expect(row != nil)
        #expect(abs((row?.meanChange ?? 0) - 4.0 * 365 / 182) < 0.01)
        // 남은 여지 100점 중 4점 = 4%, 연 환산이면 8%.
        #expect(abs((row?.realisedShare ?? 0) - 0.04 * 365 / 182) < 0.001)
    }

    /// **생일까지 본다.** 나이를 연도 차이로만 세면 1월 스냅샷에서 나이대가 통째로 한 칸
    /// 밀린다 — 처음 이 자료를 훑을 때 실제로 그렇게 나왔고, 표가 한 칸 어긋난 채로 그럴듯해
    /// 보였다. 셈법이 틀려도 결과가 자연스러우면 알아채지 못한다.
    @Test("나이는 시작 시점 기준이고 생일을 본다")
    func ageRespectsBirthday() {
        // 2008년 200일생. 2026년 17일에는 아직 생일 전이라 열일곱이다(연도 차이로는 열여덟).
        let born = (year: 2008, day: 200)
        var before = [Player](), after = [Player]()
        for i in 1...40 {
            before.append(player(UInt32(i), born: born, ca: 100, pa: 200))
            after.append(player(UInt32(i), born: born, ca: 110, pa: 200))
        }
        let a = snapshot((2026, 17), before)
        let b = snapshot((2026, 282), after)
        guard let cohort = GrowthCohort(from: a, to: b) else {
            return #expect(Bool(false), "코호트를 만들지 못했다")
        }

        #expect(cohort.rows.map(\.age) == [17])
        #expect(cohort.rows.first?.age != 18)
    }

    /// 여지가 한두 점인 선수를 분모로 쓰면 한 점 변화가 100%가 된다. 그런 선수는 비율에서만
    /// 빠지고, 능력치 변화 평균에는 그대로 들어가야 한다 — 빼 버리면 정점 이후가 사라진다.
    @Test("여지가 거의 없는 선수는 비율에서만 뺀다")
    func headroomFloor() {
        let born = (year: 2000, day: 10)
        var before = [Player](), after = [Player]()
        for i in 0..<40 {                                   // 여지 2점 — 비율에서 빠진다
            before.append(player(UInt32(i), born: born, ca: 148, pa: 150))
            after.append(player(UInt32(i), born: born, ca: 149, pa: 150))
        }
        let a = snapshot((2026, 100), before)
        let b = snapshot((2027, 100), after)
        let row = GrowthCohort(from: a, to: b)?.rows.first

        #expect(row?.players == 40)
        #expect(row?.withHeadroom == 0)
        #expect(row?.realisedShare == nil)
        #expect(abs((row?.meanChange ?? 0) - 1.0) < 0.02)    // 평균에는 남아 있다
    }

    /// 하락이 어디서 시작하는지가 이 표를 보는 첫 번째 이유다.
    @Test("평균이 처음 음수가 되는 나이를 낸다")
    func findsWhereDeclineBegins() {
        var before = [Player](), after = [Player]()
        var id: UInt32 = 1
        for (age, delta) in [(19, 6), (20, 3), (21, 1), (22, -2), (23, -4)] {
            for _ in 0..<40 {
                let born = (year: 2026 - age, day: 10)
                before.append(player(id, born: born, ca: 120, pa: 180))
                after.append(player(id, born: born, ca: 120 + delta, pa: 180))
                id += 1
            }
        }
        let cohort = GrowthCohort(from: snapshot((2026, 100), before),
                                  to: snapshot((2027, 100), after))
        #expect(cohort?.declineBegins == 22)
    }

    /// 겹치는 구간은 독립 표본이 아니다. 끝점을 공유하는 구간 셋이 서로 잘 맞는 것은 측정이
    /// 안정적이라는 뜻이지, 그 해가 보통 해였다는 뜻이 아니다.
    @Test("측정 구간은 겹치지 않고, 너무 짧으면 건너뛴다")
    func intervalsDoNotOverlap() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("cohort-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SnapshotStore(directory: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // 2025-100, 2025-140(40일 뒤), 2026-100(365일 뒤), 2026-140, 2027-100
        for (year, day) in [(2025, 100), (2025, 140), (2026, 100), (2026, 140), (2027, 100)] {
            let dump = """
            {"my":{"manager":"나","club":"J","league":"L","team":881,\
            "date":\(UInt32(year << 16 | day))},"players":[]}
            """
            let url = dir.appendingPathComponent("in.json")
            try Data(dump.utf8).write(to: url)
            _ = try store.archive(dumpAt: url)
            try FileManager.default.removeItem(at: url)
        }

        let pairs = store.cohortIntervals(minimumDays: 150)
        #expect(pairs.count == 2)
        // 첫 구간이 끝난 자리에서 다음이 시작한다 — 40일짜리는 통째로 건너뛴다.
        #expect(pairs.first?.from.date.year == 2025 && pairs.first?.from.date.dayOfYear == 100)
        #expect(pairs.first?.to.date.year == 2026 && pairs.first?.to.date.dayOfYear == 100)
        #expect(pairs.last?.from.date.year == 2026 && pairs.last?.from.date.dayOfYear == 100)
        #expect(pairs.last?.to.date.year == 2027)
    }
}
