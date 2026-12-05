import Foundation
import FMScoutKit

// Smoke-test harness for FMScoutKit: reads whatever FMProbe last wrote and prints the squad
// the way the app will eventually talk about it. Deliberately never prints potential ability.

// Strip flags and their values before looking for a dump path, or `--as "Gwangju FC"` gets
// read as the file to open.
let argv = Array(CommandLine.arguments.dropFirst())
var positional = [String]()
var i = 0
while i < argv.count {
    if argv[i] == "--as" || argv[i] == "--find" || argv[i] == "--store"
        || argv[i] == "--ask" || argv[i] == "--context" { i += 2; continue }
    if argv[i] == "--snapshots" || argv[i] == "--diff" || argv[i] == "--cohort" {
        i += 1; continue
    }
    // `--seasons` 는 이름이 따라올 수도, 안 올 수도 있다. 따라온 이름을 덤프 경로로
    // 읽으면 "덤프 파일이 없습니다"로 끝난다.
    if argv[i] == "--scatter" {
        var n = 1
        while i + n < argv.count && !argv[i + n].hasPrefix("-") && n <= 2 { n += 1 }
        i += n
        continue
    }
    if argv[i] == "--stat" {
        if i + 1 < argv.count && !argv[i + 1].hasPrefix("-") { i += 2 } else { i += 1 }
        continue
    }
    if argv[i] == "--seasons" {
        if i + 1 < argv.count && !argv[i + 1].hasPrefix("-") { i += 2 } else { i += 1 }
        continue
    }
    if !argv[i].hasPrefix("-") { positional.append(argv[i]) }
    i += 1
}
let url = positional.first.map { URL(fileURLWithPath: $0) } ?? DumpLoader.defaultURL

// 스냅샷을 먼저 적립한다. 지나간 인게임 날짜는 다시 읽을 수 없고, 덤프 파일은 매번
// 덮어써지므로 여기서 붙잡지 않으면 그 시점은 영원히 사라진다. 같은 날짜면 아무 일도
// 하지 않으므로 매 실행마다 불러도 안전하다.
// `--store <경로>`는 다른 커리어를 따로 쌓거나, 실제 보관함을 건드리지 않고 시험할 때 쓴다.
let storeDir = CommandLine.arguments.firstIndex(of: "--store")
    .flatMap { $0 + 1 < CommandLine.arguments.count ? CommandLine.arguments[$0 + 1] : nil }
    .map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
let store = SnapshotStore(directory: storeDir)
var archiveLine: String?
do {
    switch try store.archive(dumpAt: url) {
    case .archived(let r):
        archiveLine = "스냅샷 보관 \(r.date) · \(r.byteCount / 1024 / 1024)MB · 총 \(store.all().count)개"
    case .replaced(let r):
        archiveLine = "스냅샷 \(r.date) 갱신 · \(r.byteCount / 1024 / 1024)MB · 총 \(store.all().count)개"
    case .alreadyHave(let r):
        archiveLine = "스냅샷 \(r.date) 유지 — 새 덤프에 재정이 없어 덮지 않음 · 총 \(store.all().count)개"
    case .undatable:
        archiveLine = "인게임 날짜가 없는 덤프 — 스냅샷으로 보관하지 않음"
    }
} catch {
    // 보관 실패가 분석을 막아서는 안 된다 — 알리고 계속한다.
    archiveLine = "스냅샷 보관 실패: \(error.localizedDescription)"
}

let loaded: Snapshot
do {
    loaded = try DumpLoader.load(from: url)
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}

func pad(_ s: String, _ n: Int) -> String {
    // Korean glyphs are double-width in a terminal, so count them twice or columns drift.
    let w = s.reduce(0) { $0 + ($1.unicodeScalars.first.map { u in
        (0x1100...0x11FF).contains(u.value) || (0x3000...0x303F).contains(u.value) ||
        (0xAC00...0xD7AF).contains(u.value) || (0x4E00...0x9FFF).contains(u.value) ? 2 : 1
    } ?? 1) }
    return s + String(repeating: " ", count: max(0, n - w))
}

func money(_ v: Int) -> String {
    v >= 1_000_000 ? "£\(v / 1_000_000).\((v % 1_000_000) / 100_000)M"
        : v >= 1_000 ? "£\(v / 1_000)k" : "£\(v)"
}

// `--as <club>` re-runs the whole report from another club's point of view. Nothing here is
// meant to be Juventus-specific, and the only way to know that is to be someone else.
var snapshot = loaded
if let i = CommandLine.arguments.firstIndex(of: "--as"),
   i + 1 < CommandLine.arguments.count {
    let wanted = CommandLine.arguments[i + 1]
    guard let anchor = snapshot.players.first(where: {
        $0.club == wanted && $0.teamKind?.isFirstTeam == true
    }) else {
        FileHandle.standardError.write(Data("'\(wanted)' 클럽의 1군 선수를 찾지 못했습니다\n".utf8))
        exit(1)
    }
    snapshot = Snapshot(
        me: ManagedTeam(manager: "(가정)", club: wanted,
                        league: anchor.league ?? "", teamID: anchor.teamID),
        date: snapshot.date, players: snapshot.players)
}

// `--find <이름>`은 한글·라틴 어느 쪽으로 물어도 같은 선수를 찾아야 한다. 동명이인이 흔하므로
// 하나로 좁히지 않고 후보를 전부 낸다 — 이름으로 단정했다가 엉뚱한 선수를 보고한 적이 있다.
if let i = CommandLine.arguments.firstIndex(of: "--find"),
   i + 1 < CommandLine.arguments.count {
    let query = CommandLine.arguments[i + 1]
    let hits = snapshot.find(name: query)
    print("\n  \"\(query)\" — \(hits.count)명")
    print("  " + String(repeating: "─", count: 82))
    for p in hits {
        let age = snapshot.age(of: p).map { "\($0)세" } ?? "?"
        print("  \(pad(p.displayName, 22))\(pad(age, 6))\(pad(p.fullName, 34))"
              + "CA\(String(format: "%3d", p.currentAbility))  \(p.club ?? "무소속")")
    }
    exit(hits.isEmpty ? 1 : 0)
}

if CommandLine.arguments.contains("--snapshots") {
    let refs = store.all()
    print("\n  보관된 스냅샷 \(refs.count)개 · 총 \(store.byteCount / 1024 / 1024)MB")
    print("  " + String(repeating: "─", count: 82))
    if refs.isEmpty { print("  아직 없습니다 — fmscout을 한 번 돌리면 현재 덤프가 보관됩니다") }
    let fmt = RelativeDateTimeFormatter()
    fmt.locale = Locale(identifier: "ko_KR")
    for r in refs.reversed() {
        print("  \(pad(String(describing: r.date), 14))"
              + "\(pad("\(r.byteCount / 1024 / 1024)MB", 8))"
              + "읽음 \(fmt.localizedString(for: r.capturedAt, relativeTo: Date()))")
    }
    exit(0)
}

// 산점도를 실제 자료로 훑는다. 어긋난 선수가 실제로 잡히는지 본다.
if let i = CommandLine.arguments.firstIndex(of: "--scatter") {
    var q = PlayerQuery()
    q.minMinutes = 450
    q.excludeOwnClub = false
    q.leagues = [snapshot.me.league]
    let one = CommandLine.arguments.count > i + 2
    let x = StatColumn.all.first { $0.id == (one ? CommandLine.arguments[i + 1] : "xg") } ?? .expectedGoals
    let y = StatColumn.all.first { $0.id == (one ? CommandLine.arguments[i + 2] : "goals") } ?? .goals
    let out = snapshot.statScatter(q, x: x, y: y, basis: .total)
    print("\n  \(x.koreanName) × \(y.koreanName) — \(out.points.count)명"
          + (out.percentile ? " (백분위로 그림)" : " (원값)"))
    print("  " + String(repeating: "─", count: 78))
    // 어긋난 정도가 큰 순서 — 산점도에서 눈에 띄어야 하는 선수들이다.
    let gap = out.points.map { (p: $0, d: $0.y - $0.x) }.sorted { $0.d > $1.d }
    for r in gap.prefix(5) {
        print("  넘침 \(pad(r.p.player.displayName, 18))"
              + "\(pad(x.text(r.p.x, basis: .total), 8))→ \(pad(y.text(r.p.y, basis: .total), 8))"
              + "\(r.p.player.club ?? "")")
    }
    for r in gap.suffix(3).reversed() {
        print("  모자람 \(pad(r.p.player.displayName, 17))"
              + "\(pad(x.text(r.p.x, basis: .total), 8))→ \(pad(y.text(r.p.y, basis: .total), 8))"
              + "\(r.p.player.club ?? "")")
    }
    exit(0)
}

// 스탯 테이블을 실제 자료로 훑는다. 합성 테스트는 규칙이 도는지만 보여 주고,
// 진짜 리그에서 무엇이 걸러지는지는 여기서만 보인다.
if let i = CommandLine.arguments.firstIndex(of: "--stat") {
    let want = i + 1 < CommandLine.arguments.count
        && !CommandLine.arguments[i + 1].hasPrefix("-") ? CommandLine.arguments[i + 1] : "rating"
    guard let column = StatColumn.all.first(where: { $0.id == want }) else {
        print("  모르는 열: \(want)")
        print("  고를 수 있는 것: " + StatColumn.all.map(\.id).joined(separator: " "))
        exit(1)
    }
    var q = PlayerQuery()
    q.minMinutes = 450
    q.excludeOwnClub = false

    // 여러 열은 열마다 한 번씩 훑는다. 화면이 기본으로 여섯 열을 켜므로 그 값을 잰다.
    let started = Date()
    let rows = snapshot.statRows(q, column: column, basis: .per90)
    let took = Date().timeIntervalSince(started)

    var leagues = Set<String>()
    for r in rows { if let lg = r.player.league { leagues.insert(lg) } }
    print("\n  \(column.koreanName) — \(rows.count)명 · 리그 \(leagues.count)개 · \(String(format: "%.2f", took))초")
    print("  " + String(repeating: "─", count: 88))
    for (n, r) in rows.prefix(12).enumerated() {
        let pct = r.percentile.map { String(format: "%.0f%%", $0) } ?? "—"
        print("  \(pad("\(n + 1)", 4))\(pad(r.player.displayName, 20))"
              + "\(pad(r.player.club ?? "무소속", 22))"
              + "\(pad(column.text(r.value, basis: .per90), 9))\(pad(pct, 6))"
              + (r.player.league ?? ""))
    }
    exit(0)
}

// 시즌 아카이브. 보관된 스냅샷을 시즌으로 묶고, 한 선수의 시즌별 기록을 낸다.
// `--seasons` 만 주면 무엇을 갖고 있는지, `--seasons <이름>` 이면 그 선수의 줄을 낸다.
if let i = CommandLine.arguments.firstIndex(of: "--seasons") {
    let archive = SeasonArchive(store: store)
    do { try archive.rebuild() } catch { print("  아카이브 실패: \(error)") }

    let who = i + 1 < CommandLine.arguments.count && !CommandLine.arguments[i + 1].hasPrefix("-")
        ? CommandLine.arguments[i + 1] : nil
    guard let who, let p = snapshot.find(name: who).first else {
        let seasons = archive.seasons()
        print("\n  보관된 시즌 \(seasons.count)개: "
              + (seasons.isEmpty ? "없음" : seasons.map(\.label).joined(separator: " · ")))
        exit(0)
    }

    let rows = archive.history(of: p.id)
    print("\n  \(p.displayName) — 시즌 \(rows.count)개")
    print("  " + String(repeating: "─", count: 82))
    if rows.isEmpty { print("  아직 없습니다 — 시즌 기록을 실은 스냅샷이 보관되면 생깁니다") }
    for r in rows {
        let s = r.stats
        let rating = s.averageRating.map { String(format: "%.2f", $0) } ?? "—"
        print("  \(pad(r.season.label, 10))\(pad(r.club ?? "무소속", 22))"
              + "\(pad("\(s.appearances)경기", 9))\(pad("\(s.minutes)분", 8))"
              + "\(pad("\(s.goals)골 \(s.assists)도움", 12))\(pad(rating, 7))"
              + "xG \(String(format: "%.1f", s.expectedGoals))  (\(r.readOn) 기준)")
    }
    exit(0)
}

// 성장 모델을 고치기 위한 자료. 화면에 쓰는 값이 아니라 **모델을 재는 값**이다.
//
// 지금 모델의 성장·노화는 전부 단면 자료라 살아남은 쪽만 본다. 이 명령은 같은 선수를 두
// 시점에서 견줘 진짜 변화를 낸다. 시즌이 쌓여 구간이 여럿이 되고 값이 안정되면, 그때
// `realisationFactor`를 이 표로 갈아 끼운다.
if CommandLine.arguments.contains("--production") {
    let league = snapshot.me.league
    let pool = snapshot.pool(.league(league))
    print("\n  능력치와 실제 생산량이 갈리는 선수 — \(league)")
    print("  " + String(repeating: "─", count: 84))

    var rows: [(Player, ProductionVerdict)] = []
    for p in snapshot.players where p.league == league {
        guard let role = p.bestRole()?.role,
              let v = ProductionVerdict(player: p, role: role, pool: pool) else { continue }
        rows.append((p, v))
    }
    guard !rows.isEmpty else {
        print("  판정할 수 있는 선수가 없습니다 — 시즌 기록이 실린 덤프가 필요합니다(FMProbe 1.31~).")
        exit(1)
    }
    let floor = rows[0].1
    print("  표본 \(rows.count)명 · 판정을 받으려면 최소 \(ProductionBenchmark(role: floor.role, pool: pool).minimumMinutes)분")
    print("  격차 = 평점 백분위 − 능력치 백분위. 양수면 능력치가 말하는 것보다 잘하고 있다는 뜻입니다.\n")

    func table(_ title: String, _ list: [(Player, ProductionVerdict)]) {
        print("  \(title)")
        print("   이름                  나이  역할              능력치   평점   격차   출전분")
        for (p, v) in list.prefix(10) {
            let age = snapshot.date.flatMap { p.age(on: $0) }
            print(String(format: "   %@ %@  %@ %5.0f%% %5.0f%%  %+5.0f  %5d",
                         p.displayName.padding(toLength: 20, withPad: " ", startingAt: 0),
                         age.map { String(format: "%3d", $0) } ?? "  —",
                         v.role.koreanName.padding(toLength: 16, withPad: " ", startingAt: 0),
                         v.abilityPercentile, v.productionPercentile, v.gap, v.minutes))
        }
        print("")
    }
    table("── 능력치보다 잘하고 있다 ──", rows.sorted { $0.1.gap > $1.1.gap })
    table("── 능력치만큼 못하고 있다 ──", rows.sorted { $0.1.gap < $1.1.gap })
    exit(0)
}

if CommandLine.arguments.contains("--cohort") {
    let pairs = store.cohortIntervals()
    print("\n  성장 코호트 — 같은 선수를 따라간 실제 변화 (연 환산)")
    print("  " + String(repeating: "─", count: 82))
    if pairs.isEmpty {
        print("  잴 수 있는 구간이 없습니다. 서로 150일 이상 떨어진 스냅샷이 두 벌 필요합니다.")
        print("  지금 보관: \(store.all().count)벌"
              + (store.all().count >= 2 ? " (간격이 짧습니다)" : ""))
        exit(1)
    }
    print("  구간이 겹치지 않게 골랐습니다 — 끝점을 공유하면 독립 표본이 아닙니다.\n")
    for (from, to) in pairs {
        guard let older = try? store.load(from), let newer = try? store.load(to),
              let cohort = GrowthCohort(from: older, to: newer) else {
            print("  \(from.date) → \(to.date): 읽지 못했습니다")
            continue
        }
        print("  \(cohort.from) → \(cohort.to)  ·  \(cohort.days)일  ·  "
              + "맞물린 선수 \(cohort.matched)명"
              + (cohort.declineBegins.map { "  ·  하락 시작 \($0)세" } ?? ""))
        print("  " + String(repeating: "─", count: 82))
        print("   나이      인원      CA 변화(평균)   중위    남은 여지 대비")
        for r in cohort.rows where r.age >= 15 && r.age <= 36 {
            let share = r.realisedShare.map { String(format: "%6.1f%%", $0 * 100) } ?? "     —"
            print(String(format: "   %2d    %7d      %+7.2f     %+5.1f      %@",
                         r.age, r.players, r.meanChange, r.medianChange, share))
        }
        print("")
    }
    print("  사라진 선수(은퇴·DB 이탈)는 셀 수 없으므로 하락은 적게 잡힌 값입니다.")
    exit(0)
}

// 가장 최근 두 스냅샷을 비교한다. 스냅샷을 쌓는 이유가 이것 하나다.
if CommandLine.arguments.contains("--diff") {
    let refs = store.all()
    guard refs.count >= 2, let a = try? store.load(refs[refs.count - 2]),
          let b = try? store.load(refs[refs.count - 1]) else {
        print("\n  비교하려면 서로 다른 인게임 날짜의 스냅샷이 2개 필요합니다 "
              + "(현재 \(store.all().count)개)")
        print("  게임을 진행한 뒤 덤프를 다시 뜨면 두 번째가 쌓입니다.")
        exit(1)
    }
    let d = SnapshotDiff(from: a, to: b)
    let span = d.daysApart.map { "\($0)일" } ?? "?"
    print("\n  변화 — \(d.from.map(String.init(describing:)) ?? "?") → "
          + "\(d.to.map(String.init(describing:)) ?? "?")  (\(span)) · \(d.scope ?? "전체")")
    print("  " + String(repeating: "─", count: 82))
    if d.isEmpty { print("  변화 없음") }

    if !d.improved.isEmpty {
        print("\n  [성장] \(d.improved.count)명")
        for c in d.improved.prefix(12) {
            let age = c.age.map { "\($0)세" } ?? "?"
            let attrs = c.attributes.prefix(3)
                .map { "\($0.attribute.koreanName) \($0.before)→\($0.after)" }
                .joined(separator: " · ")
            print("   \(pad(c.player.displayName, 20))\(pad(age, 6))\(pad(c.role.koreanName, 20))"
                  + String(format: "%5.1f → %5.1f  %+.1f", c.before, c.after, c.delta)
                  + "   CA\(c.currentAbilityAfter)"
                  + (c.abilityDelta != 0 ? String(format: " (%+d)", c.abilityDelta) : ""))
            if !attrs.isEmpty { print("   \(pad("", 20))\(attrs)") }
        }
    }
    if !d.declined.isEmpty {
        print("\n  [하락] \(d.declined.count)명")
        for c in d.declined.prefix(6) {
            let age = c.age.map { "\($0)세" } ?? "?"
            print("   \(pad(c.player.displayName, 20))\(pad(age, 6))\(pad(c.role.koreanName, 20))"
                  + String(format: "%5.1f → %5.1f  %+.1f", c.before, c.after, c.delta))
        }
    }
    if !d.arrivals.isEmpty {
        print("\n  [신규] \(d.arrivals.count)명 — 지난 스냅샷에 없던 선수 (유스 입단·뉴젠)")
        for p in d.arrivals.prefix(10) {
            let age = snapshot.age(of: p).map { "\($0)세" } ?? "?"
            print("   \(pad(p.displayName, 20))\(pad(age, 6))CA\(p.currentAbility)   \(p.club ?? "무소속")")
        }
    }
    if !d.moves.isEmpty {
        print("\n  [이동] \(d.moves.count)명")
        for m in d.moves.prefix(10) {
            print("   \(pad(m.player.displayName, 20))\(m.fromClub ?? "무소속") → \(m.toClub ?? "무소속")")
        }
    }
    if !d.departures.isEmpty {
        print("\n  [이탈] \(d.departures.count)명 — DB에서 사라짐 (은퇴 등)")
        for p in d.departures.prefix(6) { print("   \(p.displayName)") }
    }
    exit(0)
}

// `--ask "질문"` — 조언자를 붙여 본다. 분류는 구조로 받고, 서술은 규칙 엔진이 만든
// 모델을 부르지 않고 **조언자가 받을 재료만** 찍는다.
//
// 답이 부실할 때 모델을 탓하기 쉬운데, 대개는 재료가 부실한 것이다 — 실제로 "누구
// 데려와야 돼?"에 아는 이름만 되풀이하던 것도 그 질문에 자리가 없어서 DB를 아예
// 안 뒤졌기 때문이었다. 그건 이 출력으로만 보인다.
if let i = CommandLine.arguments.firstIndex(of: "--context"),
   i + 1 < CommandLine.arguments.count {
    let question = CommandLine.arguments[i + 1]
    let plan = TransferPlan(snapshot: snapshot)
    print(AdvisorContext.brief(snapshot: snapshot, plan: plan, question: question))
    exit(0)
}

// 사실만 근거로 시킨다. 조언자가 없으면 앱은 그냥 이 기능만 접는다.
if let i = CommandLine.arguments.firstIndex(of: "--ask"),
   i + 1 < CommandLine.arguments.count {
    let question = CommandLine.arguments[i + 1]
    let advisor = RemoteAdvisor()
    guard advisor.isAvailable else {
        print("\n  조언자를 쓸 수 없습니다 — \(advisor.provider.displayName) API 키가 없습니다.")
        for l in advisor.keyLocations { print("    · \(l)") }
        exit(1)
    }
    let plan = TransferPlan(snapshot: snapshot)
    let context = AdvisorContext.brief(snapshot: snapshot, plan: plan, question: question)

    do {
        // 질문 하나에 요청 하나 — 무료 한도에서는 이게 곧 두 배다.
        let answer = try await advisor.ask(context: context, question: question)
        print("\n  질문 해석  \(answer.intent.kind.rawValue)"
              + (answer.intent.players.isEmpty ? "" : " · \(answer.intent.players.joined(separator: ", "))"))
        for name in answer.intent.players {
            let hits = snapshot.find(name: name, limit: 3)
            let who = hits.isEmpty ? "못 찾음"
                : hits.map { "\($0.displayName) (\($0.club ?? "무소속"))" }.joined(separator: " / ")
            print("             \(name) → \(who)")
        }
        if answer.text.isEmpty {
            print("\n  이 앱에 없는 데이터이거나 범위 밖 질문입니다.\n")
        } else {
            print("\n  \(answer.text)\n")
        }
    } catch {
        print("\n  실패: \(error.localizedDescription)\n")
        exit(1)
    }
    exit(0)
}

let me = snapshot.me
let squad = snapshot.squad
print("""

  \(me.club)  ·  \(me.league)
  감독 \(me.manager)   ·   \(snapshot.date.map(String.init(describing:)) ?? "날짜 불명")   ·   1군 \(squad.count)명   ·   DB \(snapshot.players.count.formatted())명
""")
if let a = archiveLine { print("  \(a)") }

// ── squad, by best role ─────────────────────────────────────────────────────
print("\n  선수단 — 최적 역할 기준 (PA 비표시)")
print("  " + String(repeating: "─", count: 82))
for p in squad.sorted(by: { ($0.squadNumber ?? 99) < ($1.squadNumber ?? 99) }) {
    let no = p.squadNumber.map { String(format: "%2d", $0) } ?? " -"
    let age = snapshot.age(of: p).map { "\($0)세" } ?? "?"
    guard let best = p.bestRole() else {
        print("  #\(no)  \(pad(p.displayName, 22)) \(pad(age, 6)) — 소화 가능 포지션 없음")
        continue
    }
    print("  #\(no)  \(pad(p.displayName, 22)) \(pad(age, 6))"
          + "\(pad(best.role.koreanName, 22)) \(String(format: "%5.1f", best.score))"
          + "   CA\(String(format: "%3d", p.currentAbility))  \(money(p.weeklyWage))/주")
}

// ── registration ────────────────────────────────────────────────────────────
// A recommendation the club cannot register is not a recommendation.
if let rules = RegistrationRules[me.league], let today = snapshot.date {
    let reg = SquadRegistration(squad: squad, rules: rules, on: today)
    let mark = switch rules.confidence {
    case .inGame: "게임 내 규정 화면 확인"
    case .confirmed: "교차 검증됨"
    case .single: "단일 출처"
    case .uncertain: "확인 필요 — 게임 내 규정 화면 대조 권장"
    }
    print("\n  등록 규정 — \(rules.league)   [\(mark)]")
    print("  " + String(repeating: "─", count: 82))
    print("  \(reg.summary)")
    if let n = rules.note { print("  \(n)") }
    print("  출처: \(rules.sources.joined(separator: " / "))")
    if let free = reg.slotsFree, free < 0 {
        print("  ⚠︎ 상한을 \(-free)명 초과 — 등록 전에 정리 필요")
    }
    // 유럽 대회는 국내 등록과 별개 명단을 쓴다. 세리에 A 25인을 통과한 선수가 A리스트에는
    // 못 들어가는 일이 실제로 생기므로, 유럽 리그 소속이면 같이 보여 준다.
    if RegistrationRules.europeanLeagues.contains(me.league) {
        let uefa = RegistrationRules.uefaChampionsLeague
        let a = SquadRegistration(squad: squad, rules: uefa, on: today)
        print("\n  유럽 대회 A리스트 기준 (출전할 경우) — \(uefa.league)")
        print("  " + String(repeating: "─", count: 82))
        print("  \(a.summary)")
        for s in a.shortfalls { print("  ⚠︎ \(s)") }
    }
} else {
    print("\n  등록 규정 — \(me.league): 수록된 규칙 없음 (제약 없이 평가)")
}

// ── loans ───────────────────────────────────────────────────────────────────
// A position covered by a borrowed player is not really covered, and a player out on loan is
// an asset the squad table never shows.
let inbound = snapshot.loanedIn, outbound = snapshot.loanedOut
if !inbound.isEmpty {
    print("\n  임대 영입 \(inbound.count)명 — 계약 종료 시 빠져나감")
    print("  " + String(repeating: "─", count: 82))
    for p in inbound.sorted(by: { $0.currentAbility > $1.currentAbility }) {
        let age = snapshot.age(of: p).map { "\($0)세" } ?? "?"
        print("  \(pad(p.displayName, 22))\(pad(age, 7))CA\(String(format: "%3d", p.currentAbility))"
              + "   ← \(p.parentClub ?? "?")")
    }
}
if !outbound.isEmpty {
    let useful = outbound.sorted { $0.currentAbility > $1.currentAbility }.prefix(8)
    print("\n  임대 방출 \(outbound.count)명 — 상위 \(useful.count)명 (복귀·매각 판단 대상)")
    print("  " + String(repeating: "─", count: 82))
    for p in useful {
        let age = snapshot.age(of: p).map { "\($0)세" } ?? "?"
        print("  \(pad(p.displayName, 22))\(pad(age, 7))CA\(String(format: "%3d", p.currentAbility))"
              + "   → \(p.club ?? "?")")
    }
}

// ── leagues ─────────────────────────────────────────────────────────────────
let table = LeagueTable(players: snapshot.players)
if let mineLg = table[me.league] {
    print("\n  리그 수준 — 상위 25% 선수 CA 중앙값 기준 (클럽 단위 집계)")
    print("  " + String(repeating: "─", count: 82))
    print("  \(pad("리그", 34))\(pad("클럽", 6))\(pad("수준", 7))\(pad("최고클럽명성", 14))우리 대비")
    for lg in table.top(10) {
        let mark = lg.name == me.league ? " ←" : ""
        print("  \(pad(String(lg.name.prefix(30)), 34))\(pad("\(lg.clubCount)", 6))"
              + "\(pad(String(format: "%.0f", lg.standard), 7))"
              + "\(pad(String(format: "%.0f", lg.topClubReputation), 14))"
              + String(format: "%.2f×", lg.strength(relativeTo: mineLg)) + mark)
    }
}

// ── transfer plan ───────────────────────────────────────────────────────────
// 포지션 진단이 "어디가 부족한가"라면 이 보드는 "그래서 무엇을 할 것인가"다.
let plan = TransferPlan(snapshot: snapshot)
print("\n  이적 계획 — \(plan.scope.label) 기준")
print("  " + String(repeating: "─", count: 82))
for verdict in TransferPlan.Verdict.allCases {
    let group = plan.players(verdict)
    guard !group.isEmpty else { continue }
    print("\n  [\(verdict.koreanName)] \(group.count)명")
    for e in group {
        let age = e.age.map { "\($0)세" } ?? "?"
        let growth = e.growth.map { String(format: " ↗%.1f", $0) } ?? ""
        print("   \(pad(e.player.displayName, 20))\(pad(age, 6))"
              + "\(pad(e.role.koreanName, 20))\(String(format: "%5.1f", e.score))\(pad(growth, 7))"
              + String(format: "%3.0f%%", e.percentile) + "   \(e.reasons.first ?? "")")
        for r in e.reasons.dropFirst() { print("   \(pad("", 20))\(r)") }
    }
}

if !plan.incoming.isEmpty {
    print("\n  [영입 후보]")
    if plan.needsOutgoingBeforeIncoming {
        print("   ⚠︎ 등록 정원이 찼다 — 영입하려면 먼저 자리를 비워야 한다")
    }
    for t in plan.incoming {
        let age = t.age.map { "\($0)세" } ?? "?"
        let growth = t.projected.map { String(format: " ↗%.1f", $0 - t.score) } ?? ""
        let reg = t.canRegister ? "" : "  ✘ 등록 불가"
        let covers = t.positions.map(\.koreanName).joined(separator: "·")
        print("   \(pad(t.player.displayName, 20))\(pad(age, 6))"
              + "\(pad(t.player.club ?? "무소속", 26))\(String(format: "%5.1f", t.score))"
              + "\(pad(growth, 7))" + String(format: "+%.1f", t.improvement)
              + (t.monthsLeftOnContract.map { $0 <= 12 ? "  계약 \($0)개월" : "" } ?? "") + reg)
        print("   \(pad("", 20))\(covers) — \(t.role.koreanName)"
              + (t.positions.count > 1 ? "  · 한 명으로 \(t.positions.count)자리 해결" : ""))
        for r in (t.registration?.reasons ?? []) { print("   \(pad("", 20))\(r)") }
    }
}

// ── position by position ────────────────────────────────────────────────────
// Two scopes, because they answer different questions: the league says "am I good", the
// peer group says "am I good enough to beat the clubs I am racing".
let myRep = snapshot.squad.first?.clubReputation ?? 0
let peerScope = BenchmarkScope.peers(of: me, reputation: myRep)
let analysis = SquadAnalysis(snapshot: snapshot, scope: peerScope)
let leagueWide = SquadAnalysis(snapshot: snapshot)
print("\n  포지션별 진단 — \(peerScope.label) 기준  (괄호는 \(me.league) 전체 기준)")
print("  " + String(repeating: "─", count: 82))
print("  \(pad("포지션", 14))\(pad("역할", 24))\(pad("주전", 20))\(pad("점수", 8))\(pad("동급", 6))\(pad("리그전체", 9))\(pad("인원", 5))판정")
for r in analysis.reports {
    // The league-wide figure alongside it, so the two framings can be read against each other.
    let wide = leagueWide.reports.first { $0.position == r.position }?.starter
        .map { String(format: "(%.0f%%)", $0.percentile) } ?? ""
    guard let s = r.starter else {
        print("  \(pad(r.position.koreanName, 14))\(pad(r.role.koreanName, 24))\(pad("—", 20))"
              + "\(pad("—", 8))\(pad("—", 6))\(pad(wide, 9))\(pad("0", 5))공백")
        continue
    }
    print("  \(pad(r.position.koreanName, 14))\(pad(r.role.koreanName, 24))"
          + "\(pad(s.player.displayName, 20))\(pad(String(format: "%.1f", s.rating.score), 8))"
          + "\(pad(String(format: "%.0f%%", s.percentile), 6))\(pad(wide, 9))"
          + "\(pad("\(r.depth)", 5))" + r.verdict.koreanName)
}

// ── what to do about it ─────────────────────────────────────────────────────
print("\n  손봐야 할 곳")
print("  " + String(repeating: "─", count: 82))
if analysis.concerns.isEmpty {
    print("  없음 — 전 포지션이 리그 중위권 이상이고 백업도 갖춰져 있다.")
}
for r in analysis.concerns.prefix(8) {
    let s = r.starter
    let who = s.map { "\($0.player.displayName) \(String(format: "%.0f%%", $0.percentile))" } ?? "주전 없음"
    let gap = s.map { String(format: "리그 중위 %.1f 대비 %+.1f", r.leagueMedian, $0.rating.score - r.leagueMedian) } ?? ""
    print("  · \(pad(r.position.koreanName, 12))\(pad(r.verdict.koreanName, 22))\(who)   \(gap)")
}

let strong = analysis.strengths.prefix(5)
if !strong.isEmpty {
    print("\n  강점")
    print("  " + String(repeating: "─", count: 82))
    for r in strong {
        guard let s = r.starter else { continue }
        print("  · \(pad(r.position.koreanName, 12))\(pad(s.player.displayName, 20))"
              + String(format: "%.0f%% (%d명 중)", s.percentile, r.sampleSize))
    }
}
print("")

// ── prospects ───────────────────────────────────────────────────────────────
// Current-ability tables bury the young by construction: a 19-year-old is worse *today* than
// the 27-year-old ahead of him, which says nothing about whether he is worth keeping. This
// ranks by what is still to come. The ceiling driving it never leaves FMScoutKit.
let mine = snapshot.prospects(maxAge: 23, minimumProjectedPercentile: 60,
                              limit: 10, inSquadOnly: true)
print("\n  우리 유망주 — 성장 후 예상 (PA 비표시)")
print("  " + String(repeating: "─", count: 82))
if mine.isEmpty {
    print("  해당 없음")
}
for p in mine {
    print("  \(pad(p.player.displayName, 22))\(pad("\(p.age)세", 7))\(pad(p.role.koreanName, 22))"
          + String(format: "%5.1f → %5.1f  (%+.1f)   리그 %.0f%%",
                   p.now, p.projected, p.growth, p.projectedPercentile))
}

// ── 아래 팀 ─────────────────────────────────────────────────────────────────
// 위의 '우리 유망주'는 **1군에 있는** 어린 선수다. 구단의 리저브·유스는 등번호가 없어
// 스쿼드 어디에도 들어오지 않으므로 따로 낸다 — 이 목록이 없으면 자기 구단 유망주를
// 확인할 데가 한 곳도 없다.
for side in snapshot.academySides {
    print("\n  \(side.label) — \(side.players.count)명")
    print("  " + String(repeating: "─", count: 82))
    for p in side.players.prefix(12) {
        print("  \(pad(p.player.displayName, 22))\(pad(p.age.map { "\($0)세" } ?? "—", 7))"
              + "\(pad(p.role.koreanName, 22))"
              + String(format: "%5.1f → %5.1f   ", p.score, p.grown) + p.verdict)
    }
}

let world = snapshot.prospects(maxAge: 20, minimumProjectedPercentile: 90, limit: 10)
    .filter { $0.player.teamID != snapshot.me.teamID }
print("\n  영입 후보 유망주 — 20세 이하, \(me.league) 상위 10% 예상")
print("  " + String(repeating: "─", count: 82))
if world.isEmpty { print("  해당 없음") }
for p in world {
    let club = p.player.club ?? "무소속"
    print("  \(pad(p.player.displayName, 22))\(pad("\(p.age)세", 7))\(pad(p.role.koreanName, 20))"
          + "\(pad(club, 24))" + String(format: "%5.1f → %5.1f", p.now, p.projected))
}
print("")
