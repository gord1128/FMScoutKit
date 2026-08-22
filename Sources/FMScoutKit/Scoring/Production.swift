import Foundation

/// 실제 경기에서 무엇을 해냈는가를 재는 잣대.
///
/// 능력치는 선수가 무엇을 **할 수 있는지**를 말한다. 이쪽은 무엇을 **했는지**를 말한다.
/// 둘이 갈리는 선수가 판단이 필요한 선수다 — 능력치는 평범한데 계속 잘 하는 선수와,
/// 능력치는 훌륭한데 경기에서는 안 보이는 선수.
public struct ProductionMetric: Sendable {
    public let name: String
    let value: @Sendable (SeasonStats) -> Double?

    /// FM 자신이 매기는 평균 평점.
    ///
    /// **대표 지표로 이걸 고른 이유**: 포지션을 가리지 않는 유일한 생산 지표다. xG는
    /// 공격수에게만, 태클은 수비수에게만 뜻이 있어 전 포지션을 한 잣대로 못 세운다.
    /// 평점은 게임이 그 경기의 활약을 요약한 값이라 센터백과 윙어를 같은 줄에 놓을 수 있다.
    public static let averageRating = ProductionMetric(name: "평균 평점") { $0.averageRating }

    /// 상세 블록의 어떤 수치든 90분당으로 환산해 잰다.
    ///
    /// **총량이 아니라 비율로 세는 이유**: 총량으로 줄을 세우면 그냥 많이 뛴 선수가
    /// 이긴다. 마흔 경기에 키패스 60회(90분당 1.5)보다 스무 경기에 40회(90분당 2.0)가
    /// 더 만들어 내는 선수다.
    public static func per90(_ name: String,
                             _ stat: @Sendable @escaping (SeasonStats) -> Int) -> ProductionMetric
    {
        ProductionMetric(name: "\(name)/90") { s in
            s.hasDetail ? s.per90(stat(s)) : nil
        }
    }
}

/// 한 역할·한 비교 범위에서 어떤 생산 지표가 어느 수준인가.
///
/// 능력치 쪽 ``Benchmark``와 **같은 풀**을 쓴다(리그 · 1군 · 등번호 보유 · 역할 숙련도).
/// 여기서 다른 기준을 쓰면 두 백분위를 나란히 놓는 것 자체가 뜻을 잃는다.
///
/// 다른 점은 하나, **출전 기준선**이다. 세 경기 뛴 선수의 평점을 서른 경기 뛴 선수 옆에
/// 놓으면 비교가 아니라 잡음이므로, 표본이 얇은 선수는 풀에서도 빠지고 판정도 받지 않는다.
public struct ProductionBenchmark: Sendable {
    public let role: Role
    public let league: String
    public let metric: ProductionMetric
    /// 이 리그에서 판정을 받으려면 최소 몇 분을 뛰어야 하는가.
    public let minimumMinutes: Int
    private let values: [Double]      // 오름차순

    public var sampleSize: Int { values.count }

    /// - Parameter workloadShare: 주전 출전 시간의 몇 할을 채워야 표본으로 치는가.
    public init(role: Role, pool: BenchmarkPool, metric: ProductionMetric = .averageRating,
                minimumFamiliarity: Familiarity = .competent, workloadShare: Double = 0.3)
    {
        self.role = role
        self.league = pool.label
        self.metric = metric
        self.minimumMinutes = Self.threshold(pool.firstTeams, share: workloadShare)

        let floor = self.minimumMinutes
        var v = [Double]()
        v.reserveCapacity(pool.firstTeams.count)
        for p in pool.firstTeams where p.familiarity(for: role) >= minimumFamiliarity {
            guard let s = p.season, s.minutes >= floor, let x = metric.value(s) else { continue }
            v.append(x)
        }
        self.values = v.sorted()
    }

    /// 기준선을 **그 리그가 지금 어디까지 왔는지**에서 뽑는다.
    ///
    /// 450분 같은 상수를 박으면 시즌 8라운드에는 아무도 남지 않고, 시즌 끝에는 벤치 선수도
    /// 통과한다. 대신 이 풀에서 **주전의 출전 시간**(상위 10% 자리의 값)을 보고 그 몫만
    /// 요구하면, 같은 기준이 시즌 초반에도 끝에도 같은 뜻을 갖는다.
    static func threshold(_ players: [Player], share: Double) -> Int {
        let minutes = players.compactMap(\.season).map(\.minutes).sorted()
        guard !minutes.isEmpty else { return 0 }
        let i = min(minutes.count - 1, Int(0.9 * Double(minutes.count)))
        return Int(Double(minutes[i]) * share)
    }

    /// 이 값이 이기는 풀의 비율, 0...100. 표본이 없으면 `nil` — 0으로 답하면
    /// "최하위"와 "잴 수 없음"이 같은 얼굴이 된다.
    public func percentile(of value: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        var lo = 0, hi = values.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if values[mid] < value { lo = mid + 1 } else { hi = mid }
        }
        return Double(lo) / Double(values.count) * 100
    }

    /// 이 선수의 지표값. 시즌 기록이 없거나 표본이 얇으면 `nil`.
    public func value(for player: Player) -> Double? {
        guard let s = player.season, s.minutes >= minimumMinutes else { return nil }
        return metric.value(s)
    }

    public func percentile(for player: Player) -> Double? {
        value(for: player).flatMap { percentile(of: $0) }
    }
}

/// 능력치와 생산량을 나란히 놓은 결과.
public struct ProductionVerdict: Sendable {
    public let role: Role
    public let metricName: String
    /// 역할 점수 백분위 — 무엇을 **할 수 있는가**.
    public let abilityPercentile: Double
    /// 생산 지표 백분위 — 무엇을 **했는가**.
    public let productionPercentile: Double
    public let minutes: Int
    public let sampleSize: Int

    /// 양수면 능력치가 말하는 것보다 더 해내고 있다는 뜻이다.
    public var gap: Double { productionPercentile - abilityPercentile }

    /// 판정할 수 없으면 `nil`이다 — 시즌 기록이 없거나, 출전이 기준에 못 미치거나,
    /// 견줄 표본이 없을 때. 그런 선수를 0으로 채워 넣으면 "못한다"로 읽힌다.
    public init?(player: Player, role: Role, pool: BenchmarkPool,
                 metric: ProductionMetric = .averageRating,
                 minimumFamiliarity: Familiarity = .competent)
    {
        let production = ProductionBenchmark(role: role, pool: pool, metric: metric,
                                             minimumFamiliarity: minimumFamiliarity)
        guard let season = player.season,
              let produced = production.percentile(for: player) else { return nil }

        let ability = Benchmark(role: role, pool: pool, minimumFamiliarity: minimumFamiliarity)
        guard ability.sampleSize > 0 else { return nil }

        self.role = role
        self.metricName = metric.name
        self.abilityPercentile = ability.percentile(of: player.score(for: role))
        self.productionPercentile = produced
        self.minutes = season.minutes
        self.sampleSize = production.sampleSize
    }
}
