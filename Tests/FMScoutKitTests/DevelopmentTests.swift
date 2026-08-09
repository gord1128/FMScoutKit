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
        let bench = Benchmark(role: .centralDefender, league: "이탈리아 세리에 A",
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
        #expect(teenager.rating(for: .centralDefender).score
                < veteran.rating(for: .centralDefender).score)

        let found = snap.prospects(maxAge: 23, minimumProjectedPercentile: 0, inSquadOnly: true)
        #expect(found.contains { $0.player.id == 8002 })
        #expect(!found.contains { $0.player.id == 8001 })     // 36세 — too old for the list
        let kid = try! #require(found.first { $0.player.id == 8002 })
        #expect(kid.growth > 0)
        #expect(kid.projected > kid.now)
    }
}
