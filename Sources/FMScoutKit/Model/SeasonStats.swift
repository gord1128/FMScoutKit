import Foundation

/// 한 선수의 이번 시즌 **구단 기록**. 리그와 컵을 합한 값이고 친선은 빠진다.
///
/// FM은 대회 종류마다 칸을 따로 두고, FMProbe는 그중 「전체(구단)」 칸을 뜬다.
/// **전에는 이 칸을 1부 리그라고 적어 뒀는데 틀린 이름이었다** — 남의 오프셋 표가
/// `lvl1_slot_offset`이라 불러서 그대로 믿었다. 자카(2027-09-20)의 게임 화면과 맞춰 보니
/// 리그 2(2)·7.00과 토너먼트 1·7.90을 더한 3(2)·7.22가 이 칸이었다. 리그만 필요하면
/// ``SeasonStats/byCompetition``의 리그 칸을 쓴다.
///
/// **"출전"이 두 가지라는 것만 기억하면 된다.** ``appearances``는 실제로 뛴 경기 수
/// (선발 + 교체)이고, ``ratedAppearances``는 그중 **평점이 매겨진** 경기다.
/// FM이 평균 평점을 뒤엣것으로 나누므로 ``averageRating``도 그렇게 계산한다.
///
/// 남의 오프셋 표는 뒤엣것을 `completed_appearances`라고 불렀지만 그 이름은 틀렸다.
/// 실측 53,280명에서 **선발보다 작은 경우가 1,960건**(선발했는데 이 칸에 안 잡힘 —
/// 초반 부상·퇴장으로 보인다) 있고, `분 ÷ 이 칸`의 최댓값이 **222분**까지 간다.
/// 반면 `분 ÷ (선발+교체)`는 최대 120분(추가시간)에 중앙값 83.7분이고, 이 칸이
/// 선발+교체를 넘는 경우는 **0건**이다. 그래서 경기 수는 반드시 ``appearances``를 쓴다.
public struct SeasonStats: Sendable, Equatable {

    // ── 요약 (덤프의 `ss`) ───────────────────────────────────────────────────

    /// 뛴 시간의 합. 90분당 수치는 전부 이걸로 나눈다.
    public let minutes: Int
    /// **평점이 매겨진** 경기. 경기 수를 세는 값이 아니다 — 그건 ``appearances``다.
    /// 평균 평점의 분모로만 쓴다.
    public let ratedAppearances: Int
    public let starts: Int
    public let substituteAppearances: Int
    public let goals: Int
    public let assists: Int
    /// 골키퍼만 채워진다.
    public let goalsConceded: Int
    public let penaltiesTaken: Int
    public let penaltiesScored: Int
    public let playerOfTheMatch: Int
    public let redCards: Int
    public let yellowCards: Int
    /// 골키퍼만 채워진다.
    public let cleanSheets: Int
    /// 평점의 합에 10을 곱한 값. 평균은 ``averageRating``을 쓴다.
    public let ratingTotalX10: Int

    /// 상세 블록(덤프의 `sb`) — u16 60칸을 자리 그대로 들고 있다.
    /// 블록을 못 읽은 덤프에서는 `nil`이고, 그때 아래 이름 붙은 수치는 전부 0이 된다.
    public let detail: [Int]?

    /// 실제로 뛴 경기 수 = **선발 + 교체**. 90분당 표본이 충분한지 볼 때 이걸 쓴다.
    public var appearances: Int { starts + substituteAppearances }

    /// FM이 매기는 평균 평점. 평점이 매겨진 경기가 없으면 `nil`.
    public var averageRating: Double? {
        ratedAppearances > 0
            ? Double(ratingTotalX10) / 10.0 / Double(ratedAppearances)
            : nil
    }

    /// 90분당으로 환산한다. **경기 수가 아니라 출전 분으로 나눈다** — 교체로 20분씩
    /// 나온 선수를 선발과 나란히 놓으려면 그래야 한다.
    public func per90(_ total: Int) -> Double { per90(Double(total)) }

    /// 거리·xG 처럼 이미 소수인 값도 같은 잣대로 환산한다. **정수만 환산하고 소수를
    /// 그대로 두면 한 칸에 두 단위가 섞인다** — 90분당 표에 시즌 총 이동거리가 앉는다.
    public func per90(_ total: Double) -> Double {
        minutes > 0 ? total * 90.0 / Double(minutes) : 0
    }

    // ── 상세 (덤프의 `sb`) ───────────────────────────────────────────────────

    /// 상세 블록을 실제로 읽었는가. `false`면 아래 수치가 전부 0이다.
    public var hasDetail: Bool { detail != nil }

    private func d(_ i: Int) -> Int {
        guard let detail, i < detail.count else { return 0 }
        return detail[i]
    }

    public var teamGoals: Int { d(0) }
    public var teamGoalsConceded: Int { d(1) }
    public var gamesWon: Int { d(2) }
    public var gamesLost: Int { d(3) }
    public var passesAttempted: Int { d(4) }
    public var passesCompleted: Int { d(5) }
    public var tacklesAttempted: Int { d(6) }
    public var tacklesCompleted: Int { d(7) }
    public var headersAttempted: Int { d(8) }
    public var headersWon: Int { d(9) }
    public var dribbles: Int { d(10) }
    public var foulsMade: Int { d(11) }
    public var foulsAgainst: Int { d(12) }
    public var shots: Int { d(13) }
    public var shotsOnTarget: Int { d(14) }
    public var mistakesLeadingToGoals: Int { d(20) }
    public var openPlayCrossesCompleted: Int { d(26) }
    public var keyPasses: Int { d(27) }
    public var keyTackles: Int { d(28) }
    public var interceptions: Int { d(30) }
    public var clearCutChancesCreated: Int { d(31) }
    public var blocks: Int { d(32) }
    public var possessionLost: Int { d(34) }
    public var possessionWon: Int { d(35) }
    public var clearances: Int { d(38) }
    public var goalsFromOutsideBox: Int { d(41) }
    public var openPlayCrossesAttempted: Int { d(45) }
    public var shotsFromOutsideBox: Int { d(46) }
    public var sprints: Int { d(48) }
    public var progressivePasses: Int { d(50) }
    public var pressuresAttempted: Int { d(51) }
    public var pressuresCompleted: Int { d(52) }
    public var openPlayKeyPasses: Int { d(53) }
    public var crossesAttempted: Int { d(56) }
    public var crossesCompleted: Int { d(57) }
    public var shotsBlocked: Int { d(58) }
    public var headersLost: Int { d(59) }

    // ── 비율 ────────────────────────────────────────────────────────────────

    /// 시도가 없으면 **성공률도 없다.** 0%로 답하면 "한 번도 안 해 봤다"와
    /// "해 봤는데 다 실패했다"가 같은 얼굴이 된다.
    private func rate(_ made: Int, _ tried: Int) -> Double? {
        tried > 0 ? Double(made) / Double(tried) * 100 : nil
    }

    public var passAccuracy: Double? { rate(passesCompleted, passesAttempted) }
    public var tackleSuccess: Double? { rate(tacklesCompleted, tacklesAttempted) }
    public var headerSuccess: Double? { rate(headersWon, headersAttempted) }
    public var crossAccuracy: Double? { rate(crossesCompleted, crossesAttempted) }
    public var openPlayCrossAccuracy: Double? { rate(openPlayCrossesCompleted, openPlayCrossesAttempted) }
    public var pressureSuccess: Double? { rate(pressuresCompleted, pressuresAttempted) }
    /// 슈팅 중 유효슈팅의 비율.
    public var shotAccuracy: Double? { rate(shotsOnTarget, shots) }
    /// 슈팅이 골로 이어진 비율.
    public var shotConversion: Double? { rate(goals, shots) }
    /// 패스 중 전진 패스의 비율.
    public var progressiveShare: Double? { rate(progressivePasses, passesAttempted) }
    /// 잡은 공 중 잃지 않은 비율.
    public var possessionKept: Double? {
        let total = possessionWon + possessionLost
        return total > 0 ? Double(possessionWon) / Double(total) * 100 : nil
    }

    /// 기대보다 얼마나 더(또는 덜) 넣었는가. 상세 블록이 없으면 잴 수 없다.
    ///
    /// **양수라고 좋은 선수라는 뜻은 아니다** — 표본이 얇으면 운이 대부분이다.
    /// 시즌이 쌓일수록 0 으로 돌아가는 값이라, 짧은 구간에서는 "지금 잘 풀리고 있다"
    /// 이상으로 읽지 말 것.
    public var goalsAboveExpected: Double? {
        hasDetail ? Double(goals) - expectedGoals : nil
    }

    /// 시즌 동안 뛴 거리(km). 게임은 10배로 저장한다.
    public var distanceKM: Double { Double(d(23)) / 10.0 }
    /// 기대 득점. 게임은 100배 정수로 저장한다.
    public var expectedGoals: Double { Double(d(36)) / 100.0 }
    /// 기대 도움.
    public var expectedAssists: Double { Double(d(37)) / 100.0 }
    /// 페널티킥을 뺀 기대 득점.
    public var nonPenaltyExpectedGoals: Double { Double(d(54)) / 100.0 }
    /// 골키퍼가 막아낸 기대 실점. 양수면 예상보다 더 막아냈다는 뜻이다.
    public var expectedGoalsPrevented: Double { Double(d(47)) / 100.0 }

    /// 덤프의 `ss` 열네 칸으로 되돌린다. 아카이브가 이 순서 그대로 적어 두므로,
    /// ``init(summary:detail:)`` 과 **한 자리라도 어긋나면 안 된다.**
    var summaryValues: [Int] {
        [minutes, ratedAppearances, starts, substituteAppearances, goals, assists,
         goalsConceded, penaltiesTaken, penaltiesScored, playerOfTheMatch,
         redCards, yellowCards, cleanSheets, ratingTotalX10]
    }

    // ── 덤프에서 옮기기 ──────────────────────────────────────────────────────

    /// `ss` 열네 칸을 순서대로 옮긴다. 칸 수가 다르면 `nil` — 프로브와 여기가 어긋난
    /// 채로 계속 가면 뜻이 한 칸씩 밀린 값을 조용히 쓰게 된다.
    init?(summary s: [Int], detail: [Int]?) {
        guard s.count == 14 else { return nil }
        minutes = s[0]
        ratedAppearances = s[1]
        starts = s[2]
        substituteAppearances = s[3]
        goals = s[4]
        assists = s[5]
        goalsConceded = s[6]
        penaltiesTaken = s[7]
        penaltiesScored = s[8]
        playerOfTheMatch = s[9]
        redCards = s[10]
        yellowCards = s[11]
        cleanSheets = s[12]
        ratingTotalX10 = s[13]
        self.detail = (detail?.count == 60) ? detail : nil
    }
}
