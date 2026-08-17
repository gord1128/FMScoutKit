// 이 파일은 생성됩니다 — 직접 고치지 마세요.
//   python3 Tools/generate-roles.py > Sources/FMScoutKit/Scoring/Roles+FM26.swift
//
// 출처: Tools/fm26_roles.csv (JelmerBouma1985/fm-ai-assistent에서 가져옴).
// FM26은 듀티를 없애고 역할을 **공격 시 / 수비 시** 두 벌로 나눴다. 여기 담긴 68개가
// 그 두 벌이다 — 공격 40, 수비 28. 수비 역할의 속성이 두셋뿐인 것은 빠뜨린 게 아니라
// 그렇게 정의돼 있어서다: SI는 수비 역할 적합도를 "포지션 친숙도 + 그 역할의 핵심 속성"
// 이라고만 말한다.
//
// 교차 검증: SI 공식 소개 글이 예로 든 역할(No-Nonsense Goalkeeper, Ball-Playing
// Goalkeeper, Overlapping Centre-Back, Wide Forward, Channel Forward)이 모두 여기 있다.

import Foundation

public extension Role {
    // ── 공격 시 ──────────────────────────────────────────
    static let goalkeeper = Role(
        id: "goalkeeper",
        name: "Goalkeeper", koreanName: "골키퍼",
        phase: .inPossession,
        positions: [.gk],
        key: [.aerialReach, .commandOfArea, .communication, .handling, .reflexes, .agility, .concentration, .positioning],
        preferred: [.kicking, .oneOnOnes, .throwing, .anticipation, .decisions])

    static let ballPlayingGoalkeeper = Role(
        id: "ballPlayingGoalkeeper",
        name: "Ball-Playing Goalkeeper", koreanName: "볼 플레잉 골키퍼",
        phase: .inPossession,
        positions: [.gk],
        key: [.aerialReach, .commandOfArea, .communication, .handling, .kicking, .reflexes, .agility, .concentration, .positioning],
        preferred: [.eccentricity, .oneOnOnes, .throwing, .anticipation, .composure, .decisions, .passing])

    static let noNonsenseGoalkeeper = Role(
        id: "noNonsenseGoalkeeper",
        name: "No-Nonsense Goalkeeper", koreanName: "안정형 골키퍼",
        phase: .inPossession,
        positions: [.gk],
        key: [.aerialReach, .commandOfArea, .communication, .handling, .reflexes, .agility, .concentration, .positioning],
        preferred: [.oneOnOnes, .anticipation, .decisions])

    static let centreBack = Role(
        id: "centreBack",
        name: "Centre-Back", koreanName: "센터백",
        phase: .inPossession,
        positions: [.dc, .sw],
        key: [.heading, .marking, .tackling, .anticipation, .positioning, .jumpingReach, .strength],
        preferred: [.aggression, .bravery, .composure, .concentration, .decisions, .pace])

    static let ballPlayingCentreBack = Role(
        id: "ballPlayingCentreBack",
        name: "Ball-Playing Centre-Back", koreanName: "볼 플레잉 센터백",
        phase: .inPossession,
        positions: [.dc, .sw],
        key: [.heading, .marking, .passing, .tackling, .anticipation, .composure, .positioning, .jumpingReach, .strength],
        preferred: [.firstTouch, .technique, .aggression, .bravery, .concentration, .decisions, .vision, .pace])

    static let noNonsenseCentreBack = Role(
        id: "noNonsenseCentreBack",
        name: "No-Nonsense Centre-Back", koreanName: "안정형 센터백",
        phase: .inPossession,
        positions: [.dc, .sw],
        key: [.heading, .marking, .tackling, .anticipation, .positioning, .jumpingReach, .strength],
        preferred: [.aggression, .bravery, .concentration, .pace])

    static let wideCentreBack = Role(
        id: "wideCentreBack",
        name: "Wide Centre-Back", koreanName: "와이드 센터백",
        phase: .inPossession,
        positions: [.dc],
        key: [.heading, .marking, .tackling, .anticipation, .positioning, .jumpingReach, .strength],
        preferred: [.dribbling, .aggression, .bravery, .composure, .concentration, .decisions, .workRate, .acceleration, .agility, .pace, .stamina])

    static let advancedCentreBack = Role(
        id: "advancedCentreBack",
        name: "Advanced Centre-Back", koreanName: "전진형 센터백",
        phase: .inPossession,
        positions: [.dc, .sw],
        key: [.heading, .marking, .passing, .tackling, .technique, .anticipation, .composure, .decisions, .positioning, .teamwork, .jumpingReach, .strength],
        preferred: [.dribbling, .firstTouch, .aggression, .bravery, .concentration, .vision, .pace, .stamina])

    static let overlappingCentreBack = Role(
        id: "overlappingCentreBack",
        name: "Overlapping Centre-Back", koreanName: "오버래핑 센터백",
        phase: .inPossession,
        positions: [.dc, .sw],
        key: [.crossing, .heading, .marking, .tackling, .anticipation, .workRate, .jumpingReach, .pace, .stamina, .strength],
        preferred: [.dribbling, .technique, .aggression, .bravery, .composure, .concentration, .decisions, .offTheBall, .positioning, .acceleration, .agility])

    static let fullBack = Role(
        id: "fullBack",
        name: "Full-Back", koreanName: "풀백",
        phase: .inPossession,
        positions: [.dl, .dr],
        key: [.marking, .tackling, .anticipation, .concentration, .positioning, .teamwork, .acceleration],
        preferred: [.crossing, .dribbling, .passing, .technique, .decisions, .workRate, .agility, .pace, .stamina])

    static let insideFullBack = Role(
        id: "insideFullBack",
        name: "Inside Full-Back", koreanName: "인사이드 풀백",
        phase: .inPossession,
        positions: [.dl, .dr],
        key: [.heading, .marking, .tackling, .anticipation, .positioning, .strength],
        preferred: [.dribbling, .aggression, .bravery, .composure, .concentration, .decisions, .workRate, .acceleration, .agility, .jumpingReach, .pace, .stamina])

    static let insideWingBack = Role(
        id: "insideWingBack",
        name: "Inside Wing-Back", koreanName: "인사이드 윙백",
        phase: .inPossession,
        positions: [.dl, .dr, .wbl, .wbr],
        key: [.passing, .tackling, .anticipation, .composure, .decisions, .positioning, .teamwork, .acceleration],
        preferred: [.firstTouch, .marking, .technique, .concentration, .workRate, .agility, .pace, .stamina])

    static let playmakingWingBack = Role(
        id: "playmakingWingBack",
        name: "Playmaking Wing-Back", koreanName: "플레이메이킹 윙백",
        phase: .inPossession,
        positions: [.dl, .dr, .wbl, .wbr],
        key: [.firstTouch, .passing, .tackling, .technique, .composure, .decisions, .positioning, .teamwork, .vision, .acceleration],
        preferred: [.crossing, .dribbling, .marking, .anticipation, .concentration, .offTheBall, .positioning, .workRate, .agility, .pace, .stamina])

    static let wingBack = Role(
        id: "wingBack",
        name: "Wing-Back", koreanName: "윙백",
        phase: .inPossession,
        positions: [.dl, .dr, .wbl, .wbr],
        key: [.crossing, .marking, .tackling, .teamwork, .workRate, .acceleration, .pace, .stamina],
        preferred: [.dribbling, .firstTouch, .passing, .technique, .anticipation, .concentration, .decisions, .offTheBall, .positioning, .agility, .balance])

    static let advancedWingBack = Role(
        id: "advancedWingBack",
        name: "Advanced Wing-Back", koreanName: "전진형 윙백",
        phase: .inPossession,
        positions: [.wbl, .wbr],
        key: [.crossing, .dribbling, .technique, .offTheBall, .teamwork, .workRate, .acceleration, .agility, .pace, .stamina],
        preferred: [.firstTouch, .marking, .passing, .tackling, .anticipation, .decisions, .flair, .positioning, .balance])

    static let defensiveMidfielder = Role(
        id: "defensiveMidfielder",
        name: "Defensive Midfielder", koreanName: "수비형 미드필더",
        phase: .inPossession,
        positions: [.dm],
        key: [.tackling, .anticipation, .concentration, .positioning, .teamwork],
        preferred: [.firstTouch, .marking, .passing, .aggression, .composure, .decisions, .workRate, .stamina, .strength])

    static let boxToBoxMidfielder = Role(
        id: "boxToBoxMidfielder",
        name: "Box-to-Box Midfielder", koreanName: "박스 투 박스 미드필더",
        phase: .inPossession,
        positions: [.dm],
        key: [.passing, .tackling, .offTheBall, .teamwork, .workRate, .stamina],
        preferred: [.dribbling, .finishing, .firstTouch, .longShots, .technique, .aggression, .anticipation, .composure, .decisions, .positioning, .acceleration, .balance, .pace, .strength])

    static let boxToBoxPlaymaker = Role(
        id: "boxToBoxPlaymaker",
        name: "Box-to-Box Playmaker", koreanName: "박스 투 박스 플레이메이커",
        phase: .inPossession,
        positions: [.dm],
        key: [.firstTouch, .passing, .technique, .composure, .decisions, .offTheBall, .teamwork, .vision, .workRate, .stamina],
        preferred: [.dribbling, .marking, .tackling, .anticipation, .positioning, .acceleration, .agility, .balance, .pace])

    static let deepLyingPlaymaker = Role(
        id: "deepLyingPlaymaker",
        name: "Deep-Lying Playmaker", koreanName: "딥라잉 플레이메이커",
        phase: .inPossession,
        positions: [.dm],
        key: [.firstTouch, .passing, .technique, .composure, .decisions, .offTheBall, .teamwork, .vision],
        preferred: [.marking, .tackling, .anticipation, .concentration, .offTheBall, .positioning, .workRate, .balance, .stamina])

    static let halfBack = Role(
        id: "halfBack",
        name: "Half-Back", koreanName: "하프백",
        phase: .inPossession,
        positions: [.dm],
        key: [.heading, .marking, .tackling, .anticipation, .concentration, .positioning, .teamwork, .jumpingReach, .strength],
        preferred: [.firstTouch, .passing, .aggression, .bravery, .composure, .decisions, .workRate, .stamina])

    static let centralMidfielder = Role(
        id: "centralMidfielder",
        name: "Central Midfielder", koreanName: "중앙 미드필더",
        phase: .inPossession,
        positions: [.mc],
        key: [.firstTouch, .passing, .tackling, .decisions, .teamwork],
        preferred: [.technique, .anticipation, .composure, .concentration, .offTheBall, .positioning, .vision, .workRate, .stamina])

    static let advancedPlaymaker = Role(
        id: "advancedPlaymaker",
        name: "Advanced Playmaker", koreanName: "전진형 플레이메이커",
        phase: .inPossession,
        positions: [.mc, .amc],
        key: [.firstTouch, .passing, .technique, .composure, .decisions, .offTheBall, .teamwork, .vision],
        preferred: [.crossing, .dribbling, .anticipation, .flair, .acceleration, .agility])

    static let midfieldPlaymaker = Role(
        id: "midfieldPlaymaker",
        name: "Midfield Playmaker", koreanName: "미드필드 플레이메이커",
        phase: .inPossession,
        positions: [.mc],
        key: [.firstTouch, .passing, .technique, .composure, .decisions, .offTheBall, .teamwork, .vision],
        preferred: [.dribbling, .tackling, .anticipation, .flair, .positioning, .workRate, .agility, .stamina])

    static let wideCentralMidfielder = Role(
        id: "wideCentralMidfielder",
        name: "Wide Central Midfielder", koreanName: "와이드 중앙 미드필더",
        phase: .inPossession,
        positions: [.mc],
        key: [.firstTouch, .passing, .tackling, .decisions, .teamwork],
        preferred: [.crossing, .dribbling, .technique, .anticipation, .composure, .concentration, .offTheBall, .positioning, .vision, .workRate, .agility, .stamina])

    static let wideMidfielder = Role(
        id: "wideMidfielder",
        name: "Wide Midfielder", koreanName: "와이드 미드필더",
        phase: .inPossession,
        positions: [.ml, .mr],
        key: [.crossing, .passing, .technique, .teamwork, .workRate, .pace, .stamina],
        preferred: [.dribbling, .firstTouch, .anticipation, .composure, .offTheBall, .vision, .acceleration, .agility])

    static let insideWinger = Role(
        id: "insideWinger",
        name: "Inside Winger", koreanName: "인사이드 윙어",
        phase: .inPossession,
        positions: [.ml, .mr, .aml, .amr],
        key: [.dribbling, .firstTouch, .technique, .composure, .teamwork, .acceleration, .agility],
        preferred: [.crossing, .longShots, .passing, .anticipation, .flair, .offTheBall, .vision, .workRate, .balance, .pace, .stamina])

    static let playmakingWinger = Role(
        id: "playmakingWinger",
        name: "Playmaking Winger", koreanName: "플레이메이킹 윙어",
        phase: .inPossession,
        positions: [.ml, .mr, .aml, .amr],
        key: [.crossing, .dribbling, .firstTouch, .passing, .technique, .composure, .decisions, .offTheBall, .teamwork, .vision, .acceleration],
        preferred: [.anticipation, .flair, .workRate, .agility, .pace, .stamina])

    static let winger = Role(
        id: "winger",
        name: "Winger", koreanName: "윙어",
        phase: .inPossession,
        positions: [.ml, .mr, .aml, .amr],
        key: [.crossing, .dribbling, .technique, .teamwork, .acceleration, .agility, .pace],
        preferred: [.firstTouch, .passing, .anticipation, .flair, .offTheBall, .workRate, .balance, .stamina])

    static let attackingMidfielder = Role(
        id: "attackingMidfielder",
        name: "Attacking Midfielder", koreanName: "공격형 미드필더",
        phase: .inPossession,
        positions: [.mc, .amc],
        key: [.firstTouch, .longShots, .passing, .technique, .composure, .flair, .offTheBall],
        preferred: [.crossing, .dribbling, .finishing, .anticipation, .decisions, .vision, .acceleration, .agility])

    static let channelMidfielder = Role(
        id: "channelMidfielder",
        name: "Channel Midfielder", koreanName: "채널 미드필더",
        phase: .inPossession,
        positions: [.mc, .amc],
        key: [.crossing, .firstTouch, .passing, .technique, .composure, .offTheBall, .workRate, .acceleration],
        preferred: [.dribbling, .longShots, .anticipation, .decisions, .flair, .vision, .agility, .pace, .stamina])

    static let freeRole = Role(
        id: "freeRole",
        name: "Free Role", koreanName: "프리 롤",
        phase: .inPossession,
        positions: [.amc],
        key: [.dribbling, .firstTouch, .longShots, .passing, .technique, .composure, .flair, .offTheBall, .vision],
        preferred: [.crossing, .finishing, .anticipation, .decisions, .acceleration, .agility])

    static let secondStriker = Role(
        id: "secondStriker",
        name: "Second Striker", koreanName: "세컨드 스트라이커",
        phase: .inPossession,
        positions: [.amc],
        key: [.finishing, .firstTouch, .anticipation, .composure, .offTheBall, .acceleration],
        preferred: [.dribbling, .longShots, .passing, .technique, .concentration, .decisions, .workRate, .agility, .pace, .stamina])

    static let wideForward = Role(
        id: "wideForward",
        name: "Wide Forward", koreanName: "와이드 포워드",
        phase: .inPossession,
        positions: [.aml, .amr],
        key: [.dribbling, .firstTouch, .technique, .anticipation, .offTheBall, .acceleration, .agility, .pace],
        preferred: [.crossing, .finishing, .passing, .composure, .flair, .workRate, .balance, .stamina])

    static let insideForward = Role(
        id: "insideForward",
        name: "Inside Forward", koreanName: "인사이드 포워드",
        phase: .inPossession,
        positions: [.aml, .amr],
        key: [.dribbling, .firstTouch, .technique, .anticipation, .composure, .offTheBall, .acceleration, .agility],
        preferred: [.crossing, .finishing, .longShots, .passing, .flair, .vision, .workRate, .balance, .pace, .stamina])

    static let centreForward = Role(
        id: "centreForward",
        name: "Centre Forward", koreanName: "센터 포워드",
        phase: .inPossession,
        positions: [.st],
        key: [.finishing, .firstTouch, .heading, .technique, .composure, .offTheBall, .acceleration, .strength],
        preferred: [.dribbling, .passing, .anticipation, .decisions, .agility, .balance, .jumpingReach, .pace])

    static let channelForward = Role(
        id: "channelForward",
        name: "Channel Forward", koreanName: "채널 포워드",
        phase: .inPossession,
        positions: [.st],
        key: [.dribbling, .finishing, .firstTouch, .technique, .composure, .offTheBall, .workRate, .acceleration],
        preferred: [.crossing, .heading, .passing, .anticipation, .decisions, .agility, .balance, .pace, .stamina])

    static let deepLyingForward = Role(
        id: "deepLyingForward",
        name: "Deep-Lying Forward", koreanName: "딥라잉 포워드",
        phase: .inPossession,
        positions: [.st],
        key: [.finishing, .firstTouch, .technique, .composure, .offTheBall, .strength],
        preferred: [.dribbling, .passing, .anticipation, .decisions, .teamwork, .vision, .balance])

    static let falseNine = Role(
        id: "falseNine",
        name: "False Nine", koreanName: "폴스 나인",
        phase: .inPossession,
        positions: [.st],
        key: [.dribbling, .firstTouch, .passing, .technique, .composure, .decisions, .offTheBall, .teamwork, .vision, .acceleration],
        preferred: [.finishing, .anticipation, .flair, .agility, .balance])

    static let poacher = Role(
        id: "poacher",
        name: "Poacher", koreanName: "포처",
        phase: .inPossession,
        positions: [.st],
        key: [.finishing, .heading, .anticipation, .composure, .concentration, .offTheBall, .acceleration],
        preferred: [.firstTouch, .technique, .decisions, .balance])

    static let targetForward = Role(
        id: "targetForward",
        name: "Target Forward", koreanName: "타겟 포워드",
        phase: .inPossession,
        positions: [.st],
        key: [.finishing, .heading, .aggression, .bravery, .composure, .offTheBall, .balance, .jumpingReach, .strength],
        preferred: [.firstTouch, .anticipation, .decisions, .teamwork])

    // ── 수비 시 ──────────────────────────────────────────
    static let lineHoldingKeeperOOP = Role(
        id: "lineHoldingKeeper-oop",
        name: "Line-Holding Keeper", koreanName: "라인 홀딩 키퍼",
        phase: .outOfPossession,
        positions: [.gk],
        key: [.positioning, .concentration],
        preferred: [])

    static let sweeperKeeperOOP = Role(
        id: "sweeperKeeper-oop",
        name: "Sweeper Keeper", koreanName: "스위퍼 키퍼",
        phase: .outOfPossession,
        positions: [.gk],
        key: [.rushingOut, .anticipation, .decisions],
        preferred: [])

    static let coveringCentreBackOOP = Role(
        id: "coveringCentreBack-oop",
        name: "Covering Centre-Back", koreanName: "커버링 센터백",
        phase: .outOfPossession,
        positions: [.dc, .sw],
        key: [.anticipation, .pace, .marking],
        preferred: [])

    static let stoppingCentreBackOOP = Role(
        id: "stoppingCentreBack-oop",
        name: "Stopping Centre-Back", koreanName: "스토핑 센터백",
        phase: .outOfPossession,
        positions: [.dc, .sw],
        key: [.aggression, .tackling, .strength],
        preferred: [])

    static let coveringWideCentreBackOOP = Role(
        id: "coveringWideCentreBack-oop",
        name: "Covering Wide Centre-Back", koreanName: "커버링 와이드 센터백",
        phase: .outOfPossession,
        positions: [.dc],
        key: [.anticipation, .pace, .marking],
        preferred: [])

    static let stoppingWideCentreBackOOP = Role(
        id: "stoppingWideCentreBack-oop",
        name: "Stopping Wide Centre-Back", koreanName: "스토핑 와이드 센터백",
        phase: .outOfPossession,
        positions: [.dc],
        key: [.aggression, .tackling, .strength],
        preferred: [])

    static let holdingFullBackOOP = Role(
        id: "holdingFullBack-oop",
        name: "Holding Full-Back", koreanName: "홀딩 풀백",
        phase: .outOfPossession,
        positions: [.dl, .dr],
        key: [.positioning, .concentration, .marking],
        preferred: [])

    static let pressingFullBackOOP = Role(
        id: "pressingFullBack-oop",
        name: "Pressing Full-Back", koreanName: "압박형 풀백",
        phase: .outOfPossession,
        positions: [.dl, .dr],
        key: [.aggression, .workRate, .anticipation],
        preferred: [])

    static let holdingWingBackOOP = Role(
        id: "holdingWingBack-oop",
        name: "Holding Wing-Back", koreanName: "홀딩 윙백",
        phase: .outOfPossession,
        positions: [.wbl, .wbr],
        key: [.positioning, .concentration, .marking],
        preferred: [])

    static let pressingWingBackOOP = Role(
        id: "pressingWingBack-oop",
        name: "Pressing Wing-Back", koreanName: "압박형 윙백",
        phase: .outOfPossession,
        positions: [.wbl, .wbr],
        key: [.aggression, .workRate, .anticipation],
        preferred: [])

    static let droppingDefensiveMidfielderOOP = Role(
        id: "droppingDefensiveMidfielder-oop",
        name: "Dropping Defensive Midfielder", koreanName: "드롭핑 수비형 미드필더",
        phase: .outOfPossession,
        positions: [.dm],
        key: [.positioning, .decisions, .anticipation],
        preferred: [])

    static let pressingDefensiveMidfielderOOP = Role(
        id: "pressingDefensiveMidfielder-oop",
        name: "Pressing Defensive Midfielder", koreanName: "압박형 수비형 미드필더",
        phase: .outOfPossession,
        positions: [.dm],
        key: [.aggression, .workRate, .anticipation],
        preferred: [])

    static let screeningDefensiveMidfielderOOP = Role(
        id: "screeningDefensiveMidfielder-oop",
        name: "Screening Defensive Midfielder", koreanName: "스크리닝 수비형 미드필더",
        phase: .outOfPossession,
        positions: [.dm],
        key: [.positioning, .concentration, .marking],
        preferred: [])

    static let wideCoveringDefensiveMidfielderOOP = Role(
        id: "wideCoveringDefensiveMidfielder-oop",
        name: "Wide Covering Defensive Midfielder", koreanName: "와이드 커버링 수비형 미드필더",
        phase: .outOfPossession,
        positions: [.dm],
        key: [.anticipation, .pace, .workRate],
        preferred: [])

    static let pressingCentralMidfielderOOP = Role(
        id: "pressingCentralMidfielder-oop",
        name: "Pressing Central Midfielder", koreanName: "압박형 중앙 미드필더",
        phase: .outOfPossession,
        positions: [.mc],
        key: [.aggression, .workRate, .anticipation],
        preferred: [])

    static let screeningCentralMidfielderOOP = Role(
        id: "screeningCentralMidfielder-oop",
        name: "Screening Central Midfielder", koreanName: "스크리닝 중앙 미드필더",
        phase: .outOfPossession,
        positions: [.mc],
        key: [.positioning, .concentration, .marking],
        preferred: [])

    static let wideCoveringCentralMidfielderOOP = Role(
        id: "wideCoveringCentralMidfielder-oop",
        name: "Wide Covering Central Midfielder", koreanName: "와이드 커버링 중앙 미드필더",
        phase: .outOfPossession,
        positions: [.mc],
        key: [.anticipation, .pace, .workRate],
        preferred: [])

    static let trackingWideMidfielderOOP = Role(
        id: "trackingWideMidfielder-oop",
        name: "Tracking Wide Midfielder", koreanName: "추적형 와이드 미드필더",
        phase: .outOfPossession,
        positions: [.ml, .mr],
        key: [.marking, .workRate, .stamina],
        preferred: [])

    static let wideOutletWideMidfielderOOP = Role(
        id: "wideOutletWideMidfielder-oop",
        name: "Wide Outlet Wide Midfielder", koreanName: "측면 지향 와이드 미드필더",
        phase: .outOfPossession,
        positions: [.ml, .mr],
        key: [.offTheBall, .pace, .anticipation],
        preferred: [])

    static let centralOutletAttackingMidfielderOOP = Role(
        id: "centralOutletAttackingMidfielder-oop",
        name: "Central Outlet Attacking Midfielder", koreanName: "중앙 지향 공격형 미드필더",
        phase: .outOfPossession,
        positions: [.amc],
        key: [.offTheBall, .decisions, .anticipation],
        preferred: [])

    static let splittingOutletAttackingMidfielderOOP = Role(
        id: "splittingOutletAttackingMidfielder-oop",
        name: "Splitting Outlet Attacking Midfielder", koreanName: "분리 지향 공격형 미드필더",
        phase: .outOfPossession,
        positions: [.amc],
        key: [.offTheBall, .pace, .anticipation],
        preferred: [])

    static let trackingAttackingMidfielderOOP = Role(
        id: "trackingAttackingMidfielder-oop",
        name: "Tracking Attacking Midfielder", koreanName: "추적형 공격형 미드필더",
        phase: .outOfPossession,
        positions: [.amc],
        key: [.marking, .workRate, .stamina],
        preferred: [])

    static let insideOutletWingerOOP = Role(
        id: "insideOutletWinger-oop",
        name: "Inside Outlet Winger", koreanName: "인사이드 지향 윙어",
        phase: .outOfPossession,
        positions: [.aml, .amr],
        key: [.offTheBall, .decisions, .anticipation],
        preferred: [])

    static let trackingWingerOOP = Role(
        id: "trackingWinger-oop",
        name: "Tracking Winger", koreanName: "추적형 윙어",
        phase: .outOfPossession,
        positions: [.aml, .amr],
        key: [.marking, .workRate, .stamina],
        preferred: [])

    static let wideOutletWingerOOP = Role(
        id: "wideOutletWinger-oop",
        name: "Wide Outlet Winger", koreanName: "측면 지향 윙어",
        phase: .outOfPossession,
        positions: [.aml, .amr],
        key: [.offTheBall, .pace, .anticipation],
        preferred: [])

    static let centralOutletCentreForwardOOP = Role(
        id: "centralOutletCentreForward-oop",
        name: "Central Outlet Centre Forward", koreanName: "중앙 지향 센터 포워드",
        phase: .outOfPossession,
        positions: [.st],
        key: [.offTheBall, .decisions, .anticipation],
        preferred: [])

    static let splittingOutletCentreForwardOOP = Role(
        id: "splittingOutletCentreForward-oop",
        name: "Splitting Outlet Centre Forward", koreanName: "분리 지향 센터 포워드",
        phase: .outOfPossession,
        positions: [.st],
        key: [.offTheBall, .pace, .anticipation],
        preferred: [])

    static let trackingCentreForwardOOP = Role(
        id: "trackingCentreForward-oop",
        name: "Tracking Centre Forward", koreanName: "추적형 센터 포워드",
        phase: .outOfPossession,
        positions: [.st],
        key: [.marking, .workRate, .stamina],
        preferred: [])

    /// 공격 시 역할 40개.
    static let inPossessionRoles: [Role] = [
        goalkeeper,
        ballPlayingGoalkeeper,
        noNonsenseGoalkeeper,
        centreBack,
        ballPlayingCentreBack,
        noNonsenseCentreBack,
        wideCentreBack,
        advancedCentreBack,
        overlappingCentreBack,
        fullBack,
        insideFullBack,
        insideWingBack,
        playmakingWingBack,
        wingBack,
        advancedWingBack,
        defensiveMidfielder,
        boxToBoxMidfielder,
        boxToBoxPlaymaker,
        deepLyingPlaymaker,
        halfBack,
        centralMidfielder,
        advancedPlaymaker,
        midfieldPlaymaker,
        wideCentralMidfielder,
        wideMidfielder,
        insideWinger,
        playmakingWinger,
        winger,
        attackingMidfielder,
        channelMidfielder,
        freeRole,
        secondStriker,
        wideForward,
        insideForward,
        centreForward,
        channelForward,
        deepLyingForward,
        falseNine,
        poacher,
        targetForward]

    /// 수비 시 역할 28개.
    static let outOfPossessionRoles: [Role] = [
        lineHoldingKeeperOOP,
        sweeperKeeperOOP,
        coveringCentreBackOOP,
        stoppingCentreBackOOP,
        coveringWideCentreBackOOP,
        stoppingWideCentreBackOOP,
        holdingFullBackOOP,
        pressingFullBackOOP,
        holdingWingBackOOP,
        pressingWingBackOOP,
        droppingDefensiveMidfielderOOP,
        pressingDefensiveMidfielderOOP,
        screeningDefensiveMidfielderOOP,
        wideCoveringDefensiveMidfielderOOP,
        pressingCentralMidfielderOOP,
        screeningCentralMidfielderOOP,
        wideCoveringCentralMidfielderOOP,
        trackingWideMidfielderOOP,
        wideOutletWideMidfielderOOP,
        centralOutletAttackingMidfielderOOP,
        splittingOutletAttackingMidfielderOOP,
        trackingAttackingMidfielderOOP,
        insideOutletWingerOOP,
        trackingWingerOOP,
        wideOutletWingerOOP,
        centralOutletCentreForwardOOP,
        splittingOutletCentreForwardOOP,
        trackingCentreForwardOOP]
}

