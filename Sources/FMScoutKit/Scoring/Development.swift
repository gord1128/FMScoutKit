import Foundation

/// Broad position families. Attribute profiles differ sharply between them — a CA 150
/// centre-back looks nothing like a CA 150 winger — so growth has to be modelled per family
/// rather than across the whole database.
public enum PositionGroup: String, CaseIterable, Sendable {
    case gk, centreBack, fullBack, defensiveMid, centralMid, wide, attackingMid, striker

    public var koreanName: String {
        switch self {
        case .gk: "골키퍼";          case .centreBack: "중앙 수비"
        case .fullBack: "측면 수비";  case .defensiveMid: "수비형 미드"
        case .centralMid: "중앙 미드"; case .wide: "측면 공격"
        case .attackingMid: "공격형 미드"; case .striker: "공격수"
        }
    }

    /// `allCases` 안에서의 자리. 집단별 누적을 평평한 배열에 담을 때 쓴다.
    var index: Int {
        switch self {
        case .gk: 0;           case .centreBack: 1
        case .fullBack: 2;     case .defensiveMid: 3
        case .centralMid: 4;   case .wide: 5
        case .attackingMid: 6; case .striker: 7
        }
    }

    public init(_ p: Position) {
        switch p {
        case .gk: self = .gk
        case .sw, .dc: self = .centreBack
        case .dl, .dr, .wbl, .wbr: self = .fullBack
        case .dm: self = .defensiveMid
        case .mc: self = .centralMid
        case .ml, .mr, .aml, .amr: self = .wide
        case .amc: self = .attackingMid
        case .st: self = .striker
        }
    }
}

/// What players at each ability level actually look like, measured from the loaded database.
///
/// FM does not expose how potential turns into attributes: potential ability is a ceiling on
/// current ability, not a promise about passing. But the database answers the question
/// empirically — a centre-back at CA 170 has a typical profile, and the gap between that and
/// a prospect's profile today is the growth still available to him.
///
/// Rebuilt from every snapshot rather than shipped as a table, so an edited database (a `.fmf`
/// that rewrites ability) simply produces a curve that matches whatever is actually loaded.
public struct DevelopmentCurve: Sendable {
    /// Ability levels the curve is sampled at; values in between are interpolated.
    static let anchors = [80.0, 110.0, 140.0, 170.0]
    private static let windows: [(ClosedRange<Int>)] = [65...95, 95...125, 125...155, 155...200]
    private static let minimumSample = 20

    /// group → attribute → mean raw value at each anchor.
    private let table: [PositionGroup: [Int: [Double]]]

    /// 능력치 55개 × 앵커 4개를 집단마다 모은다.
    ///
    /// 합을 사전 세 겹(`acc[g]![i]![w]`)에 담았더니 이 고리 안에서만 사전 조회가 750만 번
    /// 일었고, 곡선 한 벌에 1초가 걸렸다. 곡선은 이적 계획·재계약·승계·검색이 모두 쓰는
    /// 값이라 그 1초가 화면마다 붙었다. 자리 수가 미리 정해져 있으니 평평한 배열에 담는다.
    public init(players: [Player]) {
        let groupCount = PositionGroup.allCases.count
        let anchorCount = Self.anchors.count
        let stride = 55 * anchorCount
        var sum = [Double](repeating: 0, count: groupCount * stride)
        var n = [Int](repeating: 0, count: groupCount * stride)

        // 한 선수가 소화하는 자리의 집단들. 집합을 만들지 않으려고 비트로 센다.
        var seen = [Bool](repeating: false, count: groupCount)
        for p in players {
            guard p.currentAbility >= 55, p.currentAbility <= 200 else { continue }
            guard let w = Self.windows.firstIndex(where: { $0.contains(p.currentAbility) })
            else { continue }
            // A versatile player informs every family he can actually play in.
            for i in seen.indices { seen[i] = false }
            for position in Position.allCases where p.familiarity(position).isPlayable {
                seen[PositionGroup(position).index] = true
            }
            for g in 0..<groupCount where seen[g] {
                let base = g * stride
                for i in 0..<55 where p.rawAttributes[i] > 0 {
                    let k = base + i * anchorCount + w
                    sum[k] += Double(p.rawAttributes[i])
                    n[k] += 1
                }
            }
        }

        var out = [PositionGroup: [Int: [Double]]]()
        for (g, group) in PositionGroup.allCases.enumerated() {
            var t = [Int: [Double]](minimumCapacity: 55)
            for i in 0..<55 {
                let base = g * stride + i * anchorCount
                var v = (0..<anchorCount).map {
                    n[base + $0] >= Self.minimumSample
                        ? sum[base + $0] / Double(n[base + $0]) : Double.nan
                }
                // Thin anchors — usually the very top — carry the previous level forward rather
                // than inventing a number.
                for k in v.indices where v[k].isNaN {
                    v[k] = k > 0 ? v[k - 1] : (v.first { !$0.isNaN } ?? 0)
                }
                t[i] = v
            }
            out[group] = t
        }
        self.table = out
    }

    /// Typical raw value of one attribute for this family at a given ability, interpolated.
    public func typical(_ attributeIndex: Int, group: PositionGroup, ability: Double) -> Double? {
        guard let v = table[group]?[attributeIndex], v.count == Self.anchors.count else { return nil }
        if ability <= Self.anchors[0] { return v[0] }
        if ability >= Self.anchors.last! { return v.last! }
        for k in 1..<Self.anchors.count where ability <= Self.anchors[k] {
            let lo = Self.anchors[k - 1], hi = Self.anchors[k]
            let t = (ability - lo) / (hi - lo)
            return v[k - 1] + (v[k] - v[k - 1]) * t
        }
        return v.last!
    }
}

/// How much of the remaining ceiling a player is still likely to reach.
///
/// FM development is front-loaded: the bulk of it happens before the mid-twenties and there is
/// essentially none left at thirty. A thirty-year-old with headroom on paper will not spend it,
/// so treating raw potential as reachable would recommend the wrong players.
///
/// **이 값은 "이 나이부터 앞으로 쓸 수 있는 몫"이다.** 두 나이의 값을 빼면 그 사이에 쓰는
/// 몫이 나오고(``Player/projectedAttributes(using:age:after:)``), 그게 연 단위 성장 경로다.
/// 서른하나에서 0이 되므로, 창을 충분히 길게 잡으면 언제나 성장 완료 시점과 정확히 같아진다 —
/// 연 단위를 넣어도 도달점은 한 톨도 움직이지 않는다는 뜻이다.
///
/// 대신 한 해짜리 창은 구간 안에서 평평하다. 열여덟에서 열아홉은 같은 구간이라 0이고,
/// 스물에서 스물하나로 넘어갈 때 10%가 한꺼번에 들어온다. 세 해 이상은 어느 나이에서
/// 출발하든 구간을 넘으므로, 이 앱이 실제로 묻는 창(3년·6년)에서는 평평한 자리가 없다.
public func realisationFactor(age: Int) -> Double {
    switch age {
    case ..<18: 1.00
    case 18...20: 0.95
    case 21...22: 0.85
    case 23...24: 0.65
    case 25...26: 0.40
    case 27...28: 0.20
    case 29...30: 0.07
    default: 0.0
    }
}

public extension Player {
    var positionGroups: Set<PositionGroup> {
        Set(playablePositions.map(PositionGroup.init))
    }

    /// The attribute profile this player is likely to end up with.
    ///
    /// Growth is applied as the *delta* the curve shows between his ability now and the ability
    /// he can reach — so his own shape is preserved. A quick, poor-finishing winger stays quick;
    /// he does not regress towards the average just because the average is his benchmark.
    /// Attributes never fall, and never pass FM's ceiling of 100.
    ///
    /// - Parameter years: 몇 해 뒤인가. 생략하면 **성장이 끝난 뒤**다.
    ///
    ///   넣으면 그 창에서 실제로 쓰는 몫만 센다. 예전에는 이 매개변수가 아예 없어서, 몇 해
    ///   뒤를 묻는 자리들이 전부 도달점을 받아 갔다 — 열여섯 살의 "3년 뒤"가 실제로는
    ///   열 해 뒤 값이었고, 그래서 `쓸 수 있는 기간`도 `장기 자산` 판정도 어린 선수에게는
    ///   창과 무관한 값이었다. 창을 길게 잡으면 생략했을 때와 정확히 같은 값이 나온다.
    func projectedAttributes(using curve: DevelopmentCurve, age: Int?,
                             after years: Int? = nil) -> [Int] {
        let group = bestPosition.map(PositionGroup.init) ?? .centralMid
        let now = age ?? 24
        // 이 창에서 쓰는 몫 = 지금부터 쓸 수 있는 몫 − 그때부터 쓸 수 있는 몫.
        let realisable = years.map { y in
            max(0, realisationFactor(age: now) - realisationFactor(age: now &+ max(0, min(y, 200))))
        } ?? realisationFactor(age: now)
        let target = Double(currentAbility)
            + Double(max(0, potentialAbility - currentAbility)) * realisable
        guard target > Double(currentAbility) else { return rawAttributes }

        var out = rawAttributes
        for i in 0..<55 {
            guard rawAttributes[i] > 0,
                  let now = curve.typical(i, group: group, ability: Double(currentAbility)),
                  let then = curve.typical(i, group: group, ability: target)
            else { continue }
            let growth = max(0, then - now)
            out[i] = min(100, Int((Double(rawAttributes[i]) + growth).rounded()))
        }
        return out
    }

    /// Role fit once this player has developed as far as he realistically will.
    ///
    /// The number the user sees is a role score like any other; the ceiling that produced it
    /// never leaves this module.
    ///
    /// - Parameter years: 몇 해 뒤인가. 생략하면 성장이 끝난 뒤다.
    func projectedRating(for role: Role, using curve: DevelopmentCurve, age: Int?,
                         after years: Int? = nil) -> RoleRating {
        withAttributes(projectedAttributes(using: curve, age: age, after: years)).rating(for: role)
    }

    /// 같은 선수, 속성만 다른 사본. 미래를 재는 모든 곳이 이걸 쓴다 —
    /// 성장이든 노화든 결국 "속성이 이만큼 달라진 같은 사람"의 점수이기 때문이다.
    func withAttributes(_ attrs: [Int]) -> Player {
        Player(
            id: id, firstName: firstName, lastName: lastName, commonName: commonName,
            nationality: nationality, currentAbility: currentAbility,
            potentialAbility: potentialAbility, heightCM: heightCM, condition: condition,
            currentReputation: currentReputation, worldReputation: worldReputation,
            homeReputation: homeReputation, guideValue: guideValue, transferValue: transferValue,
            birthDate: birthDate, isFemale: isFemale, club: club, clubCode: clubCode,
            league: league, clubReputation: clubReputation, parentClub: parentClub,
            teamID: teamID,
            teamKind: teamKind, squadListConfirmed: squadListConfirmed,
            weeklyWage: weeklyWage, contractExpiry: contractExpiry, squadNumber: squadNumber,
            transferStatus: transferStatus,
            rawAttributes: attrs, positionRatings: positionRatings,
            personalityValues: personalityValues)
    }
}

/// A player worth developing rather than a player worth picking.
public struct Prospect: Sendable {
    public let player: Player
    public let age: Int
    public let role: Role
    public let now: Double
    public let projected: Double
    /// How much the role score is expected to improve. This is the whole point of the type:
    /// it ranks by what is still to come, which a current-ability table can never surface.
    public var growth: Double { projected - now }

    /// Whether the player is on track to be worth a place in this league.
    public let projectedPercentile: Double
}

public extension Snapshot {
    /// Young players whose projected role fit clears a bar, ranked by how far they still have
    /// to travel. Anyone old enough that development is finished is excluded outright — their
    /// ceiling may look high but they will never spend it.
    func prospects(maxAge: Int = 23, minimumProjectedPercentile: Double = 70,
                   limit: Int = 20, inSquadOnly: Bool = false) -> [Prospect] {
        let curve = curves.growth
        let pool = inSquadOnly ? squad : players
        var out = [Prospect]()

        for p in pool {
            guard let age = age(of: p), age <= maxAge,
                  let pos = p.bestPosition else { continue }
            let role = Role.primary(for: pos)
            let nowRating = p.rating(for: role)
            let then = p.projectedRating(for: role, using: curve, age: age)
            guard then.score > nowRating.score else { continue }

            let bench = benchmark(role, in: .league(me.league))
            let pct = bench.percentile(of: then.score)
            guard pct >= minimumProjectedPercentile else { continue }
            out.append(Prospect(player: p, age: age, role: role, now: nowRating.score,
                                projected: then.score, projectedPercentile: pct))
        }
        return out.sorted { $0.projected > $1.projected }.prefix(limit).map { $0 }
    }
}
