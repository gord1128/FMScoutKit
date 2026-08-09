import Testing
import Foundation
@testable import FMScoutKit

@Suite("FM date packing")
struct FMDateTests {
    @Test("Bremer's date of birth round-trips")
    func bremerBirthday() throws {
        // 0x07CD004D was read out of Bremer's player object: year 1997, day 77.
        let d = try #require(FMDate(packed: 0x07CD_004D))
        #expect(d.year == 1997)
        #expect(d.dayOfYear == 77)
        #expect(d.description == "1997-03-18")   // his actual birthday
    }

    @Test("contract expiry lands on FM's standard 30 June")
    func contractExpiry() throws {
        let d = try #require(FMDate(packed: 0x07ED_00B5))
        #expect(d.year == 2029)
        #expect(d.description == "2029-06-30")
    }

    @Test("garbage and unset dates are rejected")
    func rejectsNonsense() {
        #expect(FMDate(packed: 0) == nil)
        #expect(FMDate(packed: 0xFFFF_FFFF) == nil)
        #expect(FMDate(packed: 0x07CD_0000) == nil)   // day 0
        #expect(FMDate(packed: 0x07CD_017C) == nil)   // day 380
    }

    @Test("dates order chronologically")
    func ordering() throws {
        let earlier = try #require(FMDate(packed: 0x07CD_004D))
        let later = try #require(FMDate(packed: 0x07ED_00B5))
        #expect(earlier < later)
    }
}

@Suite("Attribute scale")
struct AttributeTests {
    /// FM stores 1...100 with fifths of a point, so a raw 38 is 7.6 displayed as 8.
    /// Assuming multiples of 5 is what hid half the database during cycle 3.
    @Test("raw values convert to the 1-20 scale FM displays")
    func scale() {
        let p = makePlayer(attributeOverrides: [
            .pace: 100, .stamina: 38, .passing: 23, .finishing: 5, .heading: 0,
        ])
        #expect(p.value(.pace) == 20)
        #expect(p.value(.stamina) == 8)          // 7.6 rounds to 8
        #expect(p.precise(.stamina) == 7.6)
        #expect(p.value(.passing) == 5)          // 4.6 rounds to 5
        #expect(p.value(.finishing) == 1)
        #expect(p.value(.heading) == 1)          // unset floors at 1, never 0
    }

    @Test("attribute indices don't collide with hidden ones or feet")
    func indicesAreDistinct() {
        var seen = Set<Int>()
        for a in Attribute.allCases { #expect(seen.insert(a.rawValue).inserted, "중복 \(a)") }
        for h in HiddenAttribute.allCases { #expect(seen.insert(h.rawValue).inserted, "중복 \(h)") }
        for f in Foot.allCases { #expect(seen.insert(f.rawValue).inserted, "중복 \(f)") }
        #expect(seen.allSatisfy { $0 >= 0 && $0 < 55 })
    }

    @Test("goalkeeping attributes are grouped as such")
    func grouping() {
        #expect(Attribute.reflexes.group == .goalkeeping)
        #expect(Attribute.handling.group == .goalkeeping)
        #expect(Attribute.pace.group == .physical)
        #expect(Attribute.decisions.group == .mental)
        #expect(Attribute.crossing.group == .technical)
    }
}

@Suite("Positions")
struct PositionTests {
    @Test("familiarity bands follow FM's thresholds")
    func bands() {
        #expect(Familiarity(rating: 20) == .natural)
        #expect(Familiarity(rating: 17) == .accomplished)
        #expect(Familiarity(rating: 15) == .competent)
        #expect(Familiarity(rating: 14) == .unconvincing)
        #expect(Familiarity(rating: 0) == .none)
        #expect(Familiarity(rating: 15).isPlayable)
        #expect(!Familiarity(rating: 14).isPlayable)
    }

    @Test("playable positions come back best-first")
    func ordering() {
        var ratings = [Int](repeating: 1, count: 15)
        ratings[Position.dc.rawValue] = 20
        ratings[Position.dl.rawValue] = 16
        ratings[Position.wbl.rawValue] = 15
        ratings[Position.st.rawValue] = 14        // below the threshold
        let p = makePlayer(positionRatings: ratings)
        #expect(p.playablePositions == [.dc, .dl, .wbl])
        #expect(p.bestPosition == .dc)
        #expect(!p.isGoalkeeper)
    }
}

@Suite("Snapshot")
struct SnapshotTests {
    /// A loaned-out player keeps the parent club's contract but loses the shirt number,
    /// which is what separates a squad from a payroll.
    @Test("squad excludes unregistered players, on-the-books keeps them")
    func squadFiltering() {
        let mine = ManagedTeam(manager: "나탈리아 윤", club: "Juventus",
                               league: "이탈리아 세리에 A", teamID: 881)
        let snapshot = Snapshot(me: mine, date: nil, players: [
            makePlayer(id: 1, teamID: 881, squadNumber: 3),
            makePlayer(id: 2, teamID: 881, squadNumber: nil),    // 임대 중
            makePlayer(id: 3, teamID: 902, squadNumber: 9),      // 다른 팀
        ])
        #expect(snapshot.squad.map(\.id) == [1])
        #expect(snapshot.onTheBooks.map(\.id) == [1, 2])
        #expect(snapshot[2]?.squadNumber == nil)
        #expect(snapshot[99] == nil)
    }
}

// ── fixtures ────────────────────────────────────────────────────────────────

func makePlayer(
    id: UInt32 = 1,
    teamID: UInt32 = 881,
    squadNumber: Int? = 10,
    league: String = "이탈리아 세리에 A",
    currentAbility: Int = 150,
    potentialAbility: Int = 170,
    birthDate: UInt32 = 0x07CD_004D,      // 1997-03-18 → 2025 기준 28세
    weeklyWage: Int = 100_000,
    teamKind: TeamKind? = .firstTeam,
    rawAttributeValue: Int = 50,
    attributeOverrides: [Attribute: Int] = [:],
    positionRatings: [Int] = [Int](repeating: 1, count: 15)
) -> Player {
    var attrs = [Int](repeating: rawAttributeValue, count: 55)
    for (a, v) in attributeOverrides { attrs[a.rawValue] = v }
    return Player(
        id: id, firstName: "Test", lastName: "Player", commonName: nil, nationality: "이탈리아",
        currentAbility: currentAbility, potentialAbility: potentialAbility,
        heightCM: 185, condition: 9000,
        currentReputation: 5000, worldReputation: 3000, homeReputation: 6000,
        guideValue: 1_000_000, transferValue: 2_000_000, birthDate: FMDate(packed: birthDate),
        isFemale: false, club: "Juventus", clubCode: "JUV", league: league,
        clubReputation: 8450, teamID: teamID, teamKind: teamKind, weeklyWage: weeklyWage,
        contractExpiry: FMDate(packed: 0x07ED_00B5), squadNumber: squadNumber,
        rawAttributes: attrs, positionRatings: positionRatings,
        personalityValues: [Int](repeating: 12, count: 8)
    )
}
