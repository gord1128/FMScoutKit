import Foundation

/// 총량으로 볼지 90분당으로 볼지.
///
/// **기본은 90분당이다.** 총량으로 줄을 세우면 그냥 많이 뛴 선수가 이긴다 —
/// 마흔 경기에 키패스 60회(90분당 1.5)보다 스무 경기에 40회(90분당 2.0)가 더 만들어 낸다.
public enum StatBasis: Sendable, Hashable {
    case total
    case per90
}

/// 스탯 테이블의 한 열.
///
/// 선수 상세의 ``ProductionMetric``과 형제지만 하는 일이 다르다. 저쪽은 역할 안에서 한
/// 선수를 재는 잣대 하나이고, 이쪽은 **여러 선수를 한 줄에 세우기 위한 열**이라
/// 화면에 필요한 것(한글 이름 · 비율인가 · 소수 자리)을 함께 들고 있다.
public struct StatColumn: Sendable, Identifiable, Hashable {

    /// 열이 내는 값의 성격. 표시 방법과 기준 적용 여부를 함께 정한다.
    public enum Kind: Sendable, Hashable {
        /// 셀 수 있는 것. 기준(총량/90분당)을 탄다.
        case count
        /// 백분율(패스 성공률). 기준을 안 탄다 — 90분당 성공률이라는 것은 없다.
        case percent
        /// 백분율이 **아닌** 비율(평균 평점). 기준을 안 탄다.
        ///
        /// ``percent``와 갈라 둔 이유는 실제 자료를 훑다가 평점 7.19가 화면에 **"7%"**로
        /// 찍혔기 때문이다. 둘 다 "이미 나눗셈"이라 한 종류로 묶었는데, 나눗셈이라는 것과
        /// 백분율이라는 것은 다르다.
        case ratio(digits: Int)
        /// 소수로 오는 총량(xG · 이동거리). 기준을 탄다.
        case decimal(digits: Int)
    }

    public enum Group: String, Sendable, CaseIterable {
        case general = "일반", attack = "공격", pass = "패스", defend = "수비", physical = "피지컬"
    }

    public let id: String
    public let koreanName: String
    public let group: Group
    public let kind: Kind

    /// **꾸준히 뛰는 선수라면 값이 0일 수 없는 지표인가.**
    ///
    /// 이것이 리그가 그 지표를 기록하는지 판정하는 근거다. 패스·태클·압박은 아흔 분을
    /// 뛰고 0일 수 없으니 그 리그 전원이 0이면 **안 한 게 아니라 안 적힌 것**이다.
    /// 반대로 골은 대부분의 선수가 0이라 같은 규칙을 걸면 리그가 통째로 사라진다.
    public let isUniversal: Bool

    let read: @Sendable (SeasonStats) -> Double?

    public static func == (a: StatColumn, b: StatColumn) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }

    /// 총량/90분당 전환이 뜻이 있는 열인가. 비율은 이미 나눗셈이라 안 탄다 —
    /// 고르개를 그려 놓으면 눌러도 아무 일이 없어서 고장으로 읽힌다.
    public var takesBasis: Bool {
        switch kind {
        case .percent, .ratio: false
        case .count, .decimal: true
        }
    }

    /// 이 기준에서의 값. 없으면 `nil` — **0으로 바꾸지 않는다.**
    public func value(_ s: SeasonStats, basis: StatBasis) -> Double? {
        guard let raw = read(s) else { return nil }
        switch kind {
        case .percent, .ratio: return raw
        case .count, .decimal: return basis == .per90 ? s.per90(raw) : raw
        }
    }

    /// 화면에 적을 글자.
    public func text(_ v: Double, basis: StatBasis) -> String {
        switch kind {
        case .percent: return String(format: "%.0f%%", v)
        case .ratio(let digits), .decimal(let digits): return String(format: "%.\(digits)f", v)
        case .count: return basis == .per90 ? String(format: "%.2f", v) : String(Int(v.rounded()))
        }
    }

    private init(_ id: String, _ name: String, _ group: Group, _ kind: Kind,
                 universal: Bool = true, _ read: @escaping @Sendable (SeasonStats) -> Double?) {
        self.id = id; self.koreanName = name; self.group = group; self.kind = kind
        self.isUniversal = universal; self.read = read
    }

    /// 세는 지표. 상세 블록이 없으면 값이 없다 — 0이 아니다.
    private static func count(_ id: String, _ name: String, _ group: Group,
                              universal: Bool = true,
                              _ f: @escaping @Sendable (SeasonStats) -> Int) -> StatColumn {
        StatColumn(id, name, group, .count, universal: universal) {
            $0.hasDetail ? Double(f($0)) : nil
        }
    }

    // ── 일반 ────────────────────────────────────────────────────────────────

    public static let appearances = StatColumn("apps", "경기", .general, .count, universal: false) {
        Double($0.appearances)
    }
    public static let minutes = StatColumn("min", "출전 분", .general, .count, universal: false) {
        Double($0.minutes)
    }
    public static let averageRating = StatColumn("rating", "평균 평점", .general, .ratio(digits: 2)) {
        $0.averageRating
    }

    // ── 공격 ────────────────────────────────────────────────────────────────

    public static let goals = StatColumn("goals", "골", .attack, .count, universal: false) {
        Double($0.goals)
    }
    public static let assists = StatColumn("assists", "도움", .attack, .count, universal: false) {
        Double($0.assists)
    }
    public static let expectedGoals = StatColumn("xg", "기대 득점", .attack, .decimal(digits: 2)) {
        $0.hasDetail ? $0.expectedGoals : nil
    }
    public static let expectedAssists = StatColumn("xa", "기대 도움", .attack, .decimal(digits: 2)) {
        $0.hasDetail ? $0.expectedAssists : nil
    }
    public static let shots = count("shots", "슈팅", .attack) { $0.shots }
    public static let shotAccuracy = StatColumn("shotacc", "유효 슈팅률", .attack, .percent) {
        $0.shotAccuracy
    }

    // ── 패스 ────────────────────────────────────────────────────────────────

    public static let passesAttempted = count("pass", "패스 시도", .pass) { $0.passesAttempted }
    public static let passAccuracy = StatColumn("passacc", "패스 성공률", .pass, .percent) {
        $0.passAccuracy
    }
    public static let keyPasses = count("keypass", "키 패스", .pass) { $0.keyPasses }
    public static let progressivePasses = count("prog", "전진 패스", .pass) { $0.progressivePasses }
    public static let crossesAttempted = count("cross", "크로스 시도", .pass) { $0.crossesAttempted }

    // ── 수비 ────────────────────────────────────────────────────────────────

    public static let tacklesAttempted = count("tackle", "태클 시도", .defend) { $0.tacklesAttempted }
    public static let tackleSuccess = StatColumn("tackleacc", "태클 성공률", .defend, .percent) {
        $0.tackleSuccess
    }
    public static let interceptions = count("int", "인터셉트", .defend) { $0.interceptions }
    public static let clearances = count("clear", "클리어", .defend) { $0.clearances }
    public static let headersWon = count("head", "헤더 성공", .defend) { $0.headersWon }

    // ── 피지컬 ──────────────────────────────────────────────────────────────

    public static let pressuresAttempted = count("press", "압박 시도", .physical) {
        $0.pressuresAttempted
    }
    public static let sprints = count("sprint", "스프린트", .physical) { $0.sprints }
    public static let distance = StatColumn("dist", "이동 거리(km)", .physical, .decimal(digits: 1)) {
        $0.hasDetail ? $0.distanceKM : nil
    }
    public static let dribbles = count("drib", "드리블", .physical) { $0.dribbles }

    /// 고르개에 내는 순서. 묶음별로 모여 있다.
    public static let all: [StatColumn] = [
        .appearances, .minutes, .averageRating,
        .goals, .assists, .expectedGoals, .expectedAssists, .shots, .shotAccuracy,
        .passesAttempted, .passAccuracy, .keyPasses, .progressivePasses, .crossesAttempted,
        .tacklesAttempted, .tackleSuccess, .interceptions, .clearances, .headersWon,
        .pressuresAttempted, .sprints, .distance, .dribbles,
    ]

    /// 처음 열리는 표의 열.
    public static let defaults: [StatColumn] = [
        .appearances, .averageRating, .goals, .assists, .expectedGoals, .passAccuracy,
    ]
}
