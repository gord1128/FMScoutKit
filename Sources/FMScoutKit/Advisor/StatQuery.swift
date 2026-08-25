import Foundation

/// 질문 문장에서 **성적 지표**를 골라낸다.
///
/// ``PositionQuery`` 와 같은 이유로 사전 조회다. 지표 이름은 정해진 낱말 몇십 개라 모델에게
/// 물을 일이 아니고, 엔진이 먼저 뽑아 두면 질문에 맞는 성적을 컨텍스트에 담아 **한 번의
/// 호출로** 답할 수 있다.
///
/// **이게 없어서 조언자가 「경기 기록과 평점은 이 앱이 읽지 못합니다」라고 답했다.**
/// 2026-08-22 에 프로브가 시즌 기록을 싣기 시작한 뒤로 그 말은 사실이 아니었는데, 컨텍스트에
/// 성적이 한 줄도 안 실려 있었다 — 모델은 없는 것을 없다고 정직하게 말한 것뿐이다.
/// 포지션 때와 같은 실수다: **6.8만 명의 기록을 두고 한 줄도 안 보여 준 쪽이 잘못이다.**
public enum StatQuery {

    /// 문장에 나온 지표들. 앞에 나온 순서를 지킨다 — 먼저 말한 것이 묻고 싶은 것이다.
    public static func columns(in text: String) -> [StatColumn] {
        let t = fold(text)
        var found = [(index: Int, column: StatColumn)]()
        for (term, column) in synonyms {
            guard let r = t.range(of: fold(term)) else { continue }
            guard !found.contains(where: { $0.column.id == column.id }) else { continue }
            found.append((t.distance(from: t.startIndex, to: r.lowerBound), column))
        }
        return found.sorted { $0.index < $1.index }.map(\.column)
    }

    /// 이 질문이 **해낸 것**을 묻고 있는가.
    ///
    /// 지표 이름을 대지 않고도 성적을 묻는 말이 있다 — 「요즘 잘하는」, 「폼 좋은」.
    /// 그런 질문에는 평점을 기본 축으로 준다.
    public static func asksAboutForm(_ text: String) -> Bool {
        let t = fold(text)
        return formTerms.contains { t.contains(fold($0)) }
    }

    /// 이 질문이 **두 지표가 어긋나는 선수**를 묻고 있는가.
    ///
    /// 「기대 득점은 높은데 골이 없는」 — 한 지표로 줄을 세워서는 안 나오는 질문이다.
    /// 산점도가 화면에서 하는 일이고, 엔진에 이미 있는 계산이다.
    ///
    /// 「~는데」처럼 흔한 어미는 넣지 않는다. 「압박 많이 하는데 누구 있어?」 같은 문장이
    /// 전부 걸려서, 어긋남을 묻지 않은 질문에도 표가 하나 더 붙는다.
    public static func asksAboutGap(_ text: String) -> Bool {
        let t = fold(text)
        return gapTerms.contains { t.contains(fold($0)) }
    }

    private static let gapTerms = [
        "대비", "비해", "보다", "치고", "반면", "어긋", "차이",
        "높은데", "많은데", "적은데", "낮은데", "좋은데",
    ]

    private static func fold(_ s: String) -> String {
        s.replacingOccurrences(of: " ", with: "").lowercased()
    }

    private static let formTerms = [
        "잘하는", "잘한", "폼", "활약", "성적", "기록", "실적", "요즘",
    ]

    /// 사람들이 실제로 쓰는 말 → 지표.
    ///
    /// 긴 말을 먼저 둔다 — 「기대 득점」이 「득점」보다 앞에 있어야 xG 질문이 골로 새지 않는다.
    private static let synonyms: [(String, StatColumn)] = [
        ("기대득점", .expectedGoals), ("기대 득점", .expectedGoals),
        ("xg", .expectedGoals), ("expectedgoals", .expectedGoals),
        ("기대도움", .expectedAssists), ("xa", .expectedAssists),

        ("유효슈팅", .shotAccuracy), ("슈팅정확", .shotAccuracy),
        ("패스성공", .passAccuracy), ("패스정확", .passAccuracy),
        ("키패스", .keyPasses), ("찬스", .keyPasses), ("결정적패스", .keyPasses),
        ("전진패스", .progressivePasses), ("프로그레시브", .progressivePasses),
        ("크로스", .crossesAttempted),
        ("패스", .passesAttempted),

        ("득점", .goals), ("골", .goals), ("goal", .goals), ("득점력", .goals),
        ("도움", .assists), ("어시", .assists), ("assist", .assists),
        ("슈팅", .shots), ("슛", .shots),

        ("태클성공", .tackleSuccess),
        ("태클", .tacklesAttempted),
        ("인터셉트", .interceptions), ("차단", .interceptions), ("가로채", .interceptions),
        ("클리어", .clearances), ("걷어", .clearances),
        ("헤더", .headersWon), ("공중볼", .headersWon), ("제공권", .headersWon),

        ("압박", .pressuresAttempted), ("프레싱", .pressuresAttempted),
        ("스프린트", .sprints), ("전력질주", .sprints),
        ("활동량", .distance), ("이동거리", .distance), ("많이뛰", .distance),
        ("드리블", .dribbles), ("돌파", .dribbles),

        ("평점", .averageRating), ("레이팅", .averageRating), ("rating", .averageRating),
        ("출전", .minutes), ("출장", .minutes), ("경기수", .appearances),
    ]
}
