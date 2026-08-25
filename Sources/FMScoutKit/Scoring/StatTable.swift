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

    /// 자격을 갖춘 선수와 리그별 묶음.
    ///
    /// **열마다 다시 만들지 않는다.** 예전에는 열 하나마다 10만 명을 처음부터 훑어서,
    /// 기본 여섯 열이 4.37초 · 스물세 열이 13.9초였다. 자격 심사와 리그 묶기는 열과
    /// 무관하므로 한 번만 한다.
    struct Pool {
        let players: [Player]
        let seasons: [SeasonStats]
        /// 리그 이름 → ``players`` 안의 자리들.
        let byLeague: [String: [Int]]

        init(_ all: [Player], minMinutes: Int) {
            var ps = [Player](), ss = [SeasonStats](), idx = [String: [Int]]()
            ps.reserveCapacity(all.count / 4)
            for p in all {
                guard let s = p.season, s.minutes >= minMinutes else { continue }
                idx[p.league ?? "", default: []].append(ps.count)
                ps.append(p); ss.append(s)
            }
            players = ps; seasons = ss; byLeague = idx
        }
    }

    /// 한 열의 값과 백분위. 리그가 이 지표를 기록하지 않으면 그 리그는 통째로 빠진다.
    static func cells(_ pool: Pool, column: StatColumn, basis: StatBasis) -> [Player.ID: Cell] {
        var out = [Player.ID: Cell](minimumCapacity: pool.players.count)
        for (_, idxs) in pool.byLeague {
            var vals = [(i: Int, v: Double)]()
            vals.reserveCapacity(idxs.count)
            for i in idxs {
                if let v = column.value(pool.seasons[i], basis: basis) { vals.append((i, v)) }
            }
            guard !vals.isEmpty else { continue }
            // **셀 수 있는 지표에만 건다** — 골은 대부분의 선수가 0이라 같은 규칙을 걸면
            // 리그가 통째로 사라진다.
            if column.isUniversal {
                let nonZero = vals.count { $0.v > 0 }
                guard Double(nonZero) / Double(vals.count) >= recordingShare else { continue }
            }
            let sorted = vals.map(\.v).sorted()
            let enough = sorted.count >= minimumPool
            for r in vals {
                out[pool.players[r.i].id] = Cell(
                    value: r.v, percentile: enough ? percentile(of: r.v, in: sorted) : nil)
            }
        }
        return out
    }

    /// - Parameters:
    ///   - minMinutes: 이만큼 못 뛴 선수는 아예 빠진다. 화면 기본값은 450분(다섯 경기)이다.
    ///   - leagueStrength: 리그 이름 → 세기. **백분위가 같을 때 가르는 데 쓴다.**
    ///     리그가 393개면 백분위 100%도 393명이라, 이것이 없으면 스웨덴 5부 1등과
    ///     프리미어 1등이 같은 줄에 섞여 발굴이 아니라 목록 나열이 된다.
    public static func rows(players: [Player], column: StatColumn,
                            basis: StatBasis, minMinutes: Int,
                            leagueStrength: [String: Double] = [:]) -> [Row]
    {
        let pool = Pool(players, minMinutes: minMinutes)
        let cells = cells(pool, column: column, basis: basis)
        var out = [Row]()
        out.reserveCapacity(cells.count)
        for p in pool.players {
            guard let c = cells[p.id] else { continue }
            out.append(Row(player: p, value: c.value, percentile: c.percentile))
        }
        // 백분위가 먼저인 것은 그것이 리그 보정을 거친 값이기 때문이다. 같으면 강한
        // 리그를 위로 올리고, 리그 세기를 모르면 원값으로 가른다.
        func strength(_ r: Row) -> Double { leagueStrength[r.player.league ?? ""] ?? 0 }
        return out.sorted {
            ($0.percentile ?? -1, strength($0), $0.value)
                > ($1.percentile ?? -1, strength($1), $1.value)
        }
    }

    // ── 여러 열 ──────────────────────────────────────────────────────────────

    /// 한 칸. 값이 없으면 칸 자체가 없다 — **0으로 바꾸지 않는다.**
    public struct Cell: Sendable {
        public let value: Double
        /// 그 선수 자신의 리그 안에서의 백분위. 표본이 얇으면 `nil`.
        public let percentile: Double?
    }

    /// 표 한 장. 줄과, **줄 세우는 열에 값이 없어 빠진 인원**이다.
    public struct Grid: Sendable {
        public let rows: [GridRow]
        /// 자격은 됐지만 정렬 열에 값이 없어 빠진 인원. 다른 열로 세우면 돌아온다.
        public let droppedBySort: Int

        public init(rows: [GridRow], droppedBySort: Int) {
            self.rows = rows
            self.droppedBySort = droppedBySort
        }
    }

    public struct GridRow: Sendable, Identifiable {
        public var id: Player.ID { player.id }
        public let player: Player
        let byColumn: [String: Cell]

        public func cell(_ c: StatColumn) -> Cell? { byColumn[c.id] }
    }

    /// 여러 열을 한 표에 놓는다.
    ///
    /// 열이 하나뿐이면 "압박을 잘하는 선수"까지만 물을 수 있다. 실제로 찾고 싶은 것은
    /// "압박도 잘하고 패스도 좋은 선수"이고, 그건 두 열을 나란히 놔야 보인다.
    ///
    /// **줄에 들어가는 기준은 `sortBy` 열 하나다.** 다른 열은 값이 없으면 그 칸만 비고
    /// 줄은 남는다 — 스웨덴 5부 선수는 압박이 없지만 패스는 있으므로, 압박이 없다고
    /// 패스 순위에서까지 지우면 없는 사실을 만드는 것이다. 반대로 줄 세우는 열에 값이
    /// 없으면 어디에 놓을지 정할 수가 없어서 줄을 못 만든다.
    ///
    /// 빠진 인원은 **세어서 함께 낸다.** 사라진 줄은 화면에서 조용히 없어지므로, 표가
    /// 짧아진 것을 조건 탓으로 읽게 된다 — 몇 명이 어느 열 때문에 빠졌는지는 표가 말한다.
    public static func grid(players: [Player], columns: [StatColumn], sortBy: StatColumn,
                            basis: StatBasis, minMinutes: Int,
                            leagueStrength: [String: Double] = [:]) -> Grid
    {
        // 자격 심사와 리그 묶기는 열과 무관하다 — **한 번만** 한다.
        let pool = Pool(players, minMinutes: minMinutes)
        var wanted = columns
        if !wanted.contains(sortBy) { wanted.append(sortBy) }
        var byPlayer = [Player.ID: [String: Cell]](minimumCapacity: pool.players.count)
        for column in wanted {
            for (id, cell) in cells(pool, column: column, basis: basis) {
                byPlayer[id, default: [:]][column.id] = cell
            }
        }

        var out = [GridRow]()
        out.reserveCapacity(byPlayer.count)
        var dropped = 0
        for p in pool.players {
            guard let cs = byPlayer[p.id], cs[sortBy.id] != nil else {
                // 자격은 되는데 줄 세우는 열만 없는 선수다. 조건에 걸려 아예 못 들어온
                // 선수와 다르므로 따로 센다 — 다른 열로 세우면 돌아온다.
                if byPlayer[p.id] != nil { dropped += 1 }
                continue
            }
            out.append(GridRow(player: p, byColumn: cs))
        }

        func key(_ r: GridRow) -> (Double, Double, Double) {
            let c = r.cell(sortBy)
            return (c?.percentile ?? -1, leagueStrength[r.player.league ?? ""] ?? 0, c?.value ?? 0)
        }
        return Grid(rows: out.sorted { key($0) > key($1) }, droppedBySort: dropped)
    }

    // ── 산점도 ──────────────────────────────────────────────────────────────

    public struct Point: Sendable, Identifiable {
        public var id: Player.ID { player.id }
        public let player: Player
        public let x: Double
        public let y: Double
    }

    /// 이 판을 **백분위로 그려야 하는가.**
    ///
    /// 리그가 하나면 원값이 그대로 읽히고 크기까지 보인다(xG 6.9 대 7골). 그런데 리그가
    /// 여럿이면 원값으로 한 판에 찍는 순간 점이 리그별로 덩이져 보이고, **그건 선수의
    /// 차이가 아니라 리그의 차이다** — 90분당 패스 시도가 약한 리그 20회, 강한 리그 45회다.
    ///
    /// 그래서 고르개를 하나 더 두는 대신 **표본이 스스로 정하게** 한다. 축 이름에
    /// "(백분위)"가 붙으므로 어느 쪽인지는 화면이 말한다.
    public static func scatterUsesPercentile(players: [Player], minMinutes: Int) -> Bool {
        var seen = Set<String>()
        for p in players where (p.season?.minutes ?? 0) >= minMinutes {
            seen.insert(p.league ?? "")
            if seen.count > 1 { return true }
        }
        return false
    }

    /// 두 지표를 한 판에 찍는다.
    ///
    /// 표는 한 지표로 줄을 세우고, 이쪽은 **두 지표가 어긋나는 선수**를 찾는다 —
    /// xG 는 높은데 골이 없는 선수, 압박은 많은데 태클이 없는 선수.
    ///
    /// **두 축 다 값이 있어야 점을 찍는다.** 한쪽이 없다고 0에 찍으면 "한 번도 안 했다"가
    /// 되고, 기록하지 않는 리그의 선수가 전부 축에 달라붙는다.
    public static func scatter(players: [Player], x: StatColumn, y: StatColumn,
                               basis: StatBasis, minMinutes: Int,
                               leagueStrength: [String: Double] = [:]) -> [Point]
    {
        let usePercentile = scatterUsesPercentile(players: players, minMinutes: minMinutes)
        func axis(_ c: StatColumn) -> [Player.ID: Double] {
            var out = [Player.ID: Double]()
            for r in rows(players: players, column: c, basis: basis,
                          minMinutes: minMinutes, leagueStrength: leagueStrength) {
                // 백분위로 그리기로 했는데 그 선수에게 백분위가 없으면(표본이 얇은 리그)
                // 찍을 자리가 없다. 원값으로 대신 찍으면 축이 두 뜻을 갖게 된다.
                if usePercentile {
                    if let p = r.percentile { out[r.player.id] = p }
                } else {
                    out[r.player.id] = r.value
                }
            }
            return out
        }
        let xs = axis(x), ys = axis(y)
        return players.compactMap { p in
            guard let a = xs[p.id], let b = ys[p.id] else { return nil }
            return Point(player: p, x: a, y: b)
        }
    }

    /// 오름차순 표본에서의 백분위 — **나보다 낮은 선수의 비율**.
    ///
    /// 처음에는 `(아래 + 동점/2) / n` 으로 셌는데, 그러면 **최댓값이 리그 크기에 따라
    /// 달라진다.** 실제 자료에서 MLS(528명) 1등은 99.9%, 프리미어(206명) 1등은 99.76%가
    /// 나와서, 리그가 크다는 이유만으로 위에 앉았다. 리그를 보정하려고 넣은 값이
    /// 리그 크기 편향을 만들고 있었다.
    ///
    /// `아래 / (n − 1)` 은 어느 리그에서나 꼴찌 0%, 1등 100%다. 동점자는 같은 값을 받는다.
    /// 표본이 ``minimumPool`` 미만이면 애초에 매기지 않으므로 0으로 나눌 일은 없다.
    static func percentile(of v: Double, in sorted: [Double]) -> Double {
        guard sorted.count > 1 else { return 100 }
        return Double(sorted.count { $0 < v }) / Double(sorted.count - 1) * 100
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
        var strength = [String: Double]()
        for p in leagues.all { strength[p.name] = p.standard }
        return StatTable.rows(players: pool, column: column, basis: basis,
                              minMinutes: query.minMinutes ?? 0, leagueStrength: strength)
    }
}

extension Snapshot {
    /// 조건에 맞는 선수를 여러 열로 낸다. 검색과 **같은 술어**를 쓴다.
    public func statGrid(_ query: PlayerQuery, columns: [StatColumn], sortBy: StatColumn,
                         basis: StatBasis) -> StatTable.Grid
    {
        var pool: [Player] = []
        pool.reserveCapacity(2048)
        for p in players where query.admits(p, age: age(of: p), myClub: me.club) {
            pool.append(p)
        }
        var strength = [String: Double]()
        for l in leagues.all { strength[l.name] = l.standard }
        return StatTable.grid(players: pool, columns: columns, sortBy: sortBy, basis: basis,
                              minMinutes: query.minMinutes ?? 0, leagueStrength: strength)
    }
}

extension Snapshot {
    /// 조건에 맞는 선수를 두 지표로 찍는다. 검색과 **같은 술어**를 쓴다.
    public func statScatter(_ query: PlayerQuery, x: StatColumn, y: StatColumn,
                            basis: StatBasis) -> (points: [StatTable.Point], percentile: Bool)
    {
        var pool: [Player] = []
        pool.reserveCapacity(2048)
        for p in players where query.admits(p, age: age(of: p), myClub: me.club) {
            pool.append(p)
        }
        var strength = [String: Double]()
        for l in leagues.all { strength[l.name] = l.standard }
        let floor = query.minMinutes ?? 0
        return (StatTable.scatter(players: pool, x: x, y: y, basis: basis,
                                  minMinutes: floor, leagueStrength: strength),
                StatTable.scatterUsesPercentile(players: pool, minMinutes: floor))
    }
}
