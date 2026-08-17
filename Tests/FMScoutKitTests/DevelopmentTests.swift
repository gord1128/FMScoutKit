import Testing
import Foundation
@testable import FMScoutKit

@Suite("Development")
struct DevelopmentTests {
    /// A ceiling only counts if there is time left to reach it. Treating a thirty-year-old's
    /// headroom as reachable would recommend exactly the wrong players.
    @Test("realisation falls with age and is gone by the thirties")
    func realisation() {
        #expect(realisationFactor(age: 16) == 1.0)
        #expect(realisationFactor(age: 19) > realisationFactor(age: 24))
        #expect(realisationFactor(age: 24) > realisationFactor(age: 28))
        #expect(realisationFactor(age: 31) == 0)
        #expect(realisationFactor(age: 35) == 0)
        // monotone throughout, or rankings would jump around at the boundaries
        let series = (15...36).map(realisationFactor(age:))
        #expect(zip(series, series.dropFirst()).allSatisfy { $0 >= $1 })
    }

    /// 몇 해 뒤를 묻는 자리들이 오랫동안 **창을 버리고** 도달점을 받아 갔다: 스물셋 이하면
    /// `years`가 무시돼 0년 뒤와 6년 뒤가 같은 값이었다. 열여섯 살의 "3년 뒤"가 실제로는
    /// 열 해 뒤였다는 뜻이고, 그 위에 얹힌 `쓸 수 있는 기간`·`장기 자산` 판정도 같이 틀렸다.
    @Test("몇 해 뒤인지가 실제로 값을 바꾼다")
    func theWindowActuallyMoves() {
        let today = FMDate(packed: UInt32(2025 << 16 | 100))!
        let curve = DevelopmentCurve(players: league(), today: today)
        let aging = AgeCurve(players: league(), today: today)
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let kid = makePlayer(id: 9100, currentAbility: 100, potentialAbility: 180,
                             rawAttributeValue: 35, positionRatings: natural)
        let role = Role.primary(for: .dc)
        func score(_ years: Int) -> Double {
            kid.projectedRating(for: role, in: years, age: 17,
                                growth: curve, aging: aging).score
        }

        #expect(score(0) == kid.rating(for: role).score)   // 오늘은 오늘이다
        #expect(score(3) > score(0))
        #expect(score(6) > score(3))
        // 창을 충분히 길게 잡으면 도달점과 정확히 같다 — 연 단위를 넣어도 목적지는 안 움직인다.
        let end = kid.projectedRating(for: role, using: curve, age: 17).score
        #expect(abs(score(20) - end) < 0.0001)
        // 스물넷도 남은 여지를 쓴다. 예전에는 여기서 성장이 통째로 사라졌다.
        let grown = makePlayer(id: 9101, currentAbility: 140, potentialAbility: 180,
                               rawAttributeValue: 55, positionRatings: natural)
        #expect(grown.projectedRating(for: role, in: 3, age: 24,
                                      growth: curve, aging: aging).score
                > grown.rating(for: role).score)
    }

    /// 성장 일정은 **세이브에서 잰다.** 이 테스트가 지키는 것은 "그 측정이 실제로 읽히는가"다 —
    /// 나이 구간표의 차이를 경로로 쓰던 첫 구현은 열일곱 살이 스무 살까지 성장의 5%만 끝내는
    /// 것으로 계산했는데, 이 세이브의 실측은 같은 구간에서 절반이 넘는다. 끝점이 맞아도
    /// 중간이 그만큼 틀리면 "3년 뒤"는 여전히 거짓이다.
    @Test("성장 일정을 데이터에서 읽는다")
    func scheduleComesFromTheData() {
        // 열여섯에 절반, 열아홉에 4분의 3, 스물둘부터 완성되는 세계를 만든다.
        var players = [Player]()
        var uid: UInt32 = 1
        let realised: [Int: Double] = [16: 0.50, 17: 0.60, 18: 0.68, 19: 0.75,
                                       20: 0.82, 21: 0.90, 22: 1.00, 23: 1.00,
                                       24: 1.00, 25: 1.00, 30: 1.00]
        for (age, share) in realised {
            for _ in 0..<60 {
                let pa = 160
                players.append(makePlayer(id: uid, squadNumber: Int(uid % 90) + 1,
                                          currentAbility: Int(Double(pa) * share),
                                          potentialAbility: pa,
                                          birthDate: UInt32((2025 - age) << 16 | 100)))
                uid += 1
            }
        }
        let curve = DevelopmentCurve(players: players,
                                     today: FMDate(packed: UInt32(2025 << 16 | 100))!)

        // 열여섯 → 스물둘이 성장의 전부다.
        #expect(curve.completionShare(potential: 160, from: 16, to: 22) == 1.0)
        // 열여섯 → 열아홉은 (0.75-0.50)/(1.00-0.50) = 절반.
        #expect(abs(curve.completionShare(potential: 160, from: 16, to: 19) - 0.5) < 0.01)
        #expect(curve.completionShare(potential: 160, from: 16, to: 16) == 0)
        // 창이 길어지면 줄어들지 않는다.
        let series = (0...10).map { curve.completionShare(potential: 160, from: 16, to: 16 + $0) }
        #expect(zip(series, series.dropFirst()).allSatisfy { $0 <= $1 })
        // 앞쪽에 몰려 있다 — 나이 구간표 차이로 계산하면 이 값이 5%였다.
        #expect(curve.completionShare(potential: 160, from: 17, to: 20) > 0.4)
    }

    /// 날짜가 없는 스냅샷에서는 잴 수가 없다. 그래도 창을 통째로 버리지는 않는다 —
    /// 뒤쪽으로 몰린 모양이라도 창이 길어지면 값이 커져야 한다.
    @Test("일정을 재지 못하면 나이 구간표로 되돌아간다")
    func fallsBackWithoutADate() {
        let curve = DevelopmentCurve(players: league())      // today 없음
        #expect(curve.completionShare(potential: 160, from: 17, to: 17) == 0)
        #expect(curve.completionShare(potential: 160, from: 17, to: 24) > 0)
        #expect(curve.completionShare(potential: 160, from: 17, to: 31) == 1.0)
        let series = (0...16).map { curve.completionShare(potential: 160, from: 17, to: 17 + $0) }
        #expect(zip(series, series.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test("position families cover every position")
    func groups() {
        for p in Position.allCases {
            _ = PositionGroup(p)      // exhaustive switch — a new position would fail to build
        }
        #expect(PositionGroup(.dc) == .centreBack)
        #expect(PositionGroup(.wbl) == PositionGroup(.dr))     // both are wide defenders
        #expect(PositionGroup(.aml) == .wide)
    }

    /// Build a league whose better players are better at everything, so the curve has a real
    /// gradient to read.
    private func league() -> [Player] {
        var out = [Player]()
        var uid: UInt32 = 1
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        for ca in stride(from: 70, through: 190, by: 5) {
            for _ in 0..<30 {
                out.append(makePlayer(id: uid, squadNumber: Int(uid % 90) + 1,
                                      currentAbility: ca, potentialAbility: ca,
                                      rawAttributeValue: 20 + (ca - 70) / 2,
                                      positionRatings: natural))
                uid += 1
            }
        }
        return out
    }

    @Test("a young player with headroom is projected upward, and keeps his own shape")
    func projection() {
        let pool = league()
        let curve = DevelopmentCurve(players: pool)
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20

        // ordinary now, high ceiling, young enough to spend it — and unusually quick
        let kid = makePlayer(id: 9001, currentAbility: 100, potentialAbility: 180,
                             rawAttributeValue: 35,
                             attributeOverrides: [.pace: 90],
                             positionRatings: natural)
        let projected = kid.projectedAttributes(using: curve, age: 18)

        #expect(zip(kid.rawAttributes, projected).allSatisfy { $1 >= $0 })   // never regresses
        #expect(projected.allSatisfy { $0 <= 100 })                          // never exceeds FM's cap
        #expect(projected[Attribute.marking.rawValue] > kid.raw(.marking))   // did grow
        // his strength stays his strength rather than reverting to the mean
        #expect(projected[Attribute.pace.rawValue] >= 90)
    }

    @Test("an old player's headroom is not projected away")
    func ageGate() {
        let curve = DevelopmentCurve(players: league())
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let veteran = makePlayer(id: 9002, currentAbility: 100, potentialAbility: 180,
                                 rawAttributeValue: 35, positionRatings: natural)
        #expect(veteran.projectedAttributes(using: curve, age: 33) == veteran.rawAttributes)
    }

    @Test("a player already at his ceiling is projected as he is")
    func noHeadroom() {
        let curve = DevelopmentCurve(players: league())
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20
        let finished = makePlayer(id: 9003, currentAbility: 150, potentialAbility: 150,
                                  rawAttributeValue: 60, positionRatings: natural)
        #expect(finished.projectedAttributes(using: curve, age: 19) == finished.rawAttributes)
    }

    /// The benchmark pool and the scouting pool are different things, and conflating them would
    /// quietly delete the app's whole purpose. A fifteen-year-old on academy terms is not part
    /// of "what a first-teamer looks like" — but he is exactly who this tool exists to find.
    ///
    /// He is registered against the senior team here, not a youth side — which is the case the
    /// team-kind field cannot see, since Newcastle put seventy-five players of kind 0 on one
    /// team. The wage cap is what catches him.
    @Test("an academy teenager is kept out of the yardstick and still scouted")
    func youthAreScoutedNotBenchmarked() {
        var players = [Player]()
        var uid: UInt32 = 200
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20

        // Two clubs of thirty-five registered players each — past the cap, so it bites — with a
        // spread of ability so the development curve has a gradient to read.
        for team in [UInt32(900), UInt32(881)] {
            for i in 0..<35 {
                players.append(makePlayer(id: uid, teamID: team, squadNumber: i + 1,
                                          currentAbility: 100 + i * 2,
                                          potentialAbility: 100 + i * 2,
                                          weeklyWage: 5_000 + i * 500,
                                          rawAttributeValue: 30 + i,
                                          positionRatings: natural))
                uid += 1
            }
        }
        let kid = makePlayer(id: 9999, teamID: 881, squadNumber: 47,
                             currentAbility: 90, potentialAbility: 175,
                             birthDate: 0x07DA_004D,        // 2010 → 15세
                             weeklyWage: 305,               // 아카데미 토큰 주급
                             rawAttributeValue: 26, positionRatings: natural)
        players.append(kid)

        let snap = Snapshot(
            me: ManagedTeam(manager: "테스트", club: "Juventus",
                            league: "이탈리아 세리에 A", teamID: 881),
            date: FMDate(packed: 0x07E9_00BF),
            players: players)

        // kept out of the yardstick — the lowest earner past the cap, so he does not get to
        // define the standard he will later be measured against
        let bench = Benchmark(role: .centreBack, league: "이탈리아 세리에 A",
                              players: players)
        #expect(bench.sampleSize == 60)          // 30 + 30, the kid trimmed

        // …and still scouted
        let found = snap.prospects(maxAge: 23, minimumProjectedPercentile: 0, inSquadOnly: true)
        #expect(found.contains { $0.player.id == 9999 })
        // he is also still in my squad — a shirt number is what puts him there
        #expect(snap.squad.contains { $0.id == 9999 })
    }

    /// The point of the whole feature: someone the current-ability table buries has to surface.
    @Test("a prospect outranked today appears once growth is counted")
    func prospectsSurface() {
        var players = league()
        var natural = [Int](repeating: 1, count: 15)
        natural[Position.dc.rawValue] = 20

        // Today the veteran is clearly better; the teenager is nowhere near.
        let veteran = makePlayer(id: 8001, teamID: 881, squadNumber: 5,
                                 currentAbility: 150, potentialAbility: 150,
                                 birthDate: 0x07C5_004D,      // 1989 → 36세
                                 rawAttributeValue: 62, positionRatings: natural)
        let teenager = makePlayer(id: 8002, teamID: 881, squadNumber: 44,
                                  currentAbility: 95, potentialAbility: 185,
                                  birthDate: 0x07D6_004D,      // 2006 → 19세
                                  rawAttributeValue: 34, positionRatings: natural)
        players.append(contentsOf: [veteran, teenager])

        let snap = Snapshot(
            me: ManagedTeam(manager: "테스트", club: "Juventus",
                            league: "이탈리아 세리에 A", teamID: 881),
            date: FMDate(packed: 0x07E9_00BF),      // 2025-07-10
            players: players)

        // the teenager is worse today, full stop
        #expect(teenager.rating(for: .centreBack).score
                < veteran.rating(for: .centreBack).score)

        let found = snap.prospects(maxAge: 23, minimumProjectedPercentile: 0, inSquadOnly: true)
        #expect(found.contains { $0.player.id == 8002 })
        #expect(!found.contains { $0.player.id == 8001 })     // 36세 — too old for the list
        let kid = try! #require(found.first { $0.player.id == 8002 })
        #expect(kid.growth > 0)
        #expect(kid.projected > kid.now)
    }
}

/// 나이는 순위를 깎는 도구가 아니라 사실이다. 추천은 오늘 기준으로 줄을 세우되,
/// **어느 질문에 대한 답인지**와 **몇 해나 쓸 수 있는지**를 함께 말해야 한다.
@Suite("노화와 커리어")
struct AgingTests {

    /// 나이별 인원이 줄어드는 모습을 만들어 준다 — 실제 덤프에서 관측되는 형태
    /// (스물여덟 100 → 서른셋 52 → 서른여섯 20 → 서른여덟 10)를 흉내 낸다.
    private func league() -> [Player] {
        let shape: [Int: Int] = [24: 120, 25: 120, 26: 120, 27: 120, 28: 120, 29: 103,
                                 30: 95, 31: 87, 32: 80, 33: 63, 34: 50, 35: 36,
                                 36: 24, 37: 17, 38: 12, 39: 7, 40: 3]
        var out = [Player](), id: UInt32 = 1
        for (age, n) in shape {
            for _ in 0..<n {
                // 나이 든 선수일수록 신체가 낮고 정신이 높다 — 단면 자료의 그 모양.
                let physical = max(20, 75 - (age - 24) * 3)
                let mental = min(90, 55 + (age - 24) * 2)
                var attrs = [Int](repeating: 60, count: 55)
                for a in [Attribute.acceleration, .pace, .stamina] { attrs[a.rawValue] = physical }
                for a in [Attribute.positioning, .composure, .decisions] { attrs[a.rawValue] = mental }
                out.append(makePlayer(id: id, birthDate: UInt32((2025 - age) << 16 | 100),
                                      rawAttributeValue: 60,
                                      positionRatings: [Int](repeating: 20, count: 15))
                    .withAttributes(attrs))
                id += 1
            }
        }
        return out
    }

    @Test("서른여덟의 잔여 커리어는 한 해 남짓이고, 스물다섯은 넉넉하다")
    func careersEndBeforeAttributesDo() {
        let c = CareerCurve(players: league(), today: FMDate(packed: UInt32(2025 << 16 | 100))!)
        #expect(c.expectedRemainingYears(at: 38) < 2)
        #expect(c.expectedRemainingYears(at: 33) > 2)
        #expect(c.expectedRemainingYears(at: 25) >= 10)   // 은퇴가 이유가 되지 않는 나이
    }

    @Test("신체를 요구하는 역할이 정신을 요구하는 역할보다 크게 깎인다")
    func declineFollowsWhatTheRoleAsksFor() {
        let players = league()
        let today = FMDate(packed: UInt32(2025 << 16 | 100))!
        let curve = AgeCurve(players: players, today: today)
        let sprinter = Role(id: "t-fast", name: "Fast", koreanName: "속도형",
                            positions: [.st], key: [.pace, .acceleration], preferred: [])
        let reader = Role(id: "t-smart", name: "Smart", koreanName: "판단형",
                          positions: [.st], key: [.positioning, .decisions], preferred: [])
        let veteran = players.first { $0.age(on: today) == 32 }!
        let growth = DevelopmentCurve(players: players)

        let fastNow = veteran.rating(for: sprinter).score
        let fastLater = veteran.projectedRating(for: sprinter, in: 3, age: 32,
                                                growth: growth, aging: curve).score
        let smartNow = veteran.rating(for: reader).score
        let smartLater = veteran.projectedRating(for: reader, in: 3, age: 32,
                                                 growth: growth, aging: curve).score
        #expect(fastLater < fastNow)                       // 속도는 빠진다
        #expect(smartLater >= smartNow)                    // 판단은 안 빠진다
        #expect((fastNow - fastLater) > (smartNow - smartLater))
    }

    @Test("정점 구간에서는 아무 모델도 손대지 않는다")
    func thePlateauIsLeftAlone() {
        let players = league()
        let today = FMDate(packed: UInt32(2025 << 16 | 100))!
        let curve = AgeCurve(players: players, today: today)
        let p = players.first { $0.age(on: today) == 25 }!
        #expect(p.agedAttributes(from: 25, by: 2, using: curve) == p.rawAttributes)
    }
}

/// 지금 약한 자리가 아니라 **곧 빌 자리**를 찾는다. 유벤투스처럼 젊은 스쿼드에서는
/// 아무것도 안 나오는 것이 정답이므로, 늙은 스쿼드를 만들어 확인한다.
@Suite("승계")
struct SuccessionTests {

    private func squad(starterAge: Int, heirAge: Int?) -> Snapshot {
        var players = [Player]()
        var id: UInt32 = 1
        func add(age: Int, quality: Int, position: Position) {
            var ratings = [Int](repeating: 1, count: 15)
            ratings[position.rawValue] = 20
            players.append(makePlayer(id: id, teamID: 881,
                                      birthDate: UInt32((2025 - age) << 16 | 100),
                                      rawAttributeValue: quality,
                                      positionRatings: ratings))
            id += 1
        }
        add(age: starterAge, quality: 80, position: .st)
        if let heirAge { add(age: heirAge, quality: 78, position: .st) }
        // 곡선을 세울 배경 인구. 나이가 들수록 줄어들고 신체가 빠진다.
        for age in 20...40 {
            let n = max(2, 60 - max(0, age - 28) * 5)
            for _ in 0..<n {
                var attrs = [Int](repeating: 60, count: 55)
                for a in [Attribute.acceleration, .pace] {
                    attrs[a.rawValue] = max(20, 75 - max(0, age - 26) * 4)
                }
                var ratings = [Int](repeating: 1, count: 15)
                ratings[Position.st.rawValue] = 20
                players.append(makePlayer(id: id, teamID: 999,
                                          birthDate: UInt32((2025 - age) << 16 | 100),
                                          positionRatings: ratings).withAttributes(attrs))
                id += 1
            }
        }
        let me = ManagedTeam(manager: "나", club: "Juventus", league: "L", teamID: 881)
        return Snapshot(me: me, date: FMDate(packed: UInt32(2025 << 16 | 100)), players: players)
    }

    private var tactic: Tactic {
        Tactic(name: "시험", slots: [.init(position: .st, roleID: "poacher")])
    }

    @Test("젊은 주전이 있는 자리는 조용하다")
    func aYoungStarterRaisesNothing() {
        let s = Succession(snapshot: squad(starterAge: 24, heirAge: nil),
                           tactic: tactic, horizon: 3)
        #expect(s.openings.isEmpty)
    }

    @Test("주전이 그때 은퇴해 있으면 자리가 빈다")
    func aStarterWhoRetiresOpensTheSlot() {
        let s = Succession(snapshot: squad(starterAge: 38, heirAge: nil),
                           tactic: tactic, horizon: 3)
        #expect(s.openings.count == 1)
        #expect(s.openings.first?.scoreThen == nil)      // 그때 뛰고 있지 않다
        #expect(s.openings.first?.needsSigning == true)  // 물려받을 사람도 없다
    }

    @Test("물려받을 사람이 있으면 영입까지 필요하지는 않다")
    func anHeirMeansNoSigningIsNeeded() {
        let s = Succession(snapshot: squad(starterAge: 38, heirAge: 25),
                           tactic: tactic, horizon: 3)
        #expect(s.openings.count == 1)
        #expect(s.openings.first?.needsSigning == false)
        #expect(s.openings.first?.heir != nil)
    }

    @Test("골키퍼는 필드 플레이어보다 오래 뛴다")
    func keepersLastLonger() {
        // 실제 덤프에서 서른둘 기대 잔여가 골키퍼 3.9년 · 필드 2.5년이었다.
        // 섞어 재면 서른둘 골키퍼가 3년 뒤 은퇴한 것으로 나온다.
        var players = [Player](), id: UInt32 = 1
        for age in 28...40 {
            let keepers = max(3, 40 - (age - 28) * 2)      // 골키퍼는 천천히 줄고
            let outfield = max(1, 40 - (age - 28) * 6)     // 필드는 빨리 준다
            for (n, pos) in [(keepers, Position.gk), (outfield, Position.st)] {
                for _ in 0..<n {
                    var ratings = [Int](repeating: 1, count: 15)
                    ratings[pos.rawValue] = 20
                    players.append(makePlayer(id: id, birthDate: UInt32((2025 - age) << 16 | 100),
                                              positionRatings: ratings))
                    id += 1
                }
            }
        }
        let c = CareerCurve(players: players, today: FMDate(packed: UInt32(2025 << 16 | 100))!)
        #expect(c.expectedRemainingYears(at: 32, group: .gk)
                > c.expectedRemainingYears(at: 32, group: .striker))
    }
}
