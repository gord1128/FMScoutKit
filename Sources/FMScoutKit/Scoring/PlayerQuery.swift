import Foundation

/// 선수 검색 조건.
///
/// 화면의 필터 칩과 자연어에서 뽑은 조건이 **같은 객체에 쓰인다.** 디자인이 요구한 대로다 —
/// 두 입력이 서로 다른 상태를 들고 있으면 칩을 눌렀을 때 문장이 뜻하던 조건이 조용히 사라진다.
public struct PlayerQuery: Sendable, Equatable {
    public var text: String = ""
    public var positions: Set<Position> = []
    public var maxAge: Int?
    public var minAge: Int?
    /// 이적 가치 상한 (GBP) — 화면이 '이적 가치'로 보여주는 값, 즉 ``Player/guideValue``다.
    ///
    /// 덤프에는 값이 둘(`gv`·`xv`) 들어오는데 쓸 수 있는 것은 `gv` 하나다. `xv`는 이 세이브
    /// 68,132명 **전원이 미설정**이라, 어느 화면에도 낼 수 없다. 게임 프로필에는 늘 값이
    /// 떠 있으니 거기 적힌 '이적 가치'는 `gv` 쪽이다 — 예전 주석은 이 둘을 거꾸로 알았다.
    public var maxValue: Int?
    public var leagues: Set<String> = []
    /// 성장 여지가 남은 선수만.
    public var onlyWithGrowth = false
    /// 등록 가능한 선수만 — 뽑아 놓고 등록을 못 하면 추천이 아니다.
    public var onlyRegistrable = false
    /// 계약이 이 개월 수 이하로 남은 선수만.
    ///
    /// 돈이 없는 구단에 상단 영입이 열리는 거의 유일한 길이다. **만료일을 모르는 선수는
    /// 빠진다** — 이적 가치와 같다. 모르는 것을 "얼마 안 남았다"로 셈하면 안 된다.
    public var maxContractMonths: Int?
    /// 이름이 알려지지 않은 선수만.
    ///
    /// 적합도로 줄을 세우면 맨 위는 언제나 아는 이름이다. 스카우팅은 그 반대를 원한다.
    /// 경계는 세계 명성 상위 10%(``Snapshot/knownReputationCutoff``)이고, **명성은 절대적이라
    /// 우리 구단 수준에 따라 움직이지 않는다** — 하위 리그 세이브에서는 후보가 애초에 전부 그
    /// 선 아래라 이 조건이 아무도 걸러 내지 않는데, 그건 고장이 아니라 사실 그대로다.
    public var onlyLesserKnown = false
    /// 우리 구단 선수는 뺀다.
    public var excludeOwnClub = true
    /// 리저브·유스 선수까지 찾는다.
    ///
    /// 기본이 끔인 이유는 이 풀이 3만 명이고 대부분 열여섯·열일곱 살이라, 켜 두면 어떤 조건을
    /// 걸어도 목록이 미성년자로 덮이기 때문이다. 그래도 **켤 수 있어야 한다** — 그러지 않으면
    /// 자기 구단 유망주의 이름조차 앱에서 찾을 수 없다. 유스는 등번호가 없으므로
    /// (우리 33명 중 28명) 등록 조건도 이 선수들에게는 적용하지 않는다.
    public var includeYouth = false

    /// 이번 시즌 이만큼 못 뛴 선수는 뺀다.
    ///
    /// **성적으로 줄을 세울 때는 선택이 아니라 필수다.** 12분 뛰고 패스 서른 번 한 선수의
    /// 90분당은 225회이고, 이 조건이 없으면 그 선수가 모든 열에서 1등을 한다.
    /// 능력치로 찾을 때는 뜻이 없으므로 기본은 `nil`이고, 스탯 테이블이 450분(다섯 경기)을
    /// 걸고 연다.
    public var minMinutes: Int?

    /// 포지션 조건을 **주 포지션**으로만 볼 것인가.
    ///
    /// 검색과 스탯 표는 같은 조건 객체를 쓰지만 이 자리에서 뜻이 갈린다. 검색은
    /// "이 자리를 메울 수 있는가"를 묻는다 — 왼쪽 풀백이 중앙 수비도 된다는 것은
    /// 쓸모 있는 정보다. 스탯 표는 실제로 해낸 것을 견주는 자리라, 왼쪽 풀백만 뛴 선수의
    /// 숫자를 중앙 수비 표에 놓으면 **그 숫자는 중앙 수비의 숫자가 아니다.**
    public var mainPositionOnly = false

    public init() {}

    public var isEmpty: Bool {
        text.isEmpty && positions.isEmpty && maxAge == nil && minAge == nil
            && maxValue == nil && leagues.isEmpty && !onlyWithGrowth && !onlyRegistrable
            && !onlyLesserKnown && maxContractMonths == nil && !includeYouth
            && minMinutes == nil
    }

    /// 스탯 화면을 열 때 걸어 둘 리그를 정한다. 바꿨으면 `true`.
    ///
    /// 리그를 안 걸면 393개 리그의 1등이 위에 몰려 발굴이 아니라 리그 목록이 된다.
    /// 그래서 내 리그 하나를 기본으로 건다.
    ///
    /// **다시 걸지 말지는 `lastDefaulted` 가 정한다.** 예전에는 앱 실행당 한 번만 걸어서,
    /// 앱을 켜 둔 채 다른 세이브를 열면 프리미어가 걸린 채로 남았다 — K리그 세이브에서
    /// 표가 통째로 비고, 그 칩은 목록 밖이라 맨 뒤에 덧붙어서 왜 비었는지 알아채기도
    /// 어려웠다. 내가 뛰는 리그가 바뀌었을 때만 다시 건다.
    ///
    /// 승격·강등도 바뀐 것으로 본다. 같은 세이브라도 내가 뛰는 리그가 달라진 것이고,
    /// 그 리그를 걸어 주는 편이 맞다.
    public mutating func applyDefaultLeague(_ myLeague: String, lastDefaulted: String?) -> Bool {
        guard lastDefaulted != myLeague else { return false }
        leagues = [myLeague]
        return true
    }

    /// 점수를 매기기 **전에** 거르는 조건.
    ///
    /// 검색과 스탯 테이블이 같은 것을 쓴다 — 두 화면이 조건을 따로 들고 있으면 같은
    /// 필터를 걸어 놓고 다른 사람이 나오게 된다. 점수를 봐야 아는 조건
    /// (``onlyWithGrowth`` · ``onlyRegistrable`` · ``onlyLesserKnown``)은 여기 없다.
    ///
    /// 배열을 만들지 않고 한 명씩 묻는 형태인 것은 일부러다. 4만 명을 걸러 중간 배열로
    /// 쌓으면 검색 한 번마다 그 값을 치른다.
    public func admits(_ p: Player, age: Int?, myClub: String?) -> Bool {
        if excludeOwnClub, let myClub, p.club == myClub { return false }
        // 1군 등록이 기본 경계다. 유스를 켰을 때만 아래 팀이 들어오고, 그 선수들에게는
        // 등번호를 묻지 않는다 — 유스가 등번호를 가진 경우가 오히려 드물다.
        if !(p.isSeniorRegistered || (includeYouth && p.isAcademy)) { return false }
        if !text.isEmpty && !p.matchesName(text) { return false }
        if !positions.isEmpty {
            let ok: Bool
            if mainPositionOnly {
                let his = Set(p.mainPositions)
                ok = positions.contains { his.contains($0) }
            } else {
                ok = positions.contains { p.familiarity($0).isPlayable }
            }
            if !ok { return false }
        }
        if !leagues.isEmpty && !(p.league.map(leagues.contains) ?? false) { return false }
        // 이적 가치를 **모르는** 선수는 값싼 선수가 아니다. "이 값 이하"는 값을 아는
        // 선수에게만 할 수 있는 말이다.
        if let v = maxValue, !(p.guideValue > 0 && p.guideValue <= v) { return false }
        if let lo = minAge, (age ?? 0) < lo { return false }
        if let hi = maxAge, (age ?? 99) > hi { return false }
        // 성적으로 줄을 세울 때 이것이 없으면 12분 뛴 선수가 모든 열에서 1등을 한다.
        if let m = minMinutes, (p.season?.minutes ?? 0) < m { return false }
        return true
    }

    /// 사용자에게 보여 줄 조건 토큰. 디자인의 "해석된 조건" 행에 그대로 쓴다.
    public var tokens: [String] {
        var out = [String]()
        if !text.isEmpty { out.append("이름 \(text)") }
        if !positions.isEmpty {
            out.append(positions.map(\.koreanName).sorted().joined(separator: "·"))
        }
        if let a = minAge { out.append("\(a)세 이상") }
        if let a = maxAge { out.append("\(a)세 이하") }
        if let v = maxValue { out.append("이적 가치 ≤ \(v / 1_000_000)M") }
        if !leagues.isEmpty { out.append(leagues.sorted().joined(separator: ", ")) }
        if onlyWithGrowth { out.append("성장 여지 있음") }
        if onlyRegistrable { out.append("등록 가능") }
        if onlyLesserKnown { out.append("덜 알려진") }
        if includeYouth { out.append("유스 포함") }
        if let m = maxContractMonths { out.append("계약 \(m)개월 이하") }
        if let m = minMinutes { out.append("\(m)분 이상 출전") }
        return out
    }
}

/// 검색 한 건의 결과. 점수는 **어느 역할 기준인지**와 함께 다녀야 의미가 있다.
public struct PlayerHit: Sendable {
    public let player: Player
    public let age: Int?
    public let role: Role
    public let score: Double
    public let percentile: Double
    public let projected: Double?
    public let registration: SquadRegistration.Verdict?

    public var growth: Double? { projected.map { $0 - score } }
    public var canRegister: Bool { registration?.fits ?? true }
}

public extension Snapshot {
    /// 조건에 맞는 선수를, 물어본 자리 기준 적합도 순으로.
    ///
    /// - Parameter curve: 성장 곡선. 스냅샷 전체를 훑어 만드는 것이라 앱은 이미 갖고 있다 —
    ///   넘겨주면 검색 한 번마다 다시 만들지 않는다.
    func search(_ query: PlayerQuery, limit: Int = 60,
                curve: DevelopmentCurve? = nil) -> [PlayerHit] {
        // 점수를 잴 역할: 포지션을 골랐으면 그 자리, 아니면 각자의 최적 역할.
        let askedPosition = query.positions.sorted { $0.rawValue < $1.rawValue }.first
        let role = askedPosition.map { Role.primary(for: $0) }
        let reputation = squad.first?.clubReputation ?? 0

        let registration: SquadRegistration? = {
            guard let today = date, let rules = RegistrationRules[me.league] else { return nil }
            return SquadRegistration(squad: squad, rules: rules, on: today)
        }()
        let curve = curve ?? curves.growth
        // 조건이 켜졌을 때만 센다 — 4만 명을 정렬하는 값이라 매 검색마다 낼 일이 아니다.
        let lesserKnownCutoff = query.onlyLesserKnown ? knownReputationCutoff : .max
        // 견줄 상대는 역할과 무관하니 한 번만 추린다. 스냅샷이 들고 있어서 검색을 다시
        // 해도 다시 추리지 않는다.
        let scope = BenchmarkScope.peers(of: me, reputation: reputation)
        func bench(_ r: Role) -> Benchmark { benchmark(r, in: scope) }

        var out = [PlayerHit]()
        for p in players {
            let age = self.age(of: p)
            guard query.admits(p, age: age, myClub: me.club) else { continue }

            let r: Role
            let score: Double
            if let role {
                r = role; score = p.rating(for: role).score
            } else if let best = p.bestRole() {
                r = best.role; score = best.score
            } else { continue }

            var projected: Double?
            if let age, age <= 23 {
                let then = p.projectedRating(for: r, using: curve, age: age).score
                if then > score { projected = then }
            }
            if query.onlyWithGrowth && projected == nil { continue }
            if query.onlyLesserKnown && p.worldReputation > lesserKnownCutoff { continue }
            if let months = query.maxContractMonths {
                guard let today = date, let expiry = p.contractExpiry,
                      monthsBetween(today, expiry) <= months else { continue }
            }

            let verdict = date.flatMap { today in registration?.verdict(signing: p, on: today) }
            if query.onlyRegistrable, let verdict, !verdict.fits { continue }

            out.append(PlayerHit(player: p, age: age, role: r, score: score,
                                 percentile: bench(r).percentile(of: score),
                                 projected: projected, registration: verdict))
        }
        return out.sorted { $0.score > $1.score }.prefix(limit).map { $0 }
    }
}
