import Foundation

/// FM을 **플러그인이 올라간 채로** 띄운다.
///
/// 그냥 게임을 실행하면 안 된다. BepInEx는 `DYLD_INSERT_LIBRARIES` 로 doorstop을 밀어 넣어야
/// 올라가는데 그 환경변수는 **실행 시점에** 있어야 하므로, 이미 뜬 게임에 나중에 붙일 수 없다.
/// 그래서 게임 폴더의 `run_bepinex_arm64.sh` 를 통해 띄운다 — 그 스크립트가 doorstop 경로와
/// arm64 강제, `steam_appid.txt` 기반 SteamAppId 설정까지 해 준다.
///
/// 이걸 앱이 하는 이유는 하나다. 이 조건을 사용자가 기억하고 있어야 한다면 언젠가 잊고,
/// 그날 앱은 "게임이 안 켜져 있다"는 말만 반복하게 된다.
public struct GameLauncher: Sendable {

    public let script: URL

    public init(gameDirectory: URL? = nil) {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let dir = gameDirectory ?? home
            .appendingPathComponent("Library/Application Support/Steam/steamapps/common/Football Manager 26")
        script = dir.appendingPathComponent("run_bepinex_arm64.sh")
    }

    public var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: script.path)
    }

    public enum Failure: Error, CustomStringConvertible {
        case notInstalled(URL)
        case launchFailed(String)

        public var description: String {
            switch self {
            case .notInstalled(let u):
                "BepInEx 실행 스크립트를 찾지 못했습니다: \(u.path)"
            case .launchFailed(let m):
                "게임을 실행하지 못했습니다: \(m)"
            }
        }
    }

    /// 게임을 띄우고 곧장 돌아온다. 로딩과 세이브 불러오기는 사용자가 한다 —
    /// 그 다음에 앱이 읽으면 된다.
    public func launch() throws {
        guard isInstalled else { throw Failure.notInstalled(script) }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = [script.path]
        task.currentDirectoryURL = script.deletingLastPathComponent()
        // 게임 출력은 스크립트가 자기 로그로 보낸다. 여기서 파이프를 잡으면 버퍼가 차서
        // 게임이 멈출 수 있으므로 잡지 않는다.
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            throw Failure.launchFailed(error.localizedDescription)
        }
    }
}
