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
    public let id: String
    public let name: String
    public let koreanName: String
    public let positions: [Position]
    public let key: Set<Attribute>
    public let preferred: Set<Attribute>

    public init(id: String, name: String, koreanName: String,
                positions: [Position], key: Set<Attribute>, preferred: Set<Attribute>) {
        self.id = id
        self.name = name
        self.koreanName = koreanName
        self.positions = positions
        self.key = key
        self.preferred = preferred
    }

    /// Weight for one attribute: meta tier scaled by this role's emphasis.
    public func weight(_ a: Attribute) -> Double {
        let meta = Weighting.metaTier[a] ?? 1.0
        if key.contains(a) { return meta * Weighting.keyMultiplier }
        if preferred.contains(a) { return meta * Weighting.preferredMultiplier }
        return meta
    }

    /// Goalkeeping attributes are dead weight for outfielders and vice versa, so each role
    /// only ever scores over the half of the attribute set that applies to it.
    public var scoredAttributes: [Attribute] {
        let gk = positions.contains(.gk)
        return Attribute.allCases.filter { (($0.group == .goalkeeping) == gk) }
    }
}

public extension Role {
    static let all: [Role] = [goalkeeper, centralDefender, ballPlayingDefender, fullBack,
                              wingBack, defensiveMidfielder, deepLyingPlaymaker, boxToBox,
                              advancedPlaymaker, winger, insideForward, advancedForward,
                              targetForward, poacher]

    static func roles(for p: Position) -> [Role] { all.filter { $0.positions.contains(p) } }

    /// The role a position is normally judged by. Picking "the first role that lists this
    /// position" gave nonsense — a left midfielder measured as a wing-back — because several
    /// roles legitimately span several slots. The mapping has to be stated, not inferred.
    static func primary(for p: Position) -> Role {
        switch p {
        case .gk: goalkeeper
        case .sw, .dc: centralDefender
        case .dl, .dr: fullBack
        case .wbl, .wbr: wingBack
        case .dm: defensiveMidfielder
        case .mc: boxToBox
        case .ml, .mr: winger
        case .aml, .amr: insideForward
        case .amc: advancedPlaymaker
        case .st: advancedForward
        }
    }

    static let goalkeeper = Role(
        id: "gk", name: "Goalkeeper", koreanName: "골키퍼", positions: [.gk],
        key: [.reflexes, .handling, .oneOnOnes, .positioning, .concentration, .agility],
        preferred: [.commandOfArea, .aerialReach, .communication, .anticipation, .decisions,
                    .kicking, .composure])

    static let centralDefender = Role(
        id: "cd", name: "Central Defender", koreanName: "중앙 수비수", positions: [.dc, .sw],
        key: [.marking, .tackling, .positioning, .heading, .jumpingReach, .strength, .concentration],
        preferred: [.anticipation, .decisions, .bravery, .composure, .pace, .acceleration, .aggression])

    static let ballPlayingDefender = Role(
        id: "bpd", name: "Ball-Playing Defender", koreanName: "볼 플레잉 수비수", positions: [.dc, .sw],
        key: [.marking, .tackling, .positioning, .passing, .composure, .vision, .heading],
        preferred: [.firstTouch, .technique, .decisions, .anticipation, .jumpingReach, .strength])

    static let fullBack = Role(
        id: "fb", name: "Full-Back", koreanName: "풀백", positions: [.dl, .dr],
        key: [.marking, .tackling, .positioning, .stamina, .workRate, .pace, .acceleration],
        preferred: [.crossing, .anticipation, .concentration, .teamwork, .decisions, .dribbling])

    static let wingBack = Role(
        id: "wb", name: "Wing-Back", koreanName: "윙백", positions: [.wbl, .wbr, .dl, .dr, .ml, .mr],
        key: [.crossing, .dribbling, .stamina, .workRate, .pace, .acceleration, .tackling],
        preferred: [.passing, .firstTouch, .technique, .teamwork, .offTheBall, .marking, .balance])

    static let defensiveMidfielder = Role(
        id: "dm", name: "Defensive Midfielder", koreanName: "수비형 미드필더", positions: [.dm, .mc],
        key: [.tackling, .positioning, .anticipation, .concentration, .teamwork, .workRate],
        preferred: [.marking, .passing, .composure, .decisions, .strength, .stamina, .aggression])

    static let deepLyingPlaymaker = Role(
        id: "dlp", name: "Deep-Lying Playmaker", koreanName: "딥라잉 플레이메이커",
        positions: [.dm, .mc],
        key: [.passing, .vision, .composure, .firstTouch, .technique, .decisions],
        preferred: [.anticipation, .teamwork, .positioning, .tackling, .flair, .concentration])

    static let boxToBox = Role(
        id: "b2b", name: "Box-to-Box Midfielder", koreanName: "박스투박스",
        positions: [.mc, .dm],
        key: [.stamina, .workRate, .passing, .tackling, .offTheBall, .teamwork],
        preferred: [.longShots, .finishing, .dribbling, .strength, .determination, .decisions,
                    .anticipation, .acceleration])

    static let advancedPlaymaker = Role(
        id: "ap", name: "Advanced Playmaker", koreanName: "공격형 플레이메이커",
        positions: [.amc, .mc, .aml, .amr],
        key: [.passing, .vision, .technique, .firstTouch, .composure, .offTheBall],
        preferred: [.dribbling, .flair, .decisions, .anticipation, .teamwork, .agility])

    static let winger = Role(
        id: "w", name: "Winger", koreanName: "윙어", positions: [.aml, .amr, .ml, .mr],
        key: [.crossing, .dribbling, .pace, .acceleration, .technique, .agility],
        preferred: [.passing, .firstTouch, .offTheBall, .flair, .stamina, .workRate, .balance])

    static let insideForward = Role(
        id: "if", name: "Inside Forward", koreanName: "인사이드 포워드", positions: [.aml, .amr],
        key: [.dribbling, .finishing, .firstTouch, .technique, .acceleration, .pace, .offTheBall],
        preferred: [.passing, .composure, .flair, .agility, .balance, .longShots])

    static let advancedForward = Role(
        id: "af", name: "Advanced Forward", koreanName: "전진 공격수", positions: [.st],
        key: [.finishing, .offTheBall, .composure, .acceleration, .pace, .firstTouch],
        preferred: [.dribbling, .technique, .anticipation, .decisions, .agility, .balance,
                    .determination])

    static let targetForward = Role(
        id: "tf", name: "Target Forward", koreanName: "타깃 공격수", positions: [.st],
        key: [.heading, .strength, .jumpingReach, .bravery, .offTheBall, .finishing],
        preferred: [.firstTouch, .composure, .teamwork, .balance, .determination, .aggression])

    static let poacher = Role(
        id: "poa", name: "Poacher", koreanName: "포처", positions: [.st],
        key: [.finishing, .offTheBall, .anticipation, .composure],
        preferred: [.firstTouch, .acceleration, .pace, .heading, .technique, .determination])
}
