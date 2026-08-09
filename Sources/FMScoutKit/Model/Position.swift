import Foundation

/// A slot in the 15-byte positional-familiarity array (`+0x148` on macOS FM26).
/// Each byte is 0...20; FM shows a position as playable from about 15 upward.
public enum Position: Int, CaseIterable, Sendable, Codable {
    case gk = 0, sw, dl, dc, dr, dm, ml, mc, mr, aml, amc, amr, st, wbl, wbr

    public var code: String {
        switch self {
        case .gk: "GK";   case .sw: "SW";   case .dl: "DL";  case .dc: "DC"
        case .dr: "DR";   case .dm: "DM";   case .ml: "ML";  case .mc: "MC"
        case .mr: "MR";   case .aml: "AML"; case .amc: "AMC"; case .amr: "AMR"
        case .st: "ST";   case .wbl: "WBL"; case .wbr: "WBR"
        }
    }

    public var koreanName: String {
        switch self {
        case .gk: "골키퍼";       case .sw: "스위퍼"
        case .dl: "왼쪽 수비";    case .dc: "중앙 수비";   case .dr: "오른쪽 수비"
        case .dm: "수비형 미드";  case .ml: "왼쪽 미드";   case .mc: "중앙 미드"
        case .mr: "오른쪽 미드";  case .aml: "왼쪽 공미";  case .amc: "공격형 미드"
        case .amr: "오른쪽 공미"; case .st: "스트라이커"
        case .wbl: "왼쪽 윙백";   case .wbr: "오른쪽 윙백"
        }
    }

    /// Broad band, for reading a squad's shape at a glance.
    public var line: Line {
        switch self {
        case .gk: .goalkeeper
        case .sw, .dl, .dc, .dr, .wbl, .wbr: .defence
        case .dm, .ml, .mc, .mr: .midfield
        case .aml, .amc, .amr: .attackingMidfield
        case .st: .attack
        }
    }

    public enum Line: String, CaseIterable, Sendable {
        case goalkeeper, defence, midfield, attackingMidfield, attack
        public var koreanName: String {
            switch self {
            case .goalkeeper: "골키퍼"; case .defence: "수비"
            case .midfield: "미드필드"; case .attackingMidfield: "2선"
            case .attack: "최전방"
            }
        }
    }
}

/// Familiarity bands as FM presents them.
public enum Familiarity: Int, Comparable, Sendable {
    case none = 0, awkward, unconvincing, competent, accomplished, natural

    public init(rating: Int) {
        switch rating {
        case 20: self = .natural
        case 17...19: self = .accomplished
        case 15...16: self = .competent
        case 10...14: self = .unconvincing
        case 1...9: self = .awkward
        default: self = .none
        }
    }

    /// The threshold at which FM considers a player able to fill the position.
    public var isPlayable: Bool { self >= .competent }

    public var koreanName: String {
        switch self {
        case .none: "불가";         case .awkward: "어색함"
        case .unconvincing: "미숙"; case .competent: "무난"
        case .accomplished: "능숙"; case .natural: "완벽"
        }
    }

    public static func < (a: Familiarity, b: Familiarity) -> Bool { a.rawValue < b.rawValue }
}
