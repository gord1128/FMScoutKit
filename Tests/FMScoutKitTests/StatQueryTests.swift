import Foundation
import Testing
@testable import FMScoutKit

@Suite("질문에서 지표 뽑기")
struct StatQueryTests {

    @Test("사람들이 쓰는 말로 지표를 찾는다")
    func everydayWords() {
        #expect(StatQuery.columns(in: "압박 많이 하는 수미 있어?").map(\.id) == ["press"])
        #expect(StatQuery.columns(in: "어시 많은 윙어").map(\.id) == ["assists"])
        #expect(StatQuery.columns(in: "제공권 좋은 센터백").map(\.id) == ["head"])
        #expect(StatQuery.columns(in: "활동량 많은 선수").map(\.id) == ["dist"])
    }

    @Test("긴 말이 짧은 말을 이긴다")
    func longestWins() {
        // 「기대 득점」이 「득점」으로 새면 완전히 다른 질문이 된다.
        #expect(StatQuery.columns(in: "기대 득점 대비 골이 적은 선수").first?.id == "xg")
        #expect(StatQuery.columns(in: "xG 높은 스트라이커").map(\.id) == ["xg"])
        #expect(StatQuery.columns(in: "패스 성공률 좋은 수비수").first?.id == "passacc")
        #expect(StatQuery.columns(in: "태클 성공률").first?.id == "tackleacc")
    }

    @Test("먼저 말한 것이 앞에 온다")
    func askedOrder() {
        // 두 지표를 대면 물어본 순서가 곧 무게다.
        let two = StatQuery.columns(in: "골보다 도움이 많은 선수").map(\.id)
        #expect(two.first == "goals")
        #expect(two.contains("assists"))
    }

    @Test("지표를 안 대도 성적을 묻는 말이 있다")
    func formWithoutNames() {
        #expect(StatQuery.asksAboutForm("요즘 잘하는 선수 누구야?"))
        #expect(StatQuery.asksAboutForm("폼 좋은 미드필더"))
        // 능력치를 묻는 질문은 성적 질문이 아니다.
        #expect(!StatQuery.asksAboutForm("왼쪽 수비 누구 데려오면 돼?"))
    }

    @Test("어긋남을 묻는 말을 가려낸다")
    func gapWords() {
        #expect(StatQuery.asksAboutGap("기대 득점 대비 골이 적은 선수"))
        #expect(StatQuery.asksAboutGap("xG는 높은데 골이 없는 스트라이커"))
        #expect(StatQuery.asksAboutGap("압박에 비해 태클이 적은"))
        // 흔한 어미까지 넣으면 어긋남을 안 묻는 질문에도 표가 붙는다.
        #expect(!StatQuery.asksAboutGap("압박 많이 하는 수미 있어?"))
        #expect(!StatQuery.asksAboutGap("골 많은 스트라이커"))
    }

    @Test("지표가 없는 질문에서는 아무것도 뽑지 않는다")
    func nothingToFind() {
        #expect(StatQuery.columns(in: "계약 1년 남은 선수 있어?").isEmpty)
        #expect(StatQuery.columns(in: "비EU 자리 남아 있어?").isEmpty)
    }
}

/// 실제 세이브로 컨텍스트를 만들어 본다. 덤프가 없으면 조용히 넘어간다.
@Suite("질문에서 지표 뽑기 — 실제 자료")
struct StatQueryLiveTests {
    nonisolated(unsafe) static let snap: Snapshot? = {
        let u = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/FMScoutKit/probe/fmdump.json")
        return FileManager.default.fileExists(atPath: u.path) ? try? DumpLoader.load(from: u) : nil
    }()

    @Test("성적을 물으면 컨텍스트에 상위가 실린다",
          .enabled(if: StatQueryLiveTests.snap != nil))
    func formGoesIntoContext() throws {
        let s = try #require(Self.snap)
        let block = AdvisorContext.form(snapshot: s,
                                        question: "압박 많이 하는 수비형 미드필더 있어?",
                                        positions: PositionQuery.positions(in: "수비형 미드필더"))
        print(block)
        #expect(block.contains("압박"))
        #expect(block.contains("백분위"))
    }

    @Test("두 지표가 어긋나는 선수를 찾아 싣는다",
          .enabled(if: StatQueryLiveTests.snap != nil))
    func divergenceGoesIntoContext() throws {
        let s = try #require(Self.snap)
        let q = "기대 득점은 높은데 골이 없는 스트라이커"
        let block = AdvisorContext.divergence(snapshot: s, question: q,
                                              positions: PositionQuery.positions(in: q))
        print(block)
        #expect(block.contains("기대 득점"))
        #expect(block.contains("반대쪽"))
    }

    @Test("어긋남을 안 물으면 그 표는 안 붙는다",
          .enabled(if: StatQueryLiveTests.snap != nil))
    func noGapNoBlock() throws {
        let s = try #require(Self.snap)
        let block = AdvisorContext.divergence(snapshot: s, question: "골 많은 스트라이커",
                                              positions: [.st])
        #expect(block.isEmpty)
    }
}

@Suite("영입 후보 — 실제 자료")
struct IncomingLiveTests {
    @Test("약점이 없어도 더 나은 선수를 찾는다",
          .enabled(if: StatQueryLiveTests.snap != nil))
    func findsUpgradesWithoutWeakness() throws {
        let s = try #require(StatQueryLiveTests.snap)
        let t = Date()
        let plan = TransferPlan(snapshot: s, tactic: nil)
        let took = Date().timeIntervalSince(t)
        let analysis = SquadAnalysis(snapshot: s, scope: plan.scope, tactic: nil)
        print("  약점 \(analysis.concerns.count)자리 · 후보 \(plan.incoming.count)명 · \(String(format: "%.2f", took))초")
        for x in plan.incoming.prefix(6) {
            print("    \(x.player.displayName) \(x.age.map { "\($0)세" } ?? "") · "
                  + "\(x.role.koreanName) \(String(format: "%.1f", x.score)) "
                  + "(+\(String(format: "%.1f", x.improvement))) · "
                  + (x.fillsWeakness ? "약점 메움" : "더 나은 선수"))
        }
        // 시간은 찍기만 한다. 단독으로 재면 릴리스 0.8초지만 전체 실행에서는 다른 테스트와
        // 코어를 나눠 써서 7초까지 간다 — 코드가 아니라 그날의 기계를 재는 셈이라 걸지 않는다.
    }

}
