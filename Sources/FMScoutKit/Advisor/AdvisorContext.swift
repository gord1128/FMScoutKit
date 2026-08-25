import Foundation

/// 규칙 엔진의 결론을 조언자가 읽을 최소 상태로 압축한다.
///
/// 대화 이력을 쌓지 않고 매 턴 여기서 다시 만든다. **모델에게 산술을 시키지 않는다** —
/// 모든 수치는 계산이 끝난 뒤 문자열로 건넨다.
public enum AdvisorContext {
    /// 질문에 맞춰 컨텍스트를 만든다.
    ///
    /// 고정 요약만 넘기면 물어보지 않은 것만 답할 수 있다 — "스트라이커 추천해줘"에
    /// "후보가 없다"고 답한 것이 그래서였다. 질문에 포지션이 있으면 **그 자리를 DB 전체에서
    /// 직접 뒤져** 후보를 실어 준다. 포지션 추출은 사전 조회라 모델을 부를 필요가 없고,
    /// 그래서 호출은 여전히 한 번이다.
    public static func brief(snapshot: Snapshot, plan: TransferPlan,
                             tactic: Tactic? = nil, currency: Currency = .won,
                             question: String? = nil) -> String {
        var text = base(snapshot: snapshot, plan: plan, tactic: tactic, currency: currency)
        guard let question else { return text }

        // 포지션을 말하지 않아도 DB를 뒤진다.
        //
        // 예전에는 질문에 포지션이 있을 때만 뒤졌다. 그래서 "누구 데려와야 돼?"처럼 자리를
        // 안 대면 컨텍스트에 남는 선수가 **영입 후보 다섯과 우리 스쿼드뿐**이었고, 모델은
        // 아는 이름만 되풀이했다. 자리를 안 물으면 우리가 약한 자리를 대신 뒤진다 —
        // 그게 물어본 사람이 알고 싶었던 것이다.
        let asked = PositionQuery.positions(in: question)

        // **해낸 것**을 물으면 성적을 싣는다. 능력치(할 수 있는 것)만 실어 두면
        // 「압박 많이 하는 수미」 같은 질문에 답할 재료가 없다.
        text += Self.form(snapshot: snapshot, question: question, positions: asked)
        text += Self.divergence(snapshot: snapshot, question: question, positions: asked)

        let positions = asked.isEmpty
            ? SquadAnalysis(snapshot: snapshot, scope: plan.scope, tactic: tactic)
                .concerns.prefix(2).map(\.position)
            : Array(asked.prefix(4))
        guard !positions.isEmpty else { return text }

        let budget = Budget(snapshot: snapshot)
        // 이름값 선은 세이브 분포에서 한 번만 뽑는다 — 6.8만 명을 자리마다 다시 정렬할 일이 아니다.
        let cutoff = snapshot.knownReputationCutoff

        var blocks = [String]()
        for position in positions {
            // 조건을 한 칸씩 넓혀 찾는다. 예전에는 첫 조건("우리 이하 명성 클럽에서 우리
            // 최고보다 나은 선수")에서 비면 그대로 "찾지 못함"이었다 — 그 조건은 **강한
            // 자리에서 반드시 빈다.** 물어본 사람에게는 앱이 고장 난 것으로 보인다.
            let search = snapshot.recommendations(for: position, limit: 5)
            let found = search.targets
            if found.isEmpty {
                blocks.append("\(position.koreanName): 우리보다 큰 클럽까지, 기준선을 주전 "
                    + "다음까지 낮춰서도 이 자리를 볼 수 있는 선수를 찾지 못함")
            } else {
                var head = "\(position.koreanName) 후보"
                if search.loweredToDepth {
                    head += " — 이 자리는 약점이 아니다. 우리 최고보다 나은 선수는 시장에 없어"
                        + " 주전 다음을 받칠 선수로 찾았다. 아래 '로테이션'은 주전을 바꾸는"
                        + " 영입이 아니라는 뜻이므로, 업그레이드라고 말하지 말 것"
                } else if search.widenedToBiggerClubs {
                    head += " — 우리 이하 명성 클럽에는 없어 더 큰 클럽까지 넓혔다."
                        + " 값과 주급이 현실적인지 함께 말할 것"
                }
                let rows = found.map { describe($0, budget: budget, currency: currency,
                                               squad: snapshot.squad) }
                blocks.append(head + ":\n" + rows.joined(separator: "\n"))
            }

            // 시장에 답이 없을 때 남는 답은 대개 구단 안에 있다. 아래 팀은 검색·스쿼드·후보
            // 어디에도 들어오지 않아서, 물어보면 "그런 선수는 없다"는 답이 나왔다.
            let ours = snapshot.academyOptions(for: position, limit: 3)
            if !ours.isEmpty {
                let rows = ours.map { p -> String in
                    let age: String = p.age.map { "\($0)세" } ?? ""
                    let side: String = p.player.teamKind?.koreanName ?? "아래 팀"
                    let now: String = String(format: "%.1f", p.score)
                    let then: String = String(format: "%.1f", p.grown)
                    // 기준선은 이 자리 주전 다음이다 — 주전을 넘는다는 말이 아니다.
                    let ready: String = p.verdict
                    var bits = [p.player.displayName, age, side, p.role.koreanName]
                    bits.append("적합도 \(now) → 성장 후 \(then)")
                    bits.append(ready)
                    return "  - " + bits.filter { !$0.isEmpty }.joined(separator: " · ")
                }
                blocks.append("\(position.koreanName) — 우리 아래 팀(리저브·유스)에 있는 선수."
                    + " 기준선은 이 역할 1군 주전 다음이고, 판정을 그대로 옮길 것:\n"
                    + rows.joined(separator: "\n"))
            }

            // 점수만으로 줄을 세우면 맨 위는 언제나 아는 이름이다 — 이 세이브에서도
            // 메시·모드리치가 그 자리에 있었다. 스카우팅은 그 반대를 원한다.
            let shown = Set(found.map(\.player.id))
            // 여기서만 미래를 연다. 위의 '후보'는 "지금 우리보다 나은 사람" 하나로 읽혀야
            // 하고, 오늘 못 미치는 선수를 섞으면 그 뜻이 흐려진다. 반대로 이쪽은 애초에
            // "아직 아무도 모르는 사람"을 찾는 자리라 몇 해 뒤가 같이 와야 말이 된다 —
            // 주전이 이미 좋은 자리에서는 그러지 않으면 어리고 싼 선수가 원천적으로 걸러진다.
            let unknown = snapshot
                .candidates(for: position, limit: 8,
                            maxWorldReputation: cutoff, includeFuture: true)
                .filter { !shown.contains($0.player.id) }
                .prefix(4)
            if !unknown.isEmpty {
                let rows = unknown.map { describe($0, budget: budget, currency: currency,
                                                 squad: snapshot.squad) }
                blocks.append("\(position.koreanName) 덜 알려진 후보:\n"
                    + rows.joined(separator: "\n"))
            }
        }
        let heading = asked.isEmpty
            ? "[자리를 물어보지 않아, 우리가 약한 자리를 데이터베이스 전체에서 찾은 결과]"
            : "[질문한 포지션을 데이터베이스 전체에서 찾은 결과]"
        text += "\n\n" + heading + "\n" + blocks.joined(separator: "\n")
        return text
    }

    /// 질문이 성적을 묻고 있으면 그 지표의 상위를 실어 준다.
    ///
    /// **원값이 아니라 백분위를 함께 낸다.** 리그를 가로질러 원값을 견줄 수 없어서다 —
    /// 90분당 패스 시도가 약한 리그 20.2회, 강한 리그 44.6회로 2.2배 차이 난다.
    /// 모델이 그 사실을 모른 채 원값만 보면 약한 리그 선수를 상위로 말하게 된다.
    static func form(snapshot: Snapshot, question: String,
                     positions: [Position]) -> String {
        var columns = StatQuery.columns(in: question)
        if columns.isEmpty, StatQuery.asksAboutForm(question) {
            // 지표를 안 댔지만 「요즘 잘하는」을 물었다. 평점이 그 질문의 기본 축이다.
            columns = [.averageRating]
        }
        guard !columns.isEmpty else { return "" }

        // 스탯 화면과 **같은 조건**으로 뒤진다. 화면에서 본 순서와 조언자가 말하는 순서가
        // 어긋나면 둘 다 못 믿게 된다.
        var query = PlayerQuery()
        query.minMinutes = 450
        query.excludeOwnClub = false
        query.mainPositionOnly = true
        query.leagues = [snapshot.me.league]
        if !positions.isEmpty { query.positions = Set(positions.prefix(4)) }

        var blocks = [String]()
        for column in columns.prefix(2) {
            let all = snapshot.statRows(query, column: column, basis: .per90)
            let rows = all.prefix(6)
            guard !rows.isEmpty else { continue }
            func line(_ r: StatTable.Row, rank: Int? = nil) -> String {
                let value = column.text(r.value, basis: .per90)
                let pct = r.percentile.map { " · 리그 \(Int($0.rounded())) 백분위" } ?? ""
                let mine = r.player.club == snapshot.me.club ? " (우리)" : ""
                let place = rank.map { " · 전체 \($0)위" } ?? ""
                return "  \(r.player.displayName)\(mine) — \(value)\(pct)\(place)"
            }
            var block = "\(column.koreanName) 상위(90분당 · \(snapshot.me.league) · "
                + "450분 이상):\n" + rows.map { line($0) }.joined(separator: "\n")

            // **기준선이 없으면 상위 목록은 남의 이야기다.** 「우리 수미보다 압박 잘하는
            // 선수」를 물으려면 우리 최고가 어디쯤인지가 먼저 있어야 한다. 위에 이미
            // 실렸으면 다시 적지 않는다.
            if let i = all.firstIndex(where: { $0.player.club == snapshot.me.club }),
               !rows.contains(where: { $0.player.club == snapshot.me.club }) {
                block += "\n  우리 최고:\n" + line(all[i], rank: i + 1)
            }
            blocks.append(block)
        }
        guard !blocks.isEmpty else { return "" }
        return "\n\n" + blocks.joined(separator: "\n\n")
    }

    /// **두 지표가 어긋나는 선수.** 산점도가 화면에서 하는 일이다.
    ///
    /// 한 지표로 줄을 세워서는 「기대 득점은 높은데 골이 없는 선수」가 안 나온다. 둘 다
    /// 상위인 사람만 위에 오기 때문이다. 찾는 것은 **두 값의 벌어짐**이다.
    ///
    /// **원값끼리는 뺄 수 없다.** 기대 득점 5.04와 골 12는 단위가 다르다. 자기 리그 안에서의
    /// 백분위로 옮긴 뒤에야 「하나는 상위 90인데 다른 하나는 하위 20」이라고 말할 수 있다.
    static func divergence(snapshot: Snapshot, question: String,
                           positions: [Position]) -> String {
        let columns = StatQuery.columns(in: question)
        guard columns.count >= 2, StatQuery.asksAboutGap(question) else { return "" }
        let (a, b) = (columns[0], columns[1])

        var query = PlayerQuery()
        query.minMinutes = 450
        query.excludeOwnClub = false
        query.mainPositionOnly = true
        query.leagues = [snapshot.me.league]
        if !positions.isEmpty { query.positions = Set(positions.prefix(4)) }

        let rowsA = snapshot.statRows(query, column: a, basis: .per90)
        let rowsB = snapshot.statRows(query, column: b, basis: .per90)
        var byPlayer = [Player.ID: (row: StatTable.Row, pct: Double)]()
        for r in rowsB { if let p = r.percentile { byPlayer[r.player.id] = (r, p) } }

        struct Gap { let a: StatTable.Row; let b: StatTable.Row; let value: Double }
        var gaps = [Gap]()
        for r in rowsA {
            guard let pa = r.percentile, let other = byPlayer[r.player.id] else { continue }
            gaps.append(Gap(a: r, b: other.row, value: pa - other.pct))
        }
        guard gaps.count >= 4 else { return "" }
        gaps.sort { $0.value > $1.value }

        func lines(_ items: [Gap]) -> String {
            items.map { g in
                let mine = g.a.player.club == snapshot.me.club ? " (우리)" : ""
                return "  \(g.a.player.displayName)\(mine) — "
                    + "\(a.koreanName) \(a.text(g.a.value, basis: .per90))"
                    + "(리그 \(Int((g.a.percentile ?? 0).rounded()))) · "
                    + "\(b.koreanName) \(b.text(g.b.value, basis: .per90))"
                    + "(리그 \(Int((g.b.percentile ?? 0).rounded())))"
            }.joined(separator: "\n")
        }

        return "\n\n\(a.koreanName)\(a.koreanName.topicParticle) 높은데 "
            + "\(b.koreanName)\(b.koreanName.subjectParticle) 낮은 쪽"
            + "(90분당 · \(snapshot.me.league) · 백분위 차이 순):\n"
            + lines(Array(gaps.prefix(4)))
            + "\n\n반대쪽 — \(b.koreanName)\(b.koreanName.topicParticle) 높은데 "
            + "\(a.koreanName)\(a.koreanName.subjectParticle) 낮은:\n"
            // 뒤에서 넷을 떼어 **거꾸로** 읽는다. 가장 크게 어긋난 것이 먼저 와야 한다.
            + lines(gaps.suffix(4).reversed())
    }

    /// 후보 한 명을 한 줄로. 이적 계획 화면이 말하는 것과 같은 사실을 같은 순서로 적는다 —
    /// 사용자가 화면에서 본 것과 조언자가 말하는 것이 어긋나면 둘 다 못 믿게 된다.
    private static func describe(_ t: TransferPlan.Target, budget: Budget?,
                                 currency: Currency, squad: [Player]) -> String {
        var bits = ["\(t.player.displayName) \(t.age.map { "\($0)세" } ?? "")",
                    t.player.club ?? "무소속",
                    t.player.nationality ?? ""]
        // 부호를 직접 찍는다. 미래를 보는 후보는 오늘 우리 최고보다 아래일 수 있어서,
        // "+"를 박아 두면 `+-3.2`가 된다.
        bits.append("적합도 \(String(format: "%.1f", t.score))"
            + "(현재 최고보다 \(String(format: "%+.1f", t.improvement)))")
        bits.append(t.fitness.koreanName)
        // "쓸 수 있는 기간"은 **우리 최고보다 나은 기간**이다. 로테이션 후보는 그 기간이
        // 애초에 없으므로 이 항목을 적지 않는다 — `nil`을 "6년 이상"으로 읽으면
        // 우리 최고를 한 번도 넘지 못하는 선수가 가장 오래 쓸 선수로 나온다.
        if t.fitness != .depth {
            // 언제부터와 언제까지를 같이 적는다. "6년 이상" 한 줄만 있으면 지금부터 여섯 해인
            // 선수와 네 해 뒤에야 넘어서는 선수가 같은 말로 나온다.
            if let from = t.betterFromYear, from > 0 {
                bits.append("\(from)년 뒤부터 우리 최고보다 나음")
            }
            bits.append(t.usefulYears.map { "쓸 수 있는 기간 \($0)년" } ?? "쓸 수 있는 기간 6년 이상")
        }
        if let g = t.projected.map({ $0 - t.score }), g > 0 {
            bits.append(String(format: "성장 여지 +%.1f", g))
        }
        if let m = t.monthsLeftOnContract, m <= 12 { bits.append("계약 \(m)개월") }
        if t.player.guideValue > 0 {
            var money = "이적 가치 \(Money.short(t.player.guideValue, in: currency))"
            if let share = budget?.share(ofBudget: t.player.guideValue) {
                money += "(이적 예산의 \(Int(share * 100))%)"
            }
            bits.append(money)
        }
        if t.player.weeklyWage > 0 {
            bits.append("주급 \(Money.weekly(t.player.weeklyWage, in: currency))")
        }
        if !t.solvesSuccession { bits.append("이 자리 주전도 서른 넘음 — 승계 안 됨") }
        if !t.canRegister { bits.append("등록 불가") }
        return "  - " + bits.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static func base(snapshot: Snapshot, plan: TransferPlan,
                             tactic: Tactic?, currency: Currency) -> String {
        var lines = [String]()
        lines.append("구단: \(snapshot.me.club) · \(snapshot.me.league) · "
            + (snapshot.date.map(String.init(describing:)) ?? "?"))
        if let reg = plan.registration { lines.append("등록: \(reg.summary)") }
        lines.append("비교 기준: \(plan.scope.label)")

        // 돈은 이미 사용자 통화로 환산해서 넘긴다. 모델에게 환율을 시키지 않는다.
        if let b = Budget(snapshot: snapshot) {
            lines.append("재정: 이적 예산 \(Money.short(b.transfer, in: currency))"
                + " · 주급 예산 \(Money.weekly(b.wage, in: currency))"
                + " · 잔고 \(Money.short(b.balance, in: currency))"
                + " · 선수 급여 합계 \(Money.weekly(b.playerWageBill, in: currency))"
                + " (주급 예산에는 스태프 급여도 들어가므로 둘을 빼서 여유분을 말하지 말 것)")
        }

        // 공을 잃었을 때 약해지는 자리. 전술을 적어 두지 않았으면 말할 수 없다.
        if let tactic {
            let exposed = tactic.slots.compactMap { slot -> String? in
                let best = snapshot.squad
                    .filter { $0.familiarity(slot.position).isPlayable }
                    .map { ($0, $0.fit(in: slot)) }
                    .max { $0.1.inPossession.score < $1.1.inPossession.score }
                guard let (player, fit) = best, fit.defensivelyExposed else { return nil }
                return "\(slot.position.koreanName) \(player.displayName) "
                    + "공격 \(Int(fit.inPossession.score))/수비 \(Int(fit.outOfPossession.score))"
            }
            // 두 자리까지만. 수비는 이 앱이 답하는 주된 질문이 아니고, 맥락에 줄이 하나 늘 때마다
            // 모델이 질문과 상관없는 데서 근거를 끌어올 여지가 늘어난다.
            if !exposed.isEmpty {
                lines.append("공 잃었을 때 약한 자리: " + exposed.prefix(2).joined(separator: " / "))
            }
        }

        let analysis = SquadAnalysis(snapshot: snapshot, scope: plan.scope, tactic: tactic)
        let weak = analysis.concerns.prefix(3).map { r -> String in
            let who = r.starter.map { " (최고 \($0.player.displayName) \(Int($0.percentile))퍼센타일)" }
                ?? " (인원 없음)"
            return "\(r.position.koreanName) \(r.verdict.koreanName)\(who)"
        }
        if !weak.isEmpty { lines.append("약점: " + weak.joined(separator: " / ")) }

        for verdict in TransferPlan.Verdict.allCases {
            let group = plan.players(verdict)
            guard !group.isEmpty else { continue }
            let names = group.prefix(6).map { e -> String in
                let g = e.growth.map { String(format: "↗%.1f", $0) } ?? ""
                return "\(e.player.displayName) \(e.role.koreanName) \(Int(e.percentile))%\(g)"
            }
            // 집계 수는 넣지 않는다. 화면이 이미 보여 주고, 모델은 셀 필요가 없으며,
            // 숫자가 하나 늘 때마다 옆줄에서 끌어다 붙일 거리가 하나 늘어난다 —
            // 실제로 "로테이션 3명"을 "정리 3명"으로 옮겨 말한 적이 있다.
            lines.append("\(verdict.koreanName): " + names.joined(separator: ", "))
        }
        for e in plan.players(.extend) {
            lines.append("\(e.player.displayName) 사유: \(e.reasons.joined(separator: " / "))")
        }
        for e in plan.players(.sell) {
            lines.append("\(e.player.displayName) 사유: \(e.reasons.joined(separator: " / "))")
        }
        let budget = Budget(snapshot: snapshot)
        for t in plan.incoming.prefix(5) {
            let covers = t.positions.map(\.koreanName).joined(separator: "·")
            // 약점을 안 적으면 모델이 지어낸다. 강한 자리의 후보도 목록에 오르게 된 뒤로는
            // 「약점: 」줄이 아예 없는 세이브가 생기고, 그때 후보만 보면 구멍처럼 읽힌다.
            let why = t.fillsWeakness ? "" : ", 약점 아닌 자리"
            lines.append("영입 후보(\(covers)\(why)):"
                + describe(t, budget: budget, currency: currency, squad: snapshot.squad)
                    .trimmingCharacters(in: .whitespaces).dropFirst(2))
        }
        return lines.joined(separator: "\n")
    }
}
