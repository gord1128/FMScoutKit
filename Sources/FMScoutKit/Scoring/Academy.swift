import Foundation

/// 구단의 아래 팀 선수 한 명 — 오늘이 아니라 **언제 1군에 닿는지**로 읽는 값.
///
/// 1군 선수는 오늘 점수가 곧 값어치지만, 열여섯 살은 오늘 점수로는 아무것도 말해 주지 않는다.
/// 그래서 여기서는 오늘 점수를 곁들이기만 하고, 줄은 ``readyIn``과 3년 뒤 점수로 세운다.
public struct AcademyProspect: Sendable, Identifiable {
    public let player: Player
    public let age: Int?
    /// 이 선수를 가장 잘 쓰는 역할. 유스는 자리가 굳지 않아 최적 역할로 잰다.
    public let role: Role
    /// 오늘 점수.
    public let score: Double
    /// 1군 비교군 대비 오늘 위치, 0~100. **유스끼리 견준 값이 아니다** — 열일곱 살이
    /// 열일곱 살 사이에서 몇 등인지는 승격 판단에 쓸 수 없다.
    public let percentile: Double
    /// 성장이 끝난 뒤의 점수.
    ///
    /// **"3년 뒤"가 아니다.** 성장 곡선은 스물셋까지는 연 단위를 구분하지 않는다
    /// (``Player/projectedRating(for:in:age:growth:aging:)``는 그 나이대에서 `years`를 무시하고
    /// 성장 완료 시점을 돌려준다). 그래서 이 값에는 연차를 붙이지 않는다 — 열여섯 살의
    /// "3년 뒤"라고 적었다면 실제로는 열 해 뒤 값이었을 것이다.
    public let grown: Double
    /// 1군에 낄 수준인가 — 기준선은 이 자리 **주전 다음**이다.
    public let readiness: Readiness

    public enum Readiness: Int, Sendable, Comparable {
        /// 오늘 이미 그 수준이다.
        case now = 0
        /// 성장이 끝나면 그 수준이 된다.
        case afterGrowth = 1
        /// 성장이 끝나도 아니다.
        case notSoon = 2
        /// 견줄 기준선이 없다 — 1군에 이 자리를 볼 수 있는 선수가 아무도 없다.
        case unknown = 3

        public var koreanName: String {
            switch self {
            case .now: "지금 1군 수준"
            case .afterGrowth: "성장 후 1군 수준"
            case .notSoon: "성장 후에도 아님"
            case .unknown: "견줄 1군 선수 없음"
            }
        }

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public var growth: Double { grown - score }
    public var id: UInt32 { player.id }
}

/// 구단의 한 팀 — 리저브 하나, 나이대 팀 하나씩.
public struct AcademySide: Sendable, Identifiable {
    public let teamID: UInt32
    public let kind: TeamKind
    /// 1군에 가까운 순서 — ``AcademyProspect/readyIn``이 이른 선수가 위다.
    public let players: [AcademyProspect]

    public var id: UInt32 { teamID }

    /// 이 팀에 실제로 있는 나이의 범위 — 한 명이라도 있으면 그 나이가 들어온다.
    public var ageRange: ClosedRange<Int>? {
        let ages = players.compactMap(\.age).sorted()
        guard let lo = ages.first, let hi = ages.last else { return nil }
        return lo...hi
    }

    /// 이 팀 선수 대부분이 있는 나이의 범위. 위아래 10%를 잘라 낸다.
    ///
    /// 전체 범위를 이름에 쓰면 한 명이 팀 이름을 망친다 — 뉴캐슬의 어린 팀에는 서른두 살
    /// 골키퍼가 하나 등록돼 있어서 "유스 · 17~32세"가 됐다. 팀을 구분하려고 붙이는 이름이니
    /// 대표적인 범위가 맞다. 명단에는 그 선수가 그대로 보인다.
    public var typicalAgeRange: ClosedRange<Int>? {
        let ages = players.compactMap(\.age).sorted()
        guard !ages.isEmpty else { return nil }
        let lo = ages[ages.count / 10]
        let hi = ages[min(ages.count - 1, ages.count * 9 / 10)]
        return min(lo, hi)...max(lo, hi)
    }

    /// 화면에 쓸 이름. **U21·U18이라 쓰지 않는다.**
    ///
    /// 덤프에 팀 이름이 없고, 팀 유형 숫자는 U-나이가 아니다 — 이 세이브에서 10은 중위 20세,
    /// 11과 12는 17세, 18은 19세다. 그래서 게임이 실제로 담고 있는 것(팀 유형)과 데이터에서
    /// 그대로 나오는 것(나이 범위)만 적는다. 사용자는 나이 범위로 어느 팀인지 바로 안다.
    public var label: String {
        guard let r = typicalAgeRange else { return kind.koreanName }
        return r.lowerBound == r.upperBound
            ? "\(kind.koreanName) · \(r.lowerBound)세"
            : "\(kind.koreanName) · \(r.lowerBound)~\(r.upperBound)세"
    }
}

public extension Snapshot {

    /// 이 자리를 볼 수 있는 1군 선수들의 점수, 높은 순.
    ///
    /// 첫 값이 주전이고 두 번째가 그다음이다. **두 값은 서로 다른 질문에 쓰인다** — 영입은
    /// 주전을 넘어야 뜻이 있고, 유망주 승격과 뎁스 보강은 주전 다음을 넘으면 된다.
    func squadScores(at position: Position) -> [Double] {
        let role = Role.primary(for: position)
        return squad
            .filter { $0.familiarity(position).isPlayable }
            .map { $0.rating(for: role).score }
            .sorted(by: >)
    }

    /// 이 자리 1군 최고 점수.
    func squadBest(at position: Position) -> Double? { squadScores(at: position).first }

    /// 구단의 아래 팀들. 1군에 가까운 팀이 먼저다.
    ///
    /// 이 목록이 없어서 유스 선수는 앱 어디에서도 보이지 않았다 — 검색은 1군 등록 선수만
    /// 훑고(등번호가 없다), 선수단 화면은 이적 계획의 항목을 그리고(1군만 분류한다), 후보
    /// 검색도 1군만 본다. 구단에서 자기 유망주를 확인할 데가 한 곳도 없었다는 뜻이다.
    var academySides: [AcademySide] {
        let mine = players.filter { $0.club == me.club && $0.isAcademy }
        guard !mine.isEmpty else { return [] }

        let shared = curves
        let reputation = squad.first?.clubReputation ?? 0
        let scope = BenchmarkScope.peers(of: me, reputation: reputation)

        let sides = Dictionary(grouping: mine, by: \.teamID).compactMap { teamID, roster -> AcademySide? in
            guard let kind = roster.first?.teamKind else { return nil }
            let prospects = roster.compactMap { p -> AcademyProspect? in
                guard let best = p.bestRole() else { return nil }
                let age = self.age(of: p)
                // 기준선은 주전이 아니라 **주전 다음**이다. 주전을 넘는지 물으면 우리 주전이
                // 리그 94퍼센타일인 골키퍼 자리에서는 아무도 걸리지 않고, 목록이 있으나 마나가
                // 된다. 유망주에게 실제로 묻는 것은 "1군에 낄 수준인가"다.
                //
                // 자기 최적 역할로 잰 점수를 그 역할의 1군 점수와 견준다. 자리(Position)로
                // 기준선을 뽑으면 대표 역할이 달라 다른 역할끼리 견주게 된다.
                let ours = squad
                    .filter { $0.familiarity(for: best.role).isPlayable }
                    .map { $0.rating(for: best.role).score }
                    .sorted(by: >)
                let bar = ours.count > 1 ? ours[1] : ours.first
                let grown = p.projectedRating(for: best.role, using: shared.growth, age: age).score
                let readiness: AcademyProspect.Readiness
                switch bar {
                case .none: readiness = .unknown
                case .some(let bar) where best.score >= bar: readiness = .now
                case .some(let bar) where grown >= bar: readiness = .afterGrowth
                default: readiness = .notSoon
                }
                return AcademyProspect(
                    player: p, age: age, role: best.role, score: best.score,
                    percentile: benchmark(best.role, in: scope).percentile(of: best.score),
                    grown: max(grown, best.score), readiness: readiness)
            }
            // 오늘 점수 순이 아니다. 1군에 닿는지가 먼저고, 같으면 성장 후가 높은 쪽이다.
            .sorted { ($0.readiness, -$0.grown) < ($1.readiness, -$1.grown) }
            return AcademySide(teamID: teamID, kind: kind, players: prospects)
        }
        // 나이가 많은 팀이 1군에 가깝다. 팀 유형 숫자는 순서가 아니다.
        return sides.sorted { ($0.ageRange?.upperBound ?? 0) > ($1.ageRange?.upperBound ?? 0) }
    }

    /// 우리 유스 중 1군 기준선에 닿는 선수들, 이른 순.
    ///
    /// **"추천할 선수가 없다"는 답의 절반이 여기 있었다.** 강한 자리에서 시장에 답이 없을 때,
    /// 실제로 남아 있는 답은 대개 구단 안에 있다 — 데려오는 대신 올리는 것이다.
    /// 이 자리를 볼 수 있는 아래 팀 선수들, 1군에 가까운 순.
    ///
    /// 승격 가능자만 걸러 내면 강한 구단에서는 언제나 비어 있다 — 프리미어 리그 상위권의
    /// 열여섯 살은 당연히 1군 수준이 아니다. 그래도 "우리 유스에 이 자리 선수가 있나"는
    /// 답이 있는 질문이므로, 판정을 함께 실어 그대로 보여 준다.
    func academyOptions(for position: Position, limit: Int = 3) -> [AcademyProspect] {
        academySides.flatMap(\.players)
            .filter { $0.player.familiarity(position).isPlayable }
            .sorted { ($0.readiness, -$0.grown) < ($1.readiness, -$1.grown) }
            .prefix(limit)
            .map { $0 }
    }

    var promotionCandidates: [AcademyProspect] {
        academySides.flatMap(\.players)
            .filter { $0.readiness == .now || $0.readiness == .afterGrowth }
            .sorted { ($0.readiness, -$0.grown) < ($1.readiness, -$1.grown) }
    }
}
