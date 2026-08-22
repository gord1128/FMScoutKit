import Foundation

/// 질문 문장에서 포지션을 골라낸다.
///
/// **모델에게 물을 일이 아니다.** 한국어 포지션 이름은 정해진 낱말 몇십 개라 사전 조회로
/// 끝난다. 엔진이 먼저 뽑아 두면 질문에 맞는 후보를 컨텍스트에 담아 **한 번의 호출로**
/// 답할 수 있다 — 모델에게 물어보고 다시 부르면 무료 한도가 그대로 절반이 된다.
///
/// 이게 없어서 "스트라이커 추천해줘"에 "후보가 없다"는 답이 나왔다. 약점으로 판정된 자리의
/// 후보만 컨텍스트에 넣고 있었으니 스트라이커는 애초에 실려 있지 않았고, 모델은 없는 것을
/// 없다고 정직하게 말한 것뿐이다. **6.8만 명을 두고 다섯 줄만 보여 준 쪽이 잘못이다.**
public enum PositionQuery {

    /// 문장에 나온 포지션들. 넓은 말(수비수·미드필더)은 그 줄 전체로 편다.
    public static func positions(in text: String) -> [Position] {
        let t = fold(text)
        var found = [Position]()
        for (term, positions) in synonyms where t.contains(fold(term)) {
            for p in positions where !found.contains(p) { found.append(p) }
        }
        // 정식 이름도 본다 — "왼쪽 윙백"처럼 그대로 부르는 경우.
        for p in Position.allCases where !found.contains(p) {
            if t.contains(fold(p.koreanName)) { found.append(p) }
        }
        return found
    }

    private static func fold(_ s: String) -> String {
        s.replacingOccurrences(of: " ", with: "").lowercased()
    }

    /// 사람들이 실제로 쓰는 말 → 포지션.
    ///
    /// 좌우를 말하지 않으면 양쪽을 다 본다. "풀백 필요해"에 왼쪽만 보여 주면 오른쪽에 더
    /// 나은 답이 있어도 영영 보이지 않는다.
    private static let synonyms: [(String, [Position])] = [
        ("골키퍼", [.gk]), ("키퍼", [.gk]), ("gk", [.gk]), ("골리", [.gk]),

        ("센터백", [.dc]), ("중앙수비", [.dc]), ("cb", [.dc]),
        ("수비수", [.dc, .dl, .dr]), ("수비진", [.dc, .dl, .dr]), ("뒷선", [.dc, .dl, .dr]),
        ("풀백", [.dl, .dr]), ("측면수비", [.dl, .dr]), ("사이드백", [.dl, .dr]),
        ("레프트백", [.dl]), ("라이트백", [.dr]),
        ("윙백", [.wbl, .wbr]), ("wb", [.wbl, .wbr]),

        ("수비형미드", [.dm]), ("수미", [.dm]), ("dm", [.dm]), ("홀딩", [.dm]),
        ("중앙미드", [.mc]), ("중미", [.mc]), ("mc", [.mc]),
        ("미드필더", [.dm, .mc, .amc]), ("허리", [.dm, .mc]),
        ("공격형미드", [.amc]), ("공미", [.amc]), ("플레이메이커", [.amc]), ("10번", [.amc]),

        ("윙어", [.aml, .amr, .ml, .mr]), ("측면", [.aml, .amr, .ml, .mr]),
        ("윙포워드", [.aml, .amr]), ("측면공격", [.aml, .amr]),

        ("스트라이커", [.st]), ("공격수", [.st]), ("최전방", [.st]), ("st", [.st]),
        ("원톱", [.st]), ("골잡이", [.st]), ("포워드", [.st, .aml, .amr]),
    ]
}

public extension Snapshot {
    /// 이 세이브에서 "이름이 알려진 선수"의 경계.
    ///
    /// 절대값을 박아 두면 세이브마다 어긋난다 — 명성은 프리게임 에디터로 고칠 수 있는 DB 값이고
    /// 시즌이 갈수록 움직인다. 그래서 이 세이브의 분포에서 뽑는다. **상위 10%를 이름값 있는
    /// 선수로 보고, 그 아래를 "모를 만한 선수"로 친다.**
    ///
    /// 실측(2026-08-11, 68,132명): 중위 1,550 · 90% 3,800 · 99% 6,000이고
    /// 음바페 9,750 · 홀란 9,300 · 케인 8,900 · 메시 8,750 · 모드리치 8,300이었다.
    /// 상위 1%는 축구를 보는 사람이면 아는 이름이라, 그 선만으로는 목록이 거의 안 바뀐다.
    var knownReputationCutoff: Int {
        let reps = players
            .filter { $0.squadNumber != nil && $0.teamKind?.isFirstTeam != false }
            .map(\.worldReputation)
            .sorted()
        guard !reps.isEmpty else { return 0 }
        return reps[min(reps.count - 1, Int(Double(reps.count) * 0.90))]
    }

    /// 이 포지션에서 지금 데려올 만한 선수들.
    ///
    /// ``TransferPlan``의 영입 후보는 **약점으로 판정된 자리**만 다룬다. 이건 그 판정과
    /// 무관하게 물어본 자리를 직접 뒤진다 — 사용자가 원한 건 약점 목록이 아니라
    /// **DB 안에서 자기가 모르는 선수를 찾아 주는 것**이었다.
    ///
    /// - Parameters:
    ///   - allowBiggerClubs: 우리보다 명성이 높은 클럽까지 볼지. 기본은 끔 — 더 강한 클럽은
    ///     업그레이드를 팔지 않고 목록만 화려해진다.
    ///   - minimumImprovement: 우리 최고보다 이만큼은 나아야 후보다. 0이면 더 나은 전부.
    ///   - maxWorldReputation: 세계 명성 상한. 넘겨 주면 **이름값이 그보다 큰 선수를 뺀다** —
    ///     "내가 모르는 선수를 찾아 달라"는 요구는 점수만으로는 절대 답이 안 나오기 때문이다.
    ///   - listedOnly: 보유 구단이 **이적·임대 명단에 올려 둔** 선수만. 소문이 아니라 구단이
    ///     스스로 건 딱지라, 여기 걸린 선수는 값이 내려가 있고 대화가 시작돼 있다.
    ///   - bar: 후보로 남기는 기준선. 생략하면 **우리 최고**다. 낮춰 주면 주전을 넘지 못하는
    ///     선수까지 남고, 그 선수는 `fitness`가 `.depth`로 나온다 — `improvement`는 낮춘
    ///     기준선이 아니라 **언제나 우리 최고와의 차이**다.
    ///   - includeYouth: 다른 구단의 리저브·유스까지 본다. 기본은 끔 — 이 풀은 3만 명이고
    ///     대부분 16~17세라, 켜 두면 모든 자리의 목록이 미성년자로 덮인다.
    func candidates(for position: Position,
                    limit: Int = 5,
                    allowBiggerClubs: Bool = false,
                    minimumImprovement: Double = 0,
                    maxWorldReputation: Int? = nil,
                    includeFuture: Bool = false,
                    listedOnly: Bool = false,
                    bar: Double? = nil,
                    includeYouth: Bool = false) -> [TransferPlan.Target] {
        let role = Role.primary(for: position)
        let reputation = squad.first?.clubReputation ?? 0
        let ourBest = squad
            .filter { $0.familiarity(position).isPlayable }
            .map { $0.rating(for: role).score }
            .max() ?? 0
        // 남길지 정하는 선과 무엇이라 부를지 정하는 선을 나눈다. 섞으면 기준선을 낮춘 목록에서
        // 로테이션 감이 "즉시 전력"으로 나온다.
        let keepAbove = bar ?? ourBest

        let ownIDs = Set(players.filter { $0.club == me.club }.map(\.id))
        let shared = curves
        let curve = shared.growth, aging = shared.aging, careers = shared.careers
        // 이 자리 주전이 몇 살인가 — 승계가 되는 영입인지 판단하는 데 쓴다.
        let starterAge = squad
            .filter { $0.familiarity(position).isPlayable }
            .max { $0.rating(for: role).score < $1.rating(for: role).score }
            .flatMap { self.age(of: $0) }
        let bench = benchmark(role, in: .peers(of: me, reputation: reputation))
        // 등록 판정은 스쿼드 한 번만 세우면 되므로 밖에서 만든다.
        let registration: SquadRegistration? = {
            guard let today = date, let rules = RegistrationRules[me.league] else { return nil }
            return SquadRegistration(squad: squad, rules: rules, on: today)
        }()

        return players
            .filter { p in
                !ownIDs.contains(p.id)
                    && (p.isSeniorRegistered || (includeYouth && p.isAcademy))
                    && p.familiarity(position).isPlayable
                    && (allowBiggerClubs || p.clubReputation <= reputation)
                    && (maxWorldReputation.map { p.worldReputation <= $0 } ?? true)
                    && (!listedOnly || p.transferStatus != .none)
            }
            .map { p -> (Player, Double) in (p, p.rating(for: role).score) }
            .filter { pair in
                if pair.1 >= keepAbove + minimumImprovement { return true }
                // 지금 못 미쳐도 자라서 넘어설 나이면 일단 남긴다. 진짜 판정은 3년 뒤
                // 점수를 실제로 내 보고 아래에서 한다 — 6.8만 명에게 성장 곡선을 돌릴 수는 없어서,
                // 여기서는 넉넉한 창으로 후보만 줄인다.
                guard includeFuture, let a = self.age(of: pair.0), a <= 23 else { return false }
                return pair.1 >= keepAbove - 8
            }
            .sorted { $0.1 > $1.1 }
            // 미래까지 보면 낮은 점수가 뒤에 깔리므로 더 넓게 떠서 판정 뒤에 자른다.
            .prefix(includeFuture ? limit * 6 : limit)
            .compactMap { pair -> TransferPlan.Target? in
                let (p, score) = pair
                let age = self.age(of: p)
                var projected: Double?
                if let age, age <= 23 {
                    let then = p.projectedRating(for: role, using: curve, age: age).score
                    if then > score { projected = then }
                }
                let months = date.flatMap { d in p.contractExpiry.map { monthsBetween(d, $0) } }
                let verdict = date.flatMap { today in registration?.verdict(signing: p, on: today) }

                // 이적 계획과 같은 사실을 싣는다 — 질문으로 들어온 자리라고 해서
                // 후보에 대해 말할 수 있는 것이 줄어들 이유가 없다.
                func scoreIn(_ years: Int) -> Double {
                    p.projectedRating(for: role, in: years, age: age,
                                      growth: curve, aging: aging).score
                }
                let left = careers.expectedRemainingYears(at: age ?? 24, group: PositionGroup(position),
                                                          ability: p.currentAbility)
                let nowGood = score >= ourBest
                // **언제부터** 우리 최고보다 나은가. 3년으로 못 박아 두면 열여섯 살이 원천적으로
                // 걸러진다 — 그 나이의 도달점은 스물넷 언저리라 3년 창에 들어오지 않는다.
                // 곡선이 연 단위를 구분하기 전에는 이 창이 아무 일도 하지 않았으므로(몇 해를
                // 물어도 도달점이 나왔다) 3년이 그대로 통과했다.
                var from: Int? = nowGood ? 0 : nil
                if from == nil {
                    for y in 1...6 where from == nil {
                        if scoreIn(y) >= ourBest && left >= Double(y) { from = y }
                    }
                }
                let laterGood = (from ?? 0) > 0
                // 예전에는 지금 못 미치면 무조건 `.later`를 달았다. 오늘도 아니고 3년 뒤에도
                // 아닌 선수까지 "장기 자산"이 되던 셈인데, 그때는 필터가 오늘 점수로 막고 있어
                // 드러나지 않았다. 미래를 열었으니 여기서 갈라야 한다.
                //
                // **판정은 언제나 우리 최고를 기준으로 한다.** 기준선(`bar`)은 누구를 목록에
                // 남길지만 정한다. 낮춘 기준선으로 찾은 선수를 "즉시 전력"이라 부르면,
                // 화면에 같은 말이 두 뜻으로 나오게 된다.
                let fitness: TransferPlan.Fitness
                switch (nowGood, laterGood) {
                case (true, true): fitness = .both
                case (true, false): fitness = .now
                case (false, true): fitness = .later
                // 기준선을 낮춰 찾은 자리에서만 남긴다. 낮추지 않았다면 이 선수는 애초에
                // 답이 아니므로 예전처럼 뺀다.
                case (false, false): if bar == nil { return nil } else { fitness = .depth }
                }
                var useful: Int? = nil
                for y in 0...6 where scoreIn(y) >= ourBest { useful = y }
                useful = useful.map { min($0, Int(left.rounded())) }
                if useful == 6 { useful = nil }

                return TransferPlan.Target(
                    player: p, age: age, positions: [position], role: role,
                    score: score, percentile: bench.percentile(of: score),
                    improvement: score - ourBest, projected: projected,
                    monthsLeftOnContract: months, registration: verdict,
                    fitness: fitness, usefulYears: useful, betterFromYear: from,
                    solvesSuccession: !((starterAge ?? 0) >= 30 && (age ?? 0) >= 29))
            }
            .prefix(limit)
            .map { $0 }
    }

    /// 물어본 자리의 후보를, **빈손으로 끝나지 않게** 찾는다.
    ///
    /// ``candidates(for:limit:allowBiggerClubs:minimumImprovement:maxWorldReputation:includeFuture:listedOnly:bar:includeYouth:)``
    /// 는 "우리 이하 명성 클럽에서, 우리 최고보다 나은 선수"를 찾는다. 그 조건은 **강한 자리에서
    /// 반드시 아무도 남기지 않는다** — 우리 주전이 리그 98퍼센타일이면 그보다 나은 선수는
    /// 정의상 우리보다 큰 클럽에 있다. 실측(뉴캐슬, 2026-09-15): 공격형 미드와 오른쪽 수비가
    /// 그래서 후보 0명이었고, 화면에는 "찾지 못함"만 남았다.
    ///
    /// **그건 검색 실패가 아니라 좋은 소식이다.** 그런데도 같은 문장으로 나오면 사용자는 앱이
    /// 고장 난 줄 안다. 그래서 조건을 한 칸씩 넓히고, **무엇을 넓혔는지 결과에 적어** 돌려준다.
    ///
    /// 1. 우리 이하 명성 클럽에서 우리 최고보다 나은 선수 — 지금까지와 같다
    /// 2. 없으면 우리보다 큰 클럽까지 (살 수 있는지는 값과 예산이 말한다)
    /// 3. 그래도 없으면 기준선을 **주전 다음**으로 낮춘다 — 강한 자리에 남은 진짜 질문은
    ///    "주전이 빠지면 누가 뛰나"이고, 그 답은 우리 최고를 넘지 않아도 된다
    func recommendations(for position: Position, limit: Int = 5,
                         includeYouth: Bool = false) -> PositionCandidates {
        let role = Role.primary(for: position)
        let ours = squadScores(at: position)
        let reach = { (widened: Bool, lowered: Bool, found: [TransferPlan.Target]) in
            PositionCandidates(position: position, role: role, targets: found,
                               ourBest: ours.first, ourDepth: ours.count > 1 ? ours[1] : nil,
                               widenedToBiggerClubs: widened, loweredToDepth: lowered)
        }

        let strict = candidates(for: position, limit: limit, includeYouth: includeYouth)
        if !strict.isEmpty { return reach(false, false, strict) }

        let wider = candidates(for: position, limit: limit,
                               allowBiggerClubs: true, includeYouth: includeYouth)
        if !wider.isEmpty { return reach(true, false, wider) }

        // 주전 다음이 곧 기준선이다. 주전밖에 없는 자리(대체자가 아예 없는 자리)에서는
        // 리그 중간을 쓴다 — 없는 값을 0으로 두면 6.8만 명이 전부 후보가 된다.
        let fallback = benchmark(role, in: .peers(of: me, reputation: squad.first?.clubReputation ?? 0))
            .median
        let bar = ours.count > 1 ? ours[1] : fallback
        let depth = candidates(for: position, limit: limit, allowBiggerClubs: true,
                               bar: bar, includeYouth: includeYouth)
        return reach(true, true, depth)
    }
}

/// 한 자리를 찾아본 결과. **무엇을 넓혀서 찾았는지**가 목록과 함께 다녀야 한다.
///
/// 목록만 돌려주면 "우리보다 큰 클럽의 즉시 전력"과 "우리 이하 클럽의 로테이션 감"이 화면에서
/// 같은 다섯 줄로 보인다. 조건이 다르면 읽는 법도 달라야 한다.
public struct PositionCandidates: Sendable {
    public let position: Position
    public let role: Role
    public let targets: [TransferPlan.Target]
    /// 이 자리 우리 최고 점수. `nil`이면 이 자리를 볼 수 있는 선수가 스쿼드에 **없다**.
    public let ourBest: Double?
    /// 주전 다음 점수. `nil`이면 대체자가 없다 — 강한 자리에서도 이게 곧 위험이다.
    public let ourDepth: Double?
    /// 우리보다 명성이 높은 클럽까지 봤는가.
    public let widenedToBiggerClubs: Bool
    /// 기준선을 주전 다음으로 낮췄는가. 낮췄다면 목록에 우리 최고를 넘지 않는 선수가 있다.
    public let loweredToDepth: Bool

    /// 강한 자리인가 — 넓히고 낮추기 전에는 아무도 못 찾았다는 뜻이다.
    public var isCovered: Bool { widenedToBiggerClubs }

    /// 이 목록을 어떤 조건으로 찾았는지, 사용자가 읽을 한 줄.
    public var note: String {
        switch (widenedToBiggerClubs, loweredToDepth) {
        case (false, _): "우리 이하 명성 클럽에서 지금 우리 최고보다 나은 선수"
        case (true, false): "우리 이하 명성 클럽에는 없어 더 큰 클럽까지 넓혔습니다"
        case (true, true): "우리 최고보다 나은 선수는 없습니다 — 주전 다음을 받칠 선수로 찾았습니다"
        }
    }
}
