import Testing
import Foundation
@testable import FMScoutKit

/// 게임 폴더를 설치 전으로 되돌리는 일.
///
/// **남의 게임 설치를 지우고 옮기는 일이라 조용히 틀리면 되돌릴 수 없다.** 예전 설치기는
/// 밀어낸 것을 그냥 지웠고, 이미 BepInEx 를 쓰던 사람의 `core`·`unity-libs`·`dotnet_arm64`
/// 가 그대로 사라졌다 — 게임을 다시 받는 것 말고는 답이 없었다.
@Suite("프로브 설치 되돌리기")
struct ProbeInstallTests {

    /// 시험마다 새 폴더. **기본 자리를 그대로 쓰면 시험이 보스의 실제 백업을 밟는다.**
    private struct Bench {
        let root: URL
        let game: URL
        let install: ProbeInstall
        init() {
            root = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("probeinstall-\(UUID().uuidString)")
            game = root.appendingPathComponent("game")
            install = ProbeInstall(backupRoot: root.appendingPathComponent("backup"))
        }
        func put(_ path: String, _ body: String) {
            let u = game.appendingPathComponent(path)
            try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? Data(body.utf8).write(to: u)
        }
        func read(_ path: String) -> String? {
            try? String(contentsOf: game.appendingPathComponent(path), encoding: .utf8)
        }
        func has(_ path: String) -> Bool {
            FileManager.default.fileExists(atPath: game.appendingPathComponent(path).path)
        }
        /// 설치를 흉내 낸다 — 백업을 뜨고, 우리 것을 놓는다.
        func install(_ body: String = "OURS") throws {
            try install.makeBackupIfNeeded(game: game)
            for p in ProbeInstall.replacedFolders { put("\(p)/ours.dll", body) }
            for f in ProbeInstall.placedFiles { put(f, body) }
        }
        func clean() { try? FileManager.default.removeItem(at: root) }
    }

    /// 가장 위험한 갈래. 남의 것을 밀어냈으면 **도로 놓을 수 있어야** 한다.
    @Test("이미 BepInEx 를 쓰던 게임은 원래대로 돌아온다")
    func restoresAnExistingBepInEx() throws {
        let b = Bench(); defer { b.clean() }
        b.put("BepInEx/core/THEIRS.dll", "THEIRS")
        b.put("BepInEx/unity-libs/THEIRS.dll", "THEIRS")   // 우리가 담지 않는 것
        b.put("BepInEx/plugins/FM26DisplayFix/x.dll", "OTHER")
        b.put("BepInEx/config/BepInEx.cfg", "USERCFG")
        b.put("dotnet_arm64/THEIRS.dylib", "THEIRS")

        try b.install()
        #expect(b.read("BepInEx/core/ours.dll") == "OURS")
        // 남의 플러그인은 설치 중에도 건드리지 않는다.
        #expect(b.has("BepInEx/plugins/FM26DisplayFix/x.dll"))
        #expect(b.install.readBackup()?.entries.contains("BepInEx/core") == true)
        // `unity-libs` 는 BepInEx 가 스스로 내려받는 것이라 우리는 담지도 밀어내지도 않는다.
        // 백업에 안 들어가야 하고, 자리에 그대로 있어야 한다.
        #expect(b.install.readBackup()?.entries.contains("BepInEx/unity-libs") == false)
        #expect(b.read("BepInEx/unity-libs/THEIRS.dll") == "THEIRS")

        try b.install.uninstall(game: b.game)
        #expect(b.read("BepInEx/core/THEIRS.dll") == "THEIRS")
        #expect(b.read("BepInEx/unity-libs/THEIRS.dll") == "THEIRS")
        #expect(b.read("dotnet_arm64/THEIRS.dylib") == "THEIRS")
        #expect(!b.has("BepInEx/core/ours.dll"))
        #expect(b.has("BepInEx/plugins/FM26DisplayFix/x.dll"))
        // 사용자가 고쳤을 수 있는 것은 어느 갈래에서도 안 지운다.
        #expect(b.read("BepInEx/config/BepInEx.cfg") == "USERCFG")
        #expect(b.install.readBackup() == nil)
    }

    /// BepInEx 자체가 우리 때문에 생겼으면 통째로 걷어낸다 — 흔적을 남기지 않는다.
    @Test("우리가 처음 넣었으면 전부 걷어낸다")
    func removesEverythingWeIntroduced() throws {
        let b = Bench(); defer { b.clean() }
        try b.install()
        #expect(b.install.readBackup()?.entries.isEmpty == true)
        // 첫 실행 때 Cpp2IL 이 만드는 것. 우리가 넣은 것이 아니라 우리 때문에 생긴 것이라
        // 백업에 없다. 그래도 걷어내야 흔적이 안 남는다.
        b.put("BepInEx/interop/big.dll", "GENERATED")
        // BepInEx 가 스스로 내려받은 것. 우리가 넣지는 않았지만 **우리 때문에 생겼다.**
        b.put("BepInEx/unity-libs/6000.0.52.zip", "DOWNLOADED")

        try b.install.uninstall(game: b.game)
        #expect(!b.has("BepInEx"))
        #expect(!b.has("dotnet_arm64"))
        #expect(!b.has("libdoorstop.dylib"))
        #expect(!b.has("run_bepinex_arm64.sh"))
    }

    /// 우리가 처음 넣었더라도 **남의 플러그인이 들어와 있으면** 폴더를 남긴다.
    @Test("남의 플러그인이 있으면 BepInEx 폴더를 남긴다")
    func keepsBepInExWhenSomeoneElseLivesThere() throws {
        let b = Bench(); defer { b.clean() }
        try b.install()
        b.put("BepInEx/plugins/FM26PlayerExport/x.dll", "OTHER")

        try b.install.uninstall(game: b.game)
        #expect(b.has("BepInEx/plugins/FM26PlayerExport/x.dll"))
        #expect(!b.has("BepInEx/plugins/FMProbe"))
        #expect(!b.has("BepInEx/core"))
    }

    /// **두 번째 설치가 원본을 덮으면 안 된다.** 그때 밀려나는 것은 우리가 지난번에
    /// 넣은 것이라, 백업을 다시 뜨면 진짜 원본을 잃는다.
    @Test("설치를 두 번 해도 첫 백업을 지킨다")
    func aSecondInstallKeepsTheFirstBackup() throws {
        let b = Bench(); defer { b.clean() }
        b.put("BepInEx/core/THEIRS.dll", "THEIRS")

        try b.install("v1")
        try b.install("v2")           // 갱신
        #expect(b.read("BepInEx/core/ours.dll") == "v2")

        try b.install.uninstall(game: b.game)
        #expect(b.read("BepInEx/core/THEIRS.dll") == "THEIRS")
    }

    /// 게임을 다시 깔았거나 폴더를 옮겼으면 옛 백업은 쓸 수 없다.
    @Test("게임 폴더가 바뀌면 백업을 다시 뜬다")
    func aDifferentGameFolderInvalidatesTheBackup() throws {
        let b = Bench(); defer { b.clean() }
        b.put("BepInEx/core/OLD.dll", "OLD")
        try b.install()
        #expect(b.install.readBackup()?.game == b.game.path)

        let other = b.root.appendingPathComponent("game2")
        let u = other.appendingPathComponent("BepInEx/core/NEW.dll")
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data("NEW".utf8).write(to: u)

        try b.install.makeBackupIfNeeded(game: other)
        #expect(b.install.readBackup()?.game == other.path)
        #expect(b.install.readBackup()?.entries == ["BepInEx/core"])
    }

    /// 백업이 없거나 남의 게임 폴더 것이면 **되돌리기가 아무 일도 하지 않아야** 한다 —
    /// 엉뚱한 폴더에 남의 파일을 쏟아 놓으면 안 된다.
    @Test("맞지 않는 백업으로는 되돌리지 않는다")
    func aMismatchedBackupDoesNothing() throws {
        let b = Bench(); defer { b.clean() }
        b.put("BepInEx/core/THEIRS.dll", "THEIRS")
        try b.install()

        let elsewhere = b.root.appendingPathComponent("somewhere-else")
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        b.install.restoreBackup(game: elsewhere)
        #expect(!FileManager.default.fileExists(
            atPath: elsewhere.appendingPathComponent("BepInEx/core").path))
        // 원래 백업은 그대로 남아 있어야 한다.
        #expect(b.install.readBackup()?.entries == ["BepInEx/core"])
    }
}
