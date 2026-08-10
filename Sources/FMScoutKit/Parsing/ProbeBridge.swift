import Foundation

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

    /// player_list 의 RVA. **원래 프로브가 가져야 할 지식**이라 여기 두는 것은 차선이다 —
    /// FM이 패치되면 프로브와 이 상수가 따로 놀게 된다. 지금 이 게임은 더 패치되지 않으므로
    /// 프로브를 고쳐 재시작하는 비용보다 이쪽이 싸다고 보고 감수한다.
    /// 패치가 생기면 프로브에 인자 없는 `dump` 를 넣고 이 상수를 지울 것.
    public static let playerListRVA = "0x5548828"

    public init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        commandURL = home.appendingPathComponent("fmprobe.cmd")
        logURL = home.appendingPathComponent("fmprobe.log")
        dumpURL = home.appendingPathComponent("fmdump.json")
    }

    public enum Failure: Error, CustomStringConvertible {
        case gameNotRunning
        case noResponse(seconds: Int)
        case dumpUnchanged

        public var description: String {
            switch self {
            case .gameNotRunning:
                "FM26이 실행 중이 아닙니다. 게임을 켜고 세이브를 불러온 뒤 다시 시도하세요."
            case .noResponse(let s):
                "FMProbe가 \(s)초 동안 응답하지 않았습니다. 게임이 BepInEx로 실행됐는지 확인하세요."
            case .dumpUnchanged:
                "프로브는 응답했지만 덤프가 갱신되지 않았습니다."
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
        try write("dump \(Self.playerListRVA)\n")

        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(400))
            guard !FileManager.default.fileExists(atPath: commandURL.path) else { continue }
            guard let log = try? String(contentsOf: logURL, encoding: .utf8),
                  log.contains("done. total") else { continue }
            // 덤프 쓰기가 로그 flush보다 늦을 수 있어 한 박자 둔다.
            try? await Task.sleep(for: .milliseconds(600))
            guard modified(dumpURL) != before else { throw Failure.dumpUnchanged }
            return dumpURL
        }
        throw Failure.noResponse(seconds: Int(timeout.components.seconds))
    }

    /// 명령 파일은 **원자적으로** 놓아야 한다. 플러그인이 0.7초마다 읽으므로, 직접 쓰면
    /// 반쯤 쓰인 내용을 집어갈 수 있다. 옆에 쓰고 옮긴다.
    private func write(_ script: String) throws {
        let temp = commandURL.deletingLastPathComponent()
            .appendingPathComponent(".fmprobe.cmd.partial")
        try Data(script.utf8).write(to: temp, options: .atomic)
        _ = try? FileManager.default.replaceItemAt(commandURL, withItemAt: temp)
        if FileManager.default.fileExists(atPath: temp.path) {
            try? FileManager.default.moveItem(at: temp, to: commandURL)
        }
    }

    private func modified(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}
