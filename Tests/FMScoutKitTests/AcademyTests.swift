import Testing
@testable import FMScoutKit

/// 아래 팀(리저브·유스)과, 강한 자리에서도 후보를 내놓는 추천 사다리.
///
/// 둘 다 같은 증상에서 나왔다 — **없는 것이 아니라 안 보고 있었던 것.** 그래서 여기 테스트는
/// 대부분 "무엇이 나오는가"가 아니라 **경계가 그대로 있는가**를 본다: 유스를 켜지 않았을 때는
/// 예전과 한 명도 다르지 않아야 하고, 기준선을 낮춰 찾은 선수가 "즉시 전력"으로 불려서는
/// 안 되고, 연 단위를 모르는 값에 연차가 붙어서는 안 된다.

private let team = ManagedTeam(manager: "나", club: "Juventus",
                               league: "이탈리아 세리에 A", teamID: 881)
private let today = FMDate(packed: 0x07EA_00C8)!      // 2026년 200일

/// 이 자리를 소화하는 선수. `ability`가 곧 이 자리 점수의 크기다.
private func at(_ position: Position, id: UInt32, ability: Int, potential: Int? = nil,
                age: Int, teamID: UInt32 = 881, kind: TeamKind? = .firstTeam,
                squadNumber: Int? = 10, club: String = "Juventus",
                clubReputation: Int = 8450) -> Player {
    var ratings = [Int](repeating: 1, count: 15)
    ratings[position.rawValue] = 20
    return makePlayer(id: id, lastName: "P\(id)", teamID: teamID, squadNumber: squadNumber,
                      club: club, clubReputation: clubReputation,
                      currentAbility: ability, potentialAbility: potential ?? ability,
                      birthDate: UInt32((2026 - age) << 16 | 100),
                      teamKind: kind, rawAttributeValue: ability / 3,
                      positionRatings: ratings)
}

@Suite("아래 팀")
struct AcademyTests {

    /// 팀 유형 숫자로 U-나이를 지어내지 않는다. 실측: 이 값은 10이 중위 20세, 11·12가 17세,
    /// 18이 19세다 — 숫자를 나이로 읽으면 반드시 틀린다.
    @Test("팀 이름을 나이 범위로 만들고, U21·U18이라 쓰지 않는다")
    func labelsFromAges() {
        var players = [at(.dc, id: 1, ability: 150, age: 27)]
        for i in 0..<10 {
            players.append(at(.dc, id: 100 + UInt32(i), ability: 60, age: 17,
                              teamID: 5000, kind: .youth(11), squadNumber: nil))
        }
        let snap = Snapshot(me: team, date: today, players: players)
        let side = snap.academySides.first

        #expect(side?.players.count == 10)
        #expect(side?.label == "유스 · 17세")
        #expect(side?.label.contains("U21") == false)
        #expect(side?.label.contains("U18") == false)
    }

    /// 서른두 살 골키퍼 하나가 어린 팀에 등록돼 있어서 이름이 "유스 · 17~32세"가 됐다.
    /// 이름은 팀을 구분하려고 붙이는 것이라 대표 범위가 맞고, 명단에는 그대로 남아야 한다.
    @Test("나이가 튀는 한 명이 팀 이름을 망치지 않는다")
    func outlierDoesNotStretchTheLabel() {
        var players = [at(.dc, id: 1, ability: 150, age: 27)]
        for i in 0..<19 {
            players.append(at(.dc, id: 200 + UInt32(i), ability: 60, age: 17 + (i % 4),
                              teamID: 5000, kind: .youth(10), squadNumber: nil))
        }
        players.append(at(.gk, id: 999, ability: 140, age: 32,
                          teamID: 5000, kind: .youth(10), squadNumber: nil))
        let snap = Snapshot(me: team, date: today, players: players)
        let side = snap.academySides.first

        #expect(side?.ageRange == 17...32)                 // 사실은 그대로 남는다
        #expect(side?.typicalAgeRange?.upperBound ?? 99 <= 20)
        #expect(side?.label.contains("32") == false)
        #expect(side?.players.contains { $0.player.id == 999 } == true)
    }

    /// 기준선은 주전이 아니라 주전 다음이다. 주전을 기준으로 하면 우리 주전이 리그 최상위인
    /// 자리에서는 아무도 걸리지 않아, 목록이 언제나 비게 된다.
    @Test("1군에 낄 수준인지를 주전 다음과 견준다")
    func readinessUsesTheDepthBar() {
        let players = [
            at(.dc, id: 1, ability: 170, age: 27),          // 주전
            at(.dc, id: 2, ability: 120, age: 26),          // 주전 다음
            at(.dc, id: 10, ability: 140, age: 19, teamID: 5000,
               kind: .youth(10), squadNumber: nil),         // 주전 다음보다 낫다
            at(.dc, id: 11, ability: 50, potential: 55, age: 17, teamID: 5000,
               kind: .youth(10), squadNumber: nil),         // 성장해도 못 미친다
        ]
        let snap = Snapshot(me: team, date: today, players: players)
        let byID = Dictionary(uniqueKeysWithValues: snap.academySides
            .flatMap(\.players).map { ($0.player.id, $0) })

        #expect(byID[10]?.readiness == .now)
        #expect(byID[11]?.readiness == .notSoon)
        #expect(snap.promotionCandidates.map(\.player.id) == [10])
    }

    /// 연차는 창이 실제로 뜻을 가질 때만 붙는다. 여섯 해 안에 기준선에 닿지 못하면 해를
    /// 말하지 않고 "성장 후"라고만 한다 — 열여섯 살의 성장은 여덟아홉 해에 걸쳐 끝난다.
    @Test("여섯 해 밖의 유망주에게 연차를 붙이지 않는다")
    func neverClaimsAYear() {
        // 성장 곡선은 리그 전체에서 만들어진다 — 선수 셋만 넣으면 읽을 기울기가 없어
        // 성장이 0으로 나온다. 그건 제품이 아니라 준비물의 문제다.
        var players = [Player]()
        var uid: UInt32 = 1000
        for ability in stride(from: 70, through: 190, by: 5) {
            for _ in 0..<30 {
                players.append(at(.st, id: uid, ability: ability, age: 26,
                                  teamID: 902, squadNumber: Int(uid % 90) + 1,
                                  club: "Inter", clubReputation: 8000))
                uid += 1
            }
        }
        players += [
            at(.st, id: 1, ability: 160, age: 27),
            at(.st, id: 2, ability: 100, age: 25),
            at(.st, id: 10, ability: 60, potential: 175, age: 16, teamID: 5000,
               kind: .youth(12), squadNumber: nil),
        ]
        let snap = Snapshot(me: team, date: today, players: players)
        guard let kid = snap.academySides.flatMap(\.players).first(where: { $0.player.id == 10 })
        else { return #expect(Bool(false), "유망주가 목록에 없다") }

        #expect(kid.grown > kid.score)
        // 열여섯 살이 스물다섯 언저리에나 닿을 기준선이라, 여섯 해 창 안에서는 못 넘는다.
        #expect(kid.readiness == .afterGrowth)
        #expect(kid.readyIn == nil)
        #expect(kid.verdict == "성장 후 1군 수준")
        #expect(kid.verdict.contains("년 뒤") == false)
    }

    /// 연차가 창을 실제로 뜻하게 된 뒤에야 이 값이 의미를 갖는다. 예전에는 스물셋 이하에서
    /// 몇 해를 묻든 성장 완료 시점이 나와서, 오늘 못 미치는 유망주는 **언제나** `readyIn == 0`
    /// 이거나 `nil`이었다 — 둘 사이가 없었다.
    @Test("가까운 유망주에게는 몇 해 뒤인지 말한다")
    func saysTheYearWhenItMeansOne() {
        var players = [Player]()
        var uid: UInt32 = 1000
        for ability in stride(from: 70, through: 190, by: 5) {
            for _ in 0..<30 {
                players.append(at(.st, id: uid, ability: ability, age: 26,
                                  teamID: 902, squadNumber: Int(uid % 90) + 1,
                                  club: "Inter", clubReputation: 8000))
                uid += 1
            }
        }
        players += [
            at(.st, id: 1, ability: 170, age: 27),
            at(.st, id: 2, ability: 120, age: 25),           // 기준선
            at(.st, id: 10, ability: 112, potential: 180, age: 20, teamID: 5000,
               kind: .youth(10), squadNumber: nil),
        ]
        let snap = Snapshot(me: team, date: today, players: players)
        guard let kid = snap.academySides.flatMap(\.players).first(where: { $0.player.id == 10 })
        else { return #expect(Bool(false), "유망주가 목록에 없다") }

        #expect(kid.readyIn != nil)
        #expect((kid.readyIn ?? 0) > 0)                        // 오늘은 아니다
        #expect(kid.verdict == "\(kid.readyIn ?? 0)년 뒤 1군 수준")
    }

    /// 유스는 등번호가 없다(우리 33명 중 28명). 등번호를 조건으로 두면 켜도 안 나온다.
    @Test("검색은 켜야 유스를 보고, 껐을 때는 한 명도 달라지지 않는다")
    func searchGate() {
        var players = [Player]()
        for i in 0..<30 {                                    // 남의 1군
            players.append(at(.dc, id: 300 + UInt32(i), ability: 120 + i, age: 25,
                              teamID: 902, squadNumber: i + 1, club: "Inter",
                              clubReputation: 8000))
        }
        players.append(at(.dc, id: 700, ability: 130, age: 18, teamID: 903,
                          kind: .youth(11), squadNumber: nil, club: "Inter",
                          clubReputation: 8000))
        let snap = Snapshot(me: team, date: today, players: players)

        var query = PlayerQuery()
        query.positions = [.dc]
        let without = snap.search(query, limit: 100)
        query.includeYouth = true
        let with = snap.search(query, limit: 100)

        #expect(without.contains { $0.player.id == 700 } == false)
        #expect(with.contains { $0.player.id == 700 } == true)
        // 켠 것은 더 보태기만 해야 한다 — 1군 결과가 하나라도 바뀌면 경계를 잘못 옮긴 것이다.
        #expect(with.filter { $0.player.id != 700 }.map(\.player.id) == without.map(\.player.id))
        #expect(query.tokens.contains("유스 포함"))
    }
}

@Suite("추천 사다리")
struct RecommendationLadderTests {

    /// 우리 주전이 최상위면 "우리 이하 명성 클럽에서 우리 최고보다 나은 선수"는 **반드시**
    /// 빈다. 실측(뉴캐슬, 2026-09-15): 공격형 미드와 오른쪽 수비가 그래서 후보 0명이었고,
    /// 화면에는 "찾지 못함"만 남았다. 그건 검색 실패가 아니라 좋은 소식이다.
    @Test("강한 자리에서 빈손으로 끝나지 않는다")
    func strongPositionStillAnswers() {
        var players = [
            at(.dc, id: 1, ability: 175, age: 27),           // 우리 주전 — 최상위
            at(.dc, id: 2, ability: 110, age: 24),           // 주전 다음 — 얇다
        ]
        // 우리보다 큰 클럽에만 더 나은 선수가 있다.
        players.append(at(.dc, id: 50, ability: 185, age: 26, teamID: 902,
                          squadNumber: 4, club: "Real Madrid", clubReputation: 9500))
        // 우리 이하 클럽에는 주전 다음보다 나은 선수만 있다.
        players.append(at(.dc, id: 60, ability: 140, age: 25, teamID: 903,
                          squadNumber: 5, club: "Bologna", clubReputation: 7000))
        let snap = Snapshot(me: team, date: today, players: players)

        // 예전 동작: 첫 조건은 여전히 비어야 한다. 바뀐 것은 그 뒤에 하는 일이다.
        #expect(snap.candidates(for: .dc).isEmpty)

        let found = snap.recommendations(for: .dc)
        #expect(!found.targets.isEmpty)
        #expect(found.widenedToBiggerClubs)
        #expect(found.targets.contains { $0.player.id == 50 })
    }

    /// 기준선을 낮춰 찾은 선수는 주전을 바꾸는 영입이 아니다. 그 선수가 "즉시 전력"으로
    /// 나오면 화면에서 같은 말이 두 뜻이 된다.
    @Test("기준선을 낮춰 찾은 선수를 즉시 전력이라 부르지 않는다")
    func loweredBarIsLabelledDepth() {
        let players = [
            at(.st, id: 1, ability: 180, age: 26),           // 아무도 못 넘는 주전
            at(.st, id: 2, ability: 90, age: 30),            // 주전 다음
            at(.st, id: 70, ability: 130, age: 27, teamID: 902,
               squadNumber: 9, club: "Bologna", clubReputation: 7000),
        ]
        let snap = Snapshot(me: team, date: today, players: players)
        let found = snap.recommendations(for: .st)

        #expect(found.loweredToDepth)
        let target = found.targets.first { $0.player.id == 70 }
        #expect(target?.fitness == .depth)
        #expect(target?.fitness.koreanName == "로테이션")
        // 개선 폭은 낮춘 기준선이 아니라 우리 최고와의 차이다 — 음수여야 맞다.
        #expect((target?.improvement ?? 0) < 0)
    }

    /// 유스를 켜지 않은 후보 검색은 예전과 완전히 같아야 한다. 이 풀은 3만 명이고 대부분
    /// 열여섯·열일곱 살이라, 새어 들어오면 모든 자리의 목록이 미성년자로 덮인다.
    @Test("후보 검색은 기본값에서 아래 팀을 보지 않는다")
    func candidatesExcludeYouthByDefault() {
        let players = [
            at(.mc, id: 1, ability: 100, age: 27),
            at(.mc, id: 80, ability: 170, age: 18, teamID: 903,
               kind: .youth(11), squadNumber: nil, club: "Inter", clubReputation: 7000),
        ]
        let snap = Snapshot(me: team, date: today, players: players)

        #expect(snap.candidates(for: .mc).isEmpty)
        #expect(snap.candidates(for: .mc, includeYouth: true)
            .contains { $0.player.id == 80 })
    }
}
