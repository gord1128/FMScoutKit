import Foundation

/// 같은 선수를 두 시점에서 견줘 **실제로** 얼마나 자랐는지 잰다.
///
/// 성장 모델이 지금 쓰는 값은 전부 단면 자료다 — 한 선수를 따라간 것이 아니라 지금 그 나이에
/// 있는 사람들의 모양이다. 그 방식은 **살아남은 쪽만 본다.** 이 세이브에서 나이별 `CA/PA`
/// 중위값은 서른까지 오르는데, 같은 사람을 한 시즌 따라가면 스물넷부터 내려간다. 서른까지
/// DB에 남아 있는 선수가 잘 자란 쪽이기 때문이다.
///
/// 그래서 이 타입은 앱이 쌓아 둔 스냅샷 두 벌을 uid로 맞춰 **같은 사람의 변화**만 센다.
/// 실측(2026-08-18, 뉴캐슬 세이브, 308일): 92,041명이 맞물렸고 42,917명이 올랐다.
///
/// 아직 모델에 연결하지 않았다. 시즌 하나로는 서로 겹치지 않는 표본이 한 벌뿐이라, 그 해의
/// 사정인지 일반 법칙인지 가릴 수 없다. 시즌이 더 쌓여 값이 안정되면 그때 갈아 끼운다.
public struct GrowthCohort: Sendable {

    /// 한 나이대의 결과. 값은 전부 **연 환산**이다 — 구간 길이가 제각각이라 그러지 않으면
    /// 서로 견줄 수 없다.
    public struct Row: Sendable {
        public let age: Int
        /// 이 나이에서 두 시점에 모두 있던 선수 수.
        public let players: Int
        /// 능력치 변화 평균. 대부분의 선수는 한 해에 아무 변화가 없어서 중위값은 0에 눕는다 —
        /// 그래서 평균과 함께 본다.
        public let meanChange: Double
        public let medianChange: Double
        /// 남은 여지 대비 실현율. 여지가 거의 없는 선수는 비율이 발산하므로 뺀다.
        public let realisedShare: Double?
        public let withHeadroom: Int
    }

    public let from: FMDate
    public let to: FMDate
    public let days: Int
    /// 두 시점에 모두 있던 선수. 사라진 선수(은퇴·DB 이탈)는 셀 수 없다 — 그쪽이 대체로
    /// 하락한 선수이므로, 이 표의 하락은 **적게 잡힌 값**이다.
    public let matched: Int
    public let rows: [Row]

    /// 여지가 이보다 작으면 비율에서 뺀다. 1~2점 차이를 분모로 쓰면 한 점 변화가 100%가 된다.
    private static let minimumHeadroom = 3
    private static let minimumSample = 30

    public init?(from older: Snapshot, to newer: Snapshot) {
        guard let a = older.date, let b = newer.date,
              let start = a.date, let end = b.date,
              let span = Calendar(identifier: .gregorian)
                  .dateComponents([.day], from: start, to: end).day,
              span > 0
        else { return nil }

        self.from = a
        self.to = b
        self.days = span

        let before = Dictionary(older.players.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        var changes = [Int: [(delta: Double, share: Double?)]]()
        var matched = 0
        let years = Double(span) / 365
        for now in newer.players {
            guard let then = before[now.id] else { continue }
            matched += 1
            // **나이는 시작 시점 기준이고, 생일까지 본다.** 연도 차이로만 세면 1월 스냅샷에서
            // 나이대가 통째로 한 칸 밀린다 — 실제로 겪었다.
            guard let age = older.age(of: then) else { continue }
            let delta = Double(now.currentAbility - then.currentAbility) / years
            let headroom = then.potentialAbility - then.currentAbility
            let share = headroom > Self.minimumHeadroom
                ? Double(now.currentAbility - then.currentAbility) / Double(headroom) / years
                : nil
            changes[age, default: []].append((delta, share))
        }
        self.matched = matched

        self.rows = changes.keys.sorted().compactMap { age in
            guard let all = changes[age], all.count >= Self.minimumSample else { return nil }
            let deltas = all.map(\.delta).sorted()
            let shares = all.compactMap(\.share)
            return Row(
                age: age,
                players: all.count,
                meanChange: deltas.reduce(0, +) / Double(deltas.count),
                medianChange: deltas[deltas.count / 2],
                realisedShare: shares.count >= Self.minimumSample
                    ? shares.reduce(0, +) / Double(shares.count) : nil,
                withHeadroom: shares.count)
        }
    }

    /// 성장이 멈추는 나이 — 평균 변화가 처음으로 0 아래로 내려가는 지점.
    public var declineBegins: Int? {
        rows.first { $0.meanChange < 0 }?.age
    }
}

public extension SnapshotStore {
    /// 겹치지 않는 측정 구간들을 고른다, 이른 것부터.
    ///
    /// **겹치면 독립 표본이 아니다.** 끝점을 공유하는 구간 셋은 서로 잘 맞아도 그건 측정이
    /// 안정적이라는 뜻이지, 그 해가 보통 해였다는 뜻이 아니다. 그래서 한 구간이 끝난 자리에서
    /// 다음 구간을 시작한다.
    ///
    /// - Parameter minimumDays: 이보다 짧은 구간은 건너뛴다. 한 달짜리 창을 연 환산하면
    ///   잡음이 열 배로 늘어난다 — 실측에서 37일 구간은 나이대 순서가 무너졌다.
    func cohortIntervals(minimumDays: Int = 150) -> [(from: Ref, to: Ref)] {
        let refs = all()
        var out = [(from: Ref, to: Ref)]()
        var anchor: Ref?
        for ref in refs {
            guard let start = anchor else { anchor = ref; continue }
            guard let a = start.date.date, let b = ref.date.date,
                  let span = Calendar(identifier: .gregorian)
                      .dateComponents([.day], from: a, to: b).day
            else { continue }
            if span >= minimumDays {
                out.append((start, ref))
                anchor = ref
            }
        }
        return out
    }
}
