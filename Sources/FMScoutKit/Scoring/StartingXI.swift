import Foundation

/// 전술의 열한 자리에 지금 스쿼드를 앉힌 결과.
///
/// 전술 화면은 형태를 그린다. 형태를 그리려면 자리마다 **누가 서는지**가 있어야 하는데,
/// 이 앱은 선발 명단을 읽어 오지 않는다(경기마다 바뀌는 것이고 메모리에서 찾지도 못했다).
/// 그래서 여기서 앉힌다.
///
/// **한 사람은 한 자리만 맡는다.** 자리마다 따로 최고를 고르면 같은 선수가 두 자리에
/// 동시에 서고, 피치 위에 같은 얼굴이 둘 나온다 — 그건 형태가 아니다.
///
/// 고르는 방식은 탐욕법이다: 가능한 (자리, 선수) 짝을 전부 점수 순으로 늘어놓고 위에서부터
/// 집는다. 최적 배정(헝가리안)과 결과가 갈릴 수는 있지만, 갈리는 지점은 늘 "누가 어느 쪽에
/// 서느냐"가 종이 한 장 차이인 곳이고, 이 화면은 선발을 정해 주는 화면이 아니라 형태를
/// 보는 화면이다. 대신 **왜 그 사람인지 옆에서 순위로 보여 준다.**
public struct StartingXI: Sendable {

    /// 한 자리와, 거기 앉은 사람.
    public struct Fill: Sendable, Identifiable {
        public let index: Int
        public let slot: Tactic.Slot
        /// 이 자리를 볼 수 있는 사람이 하나도 없으면 `nil` — **미배정이다.**
        /// 0점을 적지 않는다. 0은 진짜 평가로 읽히고 라인 평균을 끌어내린다.
        public let player: Player?
        public let fit: SlotFit?

        public var id: UUID { slot.id }

        public func score(in phase: Role.Phase) -> Double? { fit?.score(in: phase) }

        /// 이 국면에서 취약한가. 미배정도 취약이다 — 비어 있는 자리는 약한 자리다.
        public func isWeak(in phase: Role.Phase,
                           threshold: Double = StartingXI.weakThreshold) -> Bool {
            (score(in: phase) ?? 0) < threshold
        }

        /// 두 국면 점수 차이, 공격 기준. 한쪽이라도 없으면 `nil`.
        public var swing: Double? {
            guard let a = score(in: .inPossession), let d = score(in: .outOfPossession)
            else { return nil }
            return a - d
        }
    }

    /// 이 아래면 자리가 흔들린다고 본다.
    ///
    /// 리그 수준에 따라 움직여야 한다는 지적이 디자인에 달려 있고 맞는 말이지만, 지금은
    /// 고정값이다. 움직이게 만들려면 벤치마크가 필요하고, 벤치마크를 여기 끌어들이면
    /// "형태를 본다"는 이 화면의 일이 "리그 대비 평가"로 바뀐다. 그건 다른 화면의 일이다.
    public static let weakThreshold = 60.0

    public let tactic: Tactic
    public let fills: [Fill]

    public init(tactic: Tactic, squad: [Player]) {
        self.tactic = tactic

        var taken = [Int: (player: Int, fit: SlotFit)]()
        var used = Set<Int>()

        // 사용자가 직접 세운 사람이 먼저다. **설 수 있는 자리인지 따지지 않는다** —
        // 센터백을 최전방에 세우겠다는 것도 감독의 판단이고, 얼마나 손해인지는 점수가
        // 말해 준다. 이미 팔린 선수를 가리키고 있으면 없던 일로 보고 앱이 채운다.
        for (si, slot) in tactic.slots.enumerated() {
            guard let wanted = slot.playerID,
                  let pi = squad.firstIndex(where: { $0.id == wanted }) else { continue }
            taken[si] = (pi, squad[pi].fit(in: slot))
            used.insert(pi)
        }

        // 나머지는 앱이 채운다. 여기서는 **설 수 있는 자리만** 본다 — 볼 사람이 없다는
        // 사실 자체가 형태의 정보라, 아무나 억지로 세워서 그 사실을 지우지 않는다.
        var pairs: [(slot: Int, player: Int, score: Double, fit: SlotFit)] = []
        for (si, slot) in tactic.slots.enumerated() where taken[si] == nil {
            for (pi, player) in squad.enumerated()
            where !used.contains(pi) && player.familiarity(slot.position).isPlayable {
                let fit = player.fit(in: slot)
                pairs.append((si, pi, fit.score(in: .inPossession), fit))
            }
        }
        // 점수가 같으면 스쿼드 순서로 — 읽을 때마다 배치가 바뀌지 않게 한다.
        pairs.sort { $0.score == $1.score ? $0.player < $1.player : $0.score > $1.score }

        for pair in pairs where taken[pair.slot] == nil && !used.contains(pair.player) {
            taken[pair.slot] = (pair.player, pair.fit)
            used.insert(pair.player)
            if taken.count == tactic.slots.count { break }
        }

        fills = tactic.slots.enumerated().map { si, slot in
            guard let got = taken[si] else {
                return Fill(index: si, slot: slot, player: nil, fit: nil)
            }
            return Fill(index: si, slot: slot, player: squad[got.player], fit: got.fit)
        }
    }

    public subscript(id: UUID) -> Fill? { fills.first { $0.slot.id == id } }

    public var unassignedCount: Int { fills.count { $0.player == nil } }

    // ── 국면 전환에서 흔들리는 선수 ──────────────────────────────────────────

    /// 두 국면 점수가 가장 크게 벌어지는 자리들, 큰 것부터.
    ///
    /// **부호는 언제나 공격 기준이다.** 보고 있는 국면을 바꿔도 이 목록은 그대로여야 한다 —
    /// 이건 "지금 어떤가"가 아니라 "국면이 바뀌면 어떻게 되는가"를 말하는 목록이라,
    /// 토글을 따라 부호가 뒤집히면 읽는 사람이 매번 다시 계산해야 한다.
    public func swings(limit: Int = 3) -> [(fill: Fill, delta: Double)] {
        fills.compactMap { f in f.swing.map { (f, $0) } }
            .sorted { abs($0.1) > abs($1.1) }
            .prefix(limit)
            .map { (fill: $0.0, delta: $0.1) }
    }

    // ── 가장 약한 구역 ───────────────────────────────────────────────────────

    /// 피치 위에 사각형으로 짚어 주는 한 구역.
    public struct WeakZone: Sendable, Equatable {
        public let x: Double, y: Double, width: Double, height: Double
        public let label: String
    }

    /// 이 국면에서 가장 약한 구역. 취약한 자리가 없으면 `nil`.
    ///
    /// 취약 자리 전부의 바운딩 박스를 쓰면 골키퍼와 스트라이커가 함께 약할 때 피치 전체가
    /// 빨개진다. 그래서 **가장 약한 자리 하나를 씨앗으로 잡고, 그 둘레에 모여 있는 취약
    /// 자리만** 함께 묶는다. 한 구역을 짚으라는 뜻이지 약한 곳을 전부 칠하라는 뜻이 아니다.
    public func weakZone(in phase: Role.Phase) -> WeakZone? {
        let spots = tactic.layout(in: phase)
        let weak = fills.filter { $0.isWeak(in: phase) }
        guard let seed = weak.min(by: {
            ($0.score(in: phase) ?? -1) < ($1.score(in: phase) ?? -1)
        }) else { return nil }

        let origin = spots[seed.index]
        // 둘레라고 부를 만한 범위는 좁아야 한다. 넓게 잡으면 2선이 통째로 묶여서 "구역"이
        // 아니라 "이 근처 어딘가"가 되고, 사각형이 옆 선수의 이름표까지 삼킨다.
        let cluster = weak.filter {
            abs(spots[$0.index].x - origin.x) <= 20 && abs(spots[$0.index].y - origin.y) <= 24
        }
        let xs = cluster.map { spots[$0.index].x }
        let ys = cluster.map { spots[$0.index].y }
        // 위아래 여백이 다르다. 좌표는 배지의 **중심**인데 이름과 점수가 배지 아래에
        // 붙어 있고, 이 사각형의 라벨도 아래쪽에 놓인다. 위아래를 같게 주면 라벨이
        // 선수 이름 위에 겹쳐 찍힌다.
        let padX = 9.0, padTop = 11.0, padBottom = 21.0
        let x0 = max(1, (xs.min() ?? origin.x) - padX)
        let y0 = max(1, (ys.min() ?? origin.y) - padTop)
        let x1 = min(99, (xs.max() ?? origin.x) + padX)
        let y1 = min(99, (ys.max() ?? origin.y) + padBottom)

        let where_ = seed.slot.position(in: phase).koreanName
        let label = seed.player == nil
            ? "\(where_) — 배정 없음"
            : String(format: "%@ — %.1f, 라인 최저", where_, seed.score(in: phase) ?? 0)
        return WeakZone(x: x0, y: y0, width: x1 - x0, height: y1 - y0, label: label)
    }

    // ── 이 자리에 우리 최적 선수 ─────────────────────────────────────────────

    public struct Candidate: Sendable, Identifiable {
        public let player: Player
        public let score: Double
        public let familiarity: Familiarity
        /// 지금 이 선수가 맡고 있는 다른 자리. 없으면 `nil`.
        public let holds: Position?
        public var id: UInt32 { player.id }
    }

    /// 이 자리에 세울 만한 우리 선수들, 잘 맞는 사람부터.
    ///
    /// **설 수 있는 자리인지로 거르지 않는다.** 사용자가 여기서 하는 일은 "이 자리에 누구를
    /// 세울까"이고, 그 답이 낯선 자리의 선수일 수도 있다. 거르면 그 선택 자체가 사라진다.
    /// 대신 점수가 자리 숙련도를 이미 반영하고 있어서 낯선 사람은 알아서 아래로 내려가고,
    /// 옆에 숙련도가 적혀 있어 왜 낮은지도 보인다.
    ///
    /// 이미 다른 자리에 앉은 사람도 뺀 채로 두지 않는다 — 그 사람을 여기로 옮기는 것이
    /// 사용자가 실제로 고민하는 선택지이고, 어디서 빼 오는 것인지를 같이 적어 준다.
    public func candidates(for fill: Fill, from squad: [Player], phase: Role.Phase,
                           limit: Int = 4) -> [Candidate] {
        let position = fill.slot.position(in: phase)
        var heldBy = [UInt32: Position]()
        for other in fills where other.index != fill.index {
            if let p = other.player { heldBy[p.id] = other.slot.position(in: phase) }
        }
        return squad
            .map { p -> Candidate in
                // 토큰에 찍히는 점수와 같은 셈이어야 한다. 목록에서 70.2로 읽고 세웠는데
                // 피치에서 65가 되면 둘 중 하나는 거짓말이다.
                Candidate(player: p, score: p.fit(in: fill.slot).score(in: phase),
                          familiarity: p.familiarity(position), holds: heldBy[p.id])
            }
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map { $0 }
    }
}
