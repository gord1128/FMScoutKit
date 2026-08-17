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

    public init() {}

    public var isEmpty: Bool {
        text.isEmpty && positions.isEmpty && maxAge == nil && minAge == nil
            && maxValue == nil && leagues.isEmpty && !onlyWithGrowth && !onlyRegistrable
            && !onlyLesserKnown && maxContractMonths == nil && !includeYouth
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
            if query.excludeOwnClub && p.club == me.club { continue }
            // 1군 등록이 기본 경계다. 유스를 켰을 때만 아래 팀이 들어오고, 그 선수들에게는
            // 등번호를 묻지 않는다 — 유스가 등번호를 가진 경우가 오히려 드물다.
            if !(p.isSeniorRegistered || (query.includeYouth && p.isAcademy)) { continue }
            if !query.text.isEmpty && !p.matchesName(query.text) { continue }
            if !query.positions.isEmpty
                && !query.positions.contains(where: { p.familiarity($0).isPlayable }) { continue }
            if !query.leagues.isEmpty && !(p.league.map(query.leagues.contains) ?? false) { continue }
            // 이적 가치를 **모르는** 선수는 값싼 선수가 아니다. 예전에는 `guideValue > v`로만 걸러서
            // 값이 0인 선수가 전부 통과했다 — 1군의 4분의 1이 그렇다(가치가 비어 있거나
            // 센티널이라 파싱에서 0으로 눕힌 선수들). "이 값 이하"는 값을 아는 선수에게만 할 수
            // 있는 말이다.
            if let v = query.maxValue, !(p.guideValue > 0 && p.guideValue <= v) { continue }
            let age = self.age(of: p)
            if let lo = query.minAge, (age ?? 0) < lo { continue }
            if let hi = query.maxAge, (age ?? 99) > hi { continue }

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
