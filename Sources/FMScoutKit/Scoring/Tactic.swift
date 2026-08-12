import Foundation

/// 사용자가 실제로 쓰는 전술.
///
/// 이게 없을 때는 포지션마다 **기본 역할** 하나로만 재고 있었다. 왼쪽 미드를 늘 윙어로 보는
/// 식이라, 인버티드 윙어를 쓰는 사람에게는 계속 엉뚱한 자리에서 점수를 매긴 셈이다.
/// 전술을 알려 주면 **그 사람이 실제로 시킬 역할**로 재고, 영입 후보도 그 역할 기준으로 찾는다.
///
/// FM 안의 전술을 읽어 오지는 않는다 — 메모리에서 찾지 못했고, 찾더라도 사용자가 경기마다
/// 바꾸는 것을 따라가기 어렵다. 대신 **직접 적게** 한다. 틀리면 사용자가 고칠 수 있고,
/// 그게 조용히 틀린 기본값보다 낫다.
public struct Tactic: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// 열한 자리. 순서는 뒤에서 앞으로 두는 편이 읽기 쉽다.
    public var slots: [Slot]

    public init(id: UUID = UUID(), name: String, slots: [Slot]) {
        self.id = id
        self.name = name
        self.slots = slots
    }

    /// 한 사람이 맡는 자리. FM26은 공격 시와 수비 시에 **포메이션이 다를 수 있어서**,
    /// 같은 선수가 두 국면에서 다른 자리에 서고 다른 역할을 맡는다 — 윙어가 공격 시에는
    /// 앞에 서다가 공을 잃으면 미드필드로 내려오는 식이다. 그래서 슬롯이 두 벌을 들고 있다.
    ///
    /// 수비 쪽을 안 적으면 공격 쪽과 같은 자리로 보고, 역할은 그 자리의 기본 수비 역할로 본다.
    /// 대부분의 사용자가 처음에는 공격 형태만 적을 것이므로, **그 상태로도 답이 나와야 한다.**
    public struct Slot: Codable, Sendable, Equatable, Identifiable {
        public var id: UUID
        public var position: Position
        /// ``Role/id``. 역할 정의가 바뀌어도 저장본이 깨지지 않도록 문자열로 둔다.
        public var roleID: String
        /// 수비 시 자리. `nil`이면 공격 시와 같다.
        public var oopPosition: Position?
        /// 수비 시 역할. `nil`이면 그 자리의 기본 수비 역할.
        public var oopRoleID: String?
        /// 피치 위에서 사용자가 옮겨 둔 공격 시 자리. `nil`이면 기본 배치.
        public var spot: Spot?
        /// 옮겨 둔 수비 시 자리. **공격 좌표와 완전히 별개다** — 공격에서 끌어 옮겨도
        /// 수비 형태는 그대로여야 한다.
        public var oopSpot: Spot?
        /// 사용자가 이 자리에 직접 세운 선수. `nil`이면 앱이 골라 앉힌다.
        ///
        /// 앱의 배정은 "공격 시 적합도가 가장 높은 사람"이다. 그건 답이 아니라 한 가지
        /// 기준이고, 감독이 아는 것 — 폼, 로테이션, 다음 상대 — 은 이 앱에 없다.
        /// 그래서 마지막 말은 사용자가 한다.
        public var playerID: UInt32?

        public init(id: UUID = UUID(), position: Position, roleID: String,
                    oopPosition: Position? = nil, oopRoleID: String? = nil,
                    spot: Spot? = nil, oopSpot: Spot? = nil, playerID: UInt32? = nil) {
            self.id = id
            self.position = position
            self.roleID = roleID
            self.oopPosition = oopPosition
            self.oopRoleID = oopRoleID
            self.spot = spot
            self.oopSpot = oopSpot
            self.playerID = playerID
        }

        public func spot(in phase: Role.Phase) -> Spot? {
            phase == .inPossession ? spot : oopSpot
        }

        public mutating func setSpot(_ s: Spot?, in phase: Role.Phase) {
            if phase == .inPossession { spot = s } else { oopSpot = s }
        }

        public func position(in phase: Role.Phase) -> Position {
            phase == .inPossession ? position : (oopPosition ?? position)
        }

        public func role(in phase: Role.Phase) -> Role {
            let at = position(in: phase)
            let id = phase == .inPossession ? roleID : oopRoleID
            if let id, let found = Role.byID(id), found.phase == phase { return found }
            return Role.primary(for: at, phase: phase)
        }

        public var role: Role { role(in: .inPossession) }
    }

    // ── 피치 위 좌표 ────────────────────────────────────────────────────────

    /// 피치 위 한 점. 퍼센트로 둔다 — 화면 크기가 바뀌어도 형태는 그대로여야 한다.
    ///
    /// `x` 0이 우리 골문, 100이 상대 골문이다(우리 팀은 오른쪽으로 공격한다).
    /// `y` 0이 위 터치라인, 100이 아래.
    public struct Spot: Codable, Sendable, Equatable, Hashable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }

        /// 라벨이 피치 밖으로 나가지 않는 범위. 배지 아래에 이름과 점수가 붙어 있어서
        /// 위아래는 좌우보다 여유가 더 필요하다.
        public static let xRange = 4.0...96.0
        public static let yRange = 7.0...93.0

        public var clamped: Spot {
            Spot(x: min(max(x, Spot.xRange.lowerBound), Spot.xRange.upperBound),
                 y: min(max(y, Spot.yRange.lowerBound), Spot.yRange.upperBound))
        }

        /// 수비 시 기본 자리 — 같은 줄에서 골문 쪽으로 당긴다.
        ///
        /// 계수는 지어낸 것이 아니라 디자인 시드를 맞춰 본 값이다: 센터백 22→19, 수비형
        /// 미드 38→29, 스트라이커 86→58. 골키퍼만 예외로 고정한다 — 스위퍼 키퍼는 공을
        /// 가졌을 때 앞으로 나오지, 공을 잃었을 때 나오지 않는다.
        func pulledBack(isKeeper: Bool) -> Spot {
            Spot(x: isKeeper ? 6 : 6 + x * 0.6, y: y).clamped
        }

        /// 여기 선 사람은 어떤 자리를 맡는가.
        ///
        /// ``standard(for:)`` 의 역함수다. 표에 적힌 자리를 그대로 되돌려 준다 —
        /// 센터백을 제자리에 놓으면 다시 센터백이 나오고, 왼쪽으로 끌면 왼쪽 수비가 된다.
        ///
        /// **수비 국면은 눈금을 되돌려 읽는다.** 수비 자리는 골문 쪽으로 0.6배 당겨져
        /// 있어서, 같은 자로 재면 수비형 미드가 센터백 칸에 들어온다. 당긴 것을 먼저
        /// 풀고 나서 잰다.
        ///
        /// **골키퍼는 여기서 나오지 않는다.** 열한 명 중 골키퍼는 하나이고, 그건 끌어서
        /// 정할 일이 아니다. 골키퍼 자리는 아예 이 함수를 지나지 않는다.
        public func position(in phase: Role.Phase) -> Position {
            // 되돌리기는 나누기라 46이 45.999…로 돌아온다. 그 한 톨 때문에 경계에 선
            // 자리가 중앙 미드와 수비형 미드 사이를 오간다. 재기 전에 자릿수를 끊는다.
            let raw = phase == .outOfPossession ? (x - 6) / 0.6 : x
            let depth = (raw * 1000).rounded() / 1000
            func side(_ left: Position, _ centre: Position, _ right: Position) -> Position {
                y < 28 ? left : (y > 72 ? right : centre)
            }
            switch depth {
            case ..<33:  return side(.dl, .dc, .dr)
            case ..<46:  return side(.wbl, .dm, .wbr)
            case ..<62:  return side(.ml, .mc, .mr)
            case ..<78:  return side(.aml, .amc, .amr)
            default:     return .st
            }
        }

        /// 전술을 적지 않고 포지션만 있을 때 서는 자리.
        static func standard(for p: Position) -> Spot {
            switch p {
            case .gk:  Spot(x: 7,  y: 50)
            case .sw:  Spot(x: 16, y: 50)
            case .dl:  Spot(x: 24, y: 16)
            case .dc:  Spot(x: 22, y: 50)
            case .dr:  Spot(x: 24, y: 84)
            case .wbl: Spot(x: 44, y: 12)
            case .wbr: Spot(x: 44, y: 88)
            case .dm:  Spot(x: 38, y: 50)
            case .ml:  Spot(x: 50, y: 14)
            case .mc:  Spot(x: 50, y: 50)
            case .mr:  Spot(x: 50, y: 86)
            case .aml: Spot(x: 70, y: 16)
            case .amc: Spot(x: 68, y: 50)
            case .amr: Spot(x: 70, y: 84)
            case .st:  Spot(x: 86, y: 50)
            }
        }
    }

    /// 열한 자리가 이 국면에서 실제로 서는 곳. ``slots`` 와 같은 순서다.
    ///
    /// 사용자가 끌어 옮긴 좌표가 있으면 그것을 쓰고, 없으면 ``autoLayout(in:)`` 으로 만든다.
    ///
    /// **한 국면의 자동 배치가 다른 국면의 좌표를 보면 안 된다.** 공격에서 토큰 하나를
    /// 끌었을 뿐인데 아직 손대지 않은 수비 형태가 따라 움직이면, 사용자가 짜 둔 블록이
    /// 소리 없이 무너진다. 그래서 두 국면 모두 자기 국면의 자리만 보고 만든다.
    public func layout(in phase: Role.Phase) -> [Spot] {
        let auto = autoLayout(in: phase)
        return slots.indices.map { (slots[$0].spot(in: phase) ?? auto[$0]).clamped }
    }

    /// 아무도 옮기지 않았을 때 서는 곳. 포지션 표에서만 뽑는다.
    private func autoLayout(in phase: Role.Phase) -> [Spot] {
        var total = [Position: Int]()
        for s in slots { total[s.position(in: phase), default: 0] += 1 }
        var used = [Position: Int]()
        let placed = slots.map { slot -> Spot in
            let p = slot.position(in: phase)
            var base = Spot.standard(for: p)
            // 같은 포지션이 둘 이상이면 한 점에 포개진다. 세로로 펼쳐 준다.
            let n = total[p] ?? 1
            if n > 1 {
                let i = used[p, default: 0]
                used[p] = i + 1
                base.y += 26 * (Double(i) - Double(n - 1) / 2)
            }
            if phase == .outOfPossession { base = base.pulledBack(isKeeper: p == .gk) }
            return base.clamped
        }
        return Tactic.spread(placed)
    }

    /// 서로 다른 포지션끼리도 겹칠 수 있다. 수비형 미드와 중앙 미드는 표에서 가로로
    /// 12만큼 떨어져 있는데, 수비 국면에서 골문 쪽으로 당기면 그 간격이 7로 줄어든다.
    /// 배지는 38px이라 그 정도면 안 닿지만 **이름표가 배지보다 훨씬 넓어서** 두 이름이
    /// 서로를 지운다. 그래서 가까운 짝을 세로로 벌린다.
    ///
    /// 사용자가 직접 옮긴 자리에는 하지 않는다 — 겹치게 두겠다는 것도 선택이다.
    private static func spread(_ spots: [Spot]) -> [Spot] {
        let minX = 13.0, minY = 12.0
        var out = spots
        for _ in 0..<4 {
            var moved = false
            for i in out.indices {
                for j in out.indices where j > i {
                    let dx = abs(out[i].x - out[j].x)
                    let dy = abs(out[i].y - out[j].y)
                    guard dx < minX, dy < minY else { continue }
                    let push = (minY - dy) / 2 + 0.5
                    let (up, down) = out[i].y <= out[j].y ? (i, j) : (j, i)
                    out[up] = Spot(x: out[up].x, y: out[up].y - push).clamped
                    out[down] = Spot(x: out[down].x, y: out[down].y + push).clamped
                    moved = true
                }
            }
            if !moved { break }
        }
        return out
    }

    /// 이 국면의 형태 이름 — `4-2-3-1` 처럼.
    ///
    /// 좌표가 아니라 **자리의 줄**에서 센다. 좌표로 세면 사용자가 토큰 하나를 조금 옮길
    /// 때마다 이름이 흔들린다. 두 가지만 축구대로 손본다.
    ///
    /// - 윙백은 공을 가지면 미드필드 줄에 선다. 그러라고 두는 자리다. 공을 잃으면 수비 줄로
    ///   돌아온다 — 3-4-1-2가 공을 잃고 5-2-1-2가 되는 것이 바로 그것이다.
    /// - 2선이 양 날개뿐이고 최전방에 사람이 있으면 그 셋은 한 줄이다. 흔히 스리톱이라
    ///   부르는 형태이고, `4-3-2-1`로 적으면 아무도 못 알아본다.
    public func shape(in phase: Role.Phase = .inPossession) -> String {
        var defence = 0, midfield = 0, attackingMid = 0, attack = 0
        var hasCentralAttackingMid = false
        for slot in slots {
            let p = slot.position(in: phase)
            switch p {
            case .gk:
                continue
            case .wbl, .wbr:
                if phase == .inPossession { midfield += 1 } else { defence += 1 }
            default:
                switch p.line {
                case .goalkeeper: continue
                case .defence: defence += 1
                case .midfield: midfield += 1
                case .attackingMidfield:
                    attackingMid += 1
                    if p == .amc { hasCentralAttackingMid = true }
                case .attack: attack += 1
                }
            }
        }
        if attackingMid > 0 && attack > 0 && !hasCentralAttackingMid {
            attack += attackingMid
            attackingMid = 0
        }
        return [defence, midfield, attackingMid, attack]
            .filter { $0 > 0 }.map(String.init).joined(separator: "-")
    }

    /// 화면에 적는 형태 이름. 수비 쪽은 "블록"이라 부른다 — 그쪽은 공을 잡으러 나가는
    /// 형태가 아니라 내려서서 지키는 형태다.
    public func shapeName(in phase: Role.Phase) -> String {
        switch phase {
        case .inPossession: "공 소유 시 \(shape(in: .inPossession))"
        case .outOfPossession: "공 비소유 시 \(shape(in: .outOfPossession)) 블록"
        }
    }

    /// 사용자가 옮긴 자리를 되돌린다.
    ///
    /// 프리셋에서 시작한 전술이면 프리셋의 형태로, 아니면 포지션 기본 배치로 돌아간다.
    ///
    /// **좌표만 되돌릴 수는 없다.** 끌어 옮기면 자리 이름도 따라 바뀌므로, 좌표만 제자리로
    /// 보내면 왼쪽 미드로 만들어 둔 윙어가 윙어 자리에 서 있는 중앙 미드가 된다. 둘은
    /// 같은 사실의 두 얼굴이라 함께 돌아가야 한다.
    ///
    /// 역할은 새 자리에 맞을 때만 남는다. 볼 플레잉 센터백은 옆으로 한 칸 옮겼다가
    /// 돌아와도 그대로고, 중앙 미드로 만들어 두었던 윙어의 역할은 더 이상 뜻이 없으므로
    /// **프리셋이 그 자리에 시키던 역할로** 돌아간다. 그 자리의 밋밋한 기본 역할이 아니라
    /// 프리셋의 역할인 이유는, 되돌리기가 "원래대로"여야지 "아무거나"이면 안 되기 때문이다.
    public mutating func resetLayout() {
        let seed = Tactic.preset(name)?.slots
        for i in slots.indices {
            let from = seed?.indices.contains(i) == true ? seed?[i] : nil
            slots[i].spot = from?.spot
            slots[i].oopSpot = from?.oopSpot
            if let from {
                slots[i].position = from.position
                slots[i].oopPosition = from.oopPosition
                if Role.byID(slots[i].roleID)?.positions.contains(from.position) != true {
                    slots[i].roleID = from.roleID
                }
                if let id = slots[i].oopRoleID,
                   Role.byID(id)?.positions.contains(from.position(in: .outOfPossession)) != true {
                    slots[i].oopRoleID = from.oopRoleID
                }
            }
            settleRole(i, in: .inPossession)
            settleRole(i, in: .outOfPossession)
        }
    }

    // ── 옮기기 · 세우기 ─────────────────────────────────────────────────────

    /// 한 자리를 피치 위 다른 점으로 옮긴다. **자리 이름도 따라 바뀐다.**
    ///
    /// 좌표만 바뀌고 포지션이 그대로면 피치는 전술을 그린 그림에 지나지 않는다.
    /// 왼쪽 윙어를 중앙으로 끌어다 놓았는데 앱이 계속 그를 왼쪽 윙어로 재고 있으면,
    /// 보이는 것과 계산되는 것이 갈라진다.
    ///
    /// 골키퍼는 옮겨도 골키퍼다. 열한 명 중 하나뿐이고 끌어서 정할 일이 아니다.
    public mutating func place(_ index: Int, at spot: Spot, in phase: Role.Phase) {
        guard slots.indices.contains(index) else { return }
        let landed = spot.clamped
        slots[index].setSpot(landed, in: phase)
        guard slots[index].position != .gk else { return }

        let became = landed.position(in: phase)
        switch phase {
        case .inPossession:
            slots[index].position = became
        case .outOfPossession:
            // 공격 자리와 같아졌으면 굳이 적어 두지 않는다. 안 적은 것이 "공격과 같다"다.
            slots[index].oopPosition = became == slots[index].position ? nil : became
        }
    }

    /// 옮기고 나서 역할이 그 자리에 맞는지 본다.
    ///
    /// 끄는 도중이 아니라 **손을 뗀 뒤에** 부른다. 밴드를 지날 때마다 역할을 갈아 끼우면
    /// 피치를 가로지르는 동안 사용자가 골라 둔 역할이 몇 번이고 덮여 사라진다.
    ///
    /// 맞으면 그대로 둔다 — 볼 플레잉 센터백을 옆으로 한 칸 옮겼다고 평범한 센터백으로
    /// 되돌릴 이유가 없다.
    public mutating func settleRole(_ index: Int, in phase: Role.Phase) {
        guard slots.indices.contains(index) else { return }
        let at = slots[index].position(in: phase)
        switch phase {
        case .inPossession:
            if Role.byID(slots[index].roleID)?.positions.contains(at) != true {
                slots[index].roleID = Role.primary(for: at, phase: .inPossession).id
            }
        case .outOfPossession:
            if let id = slots[index].oopRoleID,
               Role.byID(id)?.positions.contains(at) != true {
                // 그 자리의 기본 수비 역할로 돌아간다.
                slots[index].oopRoleID = nil
            }
        }
    }

    /// 이 자리에 이 선수를 세운다. `nil`이면 앱에게 다시 맡긴다.
    ///
    /// **한 사람은 한 자리만 맡는다.** 다른 자리에 세워 둔 사람을 여기로 데려오면
    /// 그쪽은 비고, 앱이 다시 채운다.
    public mutating func assign(_ playerID: UInt32?, to index: Int) {
        guard slots.indices.contains(index) else { return }
        if let playerID {
            for i in slots.indices where i != index && slots[i].playerID == playerID {
                slots[i].playerID = nil
            }
        }
        slots[index].playerID = playerID
    }

    /// 좌표를 붙이기 전에 저장된 전술을 위한 이사.
    ///
    /// 그 시절 저장본에는 자리가 없어서 포지션 표로 그려진다. 그러면 4-2-3-1의 수비형
    /// 미드와 중앙 미드가 한 줄에 서고, 수비 국면에서 골문 쪽으로 당겨지며 서로의 이름을
    /// 가린다. 이름도 자리도 프리셋 그대로면 프리셋의 형태를 가져다 쓴다 —
    /// **한 번이라도 옮긴 전술은 건드리지 않는다.**
    mutating func adoptPresetLayoutIfUnplaced() {
        guard slots.allSatisfy({ $0.spot == nil && $0.oopSpot == nil }),
              let seed = Tactic.preset(name), seed.slots.count == slots.count,
              zip(seed.slots, slots).allSatisfy({ $0.position == $1.position })
        else { return }
        for i in slots.indices {
            slots[i].spot = seed.slots[i].spot
            slots[i].oopSpot = seed.slots[i].oopSpot
        }
    }

    /// 좌표를 옮긴 자리가 하나라도 있는가 — "형태 초기화"를 보여 줄지 정할 때 쓴다.
    public func hasMovedSlots(in phase: Role.Phase? = nil) -> Bool {
        let seed = Tactic.preset(name)?.slots
        return slots.indices.contains { i in
            let want: (Spot?, Spot?) = seed?.indices.contains(i) == true
                ? (seed![i].spot, seed![i].oopSpot) : (nil, nil)
            let inPos = slots[i].spot != want.0
            let outPos = slots[i].oopSpot != want.1
            switch phase {
            case .inPossession: return inPos
            case .outOfPossession: return outPos
            case nil: return inPos || outPos
            }
        }
    }

    /// 평가에 실제로 관여하는 부분.
    ///
    /// 피치 좌표는 형태를 눈으로 보기 위한 것이지 점수에 들어가지 않는다. 토큰을 끄는
    /// 동안 스쿼드 전체를 다시 재지 않으려면 그 둘을 구분할 수 있어야 한다.
    public var scoringKey: [String] {
        slots.map {
            "\($0.position.rawValue)|\($0.roleID)|\($0.oopPosition?.rawValue ?? -1)|\($0.oopRoleID ?? "")"
        }
    }

    /// 이 전술이 이 자리에 시키는 역할. 같은 자리가 둘이면 첫 번째.
    public func role(for position: Position, phase: Role.Phase = .inPossession) -> Role? {
        slots.first { $0.position(in: phase) == position }?.role(in: phase)
    }

    /// 전술이 실제로 쓰는 자리들. 국면마다 다를 수 있다.
    public func positions(in phase: Role.Phase = .inPossession) -> [Position] {
        var seen = [Position]()
        for s in slots {
            let p = s.position(in: phase)
            if !seen.contains(p) { seen.append(p) }
        }
        return seen
    }

    public var positions: [Position] { positions(in: .inPossession) }

    /// 두 국면에서 쓰는 자리 전부. 스쿼드를 진단할 때는 이쪽을 봐야 한다 —
    /// 공격 형태에만 나오는 자리도, 수비 형태에만 나오는 자리도 사람이 필요하다.
    public var allPositions: [Position] {
        var seen = positions(in: .inPossession)
        for p in positions(in: .outOfPossession) where !seen.contains(p) { seen.append(p) }
        return seen
    }

    // ── 흔한 포메이션 ───────────────────────────────────────────────────────

    public static func preset(_ name: String) -> Tactic? { presets.first { $0.name == name } }

    /// 프리셋의 수비 형태는 공격 형태를 골문 쪽으로 당겨서 만든다.
    ///
    /// 자동 배치에 맡기지 않고 여기서 좌표로 굳혀 두는 이유는, 자동 배치가 포지션 표에서
    /// 뽑기 때문이다. 프리셋은 좌표를 직접 들고 있으므로(두 중앙 미드를 벌려 놓는 등)
    /// 그 형태가 수비 쪽에도 그대로 이어져야 같은 사람이 자기 줄에서 내려오는 그림이 된다.
    private static func withDefensiveShape(_ tactic: Tactic) -> Tactic {
        var t = tactic
        let attack = t.layout(in: .inPossession)
        // 당기면 가로 간격도 같이 줄어든다. 센터백과 수비형 미드는 공격 형태에서 16만큼
        // 떨어져 있지만 내려서면 9.6이 되고, 그 정도면 두 이름표가 겹친다.
        let defence = spread(zip(t.slots, attack).map { slot, spot in
            spot.pulledBack(isKeeper: slot.position == .gk)
        })
        for i in t.slots.indices { t.slots[i].oopSpot = defence[i] }
        return t
    }

    /// 프리셋은 좌표를 직접 적는다.
    ///
    /// 포지션만 놓고 자동 배치하면 4-2-3-1의 두 중앙 미드가 겹치고, 3-4-1-2의 공미가
    /// 스트라이커 뒤 어딘가로 흩어진다. 형태는 이 앱이 아니라 축구가 정해 둔 것이라
    /// 지어내는 대신 적어 둔다. 사용자가 끌어 옮기면 그 좌표가 이것을 덮는다.
    public static let presets: [Tactic] = seeds.map(withDefensiveShape)

    private static let seeds: [Tactic] = [
        Tactic(name: "4-2-3-1", slots: [
            .init(position: .gk, roleID: "goalkeeper", spot: .init(x: 7, y: 50)),
            .init(position: .dl, roleID: "fullBack", spot: .init(x: 24, y: 16)),
            .init(position: .dc, roleID: "centreBack", spot: .init(x: 22, y: 38)),
            .init(position: .dc, roleID: "ballPlayingCentreBack", spot: .init(x: 22, y: 62)),
            .init(position: .dr, roleID: "fullBack", spot: .init(x: 24, y: 84)),
            .init(position: .dm, roleID: "defensiveMidfielder", spot: .init(x: 38, y: 38)),
            .init(position: .mc, roleID: "deepLyingPlaymaker", spot: .init(x: 50, y: 62)),
            .init(position: .aml, roleID: "insideForward", spot: .init(x: 70, y: 16)),
            .init(position: .amc, roleID: "advancedPlaymaker", spot: .init(x: 68, y: 50)),
            .init(position: .amr, roleID: "insideForward", spot: .init(x: 70, y: 84)),
            .init(position: .st, roleID: "centreForward", spot: .init(x: 86, y: 50)),
        ]),
        Tactic(name: "4-3-3", slots: [
            .init(position: .gk, roleID: "goalkeeper", spot: .init(x: 7, y: 50)),
            .init(position: .dl, roleID: "fullBack", spot: .init(x: 24, y: 16)),
            .init(position: .dc, roleID: "centreBack", spot: .init(x: 22, y: 38)),
            .init(position: .dc, roleID: "centreBack", spot: .init(x: 22, y: 62)),
            .init(position: .dr, roleID: "fullBack", spot: .init(x: 24, y: 84)),
            .init(position: .dm, roleID: "defensiveMidfielder", spot: .init(x: 38, y: 50)),
            .init(position: .mc, roleID: "boxToBoxMidfielder", spot: .init(x: 50, y: 32)),
            .init(position: .mc, roleID: "advancedPlaymaker", spot: .init(x: 50, y: 68)),
            .init(position: .aml, roleID: "winger", spot: .init(x: 72, y: 14)),
            .init(position: .amr, roleID: "winger", spot: .init(x: 72, y: 86)),
            .init(position: .st, roleID: "centreForward", spot: .init(x: 86, y: 50)),
        ]),
        Tactic(name: "3-5-2", slots: [
            .init(position: .gk, roleID: "goalkeeper", spot: .init(x: 7, y: 50)),
            .init(position: .dc, roleID: "centreBack", spot: .init(x: 22, y: 30)),
            .init(position: .dc, roleID: "ballPlayingCentreBack", spot: .init(x: 20, y: 50)),
            .init(position: .dc, roleID: "centreBack", spot: .init(x: 22, y: 70)),
            .init(position: .wbl, roleID: "wingBack", spot: .init(x: 44, y: 12)),
            .init(position: .wbr, roleID: "wingBack", spot: .init(x: 44, y: 88)),
            .init(position: .dm, roleID: "defensiveMidfielder", spot: .init(x: 36, y: 46)),
            .init(position: .mc, roleID: "boxToBoxMidfielder", spot: .init(x: 52, y: 58)),
            .init(position: .amc, roleID: "advancedPlaymaker", spot: .init(x: 67, y: 50)),
            .init(position: .st, roleID: "centreForward", spot: .init(x: 84, y: 36)),
            .init(position: .st, roleID: "targetForward", spot: .init(x: 84, y: 64)),
        ]),
        Tactic(name: "4-4-2", slots: [
            .init(position: .gk, roleID: "goalkeeper", spot: .init(x: 7, y: 50)),
            .init(position: .dl, roleID: "fullBack", spot: .init(x: 24, y: 16)),
            .init(position: .dc, roleID: "centreBack", spot: .init(x: 22, y: 38)),
            .init(position: .dc, roleID: "centreBack", spot: .init(x: 22, y: 62)),
            .init(position: .dr, roleID: "fullBack", spot: .init(x: 24, y: 84)),
            .init(position: .ml, roleID: "winger", spot: .init(x: 52, y: 14)),
            .init(position: .mc, roleID: "boxToBoxMidfielder", spot: .init(x: 50, y: 38)),
            .init(position: .mc, roleID: "deepLyingPlaymaker", spot: .init(x: 50, y: 62)),
            .init(position: .mr, roleID: "winger", spot: .init(x: 52, y: 86)),
            .init(position: .st, roleID: "centreForward", spot: .init(x: 84, y: 38)),
            .init(position: .st, roleID: "targetForward", spot: .init(x: 84, y: 62)),
        ]),
    ]
}

/// 전술을 디스크에 둔다. 숏리스트와 같은 자리.
public struct TacticStore: Sendable {
    public let url: URL

    public init(url: URL? = nil) {
        self.url = url ?? SnapshotStore.defaultDirectory
            .deletingLastPathComponent()
            .appendingPathComponent("tactic.json")
    }

    /// 저장된 전술. 없으면 `nil` — **기본 전술을 지어내지 않는다.**
    /// 사용자가 4-2-3-1을 쓰지 않는데 그렇게 가정하면 모든 판정이 조용히 틀어진다.
    public func load() -> Tactic? {
        guard let data = try? Data(contentsOf: url),
              var tactic = try? JSONDecoder().decode(Tactic.self, from: data) else { return nil }
        tactic.adoptPresetLayoutIfUnplaced()
        return tactic
    }

    public func save(_ tactic: Tactic?) throws {
        guard let tactic else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(tactic).write(to: url, options: .atomic)
    }
}

// ── 두 국면에서의 적합도 ────────────────────────────────────────────────────

/// 한 자리에서 한 선수가 두 국면에 각각 얼마나 맞는지.
///
/// FM26은 두 역할을 따로 별점으로 매긴다. 우리도 따로 낸다 — 하나로 합치지 않는 이유는,
/// 수비 역할이 속성 두셋으로만 정의돼 있어서 평균을 내면 그 거친 점수가 공격 쪽 판단까지
/// 흔들기 때문이다. **순위는 공격 시 점수로 매기고, 수비 시 점수는 함께 보여 준다.**
public struct SlotFit: Sendable {
    public let slot: Tactic.Slot
    public let inPossession: RoleRating
    public let outOfPossession: RoleRating
    /// 이 선수가 **그 자리**에 얼마나 익숙한가. 국면마다 자리가 다를 수 있어서 둘이다.
    ///
    /// ``RoleRating/familiarity`` 로 갈음할 수 없다. 그쪽은 그 역할이 나올 수 있는 자리
    /// 전부에서 가장 높은 값이라, 오른쪽 윙어를 왼쪽에 세워도 만점으로 읽는다.
    /// 여기서 묻는 것은 역할이 아니라 **이 자리**다.
    public let inPossessionFamiliarity: Familiarity
    public let outOfPossessionFamiliarity: Familiarity

    /// 수비 시 적합도가 공격 시보다 확연히 떨어지는가 — 공을 잃었을 때 구멍이 되는 자리다.
    public var defensivelyExposed: Bool {
        score(in: .outOfPossession) + 10 < score(in: .inPossession)
    }

    public func rating(in phase: Role.Phase) -> RoleRating {
        phase == .inPossession ? inPossession : outOfPossession
    }

    public func familiarity(in phase: Role.Phase) -> Familiarity {
        phase == .inPossession ? inPossessionFamiliarity : outOfPossessionFamiliarity
    }

    /// 피치에 적는 점수.
    ///
    /// 원점수가 아니라 **자리 숙련도까지 반영한 점수**다. 여기서 묻는 것은 "이 역할에
    /// 얼마나 맞는 선수인가"가 아니라 "이 자리에 세우면 어떻게 되는가"이고, 뒤쪽 질문은
    /// 익숙하지 않은 자리에서 잃는 몫을 포함한다.
    public func score(in phase: Role.Phase) -> Double {
        rating(in: phase).score * familiarity(in: phase).efficiency
    }
}

public extension Player {
    /// 이 전술의 한 자리에 이 선수를 뒀을 때, 두 국면에서의 적합도.
    func fit(in slot: Tactic.Slot) -> SlotFit {
        SlotFit(slot: slot,
                inPossession: rating(for: slot.role(in: .inPossession)),
                outOfPossession: rating(for: slot.role(in: .outOfPossession)),
                inPossessionFamiliarity: familiarity(slot.position(in: .inPossession)),
                outOfPossessionFamiliarity: familiarity(slot.position(in: .outOfPossession)))
    }
}
