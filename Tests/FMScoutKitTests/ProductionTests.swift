import Testing
import Foundation
@testable import FMScoutKit

/// 능력치가 말하는 것과 실제로 해낸 것을 나란히 놓는 자리.
///
/// **표본이 이 판정의 전부다.** 세 경기 뛴 선수의 평점을 서른 경기 뛴 선수 옆에 놓으면
/// 그건 비교가 아니라 잡음이다. 그래서 출전 기준선이 기능의 일부이지 필터 옵션이 아니다.
@Suite("생산량")
struct ProductionTests {

    /// 센터백만 자연스러운 선수들. 능력치와 시즌 기록을 따로 준다.
    private static func pool(_ spec: [(ability: Int, minutes: Int, ratingX10: Int)]) -> [Player] {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        return spec.enumerated().map { i, s in
            let games = max(1, s.minutes / 90)
            let ss = SeasonStats(
                summary: [s.minutes, games, games, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          s.ratingX10 * games],
                detail: nil)
            return makePlayer(id: UInt32(i + 1), squadNumber: i + 1,
                              rawAttributeValue: s.ability, positionRatings: natural,
                              season: ss)
        }
    }

    private static func benchmark(_ players: [Player],
                                  metric: ProductionMetric = .averageRating)
        -> ProductionBenchmark
    {
        ProductionBenchmark(role: .centreBack,
                            pool: BenchmarkPool(scope: .league("이탈리아 세리에 A"),
                                                players: players),
                            metric: metric)
    }

    @Test("출전이 기준에 못 미치는 선수는 표본에서 빠진다")
    func thinSamplesAreExcluded() {
        // 주전 넷은 2,700분, 한 명만 90분. 90분짜리의 평점은 믿을 게 못 된다.
        let players = Self.pool([(60, 2700, 70), (60, 2700, 70), (60, 2700, 70),
                                 (60, 2700, 70), (60, 90, 95)])
        let b = Self.benchmark(players)
        #expect(b.sampleSize == 4)
        #expect(b.percentile(for: players[4]) == nil)
    }

    @Test("기준선은 그 리그 주전의 출전 시간에서 나온다")
    func thresholdFollowsTheSeason() {
        // 같은 선수 구성을 시즌 초반(라운드가 적어 출전 분이 작다)으로 옮겨도
        // 남는 사람은 같아야 한다. 450분 같은 상수를 박으면 여기서 전부 탈락한다.
        let early = Self.pool([(60, 720, 70), (60, 720, 70), (60, 720, 70),
                               (60, 720, 70), (60, 90, 95)])
        let b = Self.benchmark(early)
        #expect(b.sampleSize == 4)
        #expect(b.minimumMinutes < 720)
        #expect(b.minimumMinutes > 90)
    }

    @Test("표본이 없으면 백분위를 내지 않는다")
    func noSampleNoPercentile() {
        let b = Self.benchmark([])
        #expect(b.sampleSize == 0)
        #expect(b.percentile(of: 7.0) == nil)
    }

    @Test("시즌 기록이 없는 선수는 판정하지 않는다")
    func playersWithoutASeasonAreNotJudged() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let players = Self.pool([(60, 2700, 70), (60, 2700, 70), (60, 2700, 70), (60, 2700, 70)])
        let benched = makePlayer(id: 99, squadNumber: 99, rawAttributeValue: 60,
                                 positionRatings: natural, season: nil)
        #expect(Self.benchmark(players).percentile(for: benched) == nil)
    }

    @Test("90분당 지표는 경기 수가 아니라 출전 분으로 줄을 세운다")
    func per90RanksByRate() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        func p(_ id: UInt32, minutes: Int, keyPasses: Int) -> Player {
            var d = [Int](repeating: 0, count: 60)
            d[27] = keyPasses                       // 키패스는 상세 블록 27번 칸이다
            let games = max(1, minutes / 90)
            let ss = SeasonStats(
                summary: [minutes, games, games, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 70 * games],
                detail: d)
            return makePlayer(id: id, squadNumber: Int(id), rawAttributeValue: 60,
                              positionRatings: natural, season: ss)
        }
        // 스무 경기에 키패스 40회(90분당 2.0) vs 마흔 경기에 60회(90분당 1.5).
        // 총량으로 세면 뒤가 앞서지만, 실제로 더 만들어 내는 쪽은 앞이다.
        let players = [p(1, minutes: 1800, keyPasses: 40),
                       p(2, minutes: 3600, keyPasses: 60),
                       p(3, minutes: 3600, keyPasses: 30)]
        let b = Self.benchmark(players, metric: .per90("키패스", \.keyPasses))
        #expect(b.value(for: players[0])! > b.value(for: players[1])!)
        #expect(abs(b.percentile(for: players[0])! - 200.0 / 3.0) < 1e-9)  // 셋 중 둘을 이긴다
    }

    @Test("능력치보다 잘해내면 격차가 양수다")
    func overperformerHasPositiveGap() {
        // 능력치는 리그 최하위인데 평점은 최상위인 선수.
        var players = Self.pool([(80, 2700, 68), (80, 2700, 69), (80, 2700, 70), (80, 2700, 71)])
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let ss = SeasonStats(summary: [2700, 30, 30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 30 * 85],
                             detail: nil)
        players.append(makePlayer(id: 50, squadNumber: 50, rawAttributeValue: 20,
                                  positionRatings: natural, season: ss))

        let v = ProductionVerdict(player: players[4], role: .centreBack,
                                  pool: BenchmarkPool(scope: .league("이탈리아 세리에 A"),
                                                      players: players),
                                  metric: .averageRating)
        let verdict = try! #require(v)
        #expect(verdict.abilityPercentile == 0)       // 능력치는 꼴찌
        #expect(verdict.productionPercentile == 80)   // 평점은 1등
        #expect(verdict.gap > 0)
    }
}
