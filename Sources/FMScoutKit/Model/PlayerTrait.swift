import Foundation

/// 선호 플레이 — 능력치가 아니라 **버릇**이다.
///
/// 같은 능력치라도 라인을 타는 윙어(``hugsLine``)와 안으로 파고드는 윙어
/// (``cutsInsideFromRightWing``)는 다른 선수다. 역할 점수는 이걸 보지 않으므로,
/// 점수가 같은 둘을 가를 때 이쪽을 본다.
///
/// 게임은 여덟 바이트짜리 비트맵으로 들고 있고 (바이트, 비트) 짝이 곧 이름이다.
/// **한글은 게임 화면에서 그대로 옮겼다** — 지어내지 않았다. 사용자는 FM 과 이 앱을
/// 나란히 보므로 같은 버릇이 다른 말로 나오면 안 된다.
///
/// **`6,6` 은 남의 표가 틀렸다.** 그쪽은 `does_not_move_into_channels` 라 적어 뒀지만
/// 실제로는 `페널티 지역 선수` 다. 보유자 119명 중 **스트라이커가 88%**(전체 22%)이고
/// 결정력 +16.4 · 페널티킥 +15.3 · 헤더 +15.2 · 점프 +12.3 인 반면 마크 −7.4 · 태클 −10.6
/// 이다. 박스 안에 머무는 포처의 모양이지 수비적 움직임 특성일 수가 없다.
/// 외부 정본 목록(Glawster/fmsat)에도 `Penalty Box Player` 는 있고
/// `does not move into channels` 는 없다.
///
/// 예순한 자리만 뜻이 있다. 남은 세 자리 중 `6,0`(76명)과 `6,1`(208명)은 **실재하는
/// 특성이지만 이름을 아직 모른다.** 키미히가 그 증거다 — 덤프에는 비트가 여덟 개인데
/// 게임의 선수 프로필에는 일곱 개만 나오고, 남는 하나가 `6,1` 이다.
///
/// **남은 `6,0`(76명)·`6,1`(208명)은 특성이 아니다.** 서로 독립인 두 목록 — 게임의 에디터
/// 체크리스트와 외부 정본(Glawster/fmsat) — 이 똑같이 **예순한 가지**를 말하고, 그 예순한
/// 가지가 나머지 자리를 정확히 채운다. 남는 두 비트는 같은 바이트에 얹힌 다른 깃발이다.
/// 키미히가 그 증거다: 덤프에는 비트가 여덟 개인데 게임 프로필에는 일곱 개만 나온다.
/// 그래서 켜져 있어도 버린다.
///
/// **정체를 좁히는 법: 보유자의 능력치가 평균과 얼마나 다른지 본다.** 이 방법은 아는 둘로
/// 검증했다 — `7,5` 보유자는 프리킥이 +30.5 로, `7,6` 보유자는 페널티킥이 +37.0 으로
/// 각각 1위였다. 같은 잣대를 대면 `6,1`(208명)은 기술이 아니라 태도 쪽이다:
/// 승부욕 +12.0 · 활동량 +8.6 · 팀워크 +8.3 · 의사소통 +6.4. 주장 표시는 아니다 —
/// 소속팀 리더십 1위인 사람이 19% 뿐이다. `6,0`(76명)은 두드러지는 것이 없다.
///
/// **버리는 것이 맞다는 것을 게임 화면으로 확인했다.** 해리 케인은 비트가 여섯 개
/// 켜져 있는데 선호 플레이 목록에는 다섯 개만 나온다. 이름 있는 다섯이 화면의 다섯과
/// 정확히 같았다.
///
/// 이름은 Swift Testing 의 `Trait` 프로토콜과 부딪히지 않도록 `PlayerTrait` 이다.
public enum PlayerTrait: String, Sendable, CaseIterable {
    /// 왼쪽 측면 돌파 선호
    case runsWithBallDownLeft
    /// 오른쪽 측면 돌파 선호
    case runsWithBallDownRight
    /// 경기장 중앙으로 드리블함
    case runsWithBallDownCenter
    /// 페널티 박스 안으로 침투 선호
    case getsIntoOppositionArea
    /// 수비수와 풀백 사이로 침투
    case movesIntoChannels
    /// 가능할 때마다 최전방으로 침투 선호
    case getsForwardWheneverPossible
    /// 짧고 간단한 패스 선호
    case playsShortSimplePasses
    /// 스루패스를 자주 시도
    case triesKillerBallsOften
    /// 중거리 슛 선호
    case shootsFromDistance
    /// 강력한 슛 선호
    case shootsWithPower
    /// 정확한 슛 선호
    case placesShots
    /// 휘어차는 슛 선호
    case curlsBall
    /// 골키퍼를 제치는 것을 선호
    case likesToRoundKeeper
    /// 오프사이드 트랩 돌파를 선호
    case likesToBreakOffsideTrap
    /// 아웃프론트킥 선호
    case usesOutsideOfFoot
    /// 상대 선수를 엄격하게 마크
    case marksOpponentTightly
    /// 상대 선수를 거칠게 대하는 것을 선호
    case windsUpOpponents
    /// 심판과 언쟁하는 것을 선호
    case arguesWithOfficials
    /// 골문을 등지는 것을 선호
    case playsWithBackToGoal
    /// 공을 받기 위해 포지션보다 내려옴
    case comesDeepToGetBall
    /// 2대1 패스 선호
    case playsOneTwos
    /// 골키퍼를 넘기는 로빙 슛 선호
    case likesToLobKeeper
    /// 템포 조절을 선호
    case dictatesTempo
    /// 오버헤드킥을 시도
    case attemptsOverheadKicks
    /// 득점보다는 패스하는 것을 선호
    case looksForPassRatherThanScoring
    /// 스루패스 하지 않는 것을 선호
    case playsNoThroughBalls
    /// 공을 가지면 잠시 멈추는 플레이 선호
    case stopsPlay
    /// 공을 차놓고 상대를 제치는 것을 선호
    case knocksBallPastOpponent
    /// 공을 몰기 전 오른발에 공을 가지려고 시도
    case movesBallToRightFootBeforeDribble
    /// 공을 몰기 전 왼발에 공을 가지려고 시도
    case movesBallToLeftFootBeforeDribble
    /// 공을 오래 소유하는 것을 선호
    case dwellsOnBall
    /// 필요 시 상대 페널티 박스에 한 박자 늦게 침투하는 것을 선호
    case arrivesLateInOpponentsArea
    /// 위기 상황을 벗어나기 위해 개인기를 자주 시도
    case triesToPlayWayOutOfTrouble
    /// 항상 후방에 있는 것을 선호
    case staysBackAtAllTimes
    /// 약한 발을 사용하지 않는 것을 선호
    case avoidsUsingWeakerFoot
    /// 현란한 개인기를 자주 시도
    case triesTricks
    /// 먼 거리에서 프리킥 시 슛을 자주 시도
    case triesLongRangeFreeKicks
    /// 슬라이딩 태클 선호
    case divesIntoTackles
    /// 슬라이딩 태클을 하지 않는 것을 선호
    case doesNotDiveIntoTackles
    /// 양쪽 측면에서 중앙으로 침투
    case cutsInsideFromBothWings
    /// 터치라인을 따라 움직이는 것을 선호
    case hugsLine
    /// 관중들을 열광시키는 행동 선호
    case getsCrowdGoing
    /// 빠른 박자에 슛을 자주 시도
    case triesFirstTimeShots
    /// 긴 패스를 자주 시도
    case triesLongRangePasses
    /// 패스를 발밑으로 받는 것을 선호
    case likesBallPlayedIntoFeet
    /// 프리킥 시 강력한 슛 선호
    case hitsFreeKickWithPower
    /// 상대를 여러 차례 속이는 것을 선호
    case likesToBeatManRepeatedly
    /// 공을 넓은 지역으로 보내는 것을 선호
    case likesToSwitchBallToOtherFlank
    /// 빠르고 낮게 깔리는 스로인 구사
    case possessesLongFlatThrow
    /// 공을 자주 드리블
    case runsWithBallOften
    /// 공을 드물게 드리블
    case runsWithBallRarely
    /// 페널티 지역 선수
    case penaltyBoxPlayer
    /// 역습을 시작할 때 장거리 스로인 사용
    case usesLongThrowToStartCounterAttacks
    /// 중거리 슛 자제
    case refrainsFromLongShots
    /// 왼쪽 측면에서 중앙으로 침투
    case cutsInsideFromLeftWing
    /// 오른쪽 측면에서 중앙으로 침투
    case cutsInsideFromRightWing
    /// 얼리 크로스
    case crossesEarly
    /// 수비 진영에서 드리블하기
    case bringsBallOutOfDefense
    /// 프리킥을 차게 해 달라고 요구
    case asksToTakeFreeKicks
    /// 페널티킥을 차게 해 달라고 요구
    case asksToTakePenalties
    /// 발로 공을 다룸
    case playsBallWithFeet

    /// 비트맵에서의 자리.
    ///
    /// `7,5`·`7,6` 은 남의 오프셋 표에 아예 없던 자리다. 게임의 특성 목록에는 있는데
    /// 표에는 없어서 비트를 실측으로 찾았다 — 화면에 체크된 네 특성을 모두 가진 선수가
    /// 108,635명 중 **해리 윌슨 한 명**이었고, 그의 남는 비트가 `7,5` 였다.
    /// `7,6` 은 케인·이반 토니처럼 페널티를 도맡는 선수들에게 붙어 있고, 케인은 `7,5`
    /// 없이 `7,6` 만 갖는다 — 바이에른에서 페널티는 차고 프리킥은 안 차는 것과 맞는다.
    var slot: (byte: Int, bit: Int) {
        switch self {
        case .runsWithBallDownLeft: (0, 0)
        case .runsWithBallDownRight: (0, 1)
        case .runsWithBallDownCenter: (0, 2)
        case .getsIntoOppositionArea: (0, 3)
        case .movesIntoChannels: (0, 4)
        case .getsForwardWheneverPossible: (0, 5)
        case .playsShortSimplePasses: (0, 6)
        case .triesKillerBallsOften: (0, 7)
        case .shootsFromDistance: (1, 0)
        case .shootsWithPower: (1, 1)
        case .placesShots: (1, 2)
        case .curlsBall: (1, 3)
        case .likesToRoundKeeper: (1, 4)
        case .likesToBreakOffsideTrap: (1, 5)
        case .usesOutsideOfFoot: (1, 6)
        case .marksOpponentTightly: (1, 7)
        case .windsUpOpponents: (2, 0)
        case .arguesWithOfficials: (2, 1)
        case .playsWithBackToGoal: (2, 2)
        case .comesDeepToGetBall: (2, 3)
        case .playsOneTwos: (2, 4)
        case .likesToLobKeeper: (2, 5)
        case .dictatesTempo: (2, 6)
        case .attemptsOverheadKicks: (2, 7)
        case .looksForPassRatherThanScoring: (3, 0)
        case .playsNoThroughBalls: (3, 1)
        case .stopsPlay: (3, 2)
        case .knocksBallPastOpponent: (3, 3)
        case .movesBallToRightFootBeforeDribble: (3, 4)
        case .movesBallToLeftFootBeforeDribble: (3, 5)
        case .dwellsOnBall: (3, 6)
        case .arrivesLateInOpponentsArea: (3, 7)
        case .triesToPlayWayOutOfTrouble: (4, 0)
        case .staysBackAtAllTimes: (4, 1)
        case .avoidsUsingWeakerFoot: (4, 2)
        case .triesTricks: (4, 3)
        case .triesLongRangeFreeKicks: (4, 4)
        case .divesIntoTackles: (4, 5)
        case .doesNotDiveIntoTackles: (4, 6)
        case .cutsInsideFromBothWings: (4, 7)
        case .hugsLine: (5, 0)
        case .getsCrowdGoing: (5, 1)
        case .triesFirstTimeShots: (5, 2)
        case .triesLongRangePasses: (5, 3)
        case .likesBallPlayedIntoFeet: (5, 4)
        case .hitsFreeKickWithPower: (5, 5)
        case .likesToBeatManRepeatedly: (5, 6)
        case .likesToSwitchBallToOtherFlank: (5, 7)
        case .possessesLongFlatThrow: (6, 2)
        case .runsWithBallOften: (6, 3)
        case .runsWithBallRarely: (6, 4)
        case .penaltyBoxPlayer: (6, 6)
        case .usesLongThrowToStartCounterAttacks: (6, 7)
        case .refrainsFromLongShots: (7, 0)
        case .cutsInsideFromLeftWing: (7, 1)
        case .cutsInsideFromRightWing: (7, 2)
        case .crossesEarly: (7, 3)
        case .bringsBallOutOfDefense: (7, 4)
        case .asksToTakeFreeKicks: (7, 5)
        case .asksToTakePenalties: (7, 6)
        case .playsBallWithFeet: (7, 7)
        }
    }

    public var byte: Int { slot.byte }
    public var bit: Int { slot.bit }

        /// **개념 대응까지 검증됨 (2026-08-26).** `languages.fmf`의 영문 표와 한글 표를 같은
    /// 인덱스로 짝지어 61개 전부 대조했고 어긋난 것이 없다. 케이스 이름 몇 개는 옛 FM
    /// 명칭이라 게임 영문과 다르지만(`asksToTake…` → 게임 `Demands to Take…`,
    /// `likesToBeatManRepeatedly` → 게임 `Likes To Beat Opponent Repeatedly`) 한글은 맞다.
public var koreanName: String {
        switch self {
        case .runsWithBallDownLeft: "왼쪽 측면 돌파 선호"
        case .runsWithBallDownRight: "오른쪽 측면 돌파 선호"
        case .runsWithBallDownCenter: "경기장 중앙으로 드리블함"
        case .getsIntoOppositionArea: "페널티 박스 안으로 침투 선호"
        case .movesIntoChannels: "수비수와 풀백 사이로 침투"
        case .getsForwardWheneverPossible: "가능할 때마다 최전방으로 침투 선호"
        case .playsShortSimplePasses: "짧고 간단한 패스 선호"
        case .triesKillerBallsOften: "스루패스를 자주 시도"
        case .shootsFromDistance: "중거리 슛 선호"
        case .shootsWithPower: "강력한 슛 선호"
        case .placesShots: "정확한 슛 선호"
        case .curlsBall: "휘어차는 슛 선호"
        case .likesToRoundKeeper: "골키퍼를 제치는 것을 선호"
        case .likesToBreakOffsideTrap: "오프사이드 트랩 돌파를 선호"
        case .usesOutsideOfFoot: "아웃프론트킥 선호"
        case .marksOpponentTightly: "상대 선수를 엄격하게 마크"
        case .windsUpOpponents: "상대 선수를 거칠게 대하는 것을 선호"
        case .arguesWithOfficials: "심판과 언쟁하는 것을 선호"
        case .playsWithBackToGoal: "골문을 등지는 것을 선호"
        case .comesDeepToGetBall: "공을 받기 위해 포지션보다 내려옴"
        case .playsOneTwos: "2대1 패스 선호"
        case .likesToLobKeeper: "골키퍼를 넘기는 로빙 슛 선호"
        case .dictatesTempo: "템포 조절을 선호"
        case .attemptsOverheadKicks: "오버헤드킥을 시도"
        case .looksForPassRatherThanScoring: "득점보다는 패스하는 것을 선호"
        case .playsNoThroughBalls: "스루패스 하지 않는 것을 선호"
        case .stopsPlay: "공을 가지면 잠시 멈추는 플레이 선호"
        case .knocksBallPastOpponent: "공을 차놓고 상대를 제치는 것을 선호"
        case .movesBallToRightFootBeforeDribble: "공을 몰기 전 오른발에 공을 가지려고 시도"
        case .movesBallToLeftFootBeforeDribble: "공을 몰기 전 왼발에 공을 가지려고 시도"
        case .dwellsOnBall: "공을 오래 소유하는 것을 선호"
        case .arrivesLateInOpponentsArea: "필요 시 상대 페널티 박스에 한 박자 늦게 침투하는 것을 선호"
        case .triesToPlayWayOutOfTrouble: "위기 상황을 벗어나기 위해 개인기를 자주 시도"
        case .staysBackAtAllTimes: "항상 후방에 있는 것을 선호"
        case .avoidsUsingWeakerFoot: "약한 발을 사용하지 않는 것을 선호"
        case .triesTricks: "현란한 개인기를 자주 시도"
        case .triesLongRangeFreeKicks: "먼 거리에서 프리킥 시 슛을 자주 시도"
        case .divesIntoTackles: "슬라이딩 태클 선호"
        case .doesNotDiveIntoTackles: "슬라이딩 태클을 하지 않는 것을 선호"
        case .cutsInsideFromBothWings: "양쪽 측면에서 중앙으로 침투"
        case .hugsLine: "터치라인을 따라 움직이는 것을 선호"
        case .getsCrowdGoing: "관중들을 열광시키는 행동 선호"
        case .triesFirstTimeShots: "빠른 박자에 슛을 자주 시도"
        case .triesLongRangePasses: "긴 패스를 자주 시도"
        case .likesBallPlayedIntoFeet: "패스를 발밑으로 받는 것을 선호"
        case .hitsFreeKickWithPower: "프리킥 시 강력한 슛 선호"
        case .likesToBeatManRepeatedly: "상대를 여러 차례 속이는 것을 선호"
        case .likesToSwitchBallToOtherFlank: "공을 넓은 지역으로 보내는 것을 선호"
        case .possessesLongFlatThrow: "빠르고 낮게 깔리는 스로인 구사"
        case .runsWithBallOften: "공을 자주 드리블"
        case .runsWithBallRarely: "공을 드물게 드리블"
        case .penaltyBoxPlayer: "페널티 지역 선수"
        case .usesLongThrowToStartCounterAttacks: "역습을 시작할 때 장거리 스로인 사용"
        case .refrainsFromLongShots: "중거리 슛 자제"
        case .cutsInsideFromLeftWing: "왼쪽 측면에서 중앙으로 침투"
        case .cutsInsideFromRightWing: "오른쪽 측면에서 중앙으로 침투"
        case .crossesEarly: "얼리 크로스"
        case .bringsBallOutOfDefense: "수비 진영에서 드리블하기"
        case .asksToTakeFreeKicks: "프리킥을 차게 해 달라고 요구"
        case .asksToTakePenalties: "페널티킥을 차게 해 달라고 요구"
        case .playsBallWithFeet: "발로 공을 다룸"
        }
    }

    /// 덤프의 여덟 바이트를 특성 목록으로 옮긴다. 자리 순서를 지킨다 —
    /// 화면에서 늘 같은 순서로 나와야 눈이 익는다.
    ///
    /// 길이가 여덟이 아니면 아무것도 돌려주지 않는다. 프로브와 여기가 어긋난 채로
    /// 반쯤 읽으면 엉뚱한 버릇을 선수에게 붙이게 된다.
    public static func decode(_ bytes: [Int]) -> [PlayerTrait] {
        guard bytes.count == 8 else { return [] }
        return allCases.filter { bytes[$0.byte] >> $0.bit & 1 == 1 }
    }
}
