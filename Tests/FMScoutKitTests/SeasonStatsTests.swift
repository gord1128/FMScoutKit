import Testing
import Foundation
@testable import FMScoutKit

/// 시즌 기록을 덤프에서 옮기는 자리.
///
/// **여기서 제일 조심할 것은 "출전"이 두 가지라는 점이다.** 덤프의 두 번째 칸은 경기 수가
/// 아니라 **평점이 매겨진 경기**다 — 실측에서 선발보다 작은 경우가 1,960건 나왔다.
/// 경기 수는 반드시 선발 + 교체로 센다.
@Suite("시즌 기록")
struct SeasonStatsTests {

    /// 리브라멘투(뉴캐슬 RB)의 2027-09-14 실제 기록. 게임 화면과 REPL 양쪽으로 확인한 값이다.
    /// 교체 아웃이 한 번도 없어 완료 출전과 총 출전이 같다 — 함정이 안 보이는 쪽 표본.
    private static let livramentoSS = "[588,8,7,1,0,0,0,0,0,1,0,2,0,571]"
    private static let livramentoSB = """
    [22,7,6,1,426,403,25,22,29,23,2,3,0,0,0,0,5,220,703,0,\
    0,588,0,870,0,3,3,8,1,0,27,2,3,0,34,93,0,36,7,0,\
    0,0,0,0,0,3,0,0,145,0,63,76,24,8,0,0,3,3,2,6]
    """

    private static func dump(extra: String) -> Data {
        """
        {"my":{"manager":"보스","club":"Newcastle","league":"EPL","team":514,\
        "date":\(2027 << 16 | 257),"balance":0,"transferBudget":0,"wageBudget":0},
        "players":[\(extra)]}
        """.data(using: .utf8)!
    }

    private static func player(uid: Int, season: String?) -> String {
        let s = season.map { ",\"ss\":\($0),\"sb\":\(livramentoSB)" } ?? ""
        return """
        {"uid":\(uid),"first":"티노","last":"리브라멘토","common":"","nat":"잉글랜드",\
        "ca":161,"pa":170,"h":178,"cond":10000,"rep":3000,"wrep":2000,"hrep":4000,\
        "gv":50000000,"xv":50000000,"dob":\(2002 << 16 | 300),"fem":0,\
        "club":"Newcastle","code":"NEW","lg":"EPL","clubrep":8000,\
        "wage":80000,"exp":\(2030 << 16 | 181),"sq":2,"cflag":0,"team":514,"tt":0,"sw":1\(s),\
        "at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],\
        "po":[\(Array(repeating: "20", count: 15).joined(separator: ","))],\
        "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}
        """
    }

    private static func one(_ season: String?) throws -> Player {
        let snap = try DumpLoader.load(data: dump(extra: player(uid: 1, season: season)))
        return try #require(snap.players.first)
    }

    @Test("총 출전은 선발과 교체를 더한 것이다")
    func appearancesAreStartsPlusSubs() throws {
        // 선발 20 · 교체 4 인데 평점이 매겨진 경기는 18 뿐인 선수.
        let p = try Self.one("[2000,18,20,4,5,3,0,0,0,2,0,3,0,1500]")
        let s = try #require(p.season)
        #expect(s.appearances == 24)          // 20 + 4 — 경기 수는 이쪽이다
        #expect(s.ratedAppearances == 18)     // 평점 칸은 경기 수가 아니다
        #expect(s.starts == 20)
        #expect(s.substituteAppearances == 4)
    }

    @Test("평균 평점은 평점이 매겨진 경기로 나눈다")
    func averageRatingUsesRatedAppearances() throws {
        // 선발 20 · 교체 4 로 스물넷을 뛰었지만 평점은 열여덟 경기에만 매겨졌다.
        // 스물넷으로 나누면 6.25 가 되어 실제보다 낮게 나온다.
        let s = try #require(try Self.one("[2000,18,20,4,5,3,0,0,0,2,0,3,0,1500]").season)
        #expect(abs(s.averageRating! - 8.333) < 0.001)   // 1500 / 10 / 18
    }

    @Test("기대 득점은 백 배로 저장돼 있다")
    func expectedGoalsAreScaled() throws {
        let s = try #require(try Self.one(Self.livramentoSS).season)
        #expect(s.expectedGoals == 0)             // 슈팅이 0이었다
        #expect(abs(s.expectedAssists - 0.36) < 0.001)
    }

    @Test("90분당은 출전 분으로 나눈다")
    func per90UsesMinutes() throws {
        let s = try #require(try Self.one(Self.livramentoSS).season)
        // 키패스 8회 / 588분 → 90분당 1.22회
        #expect(abs(s.per90(s.keyPasses) - 8.0 * 90.0 / 588.0) < 0.001)
    }

    @Test("상세 수치를 이름으로 읽는다")
    func namedDetailFields() throws {
        let s = try #require(try Self.one(Self.livramentoSS).season)
        #expect(s.passesAttempted == 426)
        #expect(s.passesCompleted == 403)
        #expect(s.interceptions == 27)
        #expect(s.progressivePasses == 63)
        #expect(s.pressuresAttempted == 76)
        #expect(s.distanceKM == 87.0)
        #expect(s.headersWon == 23)
        #expect(s.headersLost == 6)
    }

    @Test("기록이 없는 선수는 시즌 기록이 없다")
    func absentWhenNotPlayed() throws {
        #expect(try Self.one(nil).season == nil)
    }
}

/// 픽스처가 아니라 **이 기계에 있는 진짜 덤프**로 확인한다. 자리가 한 칸 밀리면 픽스처는
/// 같이 밀려서 통과하지만 이건 통과하지 못한다. 덤프가 없는 기계에서는 건너뛴다.
@Suite("시즌 기록 — 실제 덤프")
struct SeasonStatsLiveDumpTests {

    private static var dumpURL: URL? {
        let u = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/FMScoutKit/probe/fmdump.json")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    @Test("리그 전체가 산수를 만족한다")
    func leagueWideArithmetic() throws {
        guard let url = Self.dumpURL else { return }
        let snap = try DumpLoader.load(from: url)
        let played = snap.players.compactMap(\.season).filter { $0.hasDetail }
        try #require(played.count > 1000, "시즌 기록이 이렇게 적을 리 없다")

        // 끝까지 뛴 경기가 실제로 뛴 경기보다 많을 수는 없다. 이게 깨지면 두 칸의 뜻이
        // 뒤바뀐 것이다 — 실측 53,280명에서 위반 0건이었다.
        #expect(played.allSatisfy { $0.ratedAppearances <= $0.appearances })
        #expect(played.allSatisfy { $0.shotsOnTarget <= $0.shots })
        #expect(played.allSatisfy { $0.passesCompleted <= $0.passesAttempted })
        #expect(played.allSatisfy { $0.tacklesCompleted <= $0.tacklesAttempted })
        #expect(played.allSatisfy { $0.nonPenaltyExpectedGoals <= $0.expectedGoals })
    }

    @Test("경기당 출전 분이 한 경기 길이를 넘지 않는다")
    func minutesPerAppearanceStayWithinAMatch() throws {
        guard let url = Self.dumpURL else { return }
        let snap = try DumpLoader.load(from: url)
        let played = snap.players.compactMap(\.season).filter { $0.appearances > 0 }
        try #require(played.count > 1000)

        // **이 테스트가 두 칸의 뜻을 가른다.** 경기 수를 선발+교체로 세면 경기당 출전 분이
        // 최대 120분(추가시간)에 머물지만, 평점 칸으로 세면 222분까지 튄다 — 사람이
        // 한 경기에 그만큼 뛸 수는 없으므로 평점 칸은 경기 수가 아니다.
        let worst = played.map { Double($0.minutes) / Double($0.appearances) }.max()!
        #expect(worst <= 125)
    }
}

/// 성공률과 90분당. **시즌 중 쌓이는 값을 견줄 수 있게 만드는 것이 여기 전부다** —
/// 패스 426번 시도한 선수와 120번 시도한 선수를 총량으로 놓으면 비교가 아니다.
@Suite("시즌 기록 — 비율")
struct SeasonRateTests {

    private static func stats(_ detail: [Int: Int], minutes: Int = 900) -> SeasonStats {
        var d = [Int](repeating: 0, count: 60)
        for (i, v) in detail { d[i] = v }
        return SeasonStats(summary: [minutes, 10, 10, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 700],
                           detail: d)!
    }

    @Test("성공률은 시도가 0이면 값이 없다")
    func ratesAreNilWithoutAttempts() {
        let s = Self.stats([:])
        #expect(s.passAccuracy == nil)
        #expect(s.tackleSuccess == nil)
        #expect(s.headerSuccess == nil)
        #expect(s.crossAccuracy == nil)
        #expect(s.pressureSuccess == nil)
        #expect(s.shotAccuracy == nil)
    }

    @Test("성공률을 백분율로 낸다")
    func ratesArePercentages() {
        // 리브라멘투 실측: 패스 426 시도 403 성공 · 태클 25/22 · 헤더 29/23
        let s = Self.stats([4: 426, 5: 403, 6: 25, 7: 22, 8: 29, 9: 23, 13: 8, 14: 3])
        #expect(abs(s.passAccuracy! - 94.6) < 0.1)
        #expect(abs(s.tackleSuccess! - 88.0) < 0.1)
        #expect(abs(s.headerSuccess! - 79.3) < 0.1)
        #expect(abs(s.shotAccuracy! - 37.5) < 0.1)
    }

    @Test("득점이 기대 득점을 얼마나 넘었는가")
    func overperformanceComparesGoalsToExpectation() {
        var d = [Int](repeating: 0, count: 60)
        d[36] = 380                                   // xG 3.80
        let s = SeasonStats(summary: [900, 10, 10, 0, 7, 0, 0, 0, 0, 0, 0, 0, 0, 700],
                            detail: d)!
        #expect(abs(s.goalsAboveExpected! - 3.2) < 0.001)   // 7골 − 3.8
    }
}

@Suite("90분당 — 소수 값")
struct Per90DoubleTests {
    @Test("거리처럼 이미 소수인 값도 같은 잣대로 환산된다")
    func doublesConvertToo() {
        var d = [Int](repeating: 0, count: 60)
        d[23] = 870                                     // 87.0 km
        let s = SeasonStats(summary: [588, 8, 7, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 571],
                            detail: d)!
        // 87.0km / 588분 → 90분당 13.3km
        #expect(abs(s.per90(s.distanceKM) - 87.0 * 90 / 588) < 0.001)
        #expect(abs(s.per90(s.distanceKM) - 13.31) < 0.01)
    }
}
