import Foundation

/// 구단이 선수를 키우는 환경. 전부 1–20이다.
///
/// **성장 예측이 지금까지 이걸 모르고 계산했다.** 같은 열여섯 살이라도 유스 시설 18인
/// 구단과 6인 구단에서 자라는 속도가 같을 수 없다. 값을 읽어 오는 것이 먼저고,
/// 성장 모델에 어떻게 먹일지는 시즌 자료가 쌓인 뒤에 정한다.
public struct ClubFacilities: Sendable, Hashable {
    public let training: Int
    public let youthFacilities: Int
    public let youthCoaching: Int
    public let youthRecruitment: Int
    /// 구단이 유스를 얼마나 중요하게 여기는가. 회장의 방침이라 시설과 따로 논다.
    public let youthImportance: Int
    public let ownership: Ownership?

    public let averageAttendance: Int
    public let minimumAttendance: Int
    public let maximumAttendance: Int

    public enum Ownership: Int, Sendable, CaseIterable {
        case limited = 1
        case publicLimited = 2
        case memberOwnedElections = 3
        case memberOwnedNoElections = 4
        case consortiumPrivate = 5
        case consortiumPublic = 6

        public var koreanName: String {
            switch self {
            case .limited: "유한회사"
            case .publicLimited: "상장회사"
            case .memberOwnedElections: "회원 소유 (선출제)"
            case .memberOwnedNoElections: "회원 소유 (비선출제)"
            case .consortiumPrivate: "컨소시엄 비상장"
            case .consortiumPublic: "컨소시엄 상장"
            }
        }
    }
}
