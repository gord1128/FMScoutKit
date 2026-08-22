import Foundation

/// 나이가 들면서 속성이 어떻게 변하는가.
///
/// 성장은 [[DevelopmentCurve]]가 본다 — 잠재 기량까지 남은 여지를 나이에 따라 얼마나 쓰는가.
/// 여기서 보는 것은 그 반대쪽, **정점을 지난 뒤의 변화**다. 둘은 겹치지 않게 나눠 쓴다.
///
/// 이 곡선이 필요한 이유는 순위를 나이로 깎기 위해서가 아니라, **역할마다 다르게 깎이기**
/// 때문이다. 역할은 이제 자기가 지명한 속성만으로 채점되므로, 속성 단위로 나이를 먹이면
/// 가속·속도를 핵심으로 삼는 윙어는 크게 떨어지고 위치선정·침착성을 삼는 센터백은 거의
/// 떨어지지 않는다. 실제 축구 분석에서 관측되는 것과 같다 — 윙어는 26세 언저리에 정점을
/// 찍고 가장 빨리 떨어지며, 센터백은 27.5세에 정점을 찍고 가장 천천히 떨어진다.
///
/// **한계: 이것은 단면 자료다.** 한 선수를 따라간 것이 아니라, 지금 그 나이에 그 능력대에
/// *남아 있는* 선수들의 모양이다. 34세에 CA 150인 선수들의 정신 능력이 높은 것은 나이가
/// 들며 올라서일 수도 있지만, 정신이 받쳐 주지 못한 선수가 그 능력대에서 이미 빠져나갔기
/// 때문일 수도 있다. 그래서 이 값은 **추정**이고, 화면에서도 그렇게 말해야 한다.
/// 앱이 스냅샷을 시점별로 쌓고 있으므로, 시즌이 지나면 같은 선수의 실제 변화가 모인다 —
/// 그때 이 자리를 진짜 곡선으로 갈아 끼우면 된다.
public struct AgeCurve: Sendable {

    /// 표본을 모으는 나이 지점. 사이는 선형 보간한다.
    static let anchors: [Double] = [21, 25, 29, 33, 36]
    private static let window = 2                 // 각 지점 ±2세
    private static let minimumSample = 40
    /// 능력대를 좁혀 두지 않으면 "나이 든 선수는 원래 더 잘한다"가 섞여 들어온다.
    private static let abilityBand = 110...185

    /// attribute index → 각 지점에서의 평균 raw 값. 표본이 모자란 지점은 `nil`.
    private let table: [Int: [Double?]]

    public init(players: [Player], today: FMDate?) {
        var acc = [Int: [(sum: Double, n: Int)]]()
        for i in 0..<55 { acc[i] = Array(repeating: (0, 0), count: Self.anchors.count) }

        for p in players {
            guard Self.abilityBand.contains(p.currentAbility),
                  let today, let age = p.age(on: today) else { continue }
            guard let k = Self.anchors.firstIndex(where: { abs(Double(age) - $0) <= Double(Self.window) })
            else { continue }
            for i in 0..<55 where p.rawAttributes[i] > 0 {
                acc[i]![k].sum += Double(p.rawAttributes[i])
                acc[i]![k].n += 1
            }
        }

        var out = [Int: [Double?]]()
        for (i, cells) in acc {
            out[i] = cells.map { $0.n >= Self.minimumSample ? $0.sum / Double($0.n) : nil }
        }
        table = out
    }

    /// 이 나이에서 저 나이로 갈 때 이 속성이 얼마나 변하는지, raw 단위. 자료가 없으면 0.
    public func delta(_ a: Attribute, from: Int, to: Int) -> Double {
        guard let level = mean(a, at: Double(from)), let then = mean(a, at: Double(to))
        else { return 0 }
        return then - level
    }

    /// 지점 사이는 보간하고, 양 끝 바깥은 끝 값을 쓴다 — 곡선을 넘겨 추정하지 않는다.
    private func mean(_ a: Attribute, at age: Double) -> Double? {
        guard let row = table[a.rawValue] else { return nil }
        let known = zip(Self.anchors, row).compactMap { anchor, v in v.map { (anchor, $0) } }
        guard let first = known.first, let last = known.last else { return nil }
        if age <= first.0 { return first.1 }
        // 마지막 지점 너머는 마지막 구간의 기울기를 잇는다. 값을 고정해 버리면 서른일곱
        // 이후로는 하락이 아예 0이 되어, 정작 가장 크게 깎여야 할 나이가 멀쩡해진다.
        if age >= last.0 {
            guard known.count >= 2 else { return last.1 }
            let prev = known[known.count - 2]
            let slope = (last.1 - prev.1) / (last.0 - prev.0)
            return last.1 + slope * (age - last.0)
        }
        for (lo, hi) in zip(known, known.dropFirst()) where age >= lo.0 && age <= hi.0 {
            let t = (age - lo.0) / (hi.0 - lo.0)
            return lo.1 + (hi.1 - lo.1) * t
        }
        return nil
    }
}

public extension Player {

    /// 나이만 먹었을 때의 속성. 성장은 여기서 다루지 않는다.
    ///
    /// **경계는 이 함수가 스스로 지킨다.** 스물여덟이 되기 전 구간은 세지 않으므로, 성장
    /// 모델과 나란히 불러도 같은 변화를 두 번 세지 않는다. 정점 구간(24~27)에서 이 곡선이
    /// 아무 말도 하지 않는 것은 그대로다 — 그 나이의 변화는 하락이 아니라 남은 성장이고,
    /// 그건 ``Player/projectedAttributes(using:age:after:)``가 답한다.
    func agedAttributes(from age: Int, by years: Int, using curve: AgeCurve) -> [Int] {
        guard years > 0, age + years > 27 else { return rawAttributes }
        // 스물여덟이 되기 전 구간은 세지 않는다.
        let start = max(age, 28)
        var out = rawAttributes
        for a in Attribute.allCases {
            let d = curve.delta(a, from: start, to: age + years)
            guard d != 0 else { continue }
            out[a.rawValue] = min(100, max(1, Int((Double(out[a.rawValue]) + d).rounded())))
        }
        return out
    }

    /// 몇 해 뒤 이 역할에서의 점수. 창 안에서 자라는 만큼 올리고, 스물여덟부터 깎는다.
    ///
    /// 예전에는 스물셋 이하면 `years`를 **버리고** 성장 완료 시점을 돌려줬다. 그래서 열여섯
    /// 살에게 "3년 뒤"를 물으면 열 해 뒤 값이 나왔고, `쓸 수 있는 기간`도 `장기 자산` 판정도
    /// 창과 무관해졌다 — 0년 뒤와 6년 뒤가 같은 값이었으니 "몇 해나 나은가"라는 질문 자체가
    /// 성립하지 않았다. 그리고 스물넷부터는 반대로 성장이 통째로 사라져서, 성장 여지가
    /// 남았다고 표시된 선수가 몇 해 뒤에는 그만큼 자라지 않는 것으로 나왔다.
    ///
    /// 이제 두 모델을 창에 대해 순서대로 먹인다. **겹쳐 세지 않는다** — 성장은 남은 여지를
    /// 나이에 따라 나눠 쓰는 것이고, 하락은 ``agedAttributes(from:by:using:)``이 스스로
    /// 스물여덟 아래를 세지 않는다. 둘이 만나는 구간은 스물여덟 이후뿐이고, 그때 남은
    /// 성장 몫은 20%에서 0으로 떨어지는 꼬리라 하락이 이긴다.
    func projectedRating(for role: Role, in years: Int, age: Int?,
                         growth: DevelopmentCurve, aging: AgeCurve) -> RoleRating {
        guard let age else { return rating(for: role) }
        let grown = projectedAttributes(using: growth, age: age, after: years)
        let attrs = withAttributes(grown).agedAttributes(from: age, by: years, using: aging)
        return withAttributes(attrs).rating(for: role)
    }
}

/// 몇 해나 더 뛰는가.
///
/// 속성을 아무리 정교하게 투영해도 은퇴는 잡히지 않는다. 서른여덟에게 "앞으로 여섯 해는
/// 우리 주전보다 낫다"고 말하는 것은 속성 문제가 아니라 **그 선수가 그때 뛰고 있지 않다**는
/// 문제다.
///
/// 그래서 나이별로 **몇 명이나 아직 뛰고 있는지**를 센다. 등번호를 달고 1군에 있는 선수만
/// 세므로, 이 비율이 떨어지는 것이 곧 은퇴다. 우리 덤프에서는 스물여덟을 100으로 놓을 때
/// 서른셋 52% · 서른여섯 20% · 서른여덟 10% · 마흔 2%로 떨어진다.
public struct CareerCurve: Sendable {
    /// 나이 → 아직 뛰고 있는 선수 수. 전체와 포지션군별로 따로 센다.
    private let count: [Int: Int]
    private let byGroup: [PositionGroup: [Int: Int]]

    public init(players: [Player], today: FMDate?) {
        var all = [Int: Int]()
        var groups = [PositionGroup: [Int: Int]]()
        var abilities = [Int: [Int: Int]]()
        for p in players {
            guard p.squadNumber != nil, p.currentAbility >= 100,
                  let today, let age = p.age(on: today) else { continue }
            all[age, default: 0] += 1
            for g in p.positionGroups { groups[g, default: [:]][age, default: 0] += 1 }
            abilities[Self.band(p.currentAbility), default: [:]][age, default: 0] += 1
        }
        count = all
        byGroup = groups
        byAbility = abilities
        series = Self.series(all)
        seriesByGroup = groups.mapValues(Self.series)
        seriesByAbility = abilities.mapValues(Self.series)
    }

    /// 능력치 구간. 잘하는 선수는 훨씬 오래 남는다 — 스냅샷 두 벌(1.85년 간격)에서
    /// 서른한 살의 생존율이 CA 100~120 은 8%, 120~140 은 20%, 140~160 은 58% 였다.
    /// 일곱 배 차이라, 구간을 나누지 않으면 우리 스쿼드의 좋은 베테랑을 전부
    /// 끝난 선수로 보게 된다.
    static func band(_ ability: Int) -> Int { min(3, max(0, (ability - 100) / 20)) }
    private let byAbility: [Int: [Int: Int]]
    private let seriesByAbility: [Int: [Int: Double]]

    /// 나이별 기대 잔여 연수. **나이가 들수록 줄어들도록 눌러 둔 값**이다.
    ///
    /// 생짜로 계산하면 값이 오르내린다 — 서른둘의 분모(서른둘 인원)가 서른하나보다 훨씬
    /// 작아서 비율이 되레 커지는 구간이 생긴다. 나이를 한 살 더 먹었는데 남은 커리어가
    /// 늘어나는 것은 어떤 자료로도 참일 수 없으므로, 지나온 값 아래로만 내려가게 한다.
    private let series: [Int: Double]
    private let seriesByGroup: [PositionGroup: [Int: Double]]

    private static func series(_ count: [Int: Int]) -> [Int: Double] {
        var out = [Int: Double]()
        var cap = Double.infinity
        for age in 28...45 {
            // **표본이 없는 나이를 "모른다"로 처리하면 안 된다.** 아무도 그 나이까지
            // 남지 않았다는 뜻이므로, 자료가 있는 가장 가까운 아래 나이를 분모로 삼는다.
            // 예전에는 여기서 최대치(열두 해)를 돌려줬고, 그래서 마흔 살에게 열두 해가
            // 남았다고 말했다 — 바로 위 주석이 하지 말라고 적어 둔 그 일이다.
            var base = age
            while (count[base] ?? 0) == 0, base > 28 { base -= 1 }
            let denom = Double(count[base] ?? 0)
            var years = 0.0
            if denom > 0, age < 45 {
                for a in (age + 1)...45 { years += Double(count[a] ?? 0) / denom }
            }
            cap = Swift.min(cap, years)
            out[age] = cap
        }
        return out
    }

    /// 이 나이에서 앞으로 몇 해나 더 뛸 것으로 보이는가.
    ///
    /// 지금 이 나이인 선수 수를 1로 놓고, 그보다 많은 나이에 남아 있는 비율을 모두 더한다 —
    /// 생존 곡선 아래 면적, 즉 기대 잔여 연수다. 서른 이전에는 은퇴가 사실상 이유가 되지
    /// 않으므로 넉넉한 값을 돌려주고, 나머지는 곡선이 말하게 둔다.
    /// 포지션군을 주면 그 군의 곡선을 쓴다.
    ///
    /// **골키퍼는 확연히 오래 뛴다** — 이 덤프에서 서른둘의 기대 잔여가 골키퍼 3.9년,
    /// 필드 플레이어 2.5년이고, 서른여덟에도 골키퍼는 35%가 남아 있는 데 반해 필드는
    /// 7.6%다. 섞어서 재면 서른둘 골키퍼가 3년 뒤 은퇴한 것으로 나온다.
    /// 표본이 얇은 군은 전체 곡선으로 물러난다.
    /// - Parameter ability: 이 선수의 현재 능력. **주면 훨씬 정확하다** —
    ///   서른 넘어 남는 사람은 잘하는 선수뿐이라, 능력치를 무시한 값은 좋은 베테랑을
    ///   실제보다 훨씬 짧게 잡는다. 이 값이 재계약·후계자 판단의 문턱으로 쓰이므로
    ///   그 왜곡이 곧 조언의 왜곡이 된다.
    public func expectedRemainingYears(at age: Int, group: PositionGroup? = nil,
                                       ability: Int? = nil) -> Double {
        guard age >= 28 else { return 12 }
        let capped = min(age, 45)
        // 능력치 구간이 먼저다. 표본이 얇으면 포지션군, 그다음 전체로 물러난다.
        if let ability {
            let b = Self.band(ability)
            if (byAbility[b]?[age] ?? 0) >= 30, let y = seriesByAbility[b]?[capped] { return y }
        }
        if let group, let table = byGroup[group], (table[age] ?? 0) >= 30,
           let y = seriesByGroup[group]?[capped] {
            return y
        }
        return series[capped] ?? 0
    }
}
