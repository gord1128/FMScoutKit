import Foundation

/// 선수 여러 명을 한 지표로 줄 세운다.
///
/// 이 표가 답하는 질문은 **발굴**이다 — "이 지표를 잘하는 선수가 누구인가". 능력치 검색은
/// 할 수 있는 것으로 찾고, 이쪽은 실제로 해낸 것으로 찾는다.
///
/// 발굴에는 함정이 둘 있고 둘 다 여기서 막는다.
///
/// **하나, 표본이 얇은 선수.** 12분 뛰고 패스 서른 번 한 선수의 90분당은 225회다. 최소
/// 출전 시간을 안 걸면 그 선수가 모든 열에서 1등을 하고 표가 통째로 쓸모없어진다. 남의
/// 도구도 같은 함정을 밟았는지 "최소 출전 시간 필터가 적용되지 않았습니다 — 출전 시간이
/// 적은 선수가 백분위를 왜곡할 수 있습니다"라는 경고 문구를 갖고 있다.
///
/// **둘, 리그가 기록하지 않는 지표.** 압박·인터셉트·스프린트·이동 거리·키 패스는
/// **세이브에 불러온 리그에서만** 기록된다. 경계는 리그 세기가 아니다 — 실측에서
/// 잉글랜드 6부(세기 76)는 84% 기록하고 스웨덴 5부는 0%다. 그 0을 값으로 쓰면 그 리그
/// 전원이 "압박을 안 하는 선수"로 최하위에 앉는데 그건 사실이 아니다.
public enum StatTable {

    public struct Row: Sendable, Identifiable {
        public var id: Player.ID { player.id }
        public let player: Player
        /// 고른 기준에서의 원값.
        public let value: Double
        /// **자기 리그 안에서의** 백분위(0...100). 견줄 표본이 없으면 `nil`.
        ///
        /// 리그를 가로질러 원값을 견줄 수 없어서 이 칸이 있다 — 90분당 패스 시도가
        /// 약한 리그 20.2회, 강한 리그 44.6회로 **2.2배** 차이 난다. 같은 60회가
        /// 어디서는 평범하고 어디서는 최상위다.
        public let percentile: Double?
    }

    /// 몇 명이 있어야 백분위를 매기는가. 혼자뿐인데 100%라고 적으면 "리그 최고"라는
    /// 없는 사실이 생긴다.
    static let minimumPool = 5

    /// 그 리그가 이 지표를 기록한다고 보려면 표본의 몇 할이 0이 아니어야 하는가.
    ///
    /// 실측에서 기록하는 리그는 84~93%, 안 하는 리그는 9%라 사이가 넓다. 절반에 그으면
    /// 어느 쪽으로도 아슬아슬하지 않다.
    static let recordingShare = 0.5

    /// - Parameters:
    ///   - minMinutes: 이만큼 못 뛴 선수는 아예 빠진다. 화면 기본값은 450분(다섯 경기)이다.
    public static func rows(players: [Player], column: StatColumn,
                            basis: StatBasis, minMinutes: Int) -> [Row]
    {
        // 1. 자격을 갖춘 선수만 남긴다. 시즌 기록이 없거나 이 지표에 값이 없으면 줄이 없다.
        var qualified: [(player: Player, value: Double)] = []
        for p in players {
            guard let s = p.season, s.minutes >= minMinutes,
                  let v = column.value(s, basis: basis) else { continue }
            qualified.append((p, v))
        }

        // 2. 리그마다 이 지표를 기록하는지 본다. 기록하지 않는 리그는 통째로 뺀다.
        //    **셀 수 있는 지표에만 건다** — 골은 대부분의 선수가 0이라 같은 규칙을 걸면
        //    리그가 통째로 사라진다.
        var byLeague: [String: [(player: Player, value: Double)]] = [:]
        for row in qualified {
            byLeague[row.player.league ?? "", default: []].append(row)
        }
        if column.isUniversal {
            byLeague = byLeague.filter { _, rows in
                let nonZero = rows.count { $0.value > 0 }
                return Double(nonZero) / Double(rows.count) >= recordingShare
            }
        }

        // 3. 리그 안에서 백분위를 매긴다.
        var out: [Row] = []
        for (_, rows) in byLeague {
            let sorted = rows.map(\.value).sorted()
            let enough = sorted.count >= minimumPool
            for r in rows {
                let pct = enough ? percentile(of: r.value, in: sorted) : nil
                out.append(Row(player: r.player, value: r.value, percentile: pct))
            }
        }

        // 백분위가 있으면 그것으로, 없으면 원값으로 줄을 세운다. 백분위가 먼저인 것은
        // 그것이 리그 보정을 거친 값이기 때문이다.
        return out.sorted {
            ($0.percentile ?? -1, $0.value) > ($1.percentile ?? -1, $1.value)
        }
    }

    /// 오름차순 표본에서의 백분위. 같은 값이 여럿이면 그 무리의 가운데를 준다 —
    /// 0%와 100%가 같은 값에 동시에 붙는 것을 막는다.
    static func percentile(of v: Double, in sorted: [Double]) -> Double {
        let below = sorted.count { $0 < v }
        let equal = sorted.count { $0 == v }
        return (Double(below) + Double(equal) / 2) / Double(sorted.count) * 100
    }
}

extension Snapshot {
    /// 조건에 맞는 선수를 이 지표로 줄 세운다.
    ///
    /// 검색과 **같은 술어**(``PlayerQuery/admits(_:age:myClub:)``)를 쓴다. 두 화면이 조건을
    /// 따로 들고 있으면 같은 필터를 걸어 놓고 다른 사람이 나온다.
    public func statRows(_ query: PlayerQuery, column: StatColumn,
                         basis: StatBasis) -> [StatTable.Row]
    {
        var pool: [Player] = []
        pool.reserveCapacity(2048)
        for p in players where query.admits(p, age: age(of: p), myClub: me.club) {
            pool.append(p)
        }
        return StatTable.rows(players: pool, column: column, basis: basis,
                              minMinutes: query.minMinutes ?? 0)
    }
}
