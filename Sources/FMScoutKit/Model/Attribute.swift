import Foundation

/// A slot in the player object's 55-byte attribute array (`+0x157` on macOS FM26).
///
/// Values are stored 1..100 with sub-point precision — five raw points per displayed point —
/// so a raw 38 is a displayed 7.6, not a rounding error. Treating the array as "always a
/// multiple of 5" silently discards half the database; see `displayed` and `precise`.
public enum Attribute: Int, CaseIterable, Sendable {
    // technical
    case crossing = 0x00, dribbling, finishing, heading, longShots, marking, offTheBall,
         passing, penaltyTaking, tackling, vision
    // goalkeeping
    case handling = 0x0B, aerialReach, commandOfArea, communication, kicking, throwing
    // mental / gk continued
    case anticipation = 0x11, decisions, oneOnOnes, positioning, reflexes
    case firstTouch = 0x16, technique
    case flair = 0x1A, corners, teamwork, workRate, longThrows, eccentricity, rushingOut, punching
    case acceleration = 0x22, freeKicks, strength, stamina, pace, jumpingReach, leadership
    case balance = 0x2A, bravery
    case aggression = 0x2D, agility
    case naturalFitness = 0x32, determination, composure, concentration

    public var name: String {
        switch self {
        case .crossing: "Crossing";              case .dribbling: "Dribbling"
        case .finishing: "Finishing";            case .heading: "Heading"
        case .longShots: "Long Shots";           case .marking: "Marking"
        case .offTheBall: "Off the Ball";        case .passing: "Passing"
        case .penaltyTaking: "Penalty Taking";   case .tackling: "Tackling"
        case .vision: "Vision";                  case .handling: "Handling"
        case .aerialReach: "Aerial Reach";       case .commandOfArea: "Command of Area"
        case .communication: "Communication";    case .kicking: "Kicking"
        case .throwing: "Throwing";              case .anticipation: "Anticipation"
        case .decisions: "Decisions";            case .oneOnOnes: "One on Ones"
        case .positioning: "Positioning";        case .reflexes: "Reflexes"
        case .firstTouch: "First Touch";         case .technique: "Technique"
        case .flair: "Flair";                    case .corners: "Corners"
        case .teamwork: "Teamwork";              case .workRate: "Work Rate"
        case .longThrows: "Long Throws";         case .eccentricity: "Eccentricity"
        case .rushingOut: "Rushing Out";         case .punching: "Punching"
        case .acceleration: "Acceleration";      case .freeKicks: "Free Kicks"
        case .strength: "Strength";              case .stamina: "Stamina"
        case .pace: "Pace";                      case .jumpingReach: "Jumping Reach"
        case .leadership: "Leadership";          case .balance: "Balance"
        case .bravery: "Bravery";                case .aggression: "Aggression"
        case .agility: "Agility";                case .naturalFitness: "Natural Fitness"
        case .determination: "Determination";    case .composure: "Composure"
        case .concentration: "Concentration"
        }
    }

    public var koreanName: String {
        switch self {
        case .crossing: "크로스";        case .dribbling: "드리블"
        case .finishing: "결정력";       case .heading: "헤딩"
        case .longShots: "중거리슛";     case .marking: "마크"
        case .offTheBall: "오프더볼";    case .passing: "패스"
        case .penaltyTaking: "PK";       case .tackling: "태클"
        case .vision: "시야";            case .handling: "핸들링"
        case .aerialReach: "공중장악";   case .commandOfArea: "지역장악"
        case .communication: "의사소통"; case .kicking: "킥"
        case .throwing: "던지기";        case .anticipation: "예측"
        case .decisions: "판단력";       case .oneOnOnes: "일대일"
        case .positioning: "위치선정";   case .reflexes: "반사신경"
        case .firstTouch: "퍼스트터치";  case .technique: "기술"
        case .flair: "임기응변";         case .corners: "코너킥"
        case .teamwork: "팀워크";        case .workRate: "활동량"
        case .longThrows: "롱스로";      case .eccentricity: "돌출성향"
        case .rushingOut: "돌진";        case .punching: "펀칭"
        case .acceleration: "가속도";    case .freeKicks: "프리킥"
        case .strength: "몸싸움";        case .stamina: "체력"
        case .pace: "속도";              case .jumpingReach: "점프"
        case .leadership: "리더십";      case .balance: "균형감각"
        case .bravery: "대담성";         case .aggression: "적극성"
        case .agility: "민첩성";         case .naturalFitness: "지구력"
        case .determination: "투지";     case .composure: "침착성"
        case .concentration: "집중력"
        }
    }

    public var group: Group {
        switch self {
        case .handling, .aerialReach, .commandOfArea, .communication, .kicking, .throwing,
             .oneOnOnes, .reflexes, .rushingOut, .punching, .eccentricity:
            .goalkeeping
        case .acceleration, .agility, .balance, .jumpingReach, .naturalFitness, .pace,
             .stamina, .strength:
            .physical
        case .aggression, .anticipation, .bravery, .composure, .concentration, .decisions,
             .determination, .flair, .leadership, .offTheBall, .positioning, .teamwork,
             .vision, .workRate:
            .mental
        default:
            .technical
        }
    }

    public enum Group: String, CaseIterable, Sendable {
        case technical, mental, physical, goalkeeping
        public var koreanName: String {
            switch self {
            case .technical: "기술"; case .mental: "정신"
            case .physical: "신체"; case .goalkeeping: "골키핑"
            }
        }
    }
}

/// Attributes FM never shows the user. All five live in the same 55-byte array.
public enum HiddenAttribute: Int, CaseIterable, Sendable {
    case dirtiness = 0x29
    case consistency = 0x2C
    case importantMatches = 0x2F
    case injuryProneness = 0x30
    case versatility = 0x31

    public var koreanName: String {
        switch self {
        case .dirtiness: "더티함";           case .consistency: "꾸준함"
        case .importantMatches: "빅매치";    case .injuryProneness: "부상 빈도"
        case .versatility: "다재다능"
        }
    }
}

/// Foot preference, also inside the attribute array.
public enum Foot: Int, CaseIterable, Sendable {
    case left = 0x18, right = 0x19
    public var koreanName: String { self == .left ? "왼발" : "오른발" }
}

/// The eight personality traits, stored separately at `+0x2B8` on a 1..20 scale.
public enum Personality: Int, CaseIterable, Sendable {
    case adaptability = 0, ambition, loyalty, pressure,
         professionalism, sportsmanship, temperament, controversy

    public var koreanName: String {
        switch self {
        case .adaptability: "적응력";        case .ambition: "포부"
        case .loyalty: "의리";               case .pressure: "압박감"
        case .professionalism: "프로 의식";  case .sportsmanship: "스포츠맨십"
        case .temperament: "기질";           case .controversy: "논란"
        }
    }
}
