import Testing
import Foundation
@testable import FMScoutKit

/// 선호 플레이. 능력치가 같아도 **어떻게 뛰는지**가 다른 선수를 가른다 —
/// 라인을 타는 윙어와 안으로 파고드는 윙어는 같은 자리에 못 놓는다.
@Suite("선호 플레이")
struct TraitTests {

    @Test("켜진 비트만 읽는다")
    func decodesSetBits() {
        // 마지막 바이트의 0번 비트 하나. 리브라멘투가 실제로 이랬다.
        #expect(PlayerTrait.decode([0, 0, 0, 0, 0, 0, 0, 1]) == [.refrainsFromLongShots])
    }

    @Test("여러 개를 자리 순서대로 읽는다")
    func decodesSeveral() {
        // 같은 스쿼드의 플레이메이커: 2번 바이트의 4·6번 비트, 3번 바이트의 0번 비트.
        var bytes = [Int](repeating: 0, count: 8)
        bytes[2] = 0b0101_0000
        bytes[3] = 0b0000_0001
        #expect(PlayerTrait.decode(bytes) == [.playsOneTwos, .dictatesTempo, .looksForPassRatherThanScoring])
    }

    @Test("하나도 없으면 빈 목록이다")
    func decodesEmpty() {
        #expect(PlayerTrait.decode([Int](repeating: 0, count: 8)).isEmpty)
    }

    @Test("뜻이 없는 비트는 버린다")
    func ignoresUndefinedBits() {
        // 6번 바이트의 0·1·5번만 어떤 특성도 아니다. 7번 바이트의 5·6번은 프리킥·페널티킥
        // 요구로 밝혀졌다 — 남의 오프셋 표에는 없고 게임 목록에만 있던 둘이다.
        var bytes = [Int](repeating: 0, count: 8)
        bytes[6] = 0b0010_0011
        #expect(PlayerTrait.decode(bytes).isEmpty)
    }

    @Test("표에 없던 프리킥·페널티킥 요구를 읽는다")
    func readsTheTwoTraitsMissingFromTheTable() {
        var fk = [Int](repeating: 0, count: 8); fk[7] = 1 << 5
        var pk = [Int](repeating: 0, count: 8); pk[7] = 1 << 6
        #expect(PlayerTrait.decode(fk) == [.asksToTakeFreeKicks])
        #expect(PlayerTrait.decode(pk) == [.asksToTakePenalties])
        #expect(PlayerTrait.asksToTakeFreeKicks.koreanName == "프리킥을 차게 해 달라고 요구")
    }

    @Test("길이가 맞지 않으면 읽지 않는다")
    func refusesWrongLength() {
        #expect(PlayerTrait.decode([1, 2, 3]).isEmpty)
    }

    @Test("예순한 가지가 모두 서로 다른 자리를 쓴다")
    func everyTraitHasItsOwnBit() {
        #expect(PlayerTrait.allCases.count == 61)
        let slots = Set(PlayerTrait.allCases.map { $0.byte * 8 + $0.bit })
        #expect(slots.count == 61)
        #expect(PlayerTrait.allCases.allSatisfy { !$0.koreanName.isEmpty })
    }

    @Test("덤프에서 선수까지 이어진다")
    func reachesThePlayer() throws {
        let json = """
        {"my":{"manager":"보스","club":"Newcastle","league":"EPL","team":514,\
        "date":\(2027 << 16 | 258),"balance":0,"transferBudget":0,"wageBudget":0},
        "players":[{"uid":1,"first":"티노","last":"리브라멘토","common":"","nat":"잉글랜드",\
        "ca":161,"pa":170,"h":178,"cond":10000,"rep":3000,"wrep":2000,"hrep":4000,\
        "gv":0,"xv":0,"dob":\(2002 << 16 | 300),"fem":0,"club":"Newcastle","code":"NEW",\
        "lg":"EPL","clubrep":8000,"wage":146082,"exp":\(2032 << 16 | 182),"sq":21,"cflag":0,\
        "team":514,"tt":0,"sw":1,"tr":[0,0,0,0,0,0,0,1],"ia":7,"ig":0,"u21a":14,"u21g":0,\
        "lb":6476400,"af":505336,"ct":1,\
        "at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],\
        "po":[\(Array(repeating: "20", count: 15).joined(separator: ","))],\
        "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}]}
        """.data(using: .utf8)!
        let p = try #require(try DumpLoader.load(data: json).players.first)
        #expect(p.traits == [.refrainsFromLongShots])
        #expect(p.internationalCaps == 7)
        #expect(p.internationalGoals == 0)
        #expect(p.under21Caps == 14)
        #expect(p.loyaltyBonus == 6_476_400)
        #expect(p.agentFee == 505_336)
        #expect(p.contractKind == .fullTime)
    }
}

/// 구단의 육성 환경. 성장 예측이 지금까지 이걸 모르고 계산하고 있었다.
@Suite("구단 시설")
struct ClubFacilitiesTests {

    private static func dump(_ extras: String) -> Data {
        """
        {"my":{"manager":"보스","club":"Newcastle","league":"EPL","team":514,\
        "date":\(2027 << 16 | 258),"balance":0,"transferBudget":0,"wageBudget":0\(extras)},
        "players":[\(Self.minimalPlayer)]}
        """.data(using: .utf8)!
    }

    /// **선수 0명짜리 덤프는 이제 실패다.** 프로브가 벡터를 잘못 짚으면 그 모양이 되는데,
    /// 예전에는 통과시켜서 화면이 「연결됨」인 채로 텅 비었다. 이 시험이 보는 것은 `my`
    /// 블록이라 선수는 관문을 넘을 최소치면 된다.
    private static let minimalPlayer = """
    {"uid":1,"first":"한","last":"명","common":"","nat":"잉글랜드","ca":100,"pa":120,"h":180,"cond":9000,"rep":1,"wrep":1,"hrep":1,"gv":1,"xv":1,"dob":131072100,"fem":0,"club":"J","code":"J","lg":"L","clubrep":1,"wage":1,"exp":0,"sq":1,"cflag":0,"team":1,"at":[50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50,50],"po":[20,20,20,20,20,20,20,20,20,20,20,20,20,20,20],"pers":[10,10,10,10,10,10,10,10]}
    """

    @Test("시설과 관중을 읽는다")
    func readsFacilities() throws {
        // 뉴캐슬 실측값이다.
        let snap = try DumpLoader.load(data: Self.dump(
            ",\"training\":16,\"youthFacilities\":14,\"youthCoaching\":13,"
            + "\"youthRecruitment\":17,\"youthImportance\":15,\"ownership\":5,"
            + "\"attendanceAvg\":53833,\"attendanceMin\":48999,\"attendanceMax\":74999"))
        let f = try #require(snap.me.facilities)
        #expect(f.training == 16)
        #expect(f.youthFacilities == 14)
        #expect(f.youthCoaching == 13)
        #expect(f.youthRecruitment == 17)
        #expect(f.youthImportance == 15)
        #expect(f.ownership == .consortiumPrivate)
        #expect(f.averageAttendance == 53_833)
    }

    @Test("옛 덤프에는 시설이 없다")
    func absentInOldDumps() throws {
        // 0 으로 채우면 "시설이 최악인 구단"과 "못 읽은 덤프"가 같은 얼굴이 된다.
        #expect(try DumpLoader.load(data: Self.dump("")).me.facilities == nil)
    }
}
