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
    /// Membership is by team, not by shirt number. A player loaned *in* holds no number and
    /// his contract names another club, yet he is available to pick; an academy player may hold
    /// a number and is not. Shirt numbers answer neither question.
    @Test("squad is the first team, academy and outsiders are not")
    func squadFiltering() {
        let mine = ManagedTeam(manager: "나탈리아 윤", club: "Juventus",
                               league: "이탈리아 세리에 A", teamID: 881)
        let snapshot = Snapshot(me: mine, date: nil, players: [
            makePlayer(id: 1, teamID: 881, squadNumber: 3),
            makePlayer(id: 2, teamID: 881, squadNumber: nil),          // 임대 영입 — 등번호 없음
            makePlayer(id: 3, teamID: 17244, squadNumber: 9,
                       teamKind: .reserves),                            // 넥스트젠
            makePlayer(id: 4, teamID: 33891, squadNumber: 44,
                       teamKind: .youth(18)),                           // U20
            makePlayer(id: 5, teamID: 902, squadNumber: 9,
                       club: "Inter"),                                  // 남의 팀
        ])
        #expect(snapshot.squad.map(\.id) == [1, 2])
        #expect(snapshot.academy.map(\.id) == [3, 4])
        #expect(snapshot.atTheClub.map(\.id) == [1, 2, 3, 4])
        #expect(snapshot[99] == nil)
    }
}

// ── fixtures ────────────────────────────────────────────────────────────────

func makePlayer(
    id: UInt32 = 1,
    firstName: String = "Test",
    lastName: String = "Player",
    commonName: String? = nil,
    teamID: UInt32 = 881,
    squadNumber: Int? = 10,
    league: String = "이탈리아 세리에 A",
    nationality: String = "이탈리아",
    club: String = "Juventus",
    clubReputation: Int = 8450,
    parentClub: String? = nil,
    currentAbility: Int = 150,
    potentialAbility: Int = 170,
    birthDate: UInt32 = 0x07CD_004D,      // 1997-03-18 → 2025 기준 28세
    weeklyWage: Int = 100_000,
    guideValue: Int = 1_000_000,
    contractExpiry: UInt32 = 0x07ED_00B5,
    teamKind: TeamKind? = .firstTeam,
    squadListConfirmed: Bool? = nil,
    rawAttributeValue: Int = 50,
    attributeOverrides: [Attribute: Int] = [:],
    positionRatings: [Int] = [Int](repeating: 1, count: 15)
) -> Player {
    var attrs = [Int](repeating: rawAttributeValue, count: 55)
    for (a, v) in attributeOverrides { attrs[a.rawValue] = v }
    return Player(
        id: id, firstName: firstName, lastName: lastName, commonName: commonName,
        nationality: nationality,
        currentAbility: currentAbility, potentialAbility: potentialAbility,
        heightCM: 185, condition: 9000,
        currentReputation: 5000, worldReputation: 3000, homeReputation: 6000,
        guideValue: guideValue, transferValue: 2_000_000, birthDate: FMDate(packed: birthDate),
        isFemale: false, club: club, clubCode: "JUV", league: league,
        clubReputation: clubReputation, parentClub: parentClub, teamID: teamID, teamKind: teamKind, squadListConfirmed: squadListConfirmed,
        weeklyWage: weeklyWage,
        contractExpiry: FMDate(packed: contractExpiry), squadNumber: squadNumber,
        rawAttributes: attrs, positionRatings: positionRatings,
        personalityValues: [Int](repeating: 12, count: 8)
    )
}


@Suite("이름 검색")
struct NameSearchTests {
    /// 한글화 툴을 돌린 세이브는 first/last가 라틴이고 common이 한글이다. 한 필드만 보면
    /// 두 스크립트 중 정확히 하나에서만 검색이 된다.
    @Test("같은 선수를 한글로도 라틴으로도 찾는다")
    func bothScripts() {
        let bremer = makePlayer(id: 1, firstName: "Gleison Bremer",
                                lastName: "Silva Nascimento", commonName: "글레이송 브레메르")
        #expect(bremer.matchesName("bremer"))
        #expect(bremer.matchesName("Bremer"))
        #expect(bremer.matchesName("브레메르"))
        #expect(bremer.matchesName("글레이송"))
        #expect(bremer.matchesName("Silva"))
        #expect(!bremer.matchesName("locatelli"))
        #expect(!bremer.matchesName(""))
        #expect(!bremer.matchesName("   "))
    }

    /// ı는 i에 점을 뺀 글자가 아니라 별개 글자라 발음부호 접기로는 안 잡힌다.
    /// 이걸 놓치면 "yildiz"로는 케난 일디즈를 영원히 못 찾는다.
    @Test("발음부호와 독립 글자를 접는다")
    func folding() {
        // FM은 이름을 항상 쪼개지 않는다 — 일디즈는 first에 다 들어가고 last가 빈다.
        let yildiz = makePlayer(id: 2, firstName: "Kenan Yıldız", lastName: "",
                                commonName: "케난 일디즈")
        #expect(yildiz.matchesName("yildiz"))
        #expect(yildiz.matchesName("Yıldız"))
        #expect(yildiz.matchesName("일디즈"))
        #expect(yildiz.matchesName("kenan"))

        let vlahovic = makePlayer(id: 3, firstName: "Dušan", lastName: "Vlahović",
                                  commonName: "두샨 블라호비치")
        #expect(vlahovic.matchesName("vlahovic"))
        #expect(vlahovic.matchesName("Dusan"))
        #expect(vlahovic.matchesName("블라호비치"))

        #expect(Player.searchFold("Ødegaard") == "odegaard")
        #expect(Player.searchFold("Conceição") == "conceicao")
        // 한글은 그대로 통과해야 한다 — 접기가 자모를 건드리면 검색이 깨진다.
        #expect(Player.searchFold("브레메르") == "브레메르")
    }

    /// 동명이인은 실제로 흔하다. 이름으로 한 명을 단정했다가 엉뚱한 선수를 보고한 적이 있어
    /// 검색은 반드시 목록을 돌려주고, 확정은 UID로 한다.
    @Test("동명이인은 전부 돌려준다")
    func namesakes() {
        let a = makePlayer(id: 10, lastName: "Conceição", commonName: "프란시스쿠 콘세이상",
                           currentAbility: 152)
        let b = makePlayer(id: 11, lastName: "Conceição", commonName: "마르셀루 콘세이상",
                           currentAbility: 122)
        let snap = Snapshot(me: ManagedTeam(manager: "t", club: "Juventus",
                                            league: "이탈리아 세리에 A", teamID: 881),
                            date: nil, players: [a, b])
        let hits = snap.find(name: "콘세이상")
        #expect(hits.count == 2)
        #expect(hits.first?.id == 10)          // 능력치 순
        #expect(snap.findOne(name: "콘세이상") == nil)
        #expect(snap.findOne(name: "프란시스쿠")?.id == 10)
    }
}

@Suite("금액 센티널")
struct GuideValueSentinelTests {

    private func dump(gv: UInt32) -> Data {
        Data("""
        {
        "my":{"manager":"나","club":"Juventus","league":"세리에 A","team":881,"date":132723393},
        "players":[{"uid":1,"first":"A","last":"B","common":"","nat":"","ca":69,"pa":80,
        "h":180,"cond":9000,"rep":100,"wrep":100,"hrep":100,"gv":\(gv),"xv":4294967295,
        "dob":129171000,"pers":[12,12,12,12,12,12,12,12],"at":[\(Array(repeating: "50", count: 55).joined(separator: ","))],
        "po":[\(Array(repeating: "10", count: 15).joined(separator: ","))],
        "club":"X","code":"X","lg":"L","clubrep":100,"team":9,"tt":0,"sq":5,
        "wage":1000,"exp":132723393,"cflag":0,"fem":0,"sw":0}]
        }
        """.utf8)
    }

    private func load(_ data: Data) throws -> Player {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("gv-\(UUID().uuidString).json")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try DumpLoader.load(from: url).players[0]
    }

    @Test("3억 고정값은 가격이 아니라 '가격 없음'이다")
    func theFlatThreeHundredMillionIsNotAPrice() throws {
        // 이 세이브에서 2,862명이 이 값을 달고 있고 그중엔 CA 69짜리도 있다.
        #expect(try load(dump(gv: 300_000_000)).guideValue == 0)
        #expect(try load(dump(gv: .max)).guideValue == 0)
        #expect(try load(dump(gv: 47_716_667)).guideValue == 47_716_667)
    }
}
