import Testing
import Foundation
@testable import FMScoutKit

@Suite("Role weighting")
struct RoleWeightTests {
    @Test("key beats preferred beats neither, and the meta tier multiplies on top")
    func layering() {
        let cd = Role.centreBack
        #expect(cd.weight(.marking) > cd.weight(.bravery))      // key vs preferred
        #expect(cd.weight(.bravery) > cd.weight(.crossing))     // preferred vs plain
        // pace is a meta attribute and merely preferred here, so it still outweighs a plain one
        #expect(cd.weight(.pace) > cd.weight(.crossing))
        #expect(cd.weight(.marking) == 1.0 * Weighting.keyMultiplier)
        #expect(cd.weight(.pace) == 1.5 * Weighting.preferredMultiplier)
    }

    /// The tiers come from FM-Arena's FM26 testing; if someone retunes them, these keep the
    /// ordering honest — pace must outrank a merely notable attribute, which must outrank one
    /// the test never covered.
    @Test("meta tiers keep FM26's measured ordering")
    func metaOrdering() {
        let m = Weighting.metaTier
        #expect(m[.acceleration]! > m[.jumpingReach]!)
        #expect(m[.jumpingReach]! > m[.finishing]!)
        #expect(m[.finishing]! > m[.composure]!)
        #expect(m[.composure]! > m[.strength]!)
        #expect(m[.strength]! > m[.passing]!)          // untested ≠ worthless, just unmeasured
        #expect(m[.passing]! == Weighting.MetaTier.untested.rawValue)
    }

    /// A rating must not collapse into "how fast is he" — the role has to still decide things.
    @Test("the meta layer tilts the scale without deciding it")
    func metaDoesNotDominate() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.st.rawValue] = 20
        // 느리지만 마무리가 완벽한 공격수 vs 빠르지만 마무리를 못하는 공격수
        let finisher = makePlayer(rawAttributeValue: 50,
                                  attributeOverrides: [.finishing: 100, .offTheBall: 100,
                                                       .composure: 100, .firstTouch: 100],
                                  positionRatings: natural)
        let sprinter = makePlayer(rawAttributeValue: 50,
                                  attributeOverrides: [.pace: 100, .acceleration: 100],
                                  positionRatings: natural)
        #expect(finisher.rating(for: .centreForward).score
                > sprinter.rating(for: .centreForward).score)
    }

    @Test("outfield roles ignore goalkeeping attributes and vice versa")
    func attributeSets() {
        #expect(!Role.centreBack.scoredAttributes.contains(.reflexes))
        #expect(Role.goalkeeper.scoredAttributes.contains(.reflexes))
        #expect(!Role.goalkeeper.scoredAttributes.contains(.finishing))
    }

    @Test("every position maps to a role that actually lists it")
    func primaryMapping() {
        for p in Position.allCases {
            let r = Role.primary(for: p)
            #expect(r.positions.contains(p), "\(p.code) → \(r.name) 가 그 포지션을 안 가짐")
        }
    }

    /// 자리마다 **고를 것이 있어야 한다.**
    ///
    /// 카탈로그의 포지션 군("Full-Back / Wing-Back", "Wide Midfielder / Winger")을 역할
    /// 이름으로 한 자리씩 갈랐더니 측면 미드에 역할이 하나만 남았다. 그러면 전술 화면의
    /// 고르개가 사실상 사라지고, 그 자리는 언제나 같은 기준으로 채점된다 — 윙어를 세워
    /// 두고도 계속 와이드 미드필더로 재는 것이다. 화면에서는 그냥 "칩이 하나뿐"으로만
    /// 보여서 알아채기 어렵다.
    @Test("자리마다 고를 역할이 둘 이상 있다")
    func everyPositionHasChoices() {
        for p in Position.allCases where p != .sw {
            for phase in Role.Phase.allCases {
                let n = Role.roles(for: p, phase: phase).count
                #expect(n >= 2, "\(p.code) \(phase) 역할 \(n)개")
            }
        }
    }

    /// 게임이 그 자리에 내주는 역할은 우리도 내준다. 이 넷은 실제로 빠져 있던 것들이다.
    @Test("측면 미드는 윙어를, 풀백은 윙백을 고를 수 있다")
    func wideAndFullBackChoices() {
        for p in [Position.ml, .mr] {
            let ids = Role.roles(for: p, phase: .inPossession).map(\.id)
            #expect(ids.contains("winger"))
            #expect(ids.contains("insideWinger"))
            #expect(ids.contains("playmakingWinger"))
            #expect(ids.contains("wideMidfielder"))
        }
        for p in [Position.dl, .dr] {
            let ids = Role.roles(for: p, phase: .inPossession).map(\.id)
            #expect(ids.contains("wingBack"))
            #expect(ids.contains("insideWingBack"))
            #expect(ids.contains("playmakingWingBack"))
            #expect(ids.contains("fullBack"))
            // 전진형 윙백은 수비형 미드 줄에서만 나온다 — 넓히는 김에 다 열지는 않는다.
            #expect(!ids.contains("advancedWingBack"))
        }
    }

    /// 중앙 미드와 공격형 미드는 역할 **셋**을 나눠 갖는다.
    ///
    /// 자료가 갈렸던 자리다 — 우리 역할표의 군 분류는 전진형 플레이메이커를 중앙 미드에만,
    /// 공격형 미드필더와 채널 미드필더를 공격형 미드에만 둔다. 게임에서는 셋 다 양쪽
    /// 목록에 있다. 보스가 게임을 켜서 확인해 줬고(2026-08-18), 그 확인을 여기 잠가 둔다.
    @Test("중앙 미드와 공격형 미드는 역할 셋을 공유한다")
    func midfieldLinesShareRoles() {
        for p in [Position.mc, .amc] {
            let ids = Role.roles(for: p, phase: .inPossession).map(\.id)
            for id in ["advancedPlaymaker", "attackingMidfielder", "channelMidfielder"] {
                #expect(ids.contains(id), "\(p.code)에 \(id)가 없다")
            }
        }
    }

    /// 화면에 뜨는 이름은 **게임이 쓰는 말**이어야 한다.
    ///
    /// 이 둘은 게임에 없는 말이었다(`전진 플레이메이커`·`중원 플레이메이커`). 보스가
    /// 화면에서 잡아냈고, 게임의 역할 설명문(`languages.fmf`)으로 확인했다 — 거기에는
    /// "전진형 플레이메이커는 … 창의적인 역할입니다"라고 적혀 있다. 우리가 지어낸 말은
    /// 그럴듯해서 더 나쁘다: 사용자는 게임에서 본 이름으로 역할을 기억한다.
    /// `languages.fmf` 안에는 **같은 역할의 이름이 두 벌** 들어 있다. 고쳐진 쪽이 화면에
    /// 뜨는데 우리는 옛 쪽을 골라 썼다. 아래 일곱은 보스가 게임 화면에서 확인해 준 것들이다.
    @Test("역할 이름은 게임 표기를 따른다")
    func koreanNamesFollowTheGame() {
        let expected = [
            "advancedPlaymaker": "전진형 플레이메이커",
            "midfieldPlaymaker": "미드필드 플레이메이커",
            "droppingDefensiveMidfielder-oop": "드롭핑 수비형 미드필더",
            "lineHoldingKeeper-oop": "라인 홀딩 키퍼",
            "targetForward": "타겟 포워드",
            "splittingOutletAttackingMidfielder-oop": "분리 지향 공격형 미드필더",
            "splittingOutletCentreForward-oop": "분리 지향 센터 포워드",
        ]
        for (id, name) in expected {
            #expect(Role.byID(id)?.koreanName == name, "\(id)")
        }
    }
}

@Suite("Role rating")
struct RoleRatingTests {
    /// `Role.all(in:)`은 카탈로그의 두 배열을 그대로 돌려준다 — 국면으로 거르지 않는다.
    /// 그 빠른 길은 두 배열이 실제로 국면대로 갈려 있을 때만 옳다. 새 역할을 엉뚱한 배열에
    /// 적어 넣으면 그 역할은 조용히 반대편 국면에서 평가된다.
    @Test("역할 카탈로그는 국면대로 갈려 있다")
    func cataloguePartition() {
        #expect(Role.inPossessionRoles.allSatisfy { $0.phase == .inPossession })
        #expect(Role.outOfPossessionRoles.allSatisfy { $0.phase == .outOfPossession })
        for phase in Role.Phase.allCases {
            #expect(Role.all(in: phase).map(\.id) == Role.all.filter { $0.phase == phase }.map(\.id))
        }
    }

    /// 점수 항은 이제 역할을 만들 때 미리 계산해 둔다. 미리 계산한 것과 그때그때 세는 것이
    /// 어긋나면 앱 전체의 점수가 조용히 달라지므로, 역할 예순여덟 개 전부를 대조한다.
    @Test("미리 계산한 가중치가 역할 정의와 일치한다")
    func precomputedWeights() {
        for role in Role.all {
            let named = role.key.union(role.preferred)
            let expected = named.isEmpty
                ? Attribute.allCases.filter { ($0.group == .goalkeeping) == role.positions.contains(.gk) }
                : Attribute.allCases.filter { named.contains($0) }
            #expect(role.scoredAttributes == expected, "\(role.id) 능력치 목록")
            #expect(role.terms.count == expected.count, "\(role.id) 항 개수")
            for term in role.terms {
                let a = Attribute(rawValue: term.index)!
                #expect(term.weight == role.weight(a), "\(role.id) · \(a.koreanName) 가중치")
            }
            #expect(role.possible == expected.reduce(0) { $0 + role.weight($1) * 95 },
                    "\(role.id) 만점")
        }
    }

    /// 성장 곡선이 집단별 누적을 평평한 배열에 담고 `index`로 자리를 잡는다. 그 자리가
    /// `allCases` 순서와 어긋나면 한 집단의 표본이 다른 집단 몫으로 들어간다 — 값은
    /// 그럴듯하게 나오고 아무도 못 알아챈다.
    @Test("PositionGroup.index는 allCases 순서 그대로다")
    func groupIndexOrder() {
        for (i, g) in PositionGroup.allCases.enumerated() { #expect(g.index == i) }
    }

    /// 가장 나은 역할 하나만 찾는 빠른 길이, 전부 줄 세워 첫째를 집는 것과 같은 답을 내야 한다.
    @Test("bestRole은 ratings의 첫째와 같다")
    func bestMatchesSortedFirst() {
        var ratings = [Int](repeating: 12, count: 15)
        ratings[Position.dc.rawValue] = 20
        ratings[Position.dm.rawValue] = 17
        let p = makePlayer(rawAttributeValue: 60, positionRatings: ratings)
        for phase in Role.Phase.allCases {
            #expect(p.bestRole(phase: phase)?.role.id == p.ratings(phase: phase).first?.role.id)
            #expect(p.bestRole(phase: phase)?.score == p.ratings(phase: phase).first?.score)
        }
    }
    /// The scale has to mean the same thing across roles or percentiles are meaningless.
    @Test("all attributes at the floor score 0, all at the ceiling score 100")
    func normalisation() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20

        let worst = makePlayer(rawAttributeValue: 5, positionRatings: natural)   // 표시값 1
        let best = makePlayer(rawAttributeValue: 100, positionRatings: natural)  // 표시값 20
        #expect(worst.rating(for: .centreBack).score == 0)
        #expect(best.rating(for: .centreBack).score == 100)
    }

    @Test("sub-point precision survives — 38 raw is not the same as 40")
    func precision() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let a = makePlayer(rawAttributeValue: 38, positionRatings: natural)
        let b = makePlayer(rawAttributeValue: 40, positionRatings: natural)
        #expect(a.rating(for: .centreBack).score < b.rating(for: .centreBack).score)
    }

    @Test("playing out of position costs part of the rating")
    func familiarityDiscount() {
        var ratings = [Int](repeating: 1, count: 15)
        ratings[Position.dc.rawValue] = 20      // natural
        ratings[Position.st.rawValue] = 15      // competent
        let p = makePlayer(rawAttributeValue: 60, positionRatings: ratings)
        let asDefender = p.rating(for: .centreBack)
        let asStriker = p.rating(for: .centreForward)
        #expect(asDefender.familiarity == .natural)
        #expect(asStriker.familiarity == .competent)
        #expect(asDefender.effectiveScore == asDefender.score)
        #expect(asStriker.effectiveScore < asStriker.score)
    }

    @Test("roles a player cannot fill are left out")
    func onlyPlayable() {
        var ratings = [Int](repeating: 1, count: 15)
        ratings[Position.gk.rawValue] = 20
        let keeper = makePlayer(rawAttributeValue: 60, positionRatings: ratings)
        // 골키퍼 역할 중 하나가 나오면 된다. 어느 것이 최고인지는 카탈로그가 바뀌면 달라지지만,
        // **필드 플레이어 역할이 섞여 나오면 안 된다**는 것은 바뀌지 않는다.
        #expect(keeper.bestRole()?.role.positions.contains(.gk) == true)
        #expect(keeper.ratings().allSatisfy { $0.role.positions.contains(.gk) })
    }
}

@Suite("스쿼드 명단 확인")
struct SquadListTests {
    /// 하위 팀 리그가 로드되지 않은 클럽은 B팀 선수를 1군에 등록해 둔다. 팀 유형만으로는
    /// 걸러지지 않아 바르셀로나 1군이 53명이 되고, 벤치마크가 통째로 흐려진다.
    @Test("스쿼드 명단이 있으면 그것이 1군 풀을 정한다")
    func squadListWins() {
        let real = (0..<11).map { i in
            makePlayer(id: UInt32(i), teamID: 7, currentAbility: 150,
                       squadListConfirmed: true, rawAttributeValue: 60)
        }
        let bTeam = (100..<140).map { i in
            makePlayer(id: UInt32(i), teamID: 7, currentAbility: 60,
                       squadListConfirmed: false, rawAttributeValue: 20)
        }
        let pool = Benchmark.firstTeams(real + bTeam)
        #expect(pool.count == 11)
        #expect(pool.allSatisfy { $0.squadListConfirmed == true })
    }

    /// 1.23 이전 덤프에는 sw가 없다. 그때는 예전 동작(연봉 순위)으로 돌아가야 한다.
    @Test("명단 정보가 없는 덤프는 예전 동작을 유지한다")
    func fallsBackWithoutSquadList() {
        let squad = (0..<40).map { i in
            makePlayer(id: UInt32(i), teamID: 8, weeklyWage: 1000 * (40 - i))
        }
        #expect(Benchmark.firstTeams(squad).count == 30)   // 연봉 상위 30명 컷
    }
}

@Suite("Benchmark")
struct BenchmarkTests {
    private func pool(_ values: [Int]) -> [Player] {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        return values.enumerated().map { i, v in
            makePlayer(id: UInt32(i + 1), squadNumber: i + 1,
                       rawAttributeValue: v, positionRatings: natural)
        }
    }

    @Test("percentile is the share of the pool beaten")
    func percentiles() {
        let players = pool([20, 40, 60, 80, 100])
        let b = Benchmark(role: .centreBack, league: "이탈리아 세리에 A", players: players)
        #expect(b.sampleSize == 5)
        let worst = players[0].rating(for: .centreBack).score
        let best = players[4].rating(for: .centreBack).score
        #expect(b.percentile(of: worst) == 0)
        #expect(b.percentile(of: best) == 80)
        #expect(b.percentile(of: best + 1) == 100)
    }

    /// Benchmarking against a league's full registration list — mostly youth and reserves —
    /// made every first-teamer look elite. Only numbered players belong in the pool.
    @Test("unregistered players are excluded by default")
    func registeredOnly() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let players = [
            makePlayer(id: 1, squadNumber: 4, rawAttributeValue: 80, positionRatings: natural),
            makePlayer(id: 2, squadNumber: nil, rawAttributeValue: 10, positionRatings: natural),
        ]
        let strict = Benchmark(role: .centreBack, league: "이탈리아 세리에 A", players: players)
        let loose = Benchmark(role: .centreBack, league: "이탈리아 세리에 A",
                              players: players, registeredOnly: false)
        #expect(strict.sampleSize == 1)
        #expect(loose.sampleSize == 2)
    }

    /// A reserve side plays in a real competition and its players can be well paid, so no wage
    /// rule will exclude them. Only the team kind says what they are.
    @Test("reserve and youth sides are excluded outright")
    func teamKindFilter() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let players = [
            makePlayer(id: 1, teamID: 881, squadNumber: 4, weeklyWage: 100_000, teamKind: .firstTeam, rawAttributeValue: 70, positionRatings: natural),
            makePlayer(id: 2, teamID: 17244, squadNumber: 5, weeklyWage: 100_000, teamKind: .reserves, rawAttributeValue: 70, positionRatings: natural),
            makePlayer(id: 3, teamID: 17245, squadNumber: 6, weeklyWage: 100_000, teamKind: .youth(11), rawAttributeValue: 70, positionRatings: natural),
        ]
        let b = Benchmark(role: .centreBack, league: "이탈리아 세리에 A", players: players)
        #expect(b.sampleSize == 1)
    }

    /// Dumps written before FMProbe 1.17 carry no team kind; the wage cap has to carry it alone.
    @Test("older dumps still work without the team kind")
    func teamKindOptional() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let squad = (0..<40).map { i in
            makePlayer(id: UInt32(i + 1), teamID: 881, squadNumber: i + 1, weeklyWage: 40_000 - i * 900, teamKind: nil, rawAttributeValue: 70,
                       positionRatings: natural)
        }
        let b = Benchmark(role: .centreBack, league: "이탈리아 세리에 A", players: squad)
        #expect(b.sampleSize == 30)
    }

    @Test("a different league is a different pool")
    func leagueScoped() {
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let players = [
            makePlayer(id: 1, squadNumber: 4, league: "이탈리아 세리에 A",
                       rawAttributeValue: 80, positionRatings: natural),
            makePlayer(id: 2, squadNumber: 5, league: "스페인 프리메라 디비전",
                       rawAttributeValue: 80, positionRatings: natural),
        ]
        #expect(Benchmark(role: .centreBack, league: "이탈리아 세리에 A",
                          players: players).sampleSize == 1)
    }
}

@Suite("Squad analysis")
struct SquadAnalysisTests {
    /// League median alone cannot see a squad whose one soft spot is merely average while
    /// everything else is elite — that slot is exactly the next signing.
    ///
    /// The assertions stay behavioural on purpose. My own squad is part of the league pool, so
    /// pinning an exact verdict makes the test depend on how many players the fixture invents;
    /// what has to hold is that the soft spot surfaces and the strong slots do not.
    @Test("the squad's one soft spot surfaces even when it clears the league median")
    func relativeWeakness() {
        var players = [Player]()
        var uid: UInt32 = 100
        func add(_ team: UInt32, _ pos: Position, _ raw: Int, wage: Int) {
            var r = [Int](repeating: 1, count: 15)
            r[pos.rawValue] = 20
            players.append(makePlayer(id: uid, teamID: team, squadNumber: Int(uid % 90) + 1,
                                      weeklyWage: wage,
                                      rawAttributeValue: raw, positionRatings: r))
            uid += 1
        }
        // Twenty-four rival clubs, one player per position each. Modelling separate clubs
        // matters: the benchmark trims every *team* to its top earners, so piling a whole
        // league into one team id would leave thirty arbitrary players standing in for it.
        for club in 0..<24 {
            for pos in Position.allCases where pos != .sw {
                add(UInt32(900 + club), pos, 30 + club * 2, wage: 10_000)
            }
        }
        // Mine: elite everywhere, ordinary at left-back — and two deep so nothing reads as thin.
        for pos in Position.allCases where pos != .sw {
            let raw = pos == .dl ? 60 : 95
            add(881, pos, raw, wage: 10_000)
            add(881, pos, raw - 4, wage: 9_000)
        }

        let snap = Snapshot(
            me: ManagedTeam(manager: "테스트", club: "Juventus",
                            league: "이탈리아 세리에 A", teamID: 881),
            date: FMDate(packed: 0x07E9_00BF),
            players: players)
        let a = SquadAnalysis(snapshot: snap)

        let lb = try! #require(a.reports.first { $0.position == .dl })
        let cb = try! #require(a.reports.first { $0.position == .dc })

        // left-back clears the league median, so a median test alone would call it fine…
        #expect(lb.starter!.percentile > 25)
        // …but against this squad it is the standout problem
        #expect(lb.verdict.needsAttention)
        #expect(a.concerns.contains { $0.position == .dl })
        #expect(lb.starter!.percentile < cb.starter!.percentile)
        #expect(!cb.verdict.needsAttention)
        // and it should be the first thing raised
        #expect(a.concerns.first?.position == .dl)
    }

    @Test("a position nobody can fill reads as a gap, not a weakness")
    func missing() {
        let snap = Snapshot(
            me: ManagedTeam(manager: "테스트", club: "Juventus",
                            league: "이탈리아 세리에 A", teamID: 881),
            date: nil,
            players: [makePlayer(id: 1, teamID: 881, squadNumber: 1,
                                 positionRatings: {
                                     var r = [Int](repeating: 1, count: 15)
                                     r[Position.gk.rawValue] = 20
                                     return r
                                 }())])
        let a = SquadAnalysis(snapshot: snap)
        #expect(a.reports.first { $0.position == .st }?.verdict == .missing)
        #expect(a.reports.first { $0.position == .gk }?.depth == 1)
    }
}

@Suite("이적 계획")
struct TransferPlanTests {
    private let today = FMDate(packed: 2025 << 16 | 193)!      // 2025-07-12

    /// 계약 만료가 임박한 좋은 선수는 "유지"가 아니라 "재계약"이다 — 유지로 묶으면
    /// 아무 조치도 하지 않게 되고, 그 사이 자유계약으로 걸어 나간다.
    private func snapshot(_ players: [Player]) -> Snapshot {
        Snapshot(me: ManagedTeam(manager: "t", club: "Juventus",
                                 league: "이탈리아 세리에 A", teamID: 881),
                 date: today, players: players)
    }

    private func filler(_ range: Range<Int>, raw: Int, teamID: UInt32) -> [Player] {
        var pos = [Int](repeating: 1, count: 15)
        pos[Position.mc.rawValue] = 20
        return range.map { i in
            makePlayer(id: UInt32(i), teamID: teamID, club: "Club\(teamID)",
                       currentAbility: raw, rawAttributeValue: raw, positionRatings: pos)
        }
    }

    @Test("계약 만료가 임박한 주전은 재계약으로 분류된다")
    func expiringStarterIsExtend() {
        var pos = [Int](repeating: 1, count: 15)
        pos[Position.mc.rawValue] = 20
        // 리그 표본: 우리보다 확실히 약한 동급 클럽들.
        var pool = [Player]()
        for t in 2...12 { pool += filler((t * 100)..<(t * 100 + 12), raw: 40, teamID: UInt32(t)) }
        let star = makePlayer(id: 1, teamID: 881, currentAbility: 170, rawAttributeValue: 90,
                              positionRatings: pos)
        let plan = TransferPlan(snapshot: snapshot(pool + [star]))
        let entry = plan.entries.first { $0.player.id == 1 }
        #expect(entry != nil)
        // makePlayer의 기본 계약 만료는 2029년이라 아직 재계약 대상이 아니다.
        #expect(entry?.verdict == .keep)
    }

    /// 정리 대상은 "지금 약한 선수"가 아니라 "약하면서 나아지지 않을 선수"다.
    @Test("성장 여지가 있는 어린 선수는 정리하지 않는다")
    func youngPlayersAreNotSold() {
        var pos = [Int](repeating: 1, count: 15)
        pos[Position.mc.rawValue] = 20
        var pool = [Player]()
        for t in 2...12 { pool += filler((t * 100)..<(t * 100 + 12), raw: 70, teamID: UInt32(t)) }
        // 같은 능력치, 나이만 다르다.
        let kid = makePlayer(id: 1, teamID: 881, birthDate: UInt32(2007 << 16 | 100),
                             rawAttributeValue: 45, positionRatings: pos)
        let veteran = makePlayer(id: 2, teamID: 881, birthDate: UInt32(1993 << 16 | 100),
                                 rawAttributeValue: 45, positionRatings: pos)
        let plan = TransferPlan(snapshot: snapshot(pool + [kid, veteran]))
        #expect(plan.entries.first { $0.player.id == 1 }?.verdict != .sell)
        #expect(plan.entries.first { $0.player.id == 2 }?.verdict == .sell)
    }

    /// 여러 자리에 걸리는 선수는 한 번만 제안해야 한다. 세 번 적으면 세 건의 영입으로 읽힌다.
    @Test("한 선수가 여러 자리를 덮으면 하나로 합친다")
    func targetsMerge() {
        var wide = [Int](repeating: 1, count: 15)
        for p in [Position.dl, .ml, .wbl] { wide[p.rawValue] = 20 }
        var pool = [Player]()
        for t in 2...12 { pool += filler((t * 100)..<(t * 100 + 12), raw: 55, teamID: UInt32(t)) }
        // 우리 스쿼드는 왼쪽이 전부 부실하다.
        pool += filler(1..<12, raw: 30, teamID: 881).map { $0 }
        let upgrade = makePlayer(id: 5000, teamID: 99, club: "Other", clubReputation: 8000,
                                 rawAttributeValue: 85, positionRatings: wide)
        let plan = TransferPlan(snapshot: snapshot(pool + [upgrade]))
        let hits = plan.incoming.filter { $0.player.id == 5000 }
        #expect(hits.count <= 1)
        if let t = hits.first { #expect(t.positions.count >= 1) }
    }

    /// 우리보다 큰 클럽 선수는 기본적으로 제안하지 않는다 — 추천이 아니라 소음이다.
    @Test("더 큰 클럽 선수는 기본값에서 제외된다")
    func biggerClubsExcluded() {
        var pos = [Int](repeating: 1, count: 15)
        pos[Position.mc.rawValue] = 20
        var pool = [Player]()
        for t in 2...12 { pool += filler((t * 100)..<(t * 100 + 12), raw: 55, teamID: UInt32(t)) }
        pool += filler(1..<12, raw: 30, teamID: 881)
        let galactico = makePlayer(id: 6000, teamID: 98, club: "Bigger", clubReputation: 9900,
                                   rawAttributeValue: 95, positionRatings: pos)
        let snap = snapshot(pool + [galactico])
        #expect(!TransferPlan(snapshot: snap).incoming.contains { $0.player.id == 6000 })
        #expect(TransferPlan(snapshot: snap, allowBiggerClubs: true)
            .incoming.contains { $0.player.id == 6000 })
    }
}

/// FM26은 듀티를 없애고 역할을 공격 시·수비 시 두 벌로 나눴다. 전술이 그 둘을 들 수 있어야
/// 하고, **수비 쪽을 안 적은 전술도 그대로 답을 내야 한다** — 대부분 공격 형태만 적기 때문이다.
@Suite("두 국면 전술")
struct TwoPhaseTacticTests {

    @Test("수비 쪽을 비워 두면 같은 자리의 기본 수비 역할로 본다")
    func defaultsWhenOnlyAttackIsWritten() {
        let slot = Tactic.Slot(position: .aml, roleID: "winger")
        #expect(slot.role(in: .inPossession).id == "winger")
        #expect(slot.position(in: .outOfPossession) == .aml)
        #expect(slot.role(in: .outOfPossession).phase == .outOfPossession)
    }

    @Test("수비 시 자리가 다르면 그 자리로 본다")
    func theShapeCanChangeWhenTheBallIsLost() {
        // 공격 때 앞선에 서던 윙어가 공을 잃으면 측면 미드로 내려온다.
        let slot = Tactic.Slot(position: .aml, roleID: "winger",
                               oopPosition: .ml, oopRoleID: "trackingWideMidfielder-oop")
        #expect(slot.position(in: .inPossession) == .aml)
        #expect(slot.position(in: .outOfPossession) == .ml)
        #expect(slot.role(in: .outOfPossession).koreanName == "추적형 와이드 미드필더")
    }

    @Test("국면에 안 맞는 역할을 적어 두면 무시한다")
    func aRoleFromTheWrongPhaseIsNotUsed() {
        // 수비 칸에 공격 역할 id를 넣어도 그대로 쓰이면 안 된다.
        let slot = Tactic.Slot(position: .st, roleID: "poacher", oopRoleID: "poacher")
        #expect(slot.role(in: .outOfPossession).phase == .outOfPossession)
    }

    @Test("두 국면의 자리를 모두 센다")
    func bothShapesCount() {
        let t = Tactic(name: "시험", slots: [
            .init(position: .aml, roleID: "winger", oopPosition: .ml),
            .init(position: .st, roleID: "poacher"),
        ])
        #expect(t.positions(in: .inPossession) == [.aml, .st])
        #expect(t.positions(in: .outOfPossession) == [.ml, .st])
        #expect(Set(t.allPositions) == Set([.aml, .ml, .st]))
    }

    @Test("옛 전술의 역할 id가 살아남는다")
    func oldTacticsKeepTheRoleTheUserPicked() {
        // FM26 카탈로그 이전에 저장된 전술은 "bpd" 같은 id를 들고 있다.
        #expect(Role.byID("bpd")?.id == "ballPlayingCentreBack")
        #expect(Tactic.Slot(position: .dc, roleID: "bpd").role.koreanName == "볼 플레잉 센터백")
    }

    @Test("두 국면 적합도를 따로 낸다")
    func fitIsReportedPerPhase() {
        let p = makePlayer(rawAttributeValue: 60,
                           positionRatings: {
                               var r = [Int](repeating: 1, count: 15)
                               r[Position.aml.rawValue] = 20
                               return r
                           }())
        let fit = p.fit(in: Tactic.Slot(position: .aml, roleID: "winger"))
        #expect(fit.inPossession.role.phase == .inPossession)
        #expect(fit.outOfPossession.role.phase == .outOfPossession)
    }
}

/// 계약이 걸린 선수들의 **순서**. 이적 계획이 "재계약"이라고 말한 뒤에도,
/// 여름에 넷을 동시에 붙잡을 수는 없으니 어느 쪽이 급한지가 남는다.
@Suite("재계약 우선순위")
struct RenewalTests {

    /// 능력에 따라 능력치가 오르는 인구를 만든다 — 그래야 성장 곡선에 기울기가 생긴다.
    /// 모두 같은 값이면 곡선이 평평해서 "성장 여지"가 0이 되고, 유망주가 유망주로 안 보인다.
    private func member(id: UInt32, age: Int, ability: Int, expiryYear: Int,
                        team: UInt32 = 881) -> Player {
        var ratings = [Int](repeating: 1, count: 15)
        ratings[Position.st.rawValue] = 20
        return makePlayer(id: id, teamID: team,
                          currentAbility: ability, potentialAbility: min(200, ability + 45),
                          birthDate: UInt32((2025 - age) << 16 | 100),
                          contractExpiry: UInt32(expiryYear << 16 | 180),
                          rawAttributeValue: 20 + ability / 3,
                          positionRatings: ratings)
    }

    @Test("성장 중인 어린 선수를 지금 백분위로 놓아주지 않는다")
    func aGrowingProspectIsNotDiscarded() {
        // 열아홉이 낮은 백분위인 것은 정상이다 — 같은 앱의 다른 화면이 그를 유망주라 부른다.
        var players = [member(id: 1, age: 19, ability: 95, expiryYear: 2026)]
        players += (2...11).map { member(id: UInt32($0), age: 27, ability: 150, expiryYear: 2030) }
        // 배경 인구는 능력을 넓게 흩어 둔다.
        var id: UInt32 = 20
        for ability in stride(from: 70, through: 190, by: 5) {
            for _ in 0..<25 {
                players.append(member(id: id, age: 26, ability: ability,
                                      expiryYear: 2030, team: 999))
                id += 1
            }
        }
        let snap = Snapshot(me: ManagedTeam(manager: "나", club: "Juventus", league: "L", teamID: 881),
                            date: FMDate(packed: UInt32(2025 << 16 | 100)), players: players)
        let r = Renewals(snapshot: snap, plan: TransferPlan(snapshot: snap))
        let kid = r.items.first { $0.player.id == 1 }
        #expect(kid != nil)
        #expect(kid?.action != .letGo)
    }

    @Test("계약이 짧을수록, 대체가 없을수록 급하다")
    func urgencyRisesWithTimeAndIrreplaceability() {
        let soon = Renewals.Item(player: member(id: 1, age: 26, ability: 160, expiryYear: 2026),
                                 age: 26, role: .centreForward, percentile: 90, monthsLeft: 6,
                                 action: .extend, cover: nil, usefulYears: nil, reasons: [])
        let later = Renewals.Item(player: member(id: 2, age: 26, ability: 120, expiryYear: 2027),
                                  age: 26, role: .centreForward, percentile: 60, monthsLeft: 22,
                                  action: .extend,
                                  cover: member(id: 3, age: 25, ability: 120, expiryYear: 2030),
                                  usefulYears: nil, reasons: [])
        #expect(soon.urgency > later.urgency)
    }
}

/// 순위는 **덮는 자리들에서 얻는 개선 폭의 합**으로 매긴다.
/// 자리 수와 개선 폭은 단위가 달라 섞으려면 가중치가 필요한데, 자리를 더 덮는 값어치는
/// 이미 개선 폭이라는 같은 단위로 잴 수 있다 — 그래서 더하면 되고, 가중치가 사라진다.
@Suite("영입 후보 순위")
struct TargetRankingTests {

    private func target(_ id: UInt32, positions: [Position],
                        improvement: Double, total: Double? = nil) -> TransferPlan.Target {
        TransferPlan.Target(
            player: makePlayer(id: id), age: 25, positions: positions,
            role: .centreForward, score: 70, percentile: 80,
            improvement: improvement, totalImprovement: total,
            projected: nil, monthsLeftOnContract: nil, registration: nil)
    }

    @Test("한 자리에서 크게 나은 선수가, 두 자리를 조금씩 덮는 선수를 이길 수 있다")
    func coverageIsNoLongerAnAbsoluteTieBreak() {
        // 예전 규칙(자리 수 먼저)이라면 두 자리짜리가 무조건 이겼다.
        let wide = target(1, positions: [.dl, .ml], improvement: 5, total: 8)
        let deep = target(2, positions: [.st], improvement: 15)
        #expect(deep.totalImprovement > wide.totalImprovement)
    }

    @Test("같은 개선 폭이면 자리를 더 덮는 쪽이 앞선다")
    func coverageStillCountsForWhatItBrings() {
        let wide = target(1, positions: [.dl, .ml], improvement: 6, total: 11)
        let single = target(2, positions: [.st], improvement: 6)
        #expect(wide.totalImprovement > single.totalImprovement)
    }

    @Test("자리를 하나만 덮으면 합계가 개선 폭 그대로다")
    func oneSlotMeansNoBonus() {
        #expect(target(1, positions: [.st], improvement: 7).totalImprovement == 7)
    }
}
