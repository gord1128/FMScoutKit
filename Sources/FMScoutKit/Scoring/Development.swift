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
    /// - Parameter today: 나이를 알아야 성장 일정을 잴 수 있다. 없으면 일정 없이 만들어지고,
    ///   연 단위를 묻는 자리는 나이 구간표로 되돌아간다.
    public init(players: [Player], today: FMDate? = nil) {
        // ── 성장 일정: 나이별 CA/PA 실현율 ──────────────────────────────────
        var byAge = [[[Double]]](repeating:
            [[Double]](repeating: [], count: Self.lastAge - Self.firstAge + 1), count: 3)
        if let today {
            for p in players {
                guard p.potentialAbility > 0, p.currentAbility > 0,
                      let age = p.age(on: today),
                      age >= Self.firstAge, age <= Self.lastAge else { continue }
                let share = min(1, Double(p.currentAbility) / Double(p.potentialAbility))
                let band = p.potentialAbility >= Self.potentialBand ? 1 : 0
                byAge[band][age - Self.firstAge].append(share)
                byAge[2][age - Self.firstAge].append(share)
            }
        }
        var realised = [[Double?]](), plateau = [Double](), plateauAge = [Int]()
        for band in 0..<3 {
            var row = byAge[band].map { samples -> Double? in
                guard samples.count >= Self.minimumAgeSample else { return nil }
                let sorted = samples.sorted()
                return sorted[sorted.count / 2]
            }
            // 표본 잡음으로 값이 내려앉는 해가 있다(이 세이브에서 스물둘). 창을 늘렸을 때
            // 예상 성장이 **줄어드는** 일이 없어야 하므로, 정점까지는 앞의 최대를 이어 간다.
            var best = -Double.infinity
            for i in row.indices {
                guard let v = row[i] else { continue }
                best = max(best, v)
                row[i] = best
            }
            let top = row.compactMap { $0 }.max() ?? 0
            realised.append(row)
            plateau.append(top)
            // 정점에 처음 닿는 나이. 그 뒤로는 성장이 아니라 하락이므로 일정에서 잘라 낸다.
            plateauAge.append((row.firstIndex { $0 == top }.map { $0 + Self.firstAge })
                ?? Self.lastAge)
        }
        self.realised = realised
        self.plateau = plateau
        self.plateauAge = plateauAge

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

    // ── 성장이 **언제** 오는가 ────────────────────────────────────────────────

    /// 나이별로 잠재의 몇 %가 이미 실현돼 있는가. 밴드 둘(잠재 140 미만/이상)과 전체.
    ///
    /// 실측이다. 나이별 `CA/PA` 중위값을 세이브에서 그대로 잰다 — 노화·커리어 곡선이 이미
    /// 같은 방식이고, 표를 박아 두지 않으므로 에디터로 고친 DB에서도 그 DB의 모양이 나온다.
    ///
    /// 밴드를 나누는 이유: 잠재가 높은 선수는 **늦게** 완성된다. 이 세이브에서 열여덟 살
    /// 완료율이 전체는 63%인데 잠재 140 이상은 43%다. 스카우팅이 묻는 선수는 후자다.
    ///
    /// **한계는 노화 곡선과 같다 — 단면 자료다.** 한 선수를 따라간 것이 아니라 지금 그 나이에
    /// 있는 선수들의 모양이므로, 세대가 다른 사람들을 한 줄로 세운 값이다. 포지션별로 나누지도
    /// 않았다(골키퍼는 더 늦게 완성된다). 스냅샷이 시즌 단위로 쌓이면 같은 선수의 실제 경로가
    /// 모이고, 그때 이 자리를 진짜 코호트로 갈아 끼우면 된다.
    private let realised: [[Double?]]        // [band][age - Self.firstAge]
    private let plateau: [Double]            // 밴드별 정점 실현율
    private let plateauAge: [Int]

    /// 열다섯은 DB의 경계라 표본이 열여섯의 200분의 1인데 중위값은 오히려 높다(이 세이브에서
    /// 53.3% 대 45.6%). 그 한 해를 기준점으로 삼으면 열여섯 살의 남은 성장이 실제보다 작아진다.
    private static let firstAge = 16, lastAge = 36
    private static let potentialBand = 140   // 이 위가 '유망주급'
    private static let minimumAgeSample = 40

    /// `from`에서 `to`까지, **남은 성장 대비** 완료 비율 0...1.
    ///
    /// 창을 충분히 길게 잡으면 1이 되므로, 도달점은 연 단위를 넣어도 움직이지 않는다.
    /// 실측이 없으면(날짜 없는 스냅샷·표본 부족) 나이 구간표의 차이로 되돌아간다 — 모양이
    /// 뒤쪽으로 몰려 정확하지 않지만, 창을 무시하고 도달점을 돌려주는 것보다는 낫다.
    func completionShare(potential: Int, from: Int, to: Int) -> Double {
        guard to > from else { return 0 }
        let band = potential >= Self.potentialBand ? 1 : 0
        for b in [band, 2] {
            guard let start = value(b, from), plateau[b] > start else { continue }
            let end = to >= plateauAge[b] ? plateau[b] : (value(b, to) ?? plateau[b])
            return min(1, max(0, (end - start) / (plateau[b] - start)))
        }
        let magnitude = realisationFactor(age: from)
        guard magnitude > 0 else { return 1 }
        return min(1, max(0, (magnitude - realisationFactor(age: to)) / magnitude))
    }

    private func value(_ band: Int, _ age: Int) -> Double? {
        let i = min(max(age, Self.firstAge), Self.lastAge) - Self.firstAge
        guard band < realised.count, i < realised[band].count else { return nil }
        return realised[band][i]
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
/// **이 값은 크기만 정한다 — 언제 오는지는 정하지 않는다.**
/// 시점은 세이브에서 잰 ``DevelopmentCurve/completionShare(potential:from:to:)``가 답한다.
///
/// 두 나이의 차이를 경로로 쓰면 안 된다. 그렇게 하면 열일곱 살이 스무 살까지 성장의 5%,
/// 스물넷까지 35%만 끝내는 것으로 나오는데 — 이 표의 첫 문장("앞쪽에 몰려 있다")과 정반대고,
/// 실측과도 어긋난다. 세이브 10만 명의 CA/PA 실현율 중위값은 16세 45.6% → 20세 79.8% →
/// 30세 91.5%(정점)로, **스무 살까지 이미 75%가 끝난다.**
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
        // 크기는 나이 구간표가, 시점은 세이브에서 잰 일정이 정한다. 창을 길게 잡으면 일정이
        // 1이 되므로 도달점은 그대로다.
        let realisable = realisationFactor(age: now) * (years.map { y in
            curve.completionShare(potential: potentialAbility,
                                  from: now, to: now &+ max(0, min(y, 200)))
        } ?? 1)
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
            potentialAbility: potentialAbility, heightCM: heightCM,
            matchSharpness: matchSharpness, fatigue: fatigue, condition: condition,
            currentReputation: currentReputation, worldReputation: worldReputation,
            homeReputation: homeReputation, guideValue: guideValue, transferValue: transferValue,
            birthDate: birthDate, isFemale: isFemale, club: club, clubCode: clubCode,
            league: league, clubReputation: clubReputation, clubUid: clubUid,
            parentClub: parentClub,
            teamID: teamID,
            teamKind: teamKind, squadListConfirmed: squadListConfirmed,
            weeklyWage: weeklyWage, contractExpiry: contractExpiry, squadNumber: squadNumber,
            transferStatus: transferStatus,
            rawAttributes: attrs, positionRatings: positionRatings,
            personalityValues: personalityValues,
            traits: traits, internationalCaps: internationalCaps,
            internationalGoals: internationalGoals, under21Caps: under21Caps,
            under21Goals: under21Goals, loyaltyBonus: loyaltyBonus, agentFee: agentFee,
            contractKind: contractKind, season: season,
            seasonByCompetition: seasonByCompetition, career: career)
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
