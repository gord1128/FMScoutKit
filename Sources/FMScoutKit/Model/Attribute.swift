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

    /// FM26 한국어판이 화면에 적는 이름 그대로.
    ///
    /// 지어내거나 줄이지 않는다 — 이 앱을 쓰는 사람은 게임에서 본 이름으로 선수를 기억한다.
    /// 게임이 `골 결정력`이라고 쓰는 것을 `결정력`으로 적으면, 맞는 말처럼 보여서 더 나쁘다.
    ///
    /// 근거는 게임 자신이다. `languages.fmf`(zstd, UTF-8)를 풀면 능력치 이름표가
    /// `결정 → 골 결정력`처럼 짧은 이름과 긴 이름의 짝으로 들어 있고, 그것도 모자라
    /// 게임이 스스로 능력치를 나열한다 — "추적자는 **일대일 마크**, 집중력, **예측력**에
    /// 따라 결정됩니다." 커뮤니티 대조표는 여기서 여러 개 틀렸으니 그쪽을 보지 말 것.
    ///
    /// **`체력`과 `지구력`을 다시 뒤집지 말 것.** 게임에서 `지구력`은 Stamina의 이름이고
    /// Natural Fitness는 `타고난 체력`이다. 예전에는 이 둘이 서로 바뀌어 있었다.
    ///
    /// **개념 대응까지 검증됨 (2026-08-26).** `languages.fmf`의 영문 표와 한글 표가 같은
    /// 인덱스로 나란히 있어서, 영↔한을 짝지어 전수 대조했다. 능력치 47 · 특성 61 ·
    /// 성격 8 · 숨은 능력치 5 = 121개 중 119개 일치. `Positioning`이 `위치 선정`으로
    /// 되어 있었는데, 그 말이 나오는 표는 Work Rate를 `운동량`이라 부르는 **옛 벌**이었다.
    /// 현행은 `수비 위치 선정`이고 백과 설명문에도 그렇게 쓴다.
    ///
    /// **`Rushing Out`은 게임이 한글 이름을 두 개 쓴다** — 능력치 표는 `패스 차단`,
    /// 백과 설명은 `돌진`. 둘 다 현행 벌이다(같은 블록의 Work Rate가 `활동량`).
    /// 우리는 백과 쪽을 쓴다. 고치기 전에 화면으로 어느 쪽이 맞는지 볼 것.
    public var koreanName: String {
        switch self {
        case .crossing: "크로스";             case .dribbling: "드리블"
        case .finishing: "골 결정력";         case .heading: "헤더"
        case .longShots: "중거리 슛";         case .marking: "일대일 마크"
        case .offTheBall: "오프 더 볼";       case .passing: "패스"
        case .penaltyTaking: "페널티킥";      case .tackling: "태클"
        case .vision: "시야";                 case .handling: "볼 핸들링"
        case .aerialReach: "공중 장악력";     case .commandOfArea: "페널티 박스 장악력"
        case .communication: "수비 조율";     case .kicking: "골킥"
        case .throwing: "공 던지기";          case .anticipation: "예측력"
        case .decisions: "판단력";            case .oneOnOnes: "일대일 방어"
        case .positioning: "수비 위치 선정";  case .reflexes: "반사 신경"
        case .firstTouch: "퍼스트 터치";      case .technique: "개인기"
        case .flair: "천재성";                case .corners: "코너킥"
        case .teamwork: "팀워크";             case .workRate: "활동량"
        case .longThrows: "장거리 스로인";    case .eccentricity: "기행"
        case .rushingOut: "돌진";             case .punching: "펀칭 빈도"
        case .acceleration: "가속도";         case .freeKicks: "프리킥"
        case .strength: "몸싸움";             case .stamina: "지구력"
        case .pace: "주력";                   case .jumpingReach: "점프 거리"
        case .leadership: "리더십";           case .balance: "균형 감각"
        case .bravery: "대담성";              case .aggression: "적극성"
        case .agility: "민첩성";              case .naturalFitness: "타고난 체력"
        case .determination: "승부욕";        case .composure: "침착성"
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

    /// 화면에 안 나오는 능력치인데도 이름은 게임 안에 있다 — 에디터가 쓴다.
    ///
    /// 근거는 `languages.fmf`의 에디터 필드명 블록이다. `Attribute.koreanName`이 근거로 삼는
    /// 큰 연속 표와는 다른 표이니 헷갈리지 말 것. 지어내면 `빅매치`, `더티함`처럼
    /// 그럴듯해서 더 위험한 말이 나온다 — 실제로 한 번 그렇게 틀려 있었다.
    public var koreanName: String {
        switch self {
        case .dirtiness: "더티 플레이";        case .consistency: "꾸준함"
        case .importantMatches: "중요 경기";   case .injuryProneness: "부상 빈도"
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

    /// 이름의 출처는 `languages.fmf`의 에디터 필드명 블록이다.
    ///
    /// 거기서는 `포부 / 논쟁성 / 의리 / 프로 의식 / 스포츠맨십 / 참을성`이 계약·국적 같은
    /// 다른 에디터 필드명과 한 줄로 이어져 나온다. `Temperament`를 `기질`,
    /// `Controversy`를 `논란`으로 적어 두었던 적이 있는데, 둘 다 뜻은 맞고 게임이 쓰는 말은
    /// 아니었다. 뜻으로 고르지 말고 파일에서 꺼낼 것.
    public var koreanName: String {
        switch self {
        case .adaptability: "적응력";        case .ambition: "포부"
        case .loyalty: "의리";               case .pressure: "압박감 대처"
        case .professionalism: "프로 의식";  case .sportsmanship: "스포츠맨십"
        case .temperament: "참을성";         case .controversy: "논쟁성"
        }
    }
}
