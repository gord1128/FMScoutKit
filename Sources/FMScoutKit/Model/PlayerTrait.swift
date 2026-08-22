import Foundation

/// 선호 플레이 — 능력치가 아니라 **버릇**이다.
///
/// 같은 능력치라도 라인을 타는 윙어(``hugsLine``)와 안으로 파고드는 윙어
/// (``cutsInsideFromRightWing``)는 다른 선수다. 역할 점수는 이걸 보지 않으므로,
/// 점수가 같은 둘을 가를 때 이쪽을 본다.
///
/// 게임은 여덟 바이트짜리 비트맵으로 들고 있고 (바이트, 비트) 짝이 곧 이름이다.
/// 쉰아홉 자리만 뜻이 있고 나머지 다섯 자리는 비어 있다 — 켜져 있어도 버린다.
///
/// 이름은 Swift Testing 의 `Trait` 프로토콜과 부딪히지 않도록 `PlayerTrait` 이다.
public enum PlayerTrait: String, Sendable, CaseIterable {
    /// 왼쪽 측면 드리블 돌파
    case runsWithBallDownLeft
    /// 오른쪽 측면 드리블 돌파
    case runsWithBallDownRight
    /// 중앙 드리블 돌파
    case runsWithBallDownCenter
    /// 상대 박스 침투
    case getsIntoOppositionArea
    /// 채널 침투
    case movesIntoChannels
    /// 기회 되면 전진
    case getsForwardWheneverPossible
    /// 짧고 간결한 패스
    case playsShortSimplePasses
    /// 결정적 패스 시도
    case triesKillerBallsOften
    /// 중거리 슛 시도
    case shootsFromDistance
    /// 강한 슛
    case shootsWithPower
    /// 구석을 노리는 슛
    case placesShots
    /// 감아 차기
    case curlsBall
    /// 골키퍼 제치기
    case likesToRoundKeeper
    /// 오프사이드 트랩 돌파
    case likesToBreakOffsideTrap
    /// 아웃프런트 사용
    case usesOutsideOfFoot
    /// 상대 밀착 마크
    case marksOpponentTightly
    /// 상대 도발
    case windsUpOpponents
    /// 심판 항의
    case arguesWithOfficials
    /// 등지고 볼 간수
    case playsWithBackToGoal
    /// 내려와 볼 받기
    case comesDeepToGetBall
    /// 원투 패스
    case playsOneTwos
    /// 로빙 슛
    case likesToLobKeeper
    /// 템포 조율
    case dictatesTempo
    /// 오버헤드 킥 시도
    case attemptsOverheadKicks
    /// 슛보다 패스
    case looksForPassRatherThanScoring
    /// 스루패스 자제
    case playsNoThroughBalls
    /// 볼 잡고 지연
    case stopsPlay
    /// 밀어 놓고 돌파
    case knocksBallPastOpponent
    /// 오른발로 옮긴 뒤 드리블
    case movesBallToRightFootBeforeDribble
    /// 왼발로 옮긴 뒤 드리블
    case movesBallToLeftFootBeforeDribble
    /// 볼 오래 소유
    case dwellsOnBall
    /// 뒤늦은 박스 침투
    case arrivesLateInOpponentsArea
    /// 압박 속 탈압박 시도
    case triesToPlayWayOutOfTrouble
    /// 항상 후방 대기
    case staysBackAtAllTimes
    /// 약발 회피
    case avoidsUsingWeakerFoot
    /// 개인기 시도
    case triesTricks
    /// 장거리 프리킥 시도
    case triesLongRangeFreeKicks
    /// 뛰어드는 태클
    case divesIntoTackles
    /// 뛰어들지 않는 태클
    case doesNotDiveIntoTackles
    /// 양 측면에서 안으로 파고들기
    case cutsInsideFromBothWings
    /// 터치라인 붙어 뛰기
    case hugsLine
    /// 관중 호응 유도
    case getsCrowdGoing
    /// 원터치 슛 시도
    case triesFirstTimeShots
    /// 긴 패스 시도
    case triesLongRangePasses
    /// 발밑 패스 선호
    case likesBallPlayedIntoFeet
    /// 강한 프리킥
    case hitsFreeKickWithPower
    /// 반복 돌파 시도
    case likesToBeatManRepeatedly
    /// 반대 측면 전환
    case likesToSwitchBallToOtherFlank
    /// 길고 낮은 스로인
    case possessesLongFlatThrow
    /// 드리블 자주
    case runsWithBallOften
    /// 드리블 자제
    case runsWithBallRarely
    /// 채널 침투 안 함
    case doesNotMoveIntoChannels
    /// 롱스로로 역습 시작
    case usesLongThrowToStartCounterAttacks
    /// 중거리 슛 자제
    case refrainsFromLongShots
    /// 왼쪽에서 안으로 파고들기
    case cutsInsideFromLeftWing
    /// 오른쪽에서 안으로 파고들기
    case cutsInsideFromRightWing
    /// 얼리 크로스
    case crossesEarly
    /// 후방에서 볼 운반
    case bringsBallOutOfDefense
    /// 발로 처리하는 골키퍼
    case playsBallWithFeet

    /// 비트맵에서의 자리.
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
        case .doesNotMoveIntoChannels: (6, 6)
        case .usesLongThrowToStartCounterAttacks: (6, 7)
        case .refrainsFromLongShots: (7, 0)
        case .cutsInsideFromLeftWing: (7, 1)
        case .cutsInsideFromRightWing: (7, 2)
        case .crossesEarly: (7, 3)
        case .bringsBallOutOfDefense: (7, 4)
        case .playsBallWithFeet: (7, 7)
        }
    }

    public var byte: Int { slot.byte }
    public var bit: Int { slot.bit }

    public var koreanName: String {
        switch self {
        case .runsWithBallDownLeft: "왼쪽 측면 드리블 돌파"
        case .runsWithBallDownRight: "오른쪽 측면 드리블 돌파"
        case .runsWithBallDownCenter: "중앙 드리블 돌파"
        case .getsIntoOppositionArea: "상대 박스 침투"
        case .movesIntoChannels: "채널 침투"
        case .getsForwardWheneverPossible: "기회 되면 전진"
        case .playsShortSimplePasses: "짧고 간결한 패스"
        case .triesKillerBallsOften: "결정적 패스 시도"
        case .shootsFromDistance: "중거리 슛 시도"
        case .shootsWithPower: "강한 슛"
        case .placesShots: "구석을 노리는 슛"
        case .curlsBall: "감아 차기"
        case .likesToRoundKeeper: "골키퍼 제치기"
        case .likesToBreakOffsideTrap: "오프사이드 트랩 돌파"
        case .usesOutsideOfFoot: "아웃프런트 사용"
        case .marksOpponentTightly: "상대 밀착 마크"
        case .windsUpOpponents: "상대 도발"
        case .arguesWithOfficials: "심판 항의"
        case .playsWithBackToGoal: "등지고 볼 간수"
        case .comesDeepToGetBall: "내려와 볼 받기"
        case .playsOneTwos: "원투 패스"
        case .likesToLobKeeper: "로빙 슛"
        case .dictatesTempo: "템포 조율"
        case .attemptsOverheadKicks: "오버헤드 킥 시도"
        case .looksForPassRatherThanScoring: "슛보다 패스"
        case .playsNoThroughBalls: "스루패스 자제"
        case .stopsPlay: "볼 잡고 지연"
        case .knocksBallPastOpponent: "밀어 놓고 돌파"
        case .movesBallToRightFootBeforeDribble: "오른발로 옮긴 뒤 드리블"
        case .movesBallToLeftFootBeforeDribble: "왼발로 옮긴 뒤 드리블"
        case .dwellsOnBall: "볼 오래 소유"
        case .arrivesLateInOpponentsArea: "뒤늦은 박스 침투"
        case .triesToPlayWayOutOfTrouble: "압박 속 탈압박 시도"
        case .staysBackAtAllTimes: "항상 후방 대기"
        case .avoidsUsingWeakerFoot: "약발 회피"
        case .triesTricks: "개인기 시도"
        case .triesLongRangeFreeKicks: "장거리 프리킥 시도"
        case .divesIntoTackles: "뛰어드는 태클"
        case .doesNotDiveIntoTackles: "뛰어들지 않는 태클"
        case .cutsInsideFromBothWings: "양 측면에서 안으로 파고들기"
        case .hugsLine: "터치라인 붙어 뛰기"
        case .getsCrowdGoing: "관중 호응 유도"
        case .triesFirstTimeShots: "원터치 슛 시도"
        case .triesLongRangePasses: "긴 패스 시도"
        case .likesBallPlayedIntoFeet: "발밑 패스 선호"
        case .hitsFreeKickWithPower: "강한 프리킥"
        case .likesToBeatManRepeatedly: "반복 돌파 시도"
        case .likesToSwitchBallToOtherFlank: "반대 측면 전환"
        case .possessesLongFlatThrow: "길고 낮은 스로인"
        case .runsWithBallOften: "드리블 자주"
        case .runsWithBallRarely: "드리블 자제"
        case .doesNotMoveIntoChannels: "채널 침투 안 함"
        case .usesLongThrowToStartCounterAttacks: "롱스로로 역습 시작"
        case .refrainsFromLongShots: "중거리 슛 자제"
        case .cutsInsideFromLeftWing: "왼쪽에서 안으로 파고들기"
        case .cutsInsideFromRightWing: "오른쪽에서 안으로 파고들기"
        case .crossesEarly: "얼리 크로스"
        case .bringsBallOutOfDefense: "후방에서 볼 운반"
        case .playsBallWithFeet: "발로 처리하는 골키퍼"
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
