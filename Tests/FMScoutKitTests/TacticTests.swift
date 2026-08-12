import Testing
import Foundation
@testable import FMScoutKit

/// 피치 위 좌표는 국면마다 따로 산다. 공격에서 토큰을 옮겼다고 수비 형태가 따라 움직이면
/// 사용자가 짜 둔 블록이 소리 없이 무너진다.
@Suite("전술 좌표")
struct TacticLayoutTests {

    private var tactic: Tactic { Tactic.preset("4-2-3-1")! }

    @Test("공격 좌표를 옮겨도 수비 좌표는 그대로다")
    func phasesAreIndependent() {
        var t = tactic
        let defendBefore = t.layout(in: .outOfPossession)
        t.slots[10].setSpot(Tactic.Spot(x: 60, y: 20), in: .inPossession)

        #expect(t.layout(in: .inPossession)[10] == Tactic.Spot(x: 60, y: 20))
        #expect(t.layout(in: .outOfPossession) == defendBefore)

        // 반대쪽도 마찬가지여야 한다.
        let attackNow = t.layout(in: .inPossession)
        t.slots[10].setSpot(Tactic.Spot(x: 30, y: 70), in: .outOfPossession)
        #expect(t.layout(in: .inPossession) == attackNow)
        #expect(t.layout(in: .outOfPossession)[10] == Tactic.Spot(x: 30, y: 70))
    }

    @Test("피치 밖으로 끌어도 안에서 멈춘다")
    func clamping() {
        var t = tactic
        t.slots[0].setSpot(Tactic.Spot(x: -40, y: 220), in: .inPossession)
        let s = t.layout(in: .inPossession)[0]
        #expect(s.x == Tactic.Spot.xRange.lowerBound)
        #expect(s.y == Tactic.Spot.yRange.upperBound)
    }

    /// 수비 자리를 안 적었으면 공격 자리를 골문 쪽으로 당겨서 만든다. 새로 뽑지 않는
    /// 이유는 옆으로 미끄러지지 않게 하기 위해서다 — 왼쪽 선수는 왼쪽에 남아야 한다.
    @Test("수비 기본 자리는 공격 자리를 골문 쪽으로 당긴 것이다")
    func defendDefaultsPullBack() {
        let t = tactic
        let attack = t.layout(in: .inPossession)
        let defend = t.layout(in: .outOfPossession)
        for i in t.slots.indices {
            // 자기 쪽에 남는다. 겹치지 않으려고 세로로 조금 벌리기는 하지만, 왼쪽 선수가
            // 오른쪽으로 건너가지는 않는다.
            #expect(abs(defend[i].y - attack[i].y) <= 8)
            if t.slots[i].position != .gk {
                #expect(defend[i].x < attack[i].x)
            }
        }
        // 골키퍼는 예외다. 스위퍼 키퍼는 공을 가졌을 때 앞으로 나온다.
        #expect(defend[0].x == 6)
    }

    /// 같은 포지션이 둘 이상이면 한 점에 포개진다. 프리셋은 좌표를 직접 들고 있으니
    /// 좌표 없는 전술로 확인한다.
    @Test("좌표가 없으면 같은 포지션끼리 세로로 펼친다")
    func autoLayoutSpreadsDuplicates() {
        let t = Tactic(name: "직접 만든 것", slots: [
            .init(position: .gk, roleID: "goalkeeper"),
            .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "centreBack"),
        ])
        let spots = t.layout(in: .inPossession)
        let ys = spots[1...3].map(\.y)
        #expect(Set(ys).count == 3)
        #expect(ys == ys.sorted())
        #expect(Set(spots[1...3].map(\.x)).count == 1)   // 같은 줄에 선다
    }

    /// 이름표는 배지보다 훨씬 넓다. 배지 둘이 안 닿아도 이름 둘은 서로를 지운다.
    ///
    /// 특히 수비 국면이 위험하다. 자리를 골문 쪽으로 당기면 가로 간격까지 같이 줄어들어서,
    /// 공격 형태에서 멀쩡히 떨어져 있던 센터백과 수비형 미드가 붙어 버린다.
    @Test("어떤 형태에서도 두 자리가 겹치지 않는다")
    func layoutsNeverOverlap() {
        func check(_ t: Tactic, _ what: String) {
            for phase in Role.Phase.allCases {
                let spots = t.layout(in: phase)
                for i in spots.indices {
                    for j in spots.indices where j > i {
                        let close = abs(spots[i].x - spots[j].x) < 13
                            && abs(spots[i].y - spots[j].y) < 12
                        #expect(!close, "\(what) \(phase) 에서 \(i)번과 \(j)번이 겹친다")
                    }
                }
            }
        }
        // 좌표를 들고 있는 프리셋 그대로.
        for preset in Tactic.presets { check(preset, preset.name) }
        // 좌표가 없어 표에서 만들어 낼 때도.
        for preset in Tactic.presets {
            var bare = preset
            for i in bare.slots.indices { bare.slots[i].spot = nil; bare.slots[i].oopSpot = nil }
            check(bare, "\(preset.name)(좌표 없음)")
        }
    }

    /// 좌표를 붙이기 전에 저장한 전술이 표 배치로 그려지면 형태가 프리셋과 달라진다.
    @Test("좌표 없던 저장본은 이름이 같은 프리셋의 형태를 물려받는다")
    func oldSavesAdoptThePresetShape() {
        var old = Tactic(name: "4-2-3-1", slots: Tactic.preset("4-2-3-1")!.slots.map {
            var s = $0; s.spot = nil; s.oopSpot = nil; return s
        })
        old.adoptPresetLayoutIfUnplaced()
        #expect(old.layout(in: .inPossession) == Tactic.preset("4-2-3-1")!.layout(in: .inPossession))

        // 한 번이라도 옮긴 전술은 건드리지 않는다.
        var moved = old
        moved.slots[0].spot = Tactic.Spot(x: 50, y: 50)
        var check = moved
        check.adoptPresetLayoutIfUnplaced()
        #expect(check.slots[0].spot == Tactic.Spot(x: 50, y: 50))
    }

    @Test("형태 초기화는 프리셋 자리로 돌아가고 역할은 건드리지 않는다")
    func resetRestoresTheSeed() {
        var t = tactic
        t.slots[10].roleID = "targetForward"
        t.slots[10].setSpot(Tactic.Spot(x: 50, y: 50), in: .inPossession)
        #expect(t.hasMovedSlots())

        t.resetLayout()
        #expect(!t.hasMovedSlots())
        #expect(t.layout(in: .inPossession) == tactic.layout(in: .inPossession))
        #expect(t.slots[10].roleID == "targetForward")
    }

    /// 형태 이름은 좌표가 아니라 자리의 줄에서 센다. 축구가 부르는 이름을 따른다.
    @Test("프리셋마다 자기 형태 이름이 나온다")
    func shapeNames() {
        #expect(Tactic.preset("4-2-3-1")?.shape(in: .inPossession) == "4-2-3-1")
        #expect(Tactic.preset("4-4-2")?.shape(in: .inPossession) == "4-4-2")
        // 2선이 양 날개뿐이면 최전방과 한 줄이다 — 4-3-2-1이라 적으면 아무도 모른다.
        #expect(Tactic.preset("4-3-3")?.shape(in: .inPossession) == "4-3-3")
        // 윙백은 공을 가지면 미드필드에 서고, 잃으면 수비로 돌아온다.
        #expect(Tactic.preset("3-5-2")?.shape(in: .inPossession) == "3-4-1-2")
        #expect(Tactic.preset("3-5-2")?.shape(in: .outOfPossession) == "5-2-1-2")
    }

    /// 수비 시 자리를 적으면 블록 이름이 그것을 따라간다.
    @Test("수비 시 자리를 내리면 수비 형태 이름이 바뀐다")
    func defendShapeFollowsOverrides() {
        var t = Tactic.preset("4-3-3")!
        for i in t.slots.indices {
            if t.slots[i].position == .aml { t.slots[i].oopPosition = .ml }
            if t.slots[i].position == .amr { t.slots[i].oopPosition = .mr }
        }
        #expect(t.shape(in: .outOfPossession) == "4-5-1")
        #expect(t.shapeName(in: .outOfPossession) == "수비 시 4-5-1 블록")
    }

    /// 좌표를 나중에 붙였다. 그 전에 저장한 전술이 열리지 않으면 사용자가 짜 둔 것이 사라진다.
    @Test("좌표가 없던 시절의 저장본도 그대로 열린다")
    func decodesTacticsSavedBeforeCoordinates() throws {
        let old = """
        {"id":"4E3C6E0E-0000-0000-0000-000000000001","name":"옛 전술","slots":[
          {"id":"4E3C6E0E-0000-0000-0000-000000000002","position":0,"roleID":"goalkeeper"},
          {"id":"4E3C6E0E-0000-0000-0000-000000000003","position":3,"roleID":"centreBack"}
        ]}
        """
        let t = try JSONDecoder().decode(Tactic.self, from: Data(old.utf8))
        #expect(t.slots.count == 2)
        #expect(t.slots[0].spot == nil)
        #expect(t.layout(in: .inPossession).count == 2)   // 그려는 진다
    }
}

@Suite("열한 자리 채우기")
struct StartingXITests {

    private func player(_ id: UInt32, _ position: Position, rating: Int = 18,
                        attr: Int = 60) -> Player {
        var ratings = [Int](repeating: 1, count: 15)
        ratings[position.rawValue] = rating
        return makePlayer(id: id, firstName: "P\(id)", lastName: "L\(id)",
                          rawAttributeValue: attr, positionRatings: ratings)
    }

    /// 자리마다 따로 최고를 고르면 같은 선수가 두 자리에 동시에 선다. 피치 위에 같은
    /// 얼굴이 둘 나오는 것은 형태가 아니다.
    @Test("한 사람이 두 자리를 맡지 않는다")
    func noPlayerFillsTwoSlots() {
        let t = Tactic(name: "둘", slots: [
            .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "centreBack"),
        ])
        let squad = [player(1, .dc, attr: 90), player(2, .dc, attr: 40)]
        let xi = StartingXI(tactic: t, squad: squad)
        #expect(Set(xi.fills.compactMap { $0.player?.id }).count == 2)
        #expect(xi.fills[0].player?.id == 1)      // 잘 맞는 사람이 먼저 앉는다
    }

    /// 0을 그리면 진짜 평가로 읽히고 라인 평균을 끌어내린다. 빈 자리는 빈 자리로 둔다.
    @Test("볼 사람이 없는 자리는 미배정이지 0점이 아니다")
    func emptySlotHasNoScore() {
        let t = Tactic(name: "하나", slots: [.init(position: .st, roleID: "centreForward")])
        let xi = StartingXI(tactic: t, squad: [player(1, .dc)])
        #expect(xi.fills[0].player == nil)
        #expect(xi.fills[0].score(in: .inPossession) == nil)
        #expect(xi.fills[0].isWeak(in: .inPossession))     // 비어 있으면 약한 자리다
        #expect(xi.unassignedCount == 1)
    }

    /// 이 목록의 부호는 언제나 공격 기준이다. 보는 국면을 바꿔도 그대로여야 한다 —
    /// 토글을 따라 부호가 뒤집히면 읽는 사람이 매번 다시 계산해야 한다.
    @Test("국면 전환 목록은 보는 국면과 무관하다")
    func swingsDoNotDependOnTheToggle() {
        let t = Tactic.preset("4-2-3-1")!
        let squad = Position.allCases.enumerated().flatMap { i, p in
            (0..<2).map { player(UInt32(i * 2 + $0 + 1), p, attr: 50 + i * 2) }
        }
        let xi = StartingXI(tactic: t, squad: squad)
        let swings = xi.swings()
        #expect(!swings.isEmpty)
        for s in swings {
            let expected = s.fill.score(in: .inPossession)! - s.fill.score(in: .outOfPossession)!
            #expect(abs(s.delta - expected) < 0.0001)
        }
        // 큰 것부터.
        #expect(swings.map { abs($0.delta) } == swings.map { abs($0.delta) }.sorted(by: >))
    }

    /// 취약 자리 전부를 감싸면 골키퍼와 스트라이커가 함께 약할 때 피치 전체가 빨개진다.
    @Test("가장 약한 구역은 피치 전체가 되지 않는다")
    func weakZoneStaysAZone() {
        let t = Tactic.preset("4-2-3-1")!
        // 아무도 없는 스쿼드 → 열한 자리 전부 취약.
        let xi = StartingXI(tactic: t, squad: [])
        let zone = try! #require(xi.weakZone(in: .inPossession))
        #expect(zone.width < 60)
        #expect(zone.height < 80)
        #expect(zone.label.contains("배정 없음"))
    }
}
