import Foundation

/// 계약의 종류. FM 이 계약 객체에 적어 두는 값이다.
///
/// 이적 계획에 걸린다 — **유스·아마추어·비계약 선수는 이적료 없이** 데려올 수 있는 경우가
/// 많고, 반대로 우리 쪽 유망주가 아직 유스 계약이면 다른 구단이 채 갈 수 있다.
public enum ContractKind: Int, Sendable, CaseIterable {
    case fullTime = 1
    case amateur = 2
    case youth = 3
    case nonContract = 4
    case futureProfessional = 5
    case reserveUSA = 7
    case designatedPlayerUSA = 9
    case seniorMinimumUSA = 10
    case generationAdidas = 11
    case designatedPlayer = 13
    case scholarshipAUS = 15
    case guestAUS = 16
    case matureAgeRookieAUS = 18
    case nwslSenior = 21

    /// 이적료 없이 데려올 여지가 있는 계약인가.
    public var isFree: Bool {
        switch self {
        case .amateur, .youth, .nonContract, .futureProfessional, .scholarshipAUS: true
        default: false
        }
    }

    public var koreanName: String {
        switch self {
        case .fullTime: "정규"
        case .amateur: "아마추어"
        case .youth: "유스"
        case .nonContract: "비계약"
        case .futureProfessional: "미래 프로 계약"
        case .reserveUSA: "리저브 (미국)"
        case .designatedPlayerUSA, .designatedPlayer: "지정 선수"
        case .seniorMinimumUSA: "시니어 최저 연봉 (미국)"
        case .generationAdidas: "제너레이션 아디다스 (미국)"
        case .scholarshipAUS: "장학 계약 (호주)"
        case .guestAUS: "객원 (호주)"
        case .matureAgeRookieAUS: "장년 신인 (호주)"
        case .nwslSenior: "NWSL 시니어"
        }
    }
}
