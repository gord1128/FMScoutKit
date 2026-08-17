import Foundation

/// How much an attribute is worth to a role, before normalisation.
///
/// Two layers multiply together, which is what keeps the ratings honest:
///
/// 1. **Meta tier** — some attributes move matches more than others whatever the role. This is
///    a heuristic drawn from the community's attribute-testing consensus, not something FM
///    publishes, so it lives in one place and is meant to be tuned rather than trusted blindly.
/// 2. **Role weight** — key attributes ×1.5, preferred ×1.2, everything else ×1.
///
/// A role therefore never ignores an attribute outright: a centre-back with no pace is still
/// penalised, just less than a full-back would be.
public struct Weighting: Sendable {
    /// Attributes that move matches whatever the role, grouped by FM-Arena's FM26 attribute
    /// testing: every player set to 12, one attribute raised to 18 and then dropped to 1,
    /// 645+ matches per configuration against five AI managers.
    ///
    /// **Why the multipliers are gentle rather than proportional to the measured effect.**
    /// That testing reports acceleration at roughly twenty times the impact of crossing, but it
    /// measures *marginal match impact inside one tactic*, which is not the question this app
    /// asks. Passing, Vision, Marking, Tackling, Technique and First Touch do not appear in the
    /// results at all — not because they are worthless, but because the test cannot see them.
    /// Applying the raw ratio would collapse every rating into "how fast is he", so the tiers
    /// tilt the scale instead of deciding it, and the role layer keeps its say.
    ///
    /// Source: FM-Arena, *I tested the attributes of FM26* (2026). Re-check after every FM
    /// patch — FM24→FM26 already doubled Finishing and tripled Long Shots.
    public enum MetaTier: Double, Sendable {
        case decisive = 1.50      // 1군: 속도·가속도
        case major = 1.30         // 2군
        case notable = 1.20       // 3군
        case moderate = 1.15      // 4군
        case slight = 1.10        // 5군
        case untested = 1.00      // 테스트에 안 나온 속성 — 없는 게 아니라 측정되지 않은 것
    }

    public static let metaTier: [Attribute: Double] = {
        var w = [Attribute: Double]()
        for a in Attribute.allCases { w[a] = MetaTier.untested.rawValue }
        func tier(_ t: MetaTier, _ attrs: [Attribute]) { for a in attrs { w[a] = t.rawValue } }
        tier(.decisive, [.pace, .acceleration])
        tier(.major,    [.workRate, .jumpingReach, .agility])
        tier(.notable,  [.finishing, .dribbling, .concentration])
        tier(.moderate, [.anticipation, .composure, .longShots, .determination])
        tier(.slight,   [.balance, .strength, .stamina, .aggression])
        return w
    }()

    public static let keyMultiplier = 1.5
    public static let preferredMultiplier = 1.2
}

/// A way of playing a position. Key attributes are what the role lives or dies on;
/// preferred ones separate a good fit from an adequate one.
public struct Role: Identifiable, Sendable {

    /// FM26은 듀티를 없애고 역할을 국면별로 둘로 나눴다. 한 선수가 공격 시 한 역할,
    /// 수비 시 다른 역할을 맡는다 — 볼 플레잉 센터백으로 빌드업을 시작하고, 공을 잃으면
    /// 스토퍼로 나가 끊는 식이다. 두 역할은 요구하는 속성이 다르므로 따로 잰다.
    public enum Phase: String, Codable, Sendable, CaseIterable {
        case inPossession, outOfPossession

        public var koreanName: String {
            switch self {
            // FM26 한국어판이 이 두 국면을 부르는 이름 그대로다. 앱이 쓰던 "공격 시 /
            // 수비 시"도, 전술 화면이 쓰던 "공격 국면 / 수비 국면"도 게임에는 없는 말이었다.
            case .inPossession: "공 소유 시"
            case .outOfPossession: "공 미소유 시"
            }
        }
    }

    public let id: String
    public let name: String
    public let koreanName: String
    public let phase: Phase
    public let positions: [Position]
    public let key: Set<Attribute>
    public let preferred: Set<Attribute>

    /// 점수 한 항: 능력치 자리와 그 가중치.
    struct Term: Sendable {
        let index: Int
        let weight: Double
    }

    /// 점수에 실제로 들어가는 항들. **역할을 만들 때 한 번 계산하고 끝이다.**
    ///
    /// 예전에는 `rating(for:)`이 부를 때마다 `scoredAttributes`가 집합을 합치고 능력치
    /// 마흔일곱 개를 걸러 새 배열을 냈다. 선수 한 명의 최적 역할을 찾는 데 그 일이 마흔 번,
    /// 6만 8천 명이면 270만 번이라, 검색 한 번이 10초였다.
    let terms: [Term]
    /// 모든 능력치가 만점일 때의 점수. 나누는 값이라 미리 더해 둔다.
    let possible: Double
    /// 자리를 소화하는 정도는 이 자리들 중 가장 나은 것으로 본다. `Familiarity`는 등급이
    /// 올라갈수록 원 수치도 큰 값이라, 가장 높은 수치 하나만 찾으면 된다.
    let positionIndices: [Int]

    public init(id: String, name: String, koreanName: String, phase: Phase = .inPossession,
                positions: [Position], key: Set<Attribute>, preferred: Set<Attribute>) {
        self.id = id
        self.name = name
        self.koreanName = koreanName
        self.phase = phase
        self.positions = positions
        self.key = key
        self.preferred = preferred

        let named = key.union(preferred)
        let scored: [Attribute] = named.isEmpty
            ? Attribute.allCases.filter { ($0.group == .goalkeeping) == positions.contains(.gk) }
            : Attribute.allCases.filter { named.contains($0) }
        var terms = [Term](); terms.reserveCapacity(scored.count)
        var possible = 0.0
        for a in scored {
            let meta = Weighting.metaTier[a] ?? 1.0
            let w = key.contains(a) ? meta * Weighting.keyMultiplier
                : preferred.contains(a) ? meta * Weighting.preferredMultiplier : meta
            terms.append(Term(index: a.rawValue, weight: w))
            possible += w * 95
        }
        self.terms = terms
        self.possible = possible
        self.positionIndices = positions.map(\.rawValue)
    }

    /// Weight for one attribute: meta tier scaled by this role's emphasis.
    public func weight(_ a: Attribute) -> Double {
        let meta = Weighting.metaTier[a] ?? 1.0
        if key.contains(a) { return meta * Weighting.keyMultiplier }
        if preferred.contains(a) { return meta * Weighting.preferredMultiplier }
        return meta
    }

    /// The attributes this role is actually scored over — its own, and nothing else.
    ///
    /// This used to be every attribute that applied to the position (all forty-seven outfield
    /// ones), with the role merely nudging a handful of weights. That made the role almost
    /// irrelevant: a Winger and a Playmaking Winger differ by a few multipliers out of
    /// forty-seven terms, so the same player scored the same to within a tenth of a point in
    /// either, and choosing a role changed nothing a user could see. FM judges a role on the
    /// attributes it names; so do we.
    ///
    /// A role with nothing named falls back to everything its side of the goalkeeping line,
    /// which is the old behaviour and is better than dividing by zero.
    public var scoredAttributes: [Attribute] {
        terms.compactMap { Attribute(rawValue: $0.index) }
    }
}

public extension Role {
    /// 역할 전체 — 공격 시 40개 + 수비 시 28개. `Roles+FM26.swift`가 생성한다.
    static let all: [Role] = inPossessionRoles + outOfPossessionRoles

    /// 한 국면의 역할들. 카탈로그가 이미 국면별로 나뉘어 있으니 매번 거르지 않는다 —
    /// 이 목록을 부르는 자리가 선수 6만 8천 명을 도는 고리 안에 있다.
    /// 두 배열이 실제로 국면대로 나뉘어 있다는 것은 `ScoringTests`가 지킨다.
    static func all(in phase: Phase) -> [Role] {
        phase == .inPossession ? inPossessionRoles : outOfPossessionRoles
    }

    static func byID(_ id: String) -> Role? {
        all.first { $0.id == id } ?? legacyIDs[id].flatMap { alias in all.first { $0.id == alias } }
    }

    /// FM26 카탈로그로 갈아타기 전에 저장된 전술들이 쓰던 id. 없으면 그 자리의 기본 역할로
    /// 떨어지는데, 그러면 사용자가 골라 둔 것(볼 플레잉 센터백 같은)이 조용히 사라진다.
    private static let legacyIDs: [String: String] = [
        "gk": "goalkeeper", "cd": "centreBack", "bpd": "ballPlayingCentreBack",
        "fb": "fullBack", "wb": "wingBack", "dm": "defensiveMidfielder",
        "dlp": "deepLyingPlaymaker", "b2b": "boxToBoxMidfielder",
        "ap": "advancedPlaymaker", "w": "winger", "if": "insideForward",
        "af": "centreForward", "tf": "targetForward", "poa": "poacher",
    ]

    /// 이 포지션에서 고를 수 있는 역할들. 국면을 주면 그쪽만.
    static func roles(for p: Position, phase: Phase? = nil) -> [Role] {
        all.filter { $0.positions.contains(p) && (phase == nil || $0.phase == phase) }
    }

    /// 전술을 모를 때 이 포지션을 재는 기준 역할. 국면마다 하나씩.
    ///
    /// "그 포지션을 포함하는 첫 역할"로 고르게 뒀다가 왼쪽 미드가 윙백으로 평가된 적이 있다.
    /// 매핑은 추론이 아니라 적어 두어야 한다.
    static func primary(for p: Position, phase: Phase = .inPossession) -> Role {
        switch (p, phase) {
        case (.gk, .inPossession): goalkeeper
        case (.sw, .inPossession), (.dc, .inPossession): centreBack
        case (.dl, .inPossession), (.dr, .inPossession): fullBack
        case (.wbl, .inPossession), (.wbr, .inPossession): wingBack
        case (.dm, .inPossession): defensiveMidfielder
        case (.mc, .inPossession): centralMidfielder
        case (.ml, .inPossession), (.mr, .inPossession): wideMidfielder
        case (.aml, .inPossession), (.amr, .inPossession): winger
        case (.amc, .inPossession): attackingMidfielder
        case (.st, .inPossession): centreForward

        case (.gk, .outOfPossession): lineHoldingKeeperOOP
        case (.sw, .outOfPossession), (.dc, .outOfPossession): coveringCentreBackOOP
        case (.dl, .outOfPossession), (.dr, .outOfPossession): holdingFullBackOOP
        case (.wbl, .outOfPossession), (.wbr, .outOfPossession): holdingWingBackOOP
        case (.dm, .outOfPossession): screeningDefensiveMidfielderOOP
        case (.mc, .outOfPossession): screeningCentralMidfielderOOP
        case (.ml, .outOfPossession), (.mr, .outOfPossession): trackingWideMidfielderOOP
        case (.aml, .outOfPossession), (.amr, .outOfPossession): trackingWingerOOP
        case (.amc, .outOfPossession): trackingAttackingMidfielderOOP
        case (.st, .outOfPossession): trackingCentreForwardOOP
        }
    }
}
