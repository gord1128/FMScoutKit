import Testing
import Foundation
@testable import FMScoutKit

/// 이 기계의 진짜 덤프로 기존 계층 전체에 불변식을 건다. 진단을 출력하는 것이 목적이라
/// 실패를 세게 걸지 않는다 — 숫자를 보고 사람이 판단한다.
@Suite("감사")
struct AuditTests {
    nonisolated(unsafe) static let snap: Snapshot? = {
        let u = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/FMScoutKit/probe/fmdump.json")
        return FileManager.default.fileExists(atPath: u.path) ? try? DumpLoader.load(from: u) : nil
    }()

    @Test("나이·날짜")
    func ages() throws {
        guard let s = Self.snap else { return }
        let ages = s.players.compactMap { s.age(of: $0) }
        let odd = ages.filter { $0 < 14 || $0 > 50 }
        print("  나이 있는 선수 \(ages.count) · 범위 \(ages.min()!)~\(ages.max()!) · 벗어남 \(odd.count)")
        let noDOB = s.players.filter { $0.birthDate == nil }
        print("  생일 없음 \(noDOB.count)")
    }

    @Test("금액 센티널")
    func money() throws {
        guard let s = Self.snap else { return }
        print("  가이드가 3억 파운드 센티널 잔존 \(s.players.filter { $0.guideValue == 300_000_000 }.count)")
        print("  가이드가 음수/거대 \(s.players.filter { $0.guideValue < 0 || $0.guideValue > 400_000_000 }.count)")
        print("  주급 음수/거대 \(s.players.filter { $0.weeklyWage < 0 || $0.weeklyWage > 2_000_000 }.count)")
        print("  이적가치가 0 아닌 선수 \(s.players.filter { $0.transferValue != 0 }.count)")
    }

    @Test("역할 점수와 백분위")
    func scoring() throws {
        guard let s = Self.snap else { return }
        let sample = Array(s.players.prefix(20_000))
        var bad = 0, noRole = 0
        for p in sample {
            guard let r = p.bestRole() else { noRole += 1; continue }
            if !(r.score >= 0 && r.score <= 100) { bad += 1 }
        }
        print("  표본 \(sample.count) · 역할 못 고름 \(noRole) · 점수 범위 벗어남 \(bad)")

        let league = s.me.league
        let b = s.benchmark(.centreBack, in: .league(league))
        print("  \(league) 센터백 기준 표본 \(b.sampleSize) · 중앙값 \(String(format: "%.1f", b.median))")
        print("  중앙값의 백분위 \(String(format: "%.0f", b.percentile(of: b.median)))  (50 이어야 한다)")
    }

    @Test("1군 추리기")
    func firstTeams() throws {
        guard let s = Self.snap else { return }
        let squads = Dictionary(grouping: Benchmark.firstTeams(s.players.filter { $0.squadNumber != nil }),
                                by: \.teamID)
        let sizes = squads.values.map(\.count)
        let over = sizes.filter { $0 > 30 }, under = sizes.filter { $0 < 18 }
        print("  스쿼드 \(sizes.count)개 · 30명 초과 \(over.count) · 18명 미만 \(under.count) · 최대 \(sizes.max() ?? 0)")
    }

    @Test("성장과 노화")
    func curves() throws {
        guard let s = Self.snap else { return }
        let c = s.curves
        var shrink = 0, huge = 0, checked = 0
        for p in s.players.prefix(20_000) {
            guard let age = s.age(of: p), age <= 23, let r = p.bestRole() else { continue }
            checked += 1
            let then = p.projectedRating(for: r.role, using: c.growth, age: age).score
            if then < r.score - 0.001 { shrink += 1 }
            if then > 100 || then < 0 { huge += 1 }
        }
        print("  23세 이하 \(checked)명 · 성장 투영이 현재보다 낮음 \(shrink) · 범위 벗어남 \(huge)")

        let years = (16...40).map { c.careers.expectedRemainingYears(at: $0) }
        let rising = zip(years, years.dropFirst()).filter { $0 < $1 }.count
        print("  잔여 커리어 16→40세: \(years.map { String(format: "%.1f", $0) }.joined(separator: " "))")
        print("  나이가 드는데 늘어나는 구간 \(rising)곳")
    }

    @Test("비슷한 선수")
    func similarity() throws {
        guard let s = Self.snap else { return }
        guard let me = s.squad.first else { return }
        let sims = s.similar(to: me, limit: 5)
        print("  기준 \(me.displayName)")
        for x in sims { print("   \(String(format: "%.0f%%", x.score * 100)) \(x.player.displayName)") }
        print("  자기 자신이 목록에 있나: \(sims.contains { $0.player.id == me.id })")
    }
}

/// 잔여 커리어. **나이가 들수록 줄어야 한다** — 이 당연한 성질이 깨지면 화면이
/// 마흔 살에게 열두 해가 남았다고 말한다.
@Suite("잔여 커리어")
struct CareerCurveTests {

    /// 서른일곱까지만 선수가 있고 그 위는 비어 있는 명단. 실제 세이브가 이 모양이다 —
    /// 38·40·42세 이상은 한 명도 없다.
    private static func curve() -> CareerCurve {
        var players: [Player] = []
        let counts = [28: 40, 29: 30, 30: 24, 31: 18, 32: 10, 33: 6, 34: 3, 35: 2, 36: 1, 37: 1]
        var id: UInt32 = 1
        let today = FMDate(packed: UInt32(2027 << 16 | 200))!
        for (age, n) in counts {
            for _ in 0..<n {
                let born = UInt32((2027 - age) << 16 | 100)
                players.append(makePlayer(id: id, birthDate: born))
                id += 1
            }
        }
        return CareerCurve(players: players, today: today)
    }

    @Test("나이가 들수록 잔여 커리어가 늘어나지 않는다")
    func neverIncreasesWithAge() {
        let c = Self.curve()
        let years = (28...45).map { (age: $0, y: c.expectedRemainingYears(at: $0)) }
        let rises = zip(years, years.dropFirst()).filter { $1.y > $0.y + 0.0001 }
        for r in rises { print("  \(r.0.age)세 \(r.0.y) → \(r.1.age)세 \(r.1.y)") }
        #expect(rises.isEmpty)
    }

    @Test("표본이 없는 나이에 최대치를 돌려주지 않는다")
    func emptyAgesDoNotReturnTheCeiling() {
        let c = Self.curve()
        // 서른여덟 이상은 명단에 아무도 없다. 모른다고 "열두 해"라고 답하면
        // 정확히 거꾸로 말하는 것이다.
        for age in 38...45 {
            #expect(c.expectedRemainingYears(at: age) < 3,
                    "\(age)세가 \(c.expectedRemainingYears(at: age))년으로 나온다")
        }
    }
}

/// 사용자에게 직접 조언하는 계층. 여기서 틀리면 화면에 확신에 찬 오답이 뜬다.
@Suite("조언 계층 감사")
struct AdviceAuditTests {

    @Test("이적 계획")
    func transferPlan() throws {
        guard let s = AuditTests.snap else { return }
        let plan = TransferPlan(snapshot: s)
        print("  범위 \(plan.scope.label) · 우리 선수 \(plan.entries.count) · 영입 후보 \(plan.incoming.count)")
        print("  임대 영입 \(plan.borrowed.count) · 임대 방출 \(plan.awayOnLoan.count)")

        let mine = Set(s.squad.map(\.id))
        let ownSuggested = plan.incoming.filter { mine.contains($0.player.id) }
        print("  ★ 우리 선수를 영입 후보로 올림: \(ownSuggested.count)"
              + (ownSuggested.isEmpty ? "" : " \(ownSuggested.prefix(3).map(\.player.displayName))"))

        let sameClub = plan.incoming.filter { $0.player.club == s.me.club }
        print("  ★ 같은 구단 소속을 영입 후보로 올림: \(sameClub.count)"
              + (sameClub.isEmpty ? "" : " \(sameClub.prefix(3).map(\.player.displayName))"))

        var seen = Set<UInt32>(), dupes = 0
        for t in plan.incoming where !seen.insert(t.player.id).inserted { dupes += 1 }
        print("  ★ 후보 목록 안 중복: \(dupes)")

        let entriesNotMine = plan.entries.filter { !mine.contains($0.player.id) }
        print("  ★ 우리 선수가 아닌데 스쿼드 표에 있음: \(entriesNotMine.count)")

        let odd = plan.incoming.filter { $0.percentile < 0 || $0.percentile > 100 }
        print("  ★ 백분위가 범위 밖: \(odd.count)")

        let noAge = plan.incoming.filter { $0.age == nil }
        print("  나이를 모르는 후보: \(noAge.count)")
    }

    @Test("등록 규정")
    func registration() throws {
        guard let s = AuditTests.snap else { return }
        let plan = TransferPlan(snapshot: s)
        if let r = plan.registration {
            print("  등록 \(r.slotsUsed) · 남은 자리 \(r.slotsFree.map(String.init) ?? "제한 없음")")
            print("  비EU \(r.nonEUCount) · 골키퍼 \(r.goalkeeperCount) · 외국인 \(r.foreignCount)")
            print("  ★ 남은 자리가 음수: \(r.slotsFree.map { $0 < 0 } ?? false)")
            print("  ★ 등록 인원이 스쿼드보다 많음: \(r.slotsUsed > s.squad.count)")
        } else { print("  등록 규정 없음") }
    }
}

@Suite("리그·성장 감사")
struct LeagueGrowthAuditTests {

    @Test("리그 수준")
    func leagues() throws {
        guard let s = AuditTests.snap else { return }
        let table = LeagueTable(players: s.players)
        print("  리그 \(table.all.count)개 · 상위 8")
        for l in table.top(8) { print("   \(l.name) 수준 \(String(format: "%.0f", l.standard)) · 클럽 \(l.clubCount)") }
        let odd = table.all.filter { $0.standard <= 0 || $0.standard > 200 }
        print("  ★ 수준이 범위 밖인 리그: \(odd.count) \(odd.prefix(3).map(\.name))")
    }

    @Test("성장 투영")
    func growth() throws {
        guard let s = AuditTests.snap else { return }
        let c = s.curves
        let young = s.players.filter { (s.age(of: $0) ?? 99) <= 23 }
        print("  23세 이하 \(young.count)명 (전체 \(s.players.count))")
        var shrink = 0, out = 0, flat = 0, checked = 0
        for p in young.prefix(8_000) {
            guard let age = s.age(of: p), let r = p.bestRole() else { continue }
            checked += 1
            let then = p.projectedRating(for: r.role, using: c.growth, age: age).score
            if then < r.score - 0.001 { shrink += 1 }
            if then > 100 || then < 0 { out += 1 }
            if abs(then - r.score) < 0.001 { flat += 1 }
        }
        print("  검사 \(checked) · ★현재보다 낮음 \(shrink) · ★범위 밖 \(out) · 전혀 안 자람 \(flat)")
    }

    @Test("스무 살 미만이 얼마나 자라는가")
    func teenagerGrowth() throws {
        guard let s = AuditTests.snap else { return }
        let c = s.curves
        var byAge = [Int: [Double]]()
        for p in s.players where (s.age(of: p) ?? 99) <= 30 {
            guard let age = s.age(of: p), let r = p.bestRole() else { continue }
            if byAge[age]?.count ?? 0 >= 300 { continue }
            let then = p.projectedRating(for: r.role, using: c.growth, age: age).score
            byAge[age, default: []].append(then - r.score)
        }
        for age in byAge.keys.sorted() where age >= 15 {
            let v = byAge[age]!
            print("   \(age)세 표본\(v.count) 평균 성장 \(String(format: "%+.2f", v.reduce(0,+)/Double(v.count)))")
        }
    }
}

/// 환율은 게임 DB 값이고 fmf 로 고치지 않는 한 바뀌지 않는다. 그러니 **이 세이브에서
/// 잰 값이 곧 정답**이고, 화면과 어긋나면 그건 우리 잘못이다.
@Suite("환율")
struct ExchangeRateTests {

    @Test("이적 예산이 게임 화면과 맞는다")
    func matchesTheGameScreen() {
        // 같은 시점에: 우리가 읽은 £21,822,771 · 게임 화면 409.37억원.
        #expect(Money.short(21_822_771, in: .won).contains("409"))
    }

    @Test("환율은 그 두 수에서 나온 값이다")
    func rateComesFromThatPair() {
        #expect(abs(Currency.won.perPound - 40_937_000_000.0 / 21_822_771.0) < 0.01)
    }
}

/// 날짜만 보고 다시 읽을지 정하는 자리. **모를 때 다시 읽으면 안 된다** —
/// 켤 때마다 5초를 쓰게 된다.
@Suite("자동 새로고침")
struct ProbeStateTests {

    private static func bridge(_ json: String?) -> ProbeBridge {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fmscout-state-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let b = ProbeBridge(directory: dir)
        if let json { try? json.write(to: b.stateURL, atomically: true, encoding: .utf8) }
        return b
    }

    @Test("프로브가 적어 둔 날짜를 읽는다")
    func readsTheDate() {
        let packed = UInt32(2027 << 16 | 261)
        let b = Self.bridge("{\"date\":\(packed),\"probe\":\"1.35.0\"}")
        #expect(b.gameDate() == FMDate(packed: packed))
    }

    @Test("파일이 없으면 모른다고 답한다")
    func absentFileMeansUnknown() {
        #expect(Self.bridge(nil).gameDate() == nil)
    }

    @Test("깨진 파일도 모른다고 답한다")
    func brokenFileMeansUnknown() {
        #expect(Self.bridge("{\"date\":").gameDate() == nil)
        #expect(Self.bridge("{}").gameDate() == nil)
    }
}

/// 프로브에 요청을 넣는 자리.
///
/// 이 둘은 **실패했을 때 엉뚱한 곳을 탓하던** 버그다. 고쳐 두지 않으면 나중에 진짜
/// 문제를 만났을 때 진단이 통째로 어긋난다.
@Suite("프로브 요청")
struct ProbeRequestTests {

    private static func bridge() -> ProbeBridge {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fmscout-req-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return ProbeBridge(directory: dir)
    }

    /// 요청을 파일로 남기지 못하면 **그 자리에서** 말해야 한다.
    ///
    /// 예전에는 배치가 둘 다 `try?` 라 조용히 사라졌고, 90초 뒤에 「FMProbe가 응답 없음」이
    /// 떴다 — 프로브는 아무것도 못 받았는데 프로브를 탓하고 게임을 껐다 켜라고 시켰다.
    /// 임시 파일이 놓일 자리를 폴더로 막아 쓰기를 실패시킨다.
    @Test("요청을 못 넣으면 기다리지 않고 그 사실을 말한다")
    func aBlockedFolderIsReportedAtOnce() async {
        let b = Self.bridge()
        defer { try? FileManager.default.removeItem(at: b.commandURL.deletingLastPathComponent()) }
        let blocked = b.commandURL.deletingLastPathComponent()
            .appendingPathComponent(".fmprobe.cmd.partial")
        try? FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: true)

        do {
            _ = try await b.requestDump(isGameRunning: { true }, timeout: .seconds(2))
            Issue.record("막힌 폴더인데 성공했다")
        } catch let f as ProbeBridge.Failure {
            guard case .commandNotPlaced = f else {
                Issue.record("프로브를 탓하는 실패로 나왔다: \(f)"); return
            }
            // 프로브가 아니라 폴더를 가리켜야 한다.
            #expect(!f.description.contains("FM26 껐다 켜고"))
        } catch {
            Issue.record("엉뚱한 오류: \(error)")
        }
    }

    /// 덤프가 안 써졌을 때 **프로브가 뭐라고 했는지 옮겨야** 한다.
    ///
    /// 예전에는 무조건 「FM26 껐다 켜고 다시 누르기」였다. 그런데 이 실패의 가장 흔한
    /// 원인은 선수 목록의 주소가 이 앱이 아는 것과 다른 것이고(게임 빌드가 다르면 그렇다),
    /// 그때 게임을 껐다 켜는 것은 아무 소용이 없다 — 사용자를 헛수고시킨다.
    @Test("프로브가 로그에 남긴 말을 그대로 옮긴다")
    func theProbesOwnWordsAreCarried() {
        let log = """
        FMProbe REPL v1.41.0   11:19:14

        $ dump 0x5548828
          빈 벡터
          (3 ms)

        done. total 3 ms
        """
        #expect(ProbeBridge.probeSaid(inLog: log) == "빈 벡터")

        // 예외로 끝난 경우도 같은 자리에 적힌다.
        let err = "$ dump 0x1\n  ERR Object reference not set\n  (1 ms)\n"
        #expect(ProbeBridge.probeSaid(inLog: err) == "ERR Object reference not set")

        // **두 줄까지만.** 성공한 덤프의 출력은 서른 줄이 넘고, 화면에 쏟아 봐야
        // 사용자가 할 수 있는 일이 없다.
        let long = "$ dump 0x1\n" + (1...30).map { "  줄 \($0)" }.joined(separator: "\n")
        #expect(ProbeBridge.probeSaid(inLog: long) == "줄 1 · 줄 2")

        // 명령이 아예 없으면 할 말이 없다.
        #expect(ProbeBridge.probeSaid(inLog: "done. total 1 ms") == nil)
        #expect(ProbeBridge.probeSaid(inLog: "$ dump 0x1\n  (1 ms)") == nil)
    }

    /// 문구가 프로브를 탓하지 말고 **원인을 가리켜야** 한다.
    @Test("빈 벡터일 때 게임을 껐다 켜라고 하지 않는다")
    func theMessagePointsAtTheRealCause() {
        let said = ProbeBridge.Failure.dumpUnchanged(probeSaid: "빈 벡터")
        #expect(said.description.contains("빈 벡터"))
        #expect(said.description.contains("게임 버전"))
        #expect(!said.description.contains("FM26 껐다 켜고"))
        // 프로브가 아무 말도 안 남겼으면 옛 문구가 여전히 최선이다.
        #expect(ProbeBridge.Failure.dumpUnchanged(probeSaid: nil)
            .description.contains("FM26 껐다 켜고"))
    }

    /// 기다리는 동안 취소되면 **밖으로 나가야 한다.**
    ///
    /// 잠드는 것을 `try?` 로 삼키던 시절에는 취소된 뒤에도 루프가 쉬지 않고 돌며 남은
    /// 시간 내내 파일을 열고 로그를 통째로 읽었고, 끝에 가서 「응답 없음」을 던졌다.
    @Test("기다리는 중에 취소되면 응답 없음이 아니라 취소로 끝난다")
    func cancellationLeavesTheLoop() async throws {
        let b = Self.bridge()
        defer { try? FileManager.default.removeItem(at: b.commandURL.deletingLastPathComponent()) }

        let task = Task { try await b.requestDump(isGameRunning: { true }, timeout: .seconds(2)) }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("취소했는데 성공했다")
        } catch is CancellationError {
            // 이것이 옳다.
        } catch let f as ProbeBridge.Failure {
            Issue.record("취소를 실패로 바꿔 말했다: \(f)")
        }
    }
}
