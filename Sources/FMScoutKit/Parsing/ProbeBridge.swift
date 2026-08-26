import Foundation
import OSLog

/// 실행 중인 게임에서 **앱이 직접** 새로 읽어 온다.
///
/// 이전에는 사람이 터미널을 열어 `~/fmprobe.cmd` 에 명령을 써야 덤프가 생겼다. 앱의
/// "다시 읽기"는 이미 있는 파일을 다시 읽을 뿐이라, 경기를 진행하다 데이터를 갱신하려면
/// 앱 밖으로 나가야 했다. 그렇게 쓰는 사람은 없다.
///
/// 명령 파일은 평범한 텍스트 파일이고 플러그인이 0.7초마다 들여다본다. 그러니 앱이 쓰면 된다.
public struct ProbeBridge: Sendable {

    public let commandURL: URL
    public let logURL: URL
    public let dumpURL: URL
    /// 프로브가 인게임 날짜만 적어 두는 자리. FMProbe 1.35 이전에는 없다.
    public let stateURL: URL

    /// player_list 의 RVA. **원래 프로브가 가져야 할 지식**이라 여기 두는 것은 차선이다 —
    /// FM이 패치되면 프로브와 이 상수가 따로 놀게 된다. 지금 이 게임은 더 패치되지 않으므로
    /// 프로브를 고쳐 재시작하는 비용보다 이쪽이 싸다고 보고 감수한다.
    /// 패치가 생기면 프로브에 인자 없는 `dump` 를 넣고 이 상수를 지울 것.
    public static let playerListRVA = "0x5548828"

    public init(directory: URL = ProbeFiles.directory) {
        commandURL = directory.appendingPathComponent("fmprobe.cmd")
        logURL = directory.appendingPathComponent("fmprobe.log")
        dumpURL = directory.appendingPathComponent("fmdump.json")
        stateURL = directory.appendingPathComponent("state.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// `LocalizedError` 인 이유는 `DumpError` 와 같다 — 그것 없이는 `localizedDescription` 이
    /// 이 문구를 버린다. 부르는 쪽이 타입을 알아보고 `description` 을 꺼내 줄 것이라고
    /// 기대하지 않는다.
    public enum Failure: Error, LocalizedError, CustomStringConvertible {
        case gameNotRunning
        case noResponse(seconds: Int)
        /// 프로브는 돌았는데 덤프가 새로 안 써졌다. `probeSaid` 는 **프로브가 로그에 적은
        /// 그 명령의 출력**이다 — 없으면 못 읽은 것이다.
        case dumpUnchanged(probeSaid: String?)
        /// 요청을 파일로 남기지 못했다. 프로브는 아무것도 못 봤으므로 기다릴 것도 없다.
        case commandNotPlaced(URL)

        public var errorDescription: String? { description }

        public var description: String {
            switch self {
            case .gameNotRunning:
                "FM26이 꺼져 있음. 게임 켜고 세이브 불러온 뒤 다시 누르기."
            case .noResponse(let s):
                "FMProbe가 \(s)초 동안 응답 없음. FM26 껐다 켜고 다시 누르기."
            // **프로브가 뭐라고 했는지 그대로 옮긴다.** 예전에는 무조건 「FM26 껐다 켜고
            // 다시 누르기」였다. 그런데 이 실패의 가장 흔한 원인은 선수 목록의 주소가
            // 이 앱이 아는 것과 다른 것이고(게임 빌드가 다르면 그렇다), 그때 게임을 껐다
            // 켜는 것은 아무 소용이 없다. 정작 프로브는 로그에 「빈 벡터」라고 적어 두는데
            // 앱이 그걸 안 읽고 있었다.
            case .dumpUnchanged(let said):
                if let said {
                    "FMProbe가 데이터를 쓰지 않음 — \(said)\n"
                        + "게임 버전이 이 앱이 아는 것과 다르면 이렇게 됨."
                } else {
                    "FMProbe는 응답했지만 데이터가 갱신되지 않음. FM26 껐다 켜고 다시 누르기."
                }
            // **프로브를 탓하지 않는다.** 요청이 아예 안 나갔으므로 게임을 껐다 켜는 것은
            // 아무 소용이 없다. 막힌 것은 이쪽 폴더다.
            case .commandNotPlaced(let u):
                "FMProbe에 요청을 넣지 못함. 이 폴더에 쓸 수 있는지 확인하기:\n\(u.deletingLastPathComponent().path)"
            }
        }
    }

    /// 게임에 덤프를 요청하고, 끝날 때까지 기다린다.
    ///
    /// 완료 판정은 **로그의 `done. total`** 로 한다. 명령 파일이 사라지는 것은 완료가 아니라
    /// *시작* 신호다 — 플러그인이 스크립트를 읽자마자 지우기 때문에, 그것으로 기다리면
    /// 스캔 도중의 상태를 완료로 착각하게 된다.
    public func requestDump(isGameRunning: @Sendable () -> Bool,
                            timeout: Duration = .seconds(90)) async throws -> URL {
        guard isGameRunning() else { throw Failure.gameNotRunning }

        let before = modified(dumpURL)
        // **로그가 언제 것인지도 봐 둔다.** 로그에는 지난 실행의 `done. total` 이 그대로
        // 남아 있다. 플러그인이 명령 파일을 지운 뒤 로그를 새로 여는 사이에 들여다보면,
        // 그 옛 완료 표시를 이번 것으로 읽고 아직 쓰이지도 않은 덤프를 확인하러 간다.
        let logBefore = modified(logURL)
        try write("dump \(Self.playerListRVA)\n")
        Log.probe.info("덤프 요청 보냄 — rva \(Self.playerListRVA, privacy: .public)")

        // **잠드는 것을 `try?` 로 삼키지 않는다.** 삼키면 취소된 뒤에도 루프가 쉬지 않고
        // 돌아, 남은 시간(최대 90초) 내내 파일을 열고 로그를 통째로 읽는다. 취소는 여기서
        // 밖으로 나가는 것이 맞다 — 기다리라고 시킨 사람이 이미 그만뒀다는 뜻이다.
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(400))
            guard !FileManager.default.fileExists(atPath: commandURL.path) else { continue }
            // 이번 요청 뒤에 쓰인 로그여야 한다.
            guard let logNow = modified(logURL), logNow != logBefore else { continue }
            guard let log = try? String(contentsOf: logURL, encoding: .utf8),
                  log.contains("done. total") else { continue }
            // 덤프 쓰기가 로그 flush보다 늦을 수 있어 한 박자 둔다.
            try await Task.sleep(for: .milliseconds(600))
            guard modified(dumpURL) != before else {
                let said = ProbeBridge.probeSaid(inLog: log)
                // **여기서 `said` 를 로그에 공개로 남겨도 되는 이유.** 프로브 로그에는 감독과
                // 구단 이름이 든 줄(`내 팀: …`)이 있고, 그것이 진단 보고서에 섞여 나가면
                // 사용자의 세이브 내용이 함께 나간다. 그런데 `CmdDump` 는 「빈 벡터」를
                // **파일을 열기 전에** 찍고 돌아가며, 그 이름 줄은 파일을 연 뒤에 찍는다 —
                // 파일이 열리면 수정 시각이 바뀌어 이 갈래 자체가 안 탄다. 그래서 이 자리의
                // `said` 는 「빈 벡터」이거나 「ERR …」이다.
                Log.probe.error("덤프가 안 써짐 — 프로브가 남긴 말: \(said ?? "없음", privacy: .public)")
                throw Failure.dumpUnchanged(probeSaid: said)
            }
            Log.probe.info("덤프 받음")
            return dumpURL
        }
        Log.probe.error("프로브 무응답 \(Int(timeout.components.seconds), privacy: .public)초")
        throw Failure.noResponse(seconds: Int(timeout.components.seconds))
    }

    /// 명령 파일은 **원자적으로** 놓아야 한다. 플러그인이 0.7초마다 읽으므로, 직접 쓰면
    /// 반쯤 쓰인 내용을 집어갈 수 있다. 옆에 쓰고 옮긴다.
    /// 게임이 지금 며칠인가. **덤프를 뜨지 않고 알 수 있는 유일한 값이다.**
    ///
    /// 전체 덤프는 96MB에 5초가 걸리므로 주기적으로 뜰 수 없다. 대신 프로브가 날짜만
    /// 계속 적어 두고, 이 값이 우리가 들고 있는 스냅샷과 달라졌을 때만 다시 뜬다.
    ///
    /// 파일이 없으면 `nil` — 옛 프로브이거나 게임이 아직 안 붙은 것이다. 그 경우
    /// **아무 일도 하지 않는다.** 모른다고 해서 다시 뜨면 켤 때마다 5초를 쓰게 된다.
    public func gameDate() -> FMDate? {
        guard let data = try? Data(contentsOf: stateURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let packed = obj["date"] as? UInt32 else { return nil }
        return FMDate(packed: packed)
    }

    /// **놓지 못하면 그 자리에서 말한다.** 예전에는 배치가 둘 다 `try?` 였다. 그래서 폴더에
    /// 쓸 수 없으면 요청이 조용히 사라지고, 90초 뒤에 「FMProbe가 응답 없음」이 떴다 —
    /// 프로브는 아무것도 못 받았는데 프로브를 탓하고, 게임을 껐다 켜라고 시켰다.
    private func write(_ script: String) throws {
        let temp = commandURL.deletingLastPathComponent()
            .appendingPathComponent(".fmprobe.cmd.partial")
        do {
            try Data(script.utf8).write(to: temp, options: .atomic)
            // 자리에 옛 명령이 남아 있을 수 있다 — 플러그인이 아직 안 집어갔거나 게임이
            // 꺼져 있었을 때다. 있으면 바꿔 끼우고 없으면 옮긴다. 둘 다 원자적이라
            // 반쯤 쓰인 것을 집어가는 일이 없다.
            if FileManager.default.fileExists(atPath: commandURL.path) {
                _ = try FileManager.default.replaceItemAt(commandURL, withItemAt: temp)
            } else {
                try FileManager.default.moveItem(at: temp, to: commandURL)
            }
        } catch {
            try? FileManager.default.removeItem(at: temp)
            Log.probe.error("요청 파일을 못 놓음 — \((error as NSError).code, privacy: .public)")
            throw Failure.commandNotPlaced(commandURL)
        }
    }

    /// 프로브 로그에서 **마지막 명령의 출력**만 뽑는다.
    ///
    /// 로그는 명령마다 `$ dump …` 로 시작해 출력이 이어지고 `  (N ms)` 로 끝난다.
    /// 실패했을 때 거기 한 줄이 적힌다 — 주소가 틀리면 「빈 벡터」, 예외면 「ERR …」.
    /// 그 한 줄이 사용자에게 무엇이 잘못됐는지 말해 주는 유일한 것이다.
    ///
    /// **두 줄까지만 가져온다.** 성공한 덤프의 출력은 서른 줄이 넘고, 그것을 화면에
    /// 쏟으면 사용자가 할 수 있는 일이 없다.
    static func probeSaid(inLog log: String) -> String? {
        let lines = log.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let start = lines.lastIndex(where: { $0.hasPrefix("$ ") }) else { return nil }
        var out: [String] = []
        for line in lines[(start + 1)...] {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { continue }
            // `  (123 ms)` 는 소요 시간이지 할 말이 아니다.
            if t.hasPrefix("("), t.hasSuffix("ms)") { break }
            if t.hasPrefix("done. total") { break }
            out.append(t)
            if out.count == 2 { break }
        }
        let joined = out.joined(separator: " · ")
        return joined.isEmpty ? nil : String(joined.prefix(200))
    }

    private func modified(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}


/// 프로브와 앱이 파일로 주고받는 자리.
///
/// 예전에는 홈 최상단이었다(`~/fmdump.json` 등). 프로브는 게임 프로세스 **안에서** 돌고
/// 앱과 CLI는 밖에서 도는데, 셋이 설정 없이 합의할 수 있는 경로가 홈뿐이라 거기서 시작했다.
/// 배포하는 앱이 남의 홈에 파일 넷을 떨어뜨리는 것은 다른 문제라 옮겼다.
///
/// **스냅샷·관심 목록과 같은 폴더 아래 두되 하위 폴더로 가른다.** 이쪽은 전부 다시 만들 수
/// 있는 것이라 백업에서 통째로 빼도 되지만, 사용자 데이터는 빼면 안 된다. 폴더가 갈려 있으면
/// 폴더 하나만 제외하면 되고, 안의 파일이 지워졌다 생겨도 제외가 유지된다 —
/// 파일 단위 제외는 파일이 새로 만들어지는 순간 조용히 풀린다.
public enum ProbeFiles {

    public static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("FMScoutKit/probe", isDirectory: true)
    }

    public static var dump: URL { directory.appendingPathComponent("fmdump.json") }

    /// 옛 자리. **읽을 때만 본다.** 앱을 먼저 갱신하고 프로브를 나중에 갈면 그 사이에
    /// 새 자리에는 아무것도 없는데, 그때 이미 읽어 둔 덤프를 못 읽게 되면 안 된다.
    public static var legacyDump: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("fmdump.json")
    }
}
