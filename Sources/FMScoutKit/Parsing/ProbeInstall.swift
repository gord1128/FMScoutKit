import Foundation
import OSLog

/// 게임 폴더를 설치 전으로 되돌리기 위해 필요한 것.
///
/// **앱이 아니라 여기 있는 이유**: 이 일은 남의 게임 설치를 지우고 옮기는 일이라 조용히
/// 틀리면 되돌릴 수 없다. 화면 코드 안에 두면 시험할 방법이 없고, 실제로 그래서 예전
/// 설치기는 **밀어낸 것을 그냥 지웠다** — 이미 BepInEx 를 쓰던 사람의 `core`·`unity-libs`·
/// `dotnet_arm64` 가 그대로 사라졌고 게임을 다시 받는 것 말고는 답이 없었다.
///
/// 짐을 게임 폴더에 **넣는** 일은 여전히 앱이 한다(진행 표시와 격리 딱지 정리가 얽혀 있다).
/// 여기 있는 것은 **밀어내기 전에 옮겨 두고, 나중에 도로 놓는** 부분이다.
public struct ProbeInstall: Sendable {

    /// 우리가 밀어낸 것을 옮겨 두는 곳.
    ///
    /// **게임 폴더가 아니라 앱 자리에 둔다.** 게임 폴더는 Steam 이 검증하고 지운다.
    /// 그리고 우리가 남긴 것이 거기 쌓이면 그것도 남의 것을 건드리는 일이다.
    public let backupRoot: URL

    /// 자리를 인자로 받는 것은 시험 때문이다. 기본값을 그대로 쓰면 시험이 **보스의 실제
    /// 백업을 밟는다** — `GeminiKey` 가 키 파일에서 같은 이유로 같은 모양을 한다.
    public init(backupRoot: URL = ProbeInstall.defaultBackupRoot) {
        self.backupRoot = backupRoot
    }

    public static var defaultBackupRoot: URL {
        ProbeFiles.directory.deletingLastPathComponent()
            .appendingPathComponent("game-backup", isDirectory: true)
    }

    // ── 짐 목록 ─────────────────────────────────────────────────────────────
    // 설치와 제거가 **같은 목록**을 봐야 한다. 갈라 두면 한쪽만 늘었을 때 제거가 남긴다.

    /// 통째로 갈아 끼우는 폴더들. `BepInEx/plugins/` 전체가 아니라 **우리 폴더만** 건드린다 —
    /// 남의 플러그인이 거기 있다(설치 확인 시점에 `FM26PlayerExport`·`FM26DisplayFix` 가 있었다).
    public static let replacedFolders = ["BepInEx/core", "BepInEx/plugins/FMProbe",
                                         "dotnet_arm64"]
    /// 게임 폴더 바닥에 놓는 파일들.
    public static let placedFiles = ["libdoorstop.dylib", "run_bepinex_arm64.sh",
                                     "steam_appid.txt"]
    /// 있으면 두는 것. 사용자가 고쳤을 수 있다.
    public static let keptIfPresent = ["BepInEx/config"]

    /// 설치가 건드리는 것 전부.
    public static var touched: [String] { replacedFolders + placedFiles }

    /// 우리가 넣은 것이 아니라 **우리 때문에 생긴** 것들. 백업에 없고, 통째로 걷어낼 때만 지운다.
    ///
    /// - `interop` 은 첫 실행 때 Cpp2IL 이 만든다(79MB).
    /// - `unity-libs` 는 BepInEx 가 스스로 내려받는다(9MB). **우리는 담지 않는다** —
    ///   Unity 의 어셈블리라 재배포 조건이 따로 있고, 게임의 Unity 판본이 바뀌면 어차피
    ///   그 판본 것을 다시 받는다. 담아 두면 낡은 것을 들고 다니면서 위험만 진다.
    public static let generated = ["BepInEx/interop", "BepInEx/unity-libs"]

    // ── 백업 ────────────────────────────────────────────────────────────────

    /// 처음 설치할 때의 게임 폴더 상태.
    public struct Backup: Codable, Sendable, Equatable {
        /// 어느 게임 폴더에서 떠 왔나. 다르면 이 백업은 쓸 수 없다.
        public let game: String
        public let at: String
        /// 실제로 옮겨 둔 것들. **비어 있을 수 있다** — 그건 우리가 처음부터 다 넣었다는
        /// 뜻이고, 되돌리기는 「전부 걷어내기」가 된다.
        public let entries: [String]
    }

    private var manifest: URL { backupRoot.appendingPathComponent("backup.json") }

    public func readBackup() -> Backup? {
        guard let d = try? Data(contentsOf: manifest),
              let b = try? JSONDecoder().decode(Backup.self, from: d) else { return nil }
        return b
    }

    /// 게임 폴더에 지금 있는 것을 백업 자리로 **옮긴다**(복사가 아니다).
    ///
    /// 옮기는 이유 셋: 빠르고, 90MB 를 두 벌 쓰지 않고, 옮기고 나면 그 자리가 비어 있어
    /// 뒤이은 복사가 깨끗하다.
    ///
    /// **이미 백업이 있으면 아무 일도 하지 않는다.** 그것이 진짜 원본이다. 두 번째 설치에서
    /// 다시 뜨면 그때 밀려나는 것은 우리가 지난번에 넣은 것이라, 덮어쓰면 원본을 잃는다.
    /// 단 그 백업이 **다른 게임 폴더** 것이면(게임을 다시 깔았거나 폴더를 옮겼다) 쓸 수
    /// 없으므로 버리고 새로 뜬다.
    public func makeBackupIfNeeded(game: URL, paths: [String] = ProbeInstall.touched) throws {
        let fm = FileManager.default
        if let held = readBackup(), held.game == game.path { return }
        try? fm.removeItem(at: backupRoot)
        try fm.createDirectory(at: backupRoot, withIntermediateDirectories: true)

        var moved: [String] = []
        for path in paths {
            let from = game.appendingPathComponent(path)
            guard fm.fileExists(atPath: from.path) else { continue }
            let to = backupRoot.appendingPathComponent(path)
            try fm.createDirectory(at: to.deletingLastPathComponent(),
                                   withIntermediateDirectories: true)
            try fm.moveItem(at: from, to: to)
            moved.append(path)
        }
        // 하나도 못 옮겼어도 적어 둔다. **「옮길 것이 없었다」도 답이다** —
        // 되돌릴 때 「전부 걷어내면 된다」는 뜻이 된다.
        let mark = Backup(game: game.path,
                          at: ISO8601DateFormatter().string(from: Date()),
                          entries: moved)
        try JSONEncoder().encode(mark).write(to: manifest, options: .atomic)
        Log.install.info("백업 뜸 — 옮긴 것 \(moved.count, privacy: .public)개")
    }

    /// 백업을 게임 폴더로 도로 옮긴다. 그 전에 우리가 놓은 것을 걷어낸다.
    ///
    /// **최선을 다하고 던지지 않는다.** 이 함수가 불리는 자리는 이미 무언가 실패한 뒤이고,
    /// 여기서 또 던지면 원래 원인이 가려진다.
    public func restoreBackup(game: URL, removing paths: [String] = ProbeInstall.touched) {
        let fm = FileManager.default
        guard let held = readBackup(), held.game == game.path else { return }
        for path in paths { try? fm.removeItem(at: game.appendingPathComponent(path)) }
        for path in held.entries {
            let from = backupRoot.appendingPathComponent(path)
            guard fm.fileExists(atPath: from.path) else { continue }
            let to = game.appendingPathComponent(path)
            try? fm.createDirectory(at: to.deletingLastPathComponent(),
                                    withIntermediateDirectories: true)
            try? fm.moveItem(at: from, to: to)
        }
    }

    // ── 되돌리기 ────────────────────────────────────────────────────────────

    /// 게임 폴더를 설치 전으로 돌린다.
    ///
    /// 두 갈래다. **백업에 든 것이 있으면** 우리 것을 걷어내고 그것을 도로 놓는다.
    /// **백업이 비어 있으면** BepInEx 자체가 우리 때문에 생긴 것이므로 통째로 걷어낸다 —
    /// 첫 실행 때 Cpp2IL 이 만든 `interop`(79MB)까지. 그것은 우리가 넣은 것이 아니라
    /// 우리 때문에 생긴 것이라 백업에 없다.
    ///
    /// **남의 플러그인이 있으면 폴더를 남긴다.** 우리 것만 지우는 규칙이 여기서도 같다.
    ///
    /// `BepInEx/config` 는 어느 갈래에서도 지우지 않는다. 우리가 놓았더라도 사용자가
    /// 고쳤을 수 있고, 남는 것이 지워지는 것보다 낫다.
    public func uninstall(game: URL) throws {
        let fm = FileManager.default
        let held = readBackup()
        let restoring = held?.game == game.path && !(held?.entries.isEmpty ?? true)

        if restoring {
            restoreBackup(game: game)
        } else {
            for path in ProbeInstall.touched + ProbeInstall.generated {
                try? fm.removeItem(at: game.appendingPathComponent(path))
            }
            let bep = game.appendingPathComponent("BepInEx")
            let plugins = bep.appendingPathComponent("plugins")
            let others = entries(of: plugins)
            if others.isEmpty { try? fm.removeItem(at: plugins) }
            if others.isEmpty, entries(of: bep, ignoring: ["config"]).isEmpty {
                try? fm.removeItem(at: bep)
            }
        }
        try? fm.removeItem(at: backupRoot)
        Log.install.info("""
            걷어냄 — \(restoring ? "있던 것 복원" : "통째로 제거", privacy: .public)
            """)
    }

    /// 폴더 안에 **셀 만한 것**이 있는가. `.DS_Store` 는 있으나 마나다 —
    /// 그것 하나 때문에 빈 폴더를 남기면 지워지지 않는 껍데기가 된다.
    private func entries(of url: URL, ignoring extra: [String] = []) -> [String] {
        let skip = [".DS_Store"] + extra
        return ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
            .filter { !skip.contains($0) }
    }
}
