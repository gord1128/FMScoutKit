import Testing
import Foundation
@testable import FMScoutKit

/// 키 파일은 비밀이고, 시험은 비밀을 밟으면 안 된다.
///
/// **모든 시험이 임시 폴더를 명시적으로 넘긴다.** 기본값을 그대로 쓰면 시험을 한 번 돌릴
/// 때마다 보스가 실제로 쓰는 `~/.config/fmscout/gemini.key`가 지워진다.
@Suite("Gemini 키 보관")
struct GeminiKeyTests {

    /// 시험마다 새 폴더. `save`가 폴더를 직접 만들어야 하는지도 함께 본다.
    private func scratch() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("fmscout-key-\(UUID().uuidString)")
            .appendingPathComponent("gemini.key")
    }

    @Test("넣은 키가 그대로 나온다")
    func roundTrip() throws {
        let url = scratch()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try GeminiKey.save("AIzaSyTESTKEY0123456789", to: url)
        #expect(GeminiKey.stored(at: url) == "AIzaSyTESTKEY0123456789")
    }

    @Test("붙여넣다 딸려온 공백과 줄바꿈은 떼고 저장한다")
    func trimsWhitespace() throws {
        let url = scratch()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try GeminiKey.save("  AIzaSyTESTKEY0123456789\n", to: url)
        #expect(GeminiKey.stored(at: url) == "AIzaSyTESTKEY0123456789")
    }

    /// 홈 아래 새 폴더는 기본이 0755다. 그대로 두면 같은 기계의 다른 계정이 키를 읽는다.
    @Test("파일도 폴더도 본인만 읽는다")
    func locksPermissions() throws {
        let url = scratch()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try GeminiKey.save("AIzaSyTESTKEY0123456789", to: url)

        let fm = FileManager.default
        let file = try #require(
            try fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)
        let folder = try #require(
            try fm.attributesOfItem(
                atPath: url.deletingLastPathComponent().path)[.posixPermissions] as? NSNumber)

        #expect(file.int16Value & 0o777 == 0o600)
        #expect(folder.int16Value & 0o777 == 0o700)
    }

    /// 원자적 쓰기는 임시 파일을 옮겨 놓는 것이라, 덮어쓰면서 권한이 풀릴 수 있다.
    @Test("덮어써도 권한이 풀리지 않는다")
    func keepsPermissionsOnOverwrite() throws {
        let url = scratch()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try GeminiKey.save("AIzaSyFIRST0123456789", to: url)
        try GeminiKey.save("AIzaSySECOND0123456789", to: url)

        let bits = try #require(
            try FileManager.default
                .attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)
        #expect(GeminiKey.stored(at: url) == "AIzaSySECOND0123456789")
        #expect(bits.int16Value & 0o777 == 0o600)
    }

    @Test("빈 값을 저장하면 지운다 — 빈 파일을 남기지 않는다")
    func savingBlankRemoves() throws {
        let url = scratch()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try GeminiKey.save("AIzaSyTESTKEY0123456789", to: url)
        try GeminiKey.save("   \n ", to: url)

        #expect(GeminiKey.stored(at: url) == nil)
        #expect(FileManager.default.fileExists(atPath: url.path) == false)
    }

    @Test("지운 뒤에는 없다")
    func removes() throws {
        let url = scratch()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try GeminiKey.save("AIzaSyTESTKEY0123456789", to: url)
        try GeminiKey.remove(at: url)
        #expect(GeminiKey.stored(at: url) == nil)
    }

    /// 설정에서 이미 없는 키에 '지우기'를 눌러도 오류창이 뜨면 안 된다.
    @Test("없는 것을 지워도 던지지 않는다")
    func removingNothingIsFine() throws {
        try GeminiKey.remove(at: scratch())
    }

    @Test("가린 키는 앞뒤 네 자만 남는다")
    func redactsMiddle() {
        let masked = GeminiKey.redacted("AIzaSyTESTKEY0123456789")
        #expect(masked.hasPrefix("AIza"))
        #expect(masked.hasSuffix("6789"))
        #expect(masked.contains("TESTKEY") == false)
    }

    /// 짧은 값은 앞뒤 네 자만 남겨도 거의 다 남는다. 그런 것은 통째로 가린다.
    @Test("짧은 값은 통째로 가린다")
    func redactsShortValuesWhole() {
        let masked = GeminiKey.redacted("AIzaSy1234")
        #expect(masked.allSatisfy { $0 == "•" })
    }

    @Test("찾는 자리는 환경변수가 먼저다")
    func environmentComesFirst() {
        #expect(GeminiKey.locations.first?.contains(GeminiKey.environmentVariable) == true)
        #expect(GeminiKey.locations.count == 2)
    }
}
