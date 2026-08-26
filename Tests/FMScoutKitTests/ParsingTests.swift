import Testing
import Foundation
@testable import FMScoutKit

/// FMProbe가 쓴 덤프를 선수로 옮기는 자리. 여기서 틀리면 아래 모든 계산이 조용히 틀린다 —
/// 센티널 하나를 흘리면 4부 리그 풀백이 £300M짜리로 화면에 뜬다.
@Suite("덤프 읽기")
struct DumpLoaderTests {

    /// 까다로운 값을 일부러 섞는다 — 센티널, 빈 문자열, 없는 선택 필드, 길이가 틀린 배열.
    private static let json = """
    {"my":{"manager":"보스","club":"Juventus","league":"이탈리아 세리에 A","team":881,\
    "date":\(2025 << 16 | 193),"balance":12345678,"transferBudget":5000000,"wageBudget":900000},
    "players":[
    {"uid":1,"first":"보통","last":"선수","common":"","nat":"이탈리아",\
    "ca":120,"pa":150,"h":180,"cond":9000,"rep":3000,"wrep":2000,"hrep":4000,\
    "gv":1000000,"xv":0,"dob":\(1997 << 16 | 100),"fem":0,"club":"Juventus","code":"JUV",\
    "lg":"이탈리아 세리에 A","clubrep":8450,"wage":50000,"exp":\(2029 << 16 | 181),\
    "sq":10,"cflag":0,"team":881,"tt":0,"sw":1,\
    "at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],\
    "po":[\(Array(repeating: "20", count: 15).joined(separator: ","))],\
    "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]},

    {"uid":2,"first":"센티널","last":"투성이","common":"별명","nat":"",\
    "ca":90,"pa":180,"h":175,"cond":8000,"rep":1000,"wrep":500,"hrep":900,\
    "gv":4294967295,"xv":4294967295,"dob":\(2006 << 16 | 5),"fem":1,"club":"","code":"",\
    "lg":"","clubrep":100,"pclub":"Atalanta","wage":4294967295,"exp":0,\
    "sq":255,"cflag":1,"team":0,\
    "at":[\(Array(repeating: "38", count: 55).joined(separator: ","))],\
    "po":[\(Array(repeating: "1", count: 15).joined(separator: ","))],\
    "pers":[\(Array(repeating: "5", count: 8).joined(separator: ","))]},

    {"uid":3,"first":"삼억","last":"짜리","common":"","nat":"대한민국",\
    "ca":104,"pa":110,"h":182,"cond":7000,"rep":200,"wrep":100,"hrep":300,\
    "gv":300000000,"xv":50000,"dob":\(1999 << 16 | 250),"fem":0,"club":"부산","code":"BUS",\
    "lg":"K리그2","clubrep":1200,"wage":300,"exp":\(2026 << 16 | 365),\
    "sq":-1,"cflag":0,"team":555,"tt":3,"sw":0,\
    "at":[\(Array(repeating: "20", count: 55).joined(separator: ","))],\
    "po":[\(Array(repeating: "15", count: 15).joined(separator: ","))],\
    "pers":[\(Array(repeating: "12", count: 8).joined(separator: ","))]},

    {"uid":4,"first":"능력치가","last":"모자란","common":"","nat":"이탈리아",\
    "ca":100,"pa":100,"h":180,"cond":9000,"rep":1,"wrep":1,"hrep":1,\
    "gv":0,"xv":0,"dob":\(2000 << 16 | 1),"fem":0,"club":"X","code":"X",\
    "lg":"X","clubrep":1,"wage":1,"exp":0,"sq":1,"cflag":0,"team":1,\
    "at":[1,2,3],"po":[\(Array(repeating: "10", count: 15).joined(separator: ","))],\
    "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}
    ]}
    """.data(using: .utf8)!

    @Test("능력치 칸이 모자란 줄은 통째로 버린다")
    func skipsMalformedRows() throws {
        let players = try DumpLoader.load(data: Self.json).players
        // 넷째 선수는 `at`이 55개가 아니다. 반쯤 읽어 들이면 그 뒤 점수가 전부 어긋난다.
        #expect(players.count == 3)
        #expect(!players.contains { $0.id == 4 })
        #expect(players.allSatisfy { $0.rawAttributes.count == 55 })
        #expect(players.allSatisfy { $0.positionRatings.count == 15 })
        #expect(players.allSatisfy { $0.personalityValues.count == 8 })
    }

    @Test("평범한 줄은 칸마다 제자리에 들어간다")
    func straightforwardRow() throws {
        let p = try DumpLoader.load(data: Self.json).players.first { $0.id == 1 }!
        #expect(p.firstName == "보통")
        #expect(p.lastName == "선수")
        #expect(p.commonName == nil)          // 빈 문자열은 별명 없음
        #expect(p.nationality == "이탈리아")
        #expect(p.currentAbility == 120)
        #expect(p.heightCM == 180)
        #expect(p.worldReputation == 2000)
        #expect(p.guideValue == 1_000_000)
        #expect(p.club == "Juventus")
        #expect(p.clubCode == "JUV")
        #expect(p.league == "이탈리아 세리에 A")
        #expect(p.clubReputation == 8450)
        #expect(p.parentClub == nil)
        #expect(p.teamID == 881)
        #expect(p.weeklyWage == 50000)
        #expect(p.squadNumber == 10)
        #expect(p.squadListConfirmed == true)
        #expect(p.birthDate == FMDate(packed: UInt32(1997 << 16 | 100)))
        #expect(p.contractExpiry == FMDate(packed: UInt32(2029 << 16 | 181)))
    }

    /// 센티널을 그대로 흘리면 4부 리그 풀백이 £300M짜리로 화면에 뜬다.
    @Test("센티널은 0으로 눕는다")
    func sentinels() throws {
        let players = try DumpLoader.load(data: Self.json).players
        let sentinel = players.first { $0.id == 2 }!
        #expect(sentinel.guideValue == 0)          // 0xFFFFFFFF
        #expect(sentinel.transferValue == 0)       // 0xFFFFFFFF
        #expect(sentinel.weeklyWage == 0)          // 0xFFFFFFFF
        #expect(sentinel.squadNumber == nil)       // 255 = 번호 없음
        #expect(sentinel.club == nil)              // 빈 문자열은 무소속
        #expect(sentinel.parentClub == "Atalanta") // 임대 온 선수
        #expect(sentinel.teamKind == nil)          // tt 없는 옛 덤프
        #expect(sentinel.squadListConfirmed == nil)

        let flat = players.first { $0.id == 3 }!
        #expect(flat.guideValue == 0)              // 300,000,000 도 "값 없음"이다
        #expect(flat.squadNumber == nil)           // 음수도 번호 없음
        #expect(flat.squadListConfirmed == false)
    }

    @Test("맡은 팀과 재정을 읽는다")
    func managedTeam() throws {
        let snap = try DumpLoader.load(data: Self.json)
        #expect(snap.me.manager == "보스")
        #expect(snap.me.club == "Juventus")
        #expect(snap.me.teamID == 881)
        #expect(snap.me.balance == 12_345_678)
        #expect(snap.me.transferBudget == 5_000_000)
        #expect(snap.me.wageBudget == 900_000)
        #expect(snap.me.hasFinances)
        #expect(snap.date == FMDate(packed: UInt32(2025 << 16 | 193)))
    }

    @Test("맡은 클럽이 없으면 읽기를 거부한다")
    func refusesClubless() {
        let data = #"{"my":{"manager":"보스","club":"","league":"L","team":1},"players":[]}"#
            .data(using: .utf8)!
        #expect(throws: DumpError.self) { try DumpLoader.load(data: data) }
    }

    /// 선수가 있는데 **하나도** 못 읽으면 그것은 성공이 아니다.
    ///
    /// 프로브가 능력치를 하나 늘리면 11만 명이 통째로 걸러진다. 예전에는 `compactMap` 이
    /// 조용히 전부 버리고 `load` 는 성공해서, 화면이 「연결됨」인 채로 전부 비어 있었다 —
    /// 원인을 찾을 실마리가 아무 데도 없는 종류의 고장이다.
    @Test("한 명도 못 읽으면 무엇이 안 맞는지 말하고 실패한다")
    func everyRowDroppedIsAFailure() {
        func row(_ uid: Int, attributes: Int) -> String {
            """
            {"uid":\(uid),"first":"넓은","last":"칸","common":"","nat":"이탈리아",\
            "ca":100,"pa":100,"h":180,"cond":9000,"rep":1,"wrep":1,"hrep":1,\
            "gv":0,"xv":0,"dob":\(2000 << 16 | 1),"fem":0,"club":"X","code":"X",\
            "lg":"X","clubrep":1,"wage":1,"exp":0,"sq":1,"cflag":0,"team":1,\
            "at":[\(Array(repeating: "50", count: attributes).joined(separator: ","))],\
            "po":[\(Array(repeating: "10", count: 15).joined(separator: ","))],\
            "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}
            """
        }
        let data = """
        {"my":{"manager":"보스","club":"Juventus","league":"L","team":881},
        "players":[\(row(1, attributes: 56)),\(row(2, attributes: 56))]}
        """.data(using: .utf8)!

        do {
            _ = try DumpLoader.load(data: data)
            Issue.record("한 명도 못 읽었는데 성공했다")
        } catch let e as DumpError {
            // **몇 명을 못 읽었고 무엇이 몇 칸인지**가 문구에 있어야 한다. 그 둘이 없으면
            // 「형식이 맞지 않음」만 남고, 그건 어디를 볼지 알려 주지 않는다.
            #expect(e.description.contains("2명"))
            #expect(e.description.contains("56개"))
            #expect(e.description.contains("55개여야"))
            #expect(e.description.contains("FMProbe 갱신"))
            // **앱은 오류를 `localizedDescription` 으로 그린다.** `LocalizedError` 를 안 달면
            // 여기까지 공들여 쓴 문구가 「The operation couldn't be completed.」로 바뀐다.
            #expect((e as Error).localizedDescription == e.description)
        } catch {
            Issue.record("엉뚱한 오류: \(error)")
        }
    }

    /// **선수 0명도 실패다.** 처음에는 「`my` 블록만 보는 덤프라 정상」이라고 두었는데,
    /// 그 근거가 시험 픽스처였다. 프로브 쪽(`Probe.cs` 의 `CmdDump`)을 읽어 보니 선수
    /// 벡터가 비면 **파일을 아예 쓰지 않고 돌아간다** — 그러니 실제로 쓰인 덤프에 선수가
    /// 0명이면 벡터를 잘못 짚은 것이고, 통과시키면 화면이 「연결됨」인 채로 텅 빈다.
    @Test("선수 목록이 비어 있어도 실패다")
    func anEmptyListIsAlsoAFailure() {
        let data = #"{"my":{"manager":"보스","club":"Juventus","league":"L","team":1},"players":[]}"#
            .data(using: .utf8)!
        #expect(throws: DumpError.self) { try DumpLoader.load(data: data) }
    }
}

/// 컨디션 세 칸.
///
/// **`0x250`을 컨디션이라 부르던 시절이 있었다.** 실은 경기 감각이었고, 1.40에서
/// `sharp`·`fat`·`fit` 세 이름으로 갈랐다. 옛 스냅샷은 `cond` 하나만 갖고 있는데
/// 그 값은 컨디션이 아니라 경기 감각이므로 그쪽으로 들어가야 한다 —
/// 컨디션 자리에 넣으면 지나간 스냅샷이 통째로 틀린 뜻을 갖게 된다.
@Suite("컨디션 · 경기 감각 · 피로도")
struct ConditionTests {

    private static func dump(_ fields: String) -> Data {
        """
        {"my":{"manager":"보스","club":"NEW","league":"EPL","team":514,\
        "date":\(2027 << 16 | 262),"balance":0,"transferBudget":0,"wageBudget":0},
        "players":[{"uid":1,"first":"티노","last":"리브라멘토","common":"","nat":"잉글랜드",\
        "ca":161,"pa":170,"h":178,\(fields),"rep":3000,"wrep":2000,"hrep":4000,\
        "gv":1,"xv":1,"dob":\(2002 << 16 | 300),"fem":0,\
        "club":"NEW","code":"NEW","lg":"EPL","clubrep":8000,\
        "wage":1,"exp":\(2030 << 16 | 181),"sq":2,"cflag":0,"team":514,"tt":0,"sw":1,\
        "at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],\
        "po":[\(Array(repeating: "20", count: 15).joined(separator: ","))],\
        "pers":[\(Array(repeating: "10", count: 8).joined(separator: ","))]}]}
        """.data(using: .utf8)!
    }

    private static func one(_ fields: String) throws -> Player {
        try #require(try DumpLoader.load(data: dump(fields)).players.first)
    }

    @Test("세 칸을 따로 읽는다")
    func three() throws {
        // 리브라멘투에게서 잰 값: 경기 감각 100% · 피로도 0.53% · 컨디션 77%.
        let p = try Self.one("\"sharp\":10000,\"fat\":53,\"fit\":7737")
        #expect(p.matchSharpness == 10000)
        #expect(p.fatigue == 53)
        #expect(p.condition == 7737)
    }

    @Test("피로도는 부호를 푼다")
    func signedFatigue() throws {
        // 켈러허의 실제 값. 부호를 안 풀면 65482 로 읽혀 선수의 25%가 65,000대가 된다.
        let p = try Self.one("\"sharp\":9275,\"fat\":65482,\"fit\":7868")
        #expect(p.fatigue == -54)
        // 양수 쪽은 그대로다.
        let q = try Self.one("\"sharp\":10000,\"fat\":139,\"fit\":8124")
        #expect(q.fatigue == 139)
    }

    @Test("옛 덤프의 cond 는 경기 감각으로 들어간다")
    func legacy() throws {
        let p = try Self.one("\"cond\":9550")
        #expect(p.matchSharpness == 9550)
        // 컨디션은 그 덤프에 아예 없었다. 0 은 "몰랐다"는 뜻이지 "0%"가 아니다.
        #expect(p.condition == 0)
        #expect(p.fatigue == 0)
    }
}
