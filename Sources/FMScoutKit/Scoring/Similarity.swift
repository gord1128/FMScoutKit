import Foundation

/// 어떤 선수와 닮은 선수 찾기.
///
/// 닮음의 기준은 **능력치 모양**이지 총합이 아니다. CA가 같아도 한 명은 빠르고 못 넣고
/// 다른 한 명은 느리고 잘 넣으면 닮지 않았다. 그래서 두 선수의 능력치를 각자의 평균으로
/// 한 번 정규화한 뒤 비교한다 — 그러면 "무엇을 잘하는가"의 모양만 남고 "얼마나 잘하는가"는
/// 빠진다. 그 위에 수준 차이를 따로 얹어, 모양이 같아도 급이 다르면 덜 닮은 것으로 본다.
public struct Similarity: Sendable {
    public let player: Player
    /// 0...100. 100이면 같은 유형.
    public let score: Double
    public let sharedPosition: Position?
}

public extension Snapshot {
    /// 이 선수와 닮은 선수들, 닮은 순서로.
    ///
    /// - Parameters:
    ///   - samePositionOnly: 같은 포지션을 소화하는 선수만 볼지. 끄면 유형은 같지만 자리가
    ///     다른 선수까지 나오는데, 그건 대개 사용자가 원한 답이 아니다.
    ///   - maxCandidates: 훑을 후보 수 상한. 6.8만 명을 전부 비교하면 화면이 멈춘다.
    func similar(to player: Player, limit: Int = 6,
                 samePositionOnly: Bool = true) -> [Similarity] {
        let base = shape(of: player)
        guard base.count == Attribute.allCases.count else { return [] }
        let position = player.bestPosition

        // 후보를 먼저 좁힌다. 능력치가 크게 차이 나면 어차피 닮은 선수가 아니고,
        // 등록조차 안 된 선수는 비교 대상이 못 된다.
        let pool = players.filter { other in
            other.id != player.id
                && other.squadNumber != nil
                && abs(other.currentAbility - player.currentAbility) <= 25
                && (!samePositionOnly || position.map { other.familiarity($0).isPlayable } ?? true)
        }

        return pool
            .map { other -> Similarity in
                let shape = self.shape(of: other)
                // 코사인 유사도: 모양이 얼마나 같은가.
                var dot = 0.0, a = 0.0, b = 0.0
                for i in 0..<min(base.count, shape.count) {
                    dot += base[i] * shape[i]; a += base[i] * base[i]; b += shape[i] * shape[i]
                }
                let cosine = (a > 0 && b > 0) ? dot / (a.squareRoot() * b.squareRoot()) : 0
                // 급 차이는 따로 깎는다. 모양이 같아도 30 차이면 다른 선수다.
                let levelGap = Double(abs(other.currentAbility - player.currentAbility)) / 25
                let score = max(0, cosine * 100 - levelGap * 12)
                return Similarity(player: other, score: score, sharedPosition: position)
            }
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map { $0 }
    }

    /// 능력치를 자기 평균 기준으로 편차만 남긴 벡터. "무엇을 잘하는가"의 모양.
    private func shape(of player: Player) -> [Double] {
        let values = Attribute.allCases.map { Double(player.raw($0)) }
        guard !values.isEmpty else { return [] }
        let mean = values.reduce(0, +) / Double(values.count)
        return values.map { $0 - mean }
    }
}
