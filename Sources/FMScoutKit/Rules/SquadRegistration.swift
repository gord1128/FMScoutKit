import Foundation

/// Whether a squad — and a player you are thinking of signing — actually fits the competition's
/// registration rules.
///
/// The point is to stop the scout recommending someone the club cannot register. A striker who
/// would be the fourth non-EU player in a La Liga squad is not a signing, and the ranking should
/// say so before the user falls in love with him.
public struct SquadRegistration: Sendable {
    public let rules: RegistrationRules
    /// Senior players occupying a registered slot.
    public let registered: [Player]
    /// Players young enough that the competition does not make them register.
    public let exempt: [Player]

    public init(squad: [Player], rules: RegistrationRules, on date: FMDate) {
        self.rules = rules
        if let limit = rules.exemptUnderAge {
            var senior = [Player](), young = [Player]()
            for p in squad {
                if let age = p.age(on: date), age < limit { young.append(p) } else { senior.append(p) }
            }
            self.registered = senior
            self.exempt = young
        } else {
            self.registered = squad
            self.exempt = []
        }
    }

    // ── counts ──────────────────────────────────────────────────────────────

    public var slotsUsed: Int { registered.count }
    public var slotsFree: Int? { rules.squadCap.map { $0 - registered.count } }

    /// Non-EU players in the registered squad.
    ///
    /// **An upper bound.** The dump carries one nationality per player, and FM tracks second
    /// nationality separately — a Brazilian on an Italian passport is EU in the game and non-EU
    /// here. Until the second-nationality field is located in memory, use this to flag a squad
    /// worth checking, not to declare one illegal.
    public var nonEUCount: Int {
        registered.filter {
            !rules.isEUEquivalent($0.nationality) && !rules.isDomestic($0.nationality)
        }.count
    }
    public var nonEUFree: Int? { rules.nonEULimit.map { $0 - nonEUCount } }

    /// Non-EU players the club actually owns — loanees excluded, which is how Serie A counts them
    /// when it decides how many more you may bring in.
    public var nonEUOwnedCount: Int {
        registered.filter {
            !rules.isEUEquivalent($0.nationality) && !rules.isDomestic($0.nationality)
                && $0.parentClub == nil
        }.count
    }

    /// The signing tier the club currently sits in, for competitions that scale the allowance.
    public var nonEUTier: NonEUSigningRule.Tier? {
        rules.nonEUSignings?.tier(existingNonEU: nonEUOwnedCount)
    }

    public var foreignCount: Int {
        registered.filter { !rules.isDomestic($0.nationality) }.count
    }

    /// Goalkeepers on the books.
    public var goalkeeperCount: Int { registered.filter(\.isGoalkeeper).count }

    /// Where the squad falls short of a *minimum* rather than exceeding a cap.
    public var shortfalls: [String] {
        var out = [String]()
        if let min = rules.goalkeeperMin, goalkeeperCount < min {
            out.append("골키퍼 \(goalkeeperCount)/\(min) — \(min - goalkeeperCount)명 부족")
        }
        if let min = rules.nationalMin, !rules.nation.isEmpty, domesticCount < min {
            out.append("\(rules.nation) 국적 \(domesticCount)/\(min) — \(min - domesticCount)명 부족")
        }
        return out
    }

    /// Foreign goalkeepers on the books, for competitions that cap or ban them.
    public var foreignGoalkeeperCount: Int {
        registered.filter { !rules.isDomestic($0.nationality) && $0.isGoalkeeper }.count
    }
    public var foreignFree: Int? { rules.foreignLimit.map { $0 - foreignCount } }

    /// Players whose nationality matches the association.
    ///
    /// **An estimate, not the homegrown count.** Homegrown status is about where a player trained
    /// between 15 and 21, which the dump does not carry — a Brazilian raised in a Portuguese
    /// academy is homegrown and counted here as foreign, and a German who came up at Ajax is the
    /// reverse. Treat it as a floor on the association-trained figure and label it as such
    /// wherever it is shown.
    public var domesticCount: Int {
        registered.filter { rules.isDomestic($0.nationality) }.count
    }

    // ── the question that matters ───────────────────────────────────────────

    /// What signing this player would do to the registration position.
    public func verdict(signing player: Player, on date: FMDate) -> Verdict {
        if let limit = rules.exemptUnderAge, let age = player.age(on: date), age < limit {
            return Verdict(fits: true, reasons: ["\(limit)세 미만이라 등록 슬롯을 쓰지 않습니다"])
        }
        var blocking = [String](), warnings = [String]()

        if let free = slotsFree {
            if free <= 0 {
                blocking.append("등록 인원 \(rules.squadCap!)명이 이미 찼습니다 — 방출·임대로 자리를 비워야 합니다")
            } else if free == 1 {
                warnings.append("등록 슬롯이 하나 남았습니다")
            }
        }
        let foreign = !rules.isDomestic(player.nationality)
        if foreign, player.isGoalkeeper, let cap = rules.foreignGoalkeeperMax,
           foreignGoalkeeperCount >= cap {
            blocking.append(cap == 0 ? "이 리그는 외국인 골키퍼를 등록할 수 없습니다"
                : "외국인 골키퍼 \(cap)명 한도가 찼습니다")
        }
        if foreign, !rules.isEUEquivalent(player.nationality), let free = nonEUFree {
            if free <= 0 {
                blocking.append("비EU 쿼터 \(rules.nonEULimit!)명이 이미 찼음 (\(player.nationality ?? "?"))")
            } else if free == 1 {
                warnings.append("마지막 비EU 자리를 쓰게 됩니다")
            }
        }
        if foreign, let free = foreignFree {
            if free <= 0 {
                blocking.append("외국인 등록 한도 \(rules.foreignLimit!)명이 이미 찼습니다")
            } else if free == 1 {
                warnings.append("마지막 외국인 자리를 쓰게 됩니다")
            }
        }
        if foreign, !rules.isEUEquivalent(player.nationality), let rule = rules.nonEUSignings {
            let nat = player.nationality ?? "?"
            if rule.firstSigningExemptNations.contains(nat) {
                warnings.append("\(nat) 국적은 해외에서 처음 영입하는 한 명에 한해 비EU 쿼터에서 빠짐 "
                    + "— 두 번째부터는 쿼터를 씁니다")
            } else if let tier = rule.tier(existingNonEU: nonEUOwnedCount) {
                var line = "비EU 보유 \(nonEUOwnedCount)명(임대 제외) → 이번 시즌 해외 영입 비EU는 "
                    + "\(tier.slots)명까지 출전 가능"
                if tier.requiresInternationalCaps {
                    line += " · A대표 5경기 이상 또는 지난 시즌 2회 이상 소집 조건이 붙습니다"
                }
                warnings.append(line + " (2국적 보유 시 해당 없음)")
            }
        }
        if let open = rules.registrationOpen(on: date), !open {
            warnings.append("지금은 등록 기간이 아닙니다 — 영입해도 등록 기간이 열려야 뜁니다")
        }
        if foreign, !rules.homegrownIsMatchday, let min = rules.homegrownMin,
           let cap = rules.squadCap {
            let room = cap - min
            if registered.count - domesticCount >= room {
                warnings.append("홈그로운 \(min)명을 채우려면 비홈그로운은 \(room)명까지 — 이미 한계에 근접"
                    + " (국적 기준 추정)")
            }
        }
        if foreign, let min = rules.nationalMin, domesticCount <= min {
            warnings.append("\(rules.nation) 국적 \(min)명 요건 — 현재 \(domesticCount)명이라 여유가 없습니다")
        }
        // 출처가 흔들리는 규칙은 경고까지만 한다. FM이 다르게 모델링하는 리그에서 실제로는
        // 가능한 영입을 막아버리는 쪽이, 놓치는 쪽보다 나쁘다.
        if !rules.mayBlock {
            return Verdict(fits: true, reasons: blocking.map { "\($0) — 규정 출처 불확실, 게임 내 확인 필요" }
                + warnings)
        }
        return Verdict(fits: blocking.isEmpty, reasons: blocking + warnings)
    }

    public struct Verdict: Sendable {
        public let fits: Bool
        public let reasons: [String]
    }

    /// One-line status for a dashboard.
    public var summary: String {
        var parts = [String]()
        if let cap = rules.squadCap { parts.append("등록 \(slotsUsed)/\(cap)") }
        else { parts.append("등록 \(slotsUsed)명 (상한 없음)") }
        if let cap = rules.nonEULimit {
            // Over the quota almost always means the squad holds second passports the dump does
            // not carry, not that the club is fielding an illegal side. Say which it is.
            parts.append("비EU \(nonEUCount)/\(cap)" + (nonEUCount > cap ? " (2국적 미반영, 상한 추정)" : ""))
        }
        else if let tier = nonEUTier {
            parts.append("비EU 보유 \(nonEUOwnedCount)명(임대 제외) → 해외 영입 \(tier.slots)명"
                + (tier.requiresInternationalCaps ? "·대표팀 조건" : ""))
        }
        if let cap = rules.foreignLimit { parts.append("외국인 \(foreignCount)/\(cap)") }
        if let m = rules.homegrownMin {
            // 국적을 홈그로운의 근사치로 쓸 수 있는 건 협회가 정해진 국내 리그뿐이다.
            // 유럽 대회는 "협회 육성"이라 소속 협회가 팀마다 달라 국적으로 대체할 수 없다.
            if rules.nation.isEmpty {
                parts.append("홈그로운 최소 \(m)명 — 육성 이력 데이터가 없어 판정 불가")
            } else {
                let scope = rules.homegrownIsMatchday ? "경기 명단" : "등록"
                parts.append("자국 국적 \(domesticCount) (\(scope) 홈그로운 최소 \(m))")
            }
        }
        if let m = rules.nationalMin { parts.append("\(rules.nation) 국적 \(domesticCount)/\(m)") }
        if let m = rules.goalkeeperMin { parts.append("골키퍼 \(goalkeeperCount)/\(m)") }
        if !exempt.isEmpty { parts.append("면제 \(exempt.count)명") }
        return parts.joined(separator: " · ")
    }
}
