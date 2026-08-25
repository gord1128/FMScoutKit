import Testing
import Foundation
@testable import FMScoutKit

/// 선수 간 성적 비교 표.
///
/// 이 표가 답하는 질문은 **발굴**이다 — "이 지표를 잘하는 선수가 누구인가".
/// 그래서 함정도 발굴 쪽에 있다: 12분 뛴 선수가 90분당 모든 칸에서 1등을 하고,
/// 불러오지 않은 리그의 선수는 압박이 0으로 찍혀 "압박을 안 한다"로 읽힌다.
@Suite("스탯 테이블")
struct StatTableTests {

    /// 원하는 값만 채운 시즌 기록. 상세 60칸 중 필요한 자리만 세운다.
    private static func season(minutes: Int, goals: Int = 0, detail: [Int: Int] = [:]) -> SeasonStats {
        var d = [Int](repeating: 0, count: 60)
        for (i, v) in detail { d[i] = v }
        // ss: [분, 평점경기, 선발, 교체, 골, 도움, …, 평점합]
        var s = [Int](repeating: 0, count: 14)
        s[0] = minutes
        s[1] = max(1, minutes / 90)
        s[2] = max(1, minutes / 90)
        s[4] = goals
        s[13] = 70 * max(1, minutes / 90)
        return SeasonStats(summary: s, detail: d)!
    }

    private static func player(_ id: UInt32, league: String, minutes: Int,
                               passes: Int = 0, pressures: Int = 0, goals: Int = 0) -> Player {
        makePlayer(id: id, league: league, club: "C\(league)",
                   season: season(minutes: minutes, goals: goals,
                                  detail: [4: passes, 51: pressures]))
    }

    // ── 최소 출전 시간 ───────────────────────────────────────────────────────

    @Test("표본이 얇은 선수는 빠진다")
    func minimumMinutes() {
        // **이 필터가 없으면 표가 통째로 쓸모없다.** 12분 뛰고 패스 30번 한 선수의
        // 90분당은 225회이고, 그 선수가 모든 열에서 1등을 한다.
        let thin = Self.player(1, league: "EPL", minutes: 12, passes: 30)
        let real = Self.player(2, league: "EPL", minutes: 900, passes: 600)
        let rows = StatTable.rows(players: [thin, real], column: .passesAttempted,
                                  basis: .per90, minMinutes: 450)
        #expect(rows.map(\.player.id) == [2])
    }

    @Test("기준을 낮추면 다시 들어온다")
    func minimumMinutesOff() {
        let thin = Self.player(1, league: "EPL", minutes: 12, passes: 30)
        let real = Self.player(2, league: "EPL", minutes: 900, passes: 600)
        let rows = StatTable.rows(players: [thin, real], column: .passesAttempted,
                                  basis: .per90, minMinutes: 0)
        // 그리고 얇은 선수가 실제로 1등을 한다 — 필터가 왜 필요한지 그대로 보여 준다.
        #expect(rows.first?.player.id == 1)
    }

    // ── 백분위 ──────────────────────────────────────────────────────────────

    @Test("백분위는 자기 리그 안에서 매긴다")
    func percentileWithinOwnLeague() throws {
        // 챔피언십에서 90분당 60회는 상위권이지만 프리미어에서는 하위권이다.
        // 두 리그를 한 줄에 세우면 그 차이가 사라진다.
        var players = (0..<10).map {
            Self.player(UInt32(100 + $0), league: "EPL", minutes: 900, passes: 400 + $0 * 100)
        }
        players += (0..<10).map {
            Self.player(UInt32(200 + $0), league: "CHA", minutes: 900, passes: 100 + $0 * 20)
        }
        let rows = StatTable.rows(players: players, column: .passesAttempted,
                                  basis: .per90, minMinutes: 450)

        let weakestEPL = try #require(rows.first { $0.player.id == 100 })
        let bestCHA = try #require(rows.first { $0.player.id == 209 })
        // 원값은 EPL 최하위(400)가 챔피언십 1위(280)보다 높지만,
        #expect(weakestEPL.value > bestCHA.value)
        // 백분위는 뒤집힌다 — 그게 리그 보정이다.
        #expect(try #require(weakestEPL.percentile) < #require(bestCHA.percentile))
    }

    @Test("리그에 표본이 하나뿐이면 백분위를 매기지 않는다")
    func percentileNeedsAPool() throws {
        // 혼자뿐인데 100%라고 적으면 "리그 최고"라는 없는 사실이 생긴다.
        let only = Self.player(1, league: "EPL", minutes: 900, passes: 600)
        let rows = StatTable.rows(players: [only], column: .passesAttempted,
                                  basis: .per90, minMinutes: 450)
        #expect(rows.count == 1)
        #expect(rows.first?.percentile == nil)
    }

    // ── 기록하지 않는 리그 ────────────────────────────────────────────────────

    @Test("불러오지 않은 리그는 그 열에서 통째로 빠진다")
    func leagueThatDoesNotRecord() {
        // 스웨덴 5부에서 압박이 0인 것은 "압박을 안 한다"가 아니라 **칸이 비어 있다**는 뜻이다.
        // 0으로 줄을 세우면 그 리그 전원이 최하위로 앉는데, 그건 사실이 아니다.
        let epl = (0..<5).map {
            Self.player(UInt32(100 + $0), league: "EPL", minutes: 900, pressures: 100 + $0 * 10)
        }
        let swe = (0..<5).map {
            Self.player(UInt32(200 + $0), league: "SWE5", minutes: 900, pressures: 0)
        }
        let rows = StatTable.rows(players: epl + swe, column: .pressuresAttempted,
                                  basis: .per90, minMinutes: 450)
        #expect(rows.allSatisfy { $0.player.league == "EPL" })
    }

    @Test("0이 사실인 지표는 안 뺀다")
    func zeroIsRealForGoals() {
        // 대부분의 선수는 골이 0이다. 압박과 같은 규칙을 걸면 리그가 통째로 사라진다.
        let scorers = (0..<2).map {
            Self.player(UInt32(100 + $0), league: "EPL", minutes: 900, goals: 5)
        }
        let rest = (0..<8).map {
            Self.player(UInt32(200 + $0), league: "EPL", minutes: 900, goals: 0)
        }
        let rows = StatTable.rows(players: scorers + rest, column: .goals,
                                  basis: .total, minMinutes: 450)
        #expect(rows.count == 10)
    }

    // ── 정렬과 표시 ─────────────────────────────────────────────────────────

    @Test("총량과 90분당은 순서가 다르다")
    func basisChangesOrder() {
        // 많이 뛴 선수는 총량에서 이기고, 효율이 좋은 선수는 90분당에서 이긴다.
        let workhorse = Self.player(1, league: "EPL", minutes: 1800, passes: 1200)  // 60/90
        let efficient = Self.player(2, league: "EPL", minutes: 900, passes: 800)    // 80/90
        let total = StatTable.rows(players: [workhorse, efficient], column: .passesAttempted,
                                   basis: .total, minMinutes: 450)
        let per90 = StatTable.rows(players: [workhorse, efficient], column: .passesAttempted,
                                   basis: .per90, minMinutes: 450)
        #expect(total.first?.player.id == 1)
        #expect(per90.first?.player.id == 2)
    }

    @Test("비율 지표는 기준을 안 탄다")
    func rateIgnoresBasis() throws {
        let p = makePlayer(id: 1, league: "EPL",
                           season: Self.season(minutes: 900, detail: [4: 600, 5: 540]))
        let q = makePlayer(id: 2, league: "EPL",
                           season: Self.season(minutes: 900, detail: [4: 400, 5: 320]))
        for basis in [StatBasis.total, .per90] {
            let rows = StatTable.rows(players: [p, q], column: .passAccuracy,
                                      basis: basis, minMinutes: 450)
            #expect(try #require(rows.first?.value) == 90)   // 540/600
        }
    }

    @Test("시즌 기록이 없는 선수는 줄을 만들지 않는다")
    func noSeasonNoRow() {
        let none = makePlayer(id: 1, league: "EPL", season: nil)
        let some = Self.player(2, league: "EPL", minutes: 900, passes: 600)
        let rows = StatTable.rows(players: [none, some], column: .passesAttempted,
                                  basis: .per90, minMinutes: 450)
        #expect(rows.map(\.player.id) == [2])
    }
}

/// 스탯 테이블이 검색과 같은 조건을 쓰는지.
@Suite("스탯 테이블 — 조건")
struct StatTableQueryTests {

    @Test("최소 출전 시간이 검색 조건에도 걸린다")
    func admitsMinMinutes() {
        var q = PlayerQuery()
        q.minMinutes = 450
        let thin = makePlayer(id: 1, season: SeasonStats(
            summary: [12, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 70], detail: nil))
        let real = makePlayer(id: 2, season: SeasonStats(
            summary: [900, 10, 10, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 700], detail: nil))
        #expect(q.admits(thin, age: 25, myClub: nil) == false)
        #expect(q.admits(real, age: 25, myClub: nil) == true)
        // 시즌 기록이 아예 없는 선수도 못 넘는다 — 0분이지 "모름"이 아니다.
        #expect(q.admits(makePlayer(id: 3, season: nil), age: 25, myClub: nil) == false)
    }

    @Test("조건에 들어간다")
    func inTokens() {
        var q = PlayerQuery()
        q.minMinutes = 450
        #expect(q.tokens.contains("450분 이상 출전"))
        #expect(q.isEmpty == false)
    }
}

/// 실제 자료를 훑다가 드러난 것들. 합성 표본으로는 안 보였다.
@Suite("스탯 테이블 — 실제 자료가 잡은 것")
struct StatTableRealDataTests {

    @Test("평점은 백분율이 아니다")
    func ratingIsNotAPercent() {
        // 평점 7.19를 "7%"라고 적어 놨었다. 성공률과 평점을 한 종류로 묶은 탓이다.
        #expect(StatColumn.averageRating.text(7.19, basis: .per90) == "7.19")
        #expect(StatColumn.passAccuracy.text(90, basis: .per90) == "90%")
    }

    @Test("백분위가 같으면 강한 리그가 위로 온다")
    func strongerLeagueBreaksTheTie() throws {
        // 리그가 393개면 백분위 100%도 393명이다. 스웨덴 5부 1등과 프리미어 1등이
        // 같은 줄에 섞이면 "발굴"이 아니라 목록 나열이 된다.
        func pool(_ league: String, base: UInt32) -> [Player] {
            (0..<5).map { i in
                makePlayer(id: base + UInt32(i), league: league, club: "C\(league)",
                           season: SeasonStats(
                            summary: [900, 10, 10, 0, i, 0, 0, 0, 0, 0, 0, 0, 0, 700],
                            detail: nil))
            }
        }
        let rows = StatTable.rows(players: pool("EPL", base: 100) + pool("SWE", base: 200),
                                  column: .goals, basis: .total, minMinutes: 450,
                                  leagueStrength: ["EPL": 157, "SWE": 40])
        // 두 리그의 1등은 둘 다 100%다. 강한 쪽이 먼저 온다.
        #expect(rows[0].player.league == "EPL")
        #expect(rows[1].player.league == "SWE")
        #expect(rows[0].percentile == rows[1].percentile)
    }

    @Test("리그 세기를 모르면 원값으로 가른다")
    func withoutStrengthFallBackToValue() {
        let a = makePlayer(id: 1, league: "A", season: SeasonStats(
            summary: [900, 10, 10, 0, 9, 0, 0, 0, 0, 0, 0, 0, 0, 700], detail: nil))
        let b = makePlayer(id: 2, league: "B", season: SeasonStats(
            summary: [900, 10, 10, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0, 700], detail: nil))
        let rows = StatTable.rows(players: [a, b], column: .goals,
                                  basis: .total, minMinutes: 450)
        #expect(rows.first?.player.id == 1)
    }
}

/// 백분위가 리그 크기에 흔들리면 리그 보정이 아니라 리그 크기 순위가 된다.
@Suite("스탯 테이블 — 백분위")
struct StatPercentileTests {

    @Test("리그가 커도 1등은 100%다")
    func topIsAlwaysHundred() {
        // 예전에는 (아래 + 동점/2)/n 이라 528명 리그 1등이 99.9%, 206명 리그 1등이
        // 99.76%였다. 큰 리그가 그 이유만으로 위에 앉았다.
        for n in [5, 20, 206, 528] {
            let sample = (0..<n).map(Double.init)
            #expect(StatTable.percentile(of: Double(n - 1), in: sample) == 100)
            #expect(StatTable.percentile(of: 0, in: sample) == 0)
        }
    }

    @Test("동점자는 같은 백분위를 받는다")
    func tiesShare() {
        let sample: [Double] = [1, 5, 5, 5, 9]
        let a = StatTable.percentile(of: 5, in: sample)
        #expect(a == StatTable.percentile(of: 5, in: sample))
        #expect(a == 25)   // 아래가 하나 / (5 − 1)
    }
}

/// 여러 열을 한 표에 놓기.
///
/// 열이 하나뿐이면 "압박을 잘하는 선수"까지만 물을 수 있다. 실제로 찾고 싶은 것은
/// "압박도 잘하고 패스도 좋은 선수"이고, 그건 두 열을 나란히 놔야 보인다.
@Suite("스탯 표 — 여러 열")
struct StatGridTests {

    private static func p(_ id: UInt32, league: String = "EPL", minutes: Int = 900,
                          passes: Int = 0, pressures: Int = 0, goals: Int = 0) -> Player {
        var d = [Int](repeating: 0, count: 60)
        d[4] = passes; d[51] = pressures
        return makePlayer(id: id, league: league, club: "C\(league)",
                          season: SeasonStats(
                            summary: [minutes, 10, 10, 0, goals, 0, 0, 0, 0, 0, 0, 0, 0, 700],
                            detail: d))
    }

    @Test("한 줄에 여러 값이 실린다")
    func manyCells() throws {
        let rows = StatTable.grid(players: [Self.p(1, passes: 600, pressures: 100)],
                                  columns: [.passesAttempted, .pressuresAttempted],
                                  sortBy: .passesAttempted, basis: .total, minMinutes: 450)
        let r = try #require(rows.rows.first)
        #expect(r.cell(.passesAttempted)?.value == 600)
        #expect(r.cell(.pressuresAttempted)?.value == 100)
    }

    @Test("정렬은 고른 열이 정한다")
    func sortColumnDecides() {
        // 1번은 패스가 많고 2번은 압박이 많다. 무엇으로 줄 세우냐에 따라 순서가 바뀐다.
        let a = Self.p(1, passes: 900, pressures: 10)
        let b = Self.p(2, passes: 100, pressures: 200)
        let byPass = StatTable.grid(players: [a, b], columns: [.passesAttempted, .pressuresAttempted],
                                    sortBy: .passesAttempted, basis: .total, minMinutes: 450)
        let byPress = StatTable.grid(players: [a, b], columns: [.passesAttempted, .pressuresAttempted],
                                     sortBy: .pressuresAttempted, basis: .total, minMinutes: 450)
        #expect(byPass.rows.first?.player.id == 1)
        #expect(byPress.rows.first?.player.id == 2)
    }

    @Test("기록 안 하는 리그는 그 칸만 비고 줄은 남는다")
    func missingCellKeepsTheRow() throws {
        // 스웨덴 5부는 압박을 기록하지 않지만 패스는 기록한다. 압박 칸이 없다고 그 선수를
        // 표에서 통째로 지우면 패스 순위에서도 사라진다 — 그건 없는 사실을 만드는 것이다.
        let epl = (0..<5).map { Self.p(UInt32(100 + $0), passes: 500, pressures: 80 + $0) }
        let swe = (0..<5).map { Self.p(UInt32(200 + $0), league: "SWE5", passes: 400 + $0, pressures: 0) }
        let rows = StatTable.grid(players: epl + swe,
                                  columns: [.passesAttempted, .pressuresAttempted],
                                  sortBy: .passesAttempted, basis: .total, minMinutes: 450)
        #expect(rows.rows.count == 10)
        let swede = try #require(rows.rows.first { $0.player.league == "SWE5" })
        #expect(swede.cell(.passesAttempted)?.value != nil)
        // 0 이 아니라 **없음**이어야 한다.
        #expect(swede.cell(.pressuresAttempted) == nil)
    }

    @Test("정렬에서 빠진 인원을 센다")
    func countsWhoFellOutOfTheSort() {
        // 사라진 줄은 화면에서 조용히 없어진다. **몇 명이 빠졌는지 말해 주지 않으면**
        // 압박으로 줄을 세운 사람은 표가 짧아진 것을 조건 탓으로 읽는다.
        let epl = (0..<5).map { Self.p(UInt32(100 + $0), passes: 500, pressures: 80 + $0) }
        let swe = (0..<2).map { Self.p(UInt32(200 + $0), league: "SWE5", passes: 400, pressures: 0) }
        let byPress = StatTable.grid(players: epl + swe,
                                     columns: [.passesAttempted, .pressuresAttempted],
                                     sortBy: .pressuresAttempted, basis: .total, minMinutes: 450)
        #expect(byPress.rows.count == 5)
        #expect(byPress.droppedBySort == 2)

        // 패스로 세우면 아무도 안 빠진다 — 그때는 할 말이 없다.
        let byPass = StatTable.grid(players: epl + swe,
                                    columns: [.passesAttempted, .pressuresAttempted],
                                    sortBy: .passesAttempted, basis: .total, minMinutes: 450)
        #expect(byPass.droppedBySort == 0)
    }

    @Test("정렬 열에 값이 없는 선수는 줄을 못 만든다")
    func noValueInSortColumn() {
        // 압박으로 줄을 세우는데 압박을 모르면 어디에 놓을지 정할 수가 없다.
        let epl = (0..<5).map { Self.p(UInt32(100 + $0), passes: 500, pressures: 80 + $0) }
        let swe = (0..<5).map { Self.p(UInt32(200 + $0), league: "SWE5", passes: 400, pressures: 0) }
        let rows = StatTable.grid(players: epl + swe,
                                  columns: [.passesAttempted, .pressuresAttempted],
                                  sortBy: .pressuresAttempted, basis: .total, minMinutes: 450)
        #expect(rows.rows.allSatisfy { $0.player.league == "EPL" })
    }

    @Test("백분위도 칸마다 자기 리그 안에서 매긴다")
    func percentilePerCell() throws {
        var players = (0..<6).map { Self.p(UInt32(100 + $0), passes: 100 + $0 * 100) }
        players += (0..<6).map { Self.p(UInt32(200 + $0), league: "CHA", passes: 50 + $0 * 10) }
        let rows = StatTable.grid(players: players, columns: [.passesAttempted],
                                  sortBy: .passesAttempted, basis: .total, minMinutes: 450)
        let topCHA = try #require(rows.rows.first { $0.player.id == 205 })
        #expect(topCHA.cell(.passesAttempted)?.percentile == 100)
    }
}

/// 산점도의 점.
///
/// 표는 한 지표로 줄을 세우고, 산점도는 **두 지표가 어긋나는 선수**를 찾는다 —
/// xG 는 높은데 골이 없는 선수, 압박은 많은데 태클이 없는 선수.
@Suite("스탯 산점도")
struct StatScatterTests {

    private static func p(_ id: UInt32, league: String = "EPL",
                          passes: Int, shots: Int) -> Player {
        var d = [Int](repeating: 0, count: 60)
        d[4] = passes; d[13] = shots
        return makePlayer(id: id, league: league, club: "C\(league)",
                          season: SeasonStats(
                            summary: [900, 10, 10, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 700],
                            detail: d))
    }

    @Test("두 축의 값을 함께 낸다")
    func twoAxes() throws {
        let players = (0..<6).map { Self.p(UInt32(100 + $0), passes: 100 + $0 * 50, shots: 10 + $0) }
        let pts = StatTable.scatter(players: players, x: .passesAttempted, y: .shots,
                                    basis: .total, minMinutes: 450)
        let one = try #require(pts.first { $0.player.id == 103 })
        #expect(one.x == 250)
        #expect(one.y == 13)
    }

    @Test("한쪽 축에 값이 없으면 점을 안 찍는다")
    func needsBoth() {
        // 슈팅을 기록하지 않는 리그의 선수를 x=0 에 찍으면 "한 번도 안 쐈다"가 된다.
        let ok = (0..<5).map { Self.p(UInt32(100 + $0), passes: 400 + $0, shots: 5 + $0) }
        let noShots = (0..<5).map { Self.p(UInt32(200 + $0), league: "NOSHOT",
                                           passes: 400 + $0, shots: 0) }
        let pts = StatTable.scatter(players: ok + noShots, x: .passesAttempted, y: .shots,
                                    basis: .total, minMinutes: 450)
        #expect(pts.allSatisfy { $0.player.league == "EPL" })
    }

    @Test("리그가 여럿이면 백분위로 그린다")
    func manyLeaguesUsePercentile() throws {
        // 90분당 패스 시도가 약한 리그 20회, 강한 리그 45회다. 원값으로 한 판에 찍으면
        // 리그가 두 덩이로 갈려 보이고, 그건 선수의 차이가 아니라 리그의 차이다.
        var players = (0..<6).map { Self.p(UInt32(100 + $0), passes: 800 + $0 * 20, shots: 10 + $0) }
        players += (0..<6).map { Self.p(UInt32(200 + $0), league: "L2",
                                        passes: 100 + $0 * 20, shots: 10 + $0) }
        let pts = StatTable.scatter(players: players, x: .passesAttempted, y: .shots,
                                    basis: .total, minMinutes: 450)
        #expect(StatTable.scatterUsesPercentile(players: players, minMinutes: 450) == true)
        // 두 리그의 1등이 같은 자리(100)에 온다 — 그게 리그 보정이다.
        let bestL1 = try #require(pts.first { $0.player.id == 105 })
        let bestL2 = try #require(pts.first { $0.player.id == 205 })
        #expect(bestL1.x == bestL2.x)
    }

    @Test("리그가 하나면 원값 그대로 그린다")
    func oneLeagueUsesRaw() {
        let players = (0..<6).map { Self.p(UInt32(100 + $0), passes: 100 + $0 * 50, shots: 10) }
        #expect(StatTable.scatterUsesPercentile(players: players, minMinutes: 450) == false)
    }
}

/// 세이브가 바뀌면 걸어 둔 리그도 따라가야 한다.
@Suite("스탯 — 기본 리그")
struct StatDefaultLeagueTests {

    @Test("처음에는 내 리그를 건다")
    func firstTime() {
        var q = PlayerQuery()
        let changed = q.applyDefaultLeague("잉글랜드 프리미어 리그", lastDefaulted: nil)
        #expect(changed == true)
        #expect(q.leagues == ["잉글랜드 프리미어 리그"])
    }

    @Test("같은 세이브에서는 고른 것을 덮지 않는다")
    func keepsUserChoice() {
        // 사용자가 일부러 리그를 바꿨는데 새로 읽을 때마다 되돌리면 못 쓴다.
        var q = PlayerQuery()
        q.leagues = ["독일 분데스리가", "프랑스 리그 1"]
        let changed = q.applyDefaultLeague("잉글랜드 프리미어 리그",
                                           lastDefaulted: "잉글랜드 프리미어 리그")
        #expect(changed == false)
        #expect(q.leagues == ["독일 분데스리가", "프랑스 리그 1"])
    }

    @Test("다른 세이브를 열면 새 리그로 바뀐다")
    func newSaveResets() {
        // **여기가 고친 자리다.** 앱을 켜 둔 채 다른 세이브를 열면 예전에는 프리미어가
        // 걸린 채로 남아, K리그 세이브에서 표가 통째로 비었다.
        var q = PlayerQuery()
        q.leagues = ["잉글랜드 프리미어 리그"]
        let changed = q.applyDefaultLeague("대한민국 K리그1",
                                           lastDefaulted: "잉글랜드 프리미어 리그")
        #expect(changed == true)
        #expect(q.leagues == ["대한민국 K리그1"])
    }

    @Test("승격·강등도 새 리그로 본다")
    func promotionCounts() {
        // 같은 세이브라도 내가 뛰는 리그가 바뀐 것이라, 그 리그를 걸어 주는 편이 맞다.
        var q = PlayerQuery()
        q.leagues = ["잉글랜드 EFL 챔피언십"]
        #expect(q.applyDefaultLeague("잉글랜드 프리미어 리그",
                                     lastDefaulted: "잉글랜드 EFL 챔피언십") == true)
        #expect(q.leagues == ["잉글랜드 프리미어 리그"])
    }
}

/// 스탯 표의 포지션 필터.
///
/// **검색과 뜻이 다르다.** 검색은 "이 자리를 메울 수 있는가"를 묻지만, 스탯 표는 실제로
/// 해낸 것을 견주는 자리다. 왼쪽 풀백만 뛴 선수가 중앙 수비도 뚫려 있다는 이유로
/// 중앙 수비 표에 끼면, 그 선수의 숫자는 중앙 수비의 숫자가 아니다.
@Suite("스탯 — 주 포지션")
struct MainPositionTests {

    private static func p(_ id: UInt32, _ ratings: [Position: Int]) -> Player {
        var r = [Int](repeating: 1, count: 15)
        for (pos, v) in ratings { r[pos.rawValue] = v }
        return makePlayer(id: id, positionRatings: r)
    }

    @Test("숙련도가 가장 높은 자리가 주 포지션이다")
    func highestWins() {
        let leftBack = Self.p(1, [.dl: 20, .dc: 15])
        #expect(leftBack.mainPositions == [.dl])
    }

    @Test("같은 값이면 둘 다 주 포지션이다")
    func tiesCountBoth() {
        // 진짜로 두 자리를 다 보는 선수다. 하나를 임의로 고르면 그 선수가 한쪽 표에서
        // 통째로 사라진다.
        let both = Self.p(1, [.dl: 20, .dc: 20, .dm: 10])
        #expect(Set(both.mainPositions) == [.dl, .dc])
    }

    @Test("뛸 수 있는 자리가 없으면 비어 있다")
    func noneIsEmpty() {
        #expect(Self.p(1, [:]).mainPositions.isEmpty)
    }

    @Test("스탯 표는 주 포지션으로 거른다")
    func statsFilterUsesMain() {
        var q = PlayerQuery()
        q.positions = [.dc]
        q.mainPositionOnly = true
        let leftBack = Self.p(1, [.dl: 20, .dc: 15])
        let centreBack = Self.p(2, [.dc: 20, .dl: 15])
        #expect(q.admits(leftBack, age: 25, myClub: nil) == false)
        #expect(q.admits(centreBack, age: 25, myClub: nil) == true)
    }

    @Test("검색은 그대로 뛸 수 있는 자리로 거른다")
    func searchKeepsPlayable() {
        // 자리를 메울 사람을 찾을 때는 "중앙 수비도 된다"가 쓸모 있는 정보다.
        var q = PlayerQuery()
        q.positions = [.dc]
        let leftBack = Self.p(1, [.dl: 20, .dc: 15])
        #expect(q.mainPositionOnly == false)
        #expect(q.admits(leftBack, age: 25, myClub: nil) == true)
    }
}
