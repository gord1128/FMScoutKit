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

    /// 자리를 끌어 옮기면 포지션도 따라 바뀐다. 그러려면 **자와 자리가 어긋나면 안 된다** —
    /// 프리셋의 중앙 미드가 수비형 미드 칸에 서 있으면, 그 토큰을 1px만 건드려도 포지션이
    /// 뒤집힌다. 옮긴 적 없는데 형태 이름이 바뀌는 것만큼 이상한 일이 없다.
    @Test("프리셋의 자리와 좌표가 같은 것을 가리킨다")
    func presetSpotsAgreeWithTheirPositions() {
        for preset in Tactic.presets {
            for phase in Role.Phase.allCases {
                let spots = preset.layout(in: phase)
                for (i, slot) in preset.slots.enumerated() where slot.position != .gk {
                    #expect(spots[i].position(in: phase) == slot.position(in: phase),
                            "\(preset.name) \(phase) \(i)번")
                }
            }
        }
    }

    /// 표에서 뽑은 자리도 마찬가지다. 자와 표가 어긋나면 자동 배치가 스스로를 부정한다.
    @Test("포지션 표와 좌표 읽기가 서로의 역함수다")
    func theRulerInvertsTheTable() {
        for p in Position.allCases where p != .gk && p != .sw {
            let single = Tactic(name: "하나", slots: [.init(position: p, roleID: "x")])
            #expect(single.layout(in: .inPossession)[0].position(in: .inPossession) == p,
                    "공격 \(p.code)")
            #expect(single.layout(in: .outOfPossession)[0].position(in: .outOfPossession) == p,
                    "수비 \(p.code)")
        }
    }

    @Test("끌어 옮기면 자리 이름과 역할이 따라간다")
    func draggingChangesThePosition() {
        var t = Tactic.preset("4-3-3")!
        let winger = t.slots.firstIndex { $0.position == .aml }!
        #expect(t.slots[winger].roleID == "winger")

        // 왼쪽 윙어를 가운데 아래로 끌어 내린다 → 중앙 미드.
        t.place(winger, at: Tactic.Spot(x: 50, y: 50), in: .inPossession)
        #expect(t.slots[winger].position == .mc)
        t.settleRole(winger, in: .inPossession)
        #expect(t.slots[winger].role.positions.contains(.mc))

        // 형태 이름도 따라간다.
        #expect(t.shape(in: .inPossession) == "4-4-2")

        // 골키퍼는 어디로 끌어도 골키퍼다.
        let keeper = t.slots.firstIndex { $0.position == .gk }!
        t.place(keeper, at: Tactic.Spot(x: 90, y: 50), in: .inPossession)
        #expect(t.slots[keeper].position == .gk)
    }

    /// 밴드를 지날 때마다 역할을 갈아 끼우면 피치를 가로지르는 동안 골라 둔 역할이 몇 번이고
    /// 덮인다. 자리에 맞는 역할이면 그대로 두어야 한다.
    @Test("자리에 맞는 역할은 옮겨도 그대로다")
    func settlingKeepsAValidRole() {
        var t = Tactic.preset("4-2-3-1")!
        let stopper = t.slots.firstIndex { $0.roleID == "ballPlayingCentreBack" }!
        t.place(stopper, at: Tactic.Spot(x: 24, y: 55), in: .inPossession)
        t.settleRole(stopper, in: .inPossession)
        #expect(t.slots[stopper].position == .dc)
        #expect(t.slots[stopper].roleID == "ballPlayingCentreBack")
    }

    @Test("수비 국면에서 끌면 수비 시 자리만 바뀐다")
    func draggingInDefenceOnlyTouchesTheDefensiveShape() {
        var t = Tactic.preset("4-3-3")!
        let winger = t.slots.firstIndex { $0.position == .aml }!
        t.place(winger, at: Tactic.Spot(x: 36, y: 14), in: .outOfPossession)
        #expect(t.slots[winger].position == .aml)          // 공격은 그대로
        #expect(t.slots[winger].oopPosition == .ml)        // 수비만 내려왔다
        #expect(t.shape(in: .inPossession) == "4-3-3")
        #expect(t.shape(in: .outOfPossession) == "4-4-2")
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

    /// 좌표만 되돌릴 수는 없다. 끌어 옮기면 자리 이름도 따라 바뀌므로, 좌표만 제자리로
    /// 보내면 중앙 미드로 만들어 둔 윙어가 윙어 자리에 서 있는 중앙 미드가 된다.
    @Test("형태 초기화는 자리와 좌표를 함께 되돌린다")
    func resetRestoresTheSeed() {
        var t = tactic
        let winger = t.slots.firstIndex { $0.position == .aml }!
        t.place(winger, at: Tactic.Spot(x: 50, y: 50), in: .inPossession)
        t.settleRole(winger, in: .inPossession)
        #expect(t.slots[winger].position == .mc)
        #expect(t.hasMovedSlots())

        t.resetLayout()
        #expect(!t.hasMovedSlots())
        #expect(t.layout(in: .inPossession) == tactic.layout(in: .inPossession))
        #expect(t.slots[winger].position == .aml)
        // 프리셋이 그 자리에 시키던 역할로 돌아간다. 밋밋한 기본 역할이 아니다.
        #expect(t.slots[winger].roleID == tactic.slots[winger].roleID)

        // 새 자리에 맞는 역할은 되돌리기가 건드리지 않는다.
        var kept = tactic
        let stopper = kept.slots.firstIndex { $0.roleID == "ballPlayingCentreBack" }!
        kept.place(stopper, at: Tactic.Spot(x: 24, y: 55), in: .inPossession)
        kept.resetLayout()
        #expect(kept.slots[stopper].roleID == "ballPlayingCentreBack")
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
        #expect(t.shapeName(in: .outOfPossession) == "공 미소유 시 4-5-1 블록")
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

    /// 앱의 배정은 "공격 시 적합도가 가장 높은 사람"이고, 그건 답이 아니라 한 가지 기준이다.
    /// 감독이 아는 것 — 폼, 로테이션, 다음 상대 — 은 이 앱에 없으니 마지막 말은 사용자가 한다.
    @Test("직접 세운 선수가 앱의 선택을 이긴다")
    func pinnedPlayersWin() {
        var t = Tactic(name: "둘", slots: [
            .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "centreBack"),
        ])
        let squad = [player(1, .dc, attr: 90), player(2, .dc, attr: 40)]
        t.assign(2, to: 0)
        let xi = StartingXI(tactic: t, squad: squad)
        #expect(xi.fills[0].player?.id == 2)      // 못해도 감독이 세웠으면 선다
        #expect(xi.fills[1].player?.id == 1)
    }

    /// 설 수 있는 자리인지 따지지 않는다. 센터백을 최전방에 세우겠다는 것도 감독의 판단이고,
    /// 얼마나 손해인지는 점수가 말해 준다.
    @Test("낯선 자리에도 세울 수 있고, 점수가 그 대가를 말한다")
    func pinningIgnoresFamiliarity() {
        var t = Tactic(name: "하나", slots: [.init(position: .st, roleID: "centreForward")])
        let defender = player(1, .dc, attr: 80)
        t.assign(1, to: 0)
        let xi = StartingXI(tactic: t, squad: [defender])
        #expect(xi.fills[0].player?.id == 1)
        let pinned = try! #require(xi.fills[0].score(in: .inPossession))
        // 같은 선수를 자기 자리에 세운 것보다 낮아야 한다.
        var home = Tactic(name: "하나", slots: [.init(position: .dc, roleID: "centreBack")])
        home.assign(1, to: 0)
        let there = try! #require(StartingXI(tactic: home, squad: [defender])
            .fills[0].score(in: .inPossession))
        #expect(pinned < there)
    }

    @Test("한 사람을 다른 자리로 데려오면 원래 자리는 비고 앱이 다시 채운다")
    func assigningStealsFromTheOtherSlot() {
        var t = Tactic(name: "둘", slots: [
            .init(position: .dc, roleID: "centreBack"),
            .init(position: .dc, roleID: "centreBack"),
        ])
        t.assign(7, to: 0)
        t.assign(7, to: 1)
        #expect(t.slots[0].playerID == nil)
        #expect(t.slots[1].playerID == 7)
    }

    /// 팔린 선수를 가리키고 있는 전술이 자리를 비워 두면, 스쿼드가 바뀔 때마다 사용자가
    /// 직접 지워 줘야 한다.
    @Test("없는 선수를 가리키면 앱이 대신 채운다")
    func aSoldPlayerFallsBackToAuto() {
        var t = Tactic(name: "하나", slots: [.init(position: .dc, roleID: "centreBack")])
        t.assign(999, to: 0)
        let xi = StartingXI(tactic: t, squad: [player(1, .dc)])
        #expect(xi.fills[0].player?.id == 1)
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
