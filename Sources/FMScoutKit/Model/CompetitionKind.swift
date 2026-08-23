import Foundation

/// 시즌 기록이 갈려 있는 여덟 칸.
///
/// FM은 한 선수의 기록을 대회 **종류**별로 따로 센다. 우리는 1.31부터 그중 한 칸만 읽고
/// 그것을 「1부 리그」라고 불러 왔는데, 남의 오프셋 표가 그렇게 이름 붙여 놓은 것을 그대로
/// 믿은 것이었다. 실제로는 리그와 컵이 합쳐진 **구단 합계**다.
///
/// 자카의 게임 화면(2027-09-20)과 한 자리도 안 틀리게 맞춰서 갈랐다:
/// 비공식 경기 1(2)·6.67 = ``friendly`` · 리그 2(2)·7.00 = ``league`` ·
/// 토너먼트 1·7.90 = ``cup`` · 전체(구단) 3(2)·7.22 = ``club``.
///
/// 그리고 ``club`` = ``league`` + ``cup`` + ``continental`` 이 **58,423명 전원,
/// 틀린 사람 0명**으로 성립한다. 국가대표는 구단 합계에 들어가지 않는다.
public enum CompetitionKind: Int, Sendable, Hashable, CaseIterable {
    /// 비공식 경기(친선). 구단 합계에 들어가지 않는다.
    case friendly = 0
    case league = 1
    /// 게임 화면의 「토너먼트」. 국내 컵이다.
    case cup = 2
    /// 대륙 대회. 유럽 대회에 나가는 구단의 선수에게만 있다 — 이 칸을 가진 선수가 많은
    /// 구단은 리베르타도레스에 나가는 남미 팀들과 뉴캐슬·레알·바이에른이고,
    /// 유럽에 못 나간 구단(선덜랜드·레스터)은 한 명도 없다.
    case continental = 3
    /// 전체(구단) = ``league`` + ``cup`` + ``continental``.
    case club = 5
    /// 국가대표.
    ///
    /// 국가대표 칸은 **둘(`4`·`7`)이고 우리는 이쪽만 쓴다.** 둘 다 국가대표인 것은
    /// 확실하다 — 보유자의 **100%가 A매치 기록을 갖고**, 리그만 뛴 대조군은 8%다.
    /// 하지만 어느 쪽이 상위 집합인지 모른다: 53%가 정확히 같고 9%는 `7`이 더 작다.
    /// 게임 화면에는 국가대표 행이 하나뿐이라 대 볼 데도 없다. 그래서 **더 흔한 쪽
    /// 하나만** 보여 준다(3,152명 대 1,156명). 둘을 더하면 겹치는 만큼 부풀고,
    /// 포함 관계라고 적으면 9%에게 거짓말이 된다.
    case international = 7

    // `6`번 칸은 일부러 빠져 있다. 한 시즌 모양(프리미어 437명 중앙값 25경기)이라
    // 「지난 시즌」인 줄 알았는데, 게임 화면과 대 보니 **세 선수 모두 어떤 카드와도
    // 안 맞았다** — 리브라멘투는 26선발 7교체·평점 7.09인데 화면의 2026/27 전체(구단)은
    // 37(7)·7.03이고, 벨링엄은 37경기 10골인데 그의 2026/27 리그가 이미 11골이라
    // 리그를 포함하는 어떤 조합도 될 수 없다. 뜻을 모르는 값에 이름을 붙이면
    // 화면에 조용히 틀린 숫자가 앉으므로, 정체가 밝혀질 때까지 아예 읽지 않는다.
    // 재는 데 쓴 값은 FMProbe 의 `OFFSETS-mac.md` 에 그대로 적어 뒀다.

    /// 게임이 쓰는 말. 앞의 넷은 화면에서 확인한 표기이고, 나머지는 화면에 같은 자리가
    /// 없어 우리가 붙인 이름이다.
    public var koreanName: String {
        switch self {
        case .friendly: "친선"
        case .league: "리그"
        case .cup: "컵"
        case .continental: "대륙 대회"
        case .club: "전체(구단)"
        case .international: "국가대표"
        }
    }

    /// 구단 합계를 이루는 대회들. 선수 상세의 대회별 표는 이 순서로 놓는다.
    public static let clubCompetitions: [CompetitionKind] = [.league, .cup, .continental]
}

/// 통산 성적. 선수 기록의 `+0x108`에 달린 u16 배열에서 온다.
///
/// **두 선수의 게임 화면과 맞춰 확인했다** — 자카 556경기·43골, 벨링엄 255경기·65골.
///
/// 한때 도움도 읽는다고 적었는데 **틀렸다.** 자카에게서 13이 화면의 도움 13과 맞아
/// 그런 줄 알았는데, 벨링엄은 같은 자리가 3이고 화면은 13이다.
/// **한 명이 맞았다고 뜻을 아는 것이 아니다.**
public struct CareerTotals: Sendable, Hashable {
    public let appearances: Int
    public let leagueAppearances: Int
    public let goals: Int
    public let leagueGoals: Int

    /// 덤프의 `car` 네 칸. 칸 수가 다르면 `nil` — 프로브와 여기가 어긋난 채로 가면
    /// 뜻이 한 칸씩 밀린 값을 조용히 쓰게 된다.
    public init?(_ v: [Int]) {
        guard v.count == 4 else { return nil }
        appearances = v[0]
        leagueAppearances = v[1]
        goals = v[2]
        leagueGoals = v[3]
    }
}
