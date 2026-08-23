import Testing
import Foundation
@testable import FMScoutKit

/// 대회별 기록과 통산 성적.
///
/// **여기 있는 값은 전부 게임 화면에서 옮겨 적은 것이다.** 자카(2027-09-20)의
/// 「2027/28 통계」 카드와 벨링엄(2026/27)의 카드가 출처다. 자리를 우리 마음대로
/// 정한 데가 없어야 해서, 검증한 표본을 그대로 테스트로 굳혀 둔다.
@Suite("대회별 기록")
struct CompetitionTests {

    /// 자카의 2027/28 카드. 화면 값 그대로:
    /// 비공식 1(2)·6.67 · 리그 2(2)·도움1·7.00 · 토너먼트 1·도움2·7.90 · 전체(구단) 3(2)·도움3·7.22
    private static let xhakaSV = """
    [[0,157,3,1,2,0,0,0,0,0,0,0,0,0,200],\
    [2,88,1,1,0,0,2,0,0,0,0,0,0,0,79],\
    [7,331,4,4,0,1,1,0,0,0,1,0,0,0,281]]
    """
    private static let xhakaSS = "[294,4,3,2,0,3,0,0,0,0,0,0,0,289]"
    private static let xhakaLeague = "[1,206,3,2,2,0,1,0,0,0,0,0,0,0,210]"

    private static func dump(_ extra: String) -> Data {
        """
        {"my":{"manager":"보스","club":"Newcastle","league":"EPL","team":514,\
        "date":\(2027 << 16 | 262),"balance":0,"transferBudget":0,"wageBudget":0},
        "players":[\(extra)]}
        """.data(using: .utf8)!
    }

    private static func player(_ tail: String) -> String {
        """
        {"uid":98003821,"first":"그라니트","last":"자카","common":"","nat":"스위스",\
        "ca":140,"pa":150,"h":186,"cond":10000,"rep":8000,"wrep":8000,"hrep":8000,\
        "gv":10000000,"xv":0,"dob":\(1992 << 16 | 271),"fem":0,\
        "club":"Newcastle","code":"NEW","lg":"EPL","clubrep":8000,\
        "wage":125000,"exp":\(2028 << 16 | 182),"sq":18,"cflag":0,"team":514,"tt":0,"sw":1\(tail),\
        "at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],\
        "po":[\(Array(repeating: "20", count: 15).joined(separator: ","))],\
        "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}
        """
    }

    private static func load(_ tail: String) throws -> Player {
        let snap = try DumpLoader.load(data: dump(player(tail)))
        return try #require(snap.players.first)
    }

    @Test("대회마다 따로 읽힌다")
    func breakdown() throws {
        let sv = "[\(Self.xhakaLeague),\(Self.xhakaSV.dropFirst().dropLast())]"
        let p = try Self.load(",\"ss\":\(Self.xhakaSS),\"sv\":\(sv)")

        let league = try #require(p.season(in: .league))
        #expect(league.appearances == 4)
        #expect(league.assists == 1)
        #expect(league.averageRating.map { ($0 * 100).rounded() / 100 } == 7.00)

        let cup = try #require(p.season(in: .cup))
        #expect(cup.appearances == 1)
        #expect(cup.assists == 2)
        #expect(cup.averageRating.map { ($0 * 100).rounded() / 100 } == 7.90)

        #expect(p.season(in: .friendly)?.appearances == 3)
        #expect(p.season(in: .international)?.goals == 1)
        // 뛴 적 없는 대회는 줄을 만들지 않는다 — 0으로 채우면 "0경기 뛰었다"가 아니라
        // "이 대회에서 못했다"로 읽힌다.
        #expect(p.season(in: .continental) == nil)
    }

    @Test("전체(구단)은 리그 + 컵 + 대륙이다")
    func clubIsTheSum() throws {
        let sv = "[\(Self.xhakaLeague),\(Self.xhakaSV.dropFirst().dropLast())]"
        let p = try Self.load(",\"ss\":\(Self.xhakaSS),\"sv\":\(sv)")

        let club = try #require(p.season(in: .club))
        let parts = CompetitionKind.clubCompetitions.compactMap { p.season(in: $0) }
        #expect(club.appearances == parts.reduce(0) { $0 + $1.appearances })
        #expect(club.assists == parts.reduce(0) { $0 + $1.assists })
        // 친선과 국가대표는 들어가지 않는다.
        #expect(club.appearances == 5)
    }

    @Test("이번 시즌은 전체(구단) 칸이다")
    func seasonIsTheClubSlot() throws {
        let sv = "[\(Self.xhakaLeague),\(Self.xhakaSV.dropFirst().dropLast())]"
        let p = try Self.load(",\"ss\":\(Self.xhakaSS),\"sv\":\(sv)")
        #expect(p.season?.appearances == p.season(in: .club)?.appearances)
    }

    @Test("통산 성적을 읽는다")
    func career() throws {
        // 자카의 화면: 통산 556경기 · 43득점. 벨링엄으로도 확인했다(255경기 · 65골).
        let p = try Self.load(",\"car\":[559,556,43,43]")
        let c = try #require(p.career)
        #expect(c.leagueAppearances == 556)
        #expect(c.goals == 43)
        #expect(c.appearances == 559)
    }

    @Test("칸 수가 어긋난 통산은 버린다")
    func careerLengthGuard() throws {
        // 프로브와 여기가 어긋난 채로 가면 한 칸씩 밀린 값을 조용히 쓰게 된다.
        // 도움을 읽는 줄 알고 다섯 칸을 받던 때가 있었다. 다섯 칸이 오면 거절한다 —
        // 뜻을 모르는 칸을 아는 척 쓰느니 통산을 안 보여 주는 편이 낫다.
        #expect(CareerTotals([559, 556, 43]) == nil)
        #expect(CareerTotals([559, 556, 43, 43, 13]) == nil)
    }

    @Test("옛 덤프에도 안 깨진다")
    func oldDump() throws {
        let p = try Self.load(",\"ss\":\(Self.xhakaSS)")
        #expect(p.career == nil)
        #expect(p.season(in: .league) == nil)
        // 전체(구단)은 `ss` 하나로도 채워진다 — 1.36 이전 덤프가 실어 온 것이 이 칸이다.
        #expect(p.season(in: .club)?.appearances == 5)
    }
}
