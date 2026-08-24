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
    transferStatus: TransferStatus = .none,
    rawAttributeValue: Int = 50,
    attributeOverrides: [Attribute: Int] = [:],
    positionRatings: [Int] = [Int](repeating: 1, count: 15),
    season: SeasonStats? = nil,
    traits: [PlayerTrait] = []
) -> Player {
    var attrs = [Int](repeating: rawAttributeValue, count: 55)
    for (a, v) in attributeOverrides { attrs[a.rawValue] = v }
    return Player(
        id: id, firstName: firstName, lastName: lastName, commonName: commonName,
        nationality: nationality,
        currentAbility: currentAbility, potentialAbility: potentialAbility,
        heightCM: 185, matchSharpness: 9000, fatigue: 0, condition: 9500,
        currentReputation: 5000, worldReputation: 3000, homeReputation: 6000,
        guideValue: guideValue, transferValue: 2_000_000, birthDate: FMDate(packed: birthDate),
        isFemale: false, club: club, clubCode: "JUV", league: league,
        clubReputation: clubReputation, clubUid: 680, parentClub: parentClub, teamID: teamID, teamKind: teamKind, squadListConfirmed: squadListConfirmed,
        weeklyWage: weeklyWage,
        contractExpiry: FMDate(packed: contractExpiry), squadNumber: squadNumber,
        transferStatus: transferStatus,
        rawAttributes: attrs, positionRatings: positionRatings,
        personalityValues: [Int](repeating: 12, count: 8),
        traits: traits, internationalCaps: 0, internationalGoals: 0,
        under21Caps: 0, under21Goals: 0, loyaltyBonus: 0, agentFee: 0,
        contractKind: nil, season: season,
        seasonByCompetition: [:], career: nil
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

/// 관심 선수 목록을 지우는 규칙.
///
/// 규칙이 화면에 있으면 시험할 데가 없어서 여기 둔다 — 앱에는 테스트 타깃이 없다.
@Suite("관심 선수 목록 삭제")
struct ShortlistDeletionTests {
    private func lists(_ names: String...) -> [Shortlist] {
        names.map { Shortlist(name: $0, entries: [Shortlist.Entry(playerID: 1)]) }
    }

    /// `ShortlistStore.load()`가 목록이 없으면 기본 목록을 만들어 돌려준다. 마지막 하나를
    /// 지울 수 있게 두면, 목록은 그대로 서 있는데 담아 둔 선수만 사라진다.
    @Test("마지막 하나는 지워지지 않는다")
    func keepsTheLastOne() {
        let one = lists("관심 선수")
        #expect(!one.canDeleteShortlist)
        let after = one.removingShortlist(one[0].id, active: one[0].id)
        #expect(after.lists.count == 1)
        #expect(after.active == one[0].id)
        // 저장소가 세우는 불변식과 같은 말이어야 한다.
        #expect(!ShortlistStore(url: URL(fileURLWithPath: "/dev/null/없음")).load().isEmpty)
    }

    @Test("보고 있던 목록을 지우면 그 자리를 메운 목록으로 옮겨 간다")
    func movesToTheReplacement() {
        let l = lists("가", "나", "다")
        let after = l.removingShortlist(l[0].id, active: l[0].id)
        #expect(after.lists.map(\.name) == ["나", "다"])
        #expect(after.active == l[1].id)          // 첫 자리를 메운 '나'
    }

    @Test("마지막 자리를 지우면 그 앞으로 옮겨 간다")
    func movesBackFromTheEnd() {
        let l = lists("가", "나", "다")
        let after = l.removingShortlist(l[2].id, active: l[2].id)
        #expect(after.lists.map(\.name) == ["가", "나"])
        #expect(after.active == l[1].id)
    }

    @Test("보고 있지 않던 목록을 지우면 보던 자리는 그대로다")
    func leavesTheSelectionAlone() {
        let l = lists("가", "나", "다")
        let after = l.removingShortlist(l[1].id, active: l[0].id)
        #expect(after.lists.map(\.name) == ["가", "다"])
        #expect(after.active == l[0].id)
    }

    @Test("없는 목록을 지우라고 하면 아무 일도 없다")
    func ignoresUnknown() {
        let l = lists("가", "나")
        let after = l.removingShortlist(UUID(), active: l[0].id)
        #expect(after.lists.count == 2)
        #expect(after.active == l[0].id)
    }
}

/// 지운 뒤 저장까지 도는지. 규칙만 맞고 저장이 빠지면, 앱을 껐다 켤 때 지운 목록이
/// 되살아난다 — 화면에서는 지워진 것처럼 보이므로 알아채기까지 오래 걸린다.
@Suite("관심 선수 목록 저장")
struct ShortlistStoreRoundTripTests {
    /// **실제 사용자 파일은 건드리지 않는다.** 늘 새 임시 폴더에 쓴다.
    private func temporaryStore() -> ShortlistStore {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fmscout-test-\(UUID().uuidString)")
        return ShortlistStore(url: dir.appendingPathComponent("shortlists.json"))
    }

    @Test("지우고 저장하면 다시 읽어도 지워져 있다")
    func deletionSurvivesAReload() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.url.deletingLastPathComponent()) }

        let kept = Shortlist(name: "지키는 목록")
        let doomed = Shortlist(name: "지울 목록", entries: [Shortlist.Entry(playerID: 7)])
        try store.save([kept, doomed])
        #expect(store.load().count == 2)

        let after = store.load().removingShortlist(doomed.id, active: doomed.id)
        try store.save(after.lists)

        let reloaded = store.load()
        #expect(reloaded.map(\.name) == ["지키는 목록"])
        #expect(after.active == kept.id)
    }

    @Test("빈 배열을 저장해도 다음에 열면 목록 하나는 있다")
    func neverLoadsNothing() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.url.deletingLastPathComponent()) }
        try store.save([])
        #expect(store.load().count == 1)
        #expect(!store.load().canDeleteShortlist)
    }
}

/// 목록이 여럿일 때 선수를 담고 빼는 규칙.
@Suite("관심 선수 담기")
struct ShortlistMembershipTests {
    private func two() -> [Shortlist] {
        [Shortlist(name: "왼발 윙어"), Shortlist(name: "계약 만료 노림")]
    }

    /// 이름이 목록을 가리키는 유일한 표시다. 같은 이름이 둘이면, 담을 목록을 고르는
    /// 메뉴에서 어느 쪽을 누르는 것인지 알 수 없다.
    @Test("목록 이름은 겹치지 않는다")
    func namesNeverCollide() {
        var l = [Shortlist]()
        #expect(l.uniqueShortlistName("") == "새 목록")
        l.append(Shortlist(name: "새 목록"))
        #expect(l.uniqueShortlistName("") == "새 목록 2")
        l.append(Shortlist(name: "새 목록 2"))
        #expect(l.uniqueShortlistName("") == "새 목록 3")
        #expect(l.uniqueShortlistName("왼발 윙어") == "왼발 윙어")
        #expect(l.uniqueShortlistName("  새 목록  ") == "새 목록 3")   // 앞뒤 공백은 이름이 아니다
    }

    @Test("찍은 목록에만 담긴다")
    func addsToTheNamedListOnly() {
        let l = two()
        let after = l.togglingShortlist(7, in: l[1].id)
        #expect(after[0].entries.isEmpty)
        #expect(after[1].entries.map(\.playerID) == [7])
        #expect(after.containing(7).map(\.name) == ["계약 만료 노림"])
    }

    /// 옮기는 것이 아니라 담는 것이다. 한 선수가 두 목록에 있는 것은 모순이 아니다.
    @Test("한 선수가 여러 목록에 담길 수 있다")
    func belongsToMany() {
        var l = two()
        l = l.togglingShortlist(7, in: l[0].id)
        l = l.togglingShortlist(7, in: l[1].id)
        #expect(l.containing(7).count == 2)
    }

    @Test("다시 누르면 그 목록에서만 빠진다")
    func removesFromOneOnly() {
        var l = two()
        l = l.togglingShortlist(7, in: l[0].id)
        l = l.togglingShortlist(7, in: l[1].id)
        l = l.togglingShortlist(7, in: l[0].id)
        #expect(l.containing(7).map(\.name) == ["계약 만료 노림"])
    }

    /// 같은 선수가 한 목록에 두 줄로 서면 개수도 이적 가치 합계도 두 번 세어진다.
    @Test("같은 선수가 한 목록에 두 번 담기지 않는다")
    func neverDuplicates() {
        var l = [Shortlist(name: "하나", entries: [Shortlist.Entry(playerID: 7)])]
        l = l.togglingShortlist(7, in: l[0].id)   // 빠지고
        l = l.togglingShortlist(7, in: l[0].id)   // 다시 담기고
        #expect(l[0].entries.count == 1)
    }

    @Test("없는 목록을 찍으면 아무 일도 없다")
    func ignoresUnknownList() {
        let l = two()
        #expect(l.togglingShortlist(7, in: UUID()).allSatisfy { $0.entries.isEmpty })
    }

    /// 목록을 지우면 거기 담겼던 선수는 함께 사라지지만, 다른 목록에 있던 것은 남는다.
    /// 확인창이 사용자에게 약속하는 내용이다.
    @Test("목록을 지워도 다른 목록에 담긴 것은 남는다")
    func deletingKeepsTheOtherCopy() {
        var l = two()
        l = l.togglingShortlist(7, in: l[0].id)
        l = l.togglingShortlist(7, in: l[1].id)
        let after = l.removingShortlist(l[0].id, active: l[0].id)
        #expect(after.lists.containing(7).map(\.name) == ["계약 만료 노림"])
    }
}
