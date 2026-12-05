import Foundation

/// API 키가 사는 곳. 제공자마다 하나씩 있다 — ``gemini``, ``xai``.
///
/// **키는 코드 안에 없다.** 두 자리를 순서대로 본다: 환경변수가 먼저고, 없으면 파일이다.
/// 환경변수를 앞에 둔 이유는 터미널 때문이다 — CLI에서 다른 키로 한 번 돌려 보는 일이
/// 파일을 고치는 일보다 잦은데, 그때 파일을 건드리면 앱 설정까지 함께 바뀐다.
///
/// **저장은 파일에만 한다.** 앱이 자기 환경변수를 고칠 수는 없다. 그래서 환경변수가
/// 잡혀 있으면 설정 화면은 저장을 받되 "지금 쓰이는 것은 이쪽이 아니다"라고 말해야 한다.
///
/// 제공자마다 **파일을 따로 둔다.** 한 파일을 같이 쓰면 제공자를 바꿀 때마다 키를 다시
/// 붙여넣어야 하고, 되돌릴 때 먼저 쓰던 키는 이미 지워져 있다.
///
/// 키체인이 아니라 파일인 것은 CLI(`fmscout`)와 앱이 **같은 키를 봐야 하기 때문이다.**
/// 대신 파일과 그 폴더를 본인만 읽게 잠근다.
///
/// **암호화하지 않는다. 2026-08-14에 다시 검토하고 그대로 두기로 했다.**
///
/// 앱이 묻지 않고 스스로 풀어야 하므로 복호화에 필요한 것이 같은 기계에 있어야 하고,
/// 그러면 같은 계정으로 도는 프로세스가 앱과 똑같이 읽는다 — macOS는 같은 uid의
/// 프로세스를 구별하지 못한다. 실제로 가르는 방법은 코드 서명에 묶인 키체인 ACL 하나뿐인데,
/// 배포본이 ad-hoc이라 빌드마다 cdhash가 바뀌어 승인 창이 매번 뜬다. 안정적인 자기 서명
/// 인증서로 풀 수 있지만 이 앱은 TCC 권한을 하나도 쓰지 않아 그걸로 얻는 것이 없다.
///
/// 지킬 값어치도 낮다. AI Studio가 지금 내는 키는 `AQ` 로 시작하는 auth key라 Gemini API에만
/// 묶여 있고 유출이 감지되면 Google이 차단한다. 새면 무료 한도만 날아가고 콘솔에서 지우면 끝이다.
/// xAI 키는 **선불 크레딧을 쓰는 키라 값어치가 더 높다.** 그래도 같은 결론이다 — 위의 이유는
/// 키의 값과 무관하고, 콘솔에서 지우면 끝나는 것도 같다. 대신 xAI 콘솔에서 지출 한도를 걸어 둘 것.
///
/// 백엔드로 옮기는 것은 문제를 옮길 뿐이다 — 서버를 부를 자격증명이 같은 자리에 남는다.
/// 사용자가 여럿이 되면 그때 다시 볼 것.
public struct APIKey: Sendable, Equatable {

    public static let gemini = APIKey(environmentVariable: "GEMINI_API_KEY", fileName: "gemini.key")
    public static let xai = APIKey(environmentVariable: "XAI_API_KEY", fileName: "xai.key")

    public let environmentVariable: String
    /// `~/.config/fmscout/` 안의 파일 이름.
    public let fileName: String

    /// `~/.config/fmscout/<fileName>`
    public var fileURL: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".config/fmscout/\(fileName)")
    }

    /// 키를 찾는 자리, 보는 순서대로.
    public var locations: [String] {
        ["환경변수 \(environmentVariable)", "~/.config/fmscout/\(fileName)"]
    }

    public enum Source: Sendable, Equatable {
        case environment
        case file
    }

    /// 지금 실제로 쓰이는 키와 그 출처. 없으면 `nil`.
    public func current() -> (key: String, source: Source)? {
        if let env = APIKey.clean(ProcessInfo.processInfo.environment[environmentVariable]) {
            return (env, .environment)
        }
        if let stored = stored() { return (stored, .file) }
        return nil
    }

    public func find() -> String? { current()?.key }

    /// 파일에 들어 있는 키. 환경변수가 이걸 가리고 있어도 이건 파일 것이다.
    ///
    /// 자리를 인자로 받는 것은 시험 때문이다. 기본값을 그대로 쓰면 시험이 **보스의 진짜
    /// 키를 덮어쓴다** — 지워 놓고 나중에 앱에서야 알아채는 일은 없어야 한다.
    public func stored(at url: URL? = nil) -> String? {
        APIKey.clean(try? String(contentsOf: url ?? fileURL, encoding: .utf8))
    }

    /// 파일에 쓴다. 빈 문자열을 주면 지우는 것으로 본다.
    public func save(_ key: String, to url: URL? = nil) throws {
        try APIKey.write(key, to: url ?? fileURL)
    }

    public func remove(at url: URL? = nil) throws {
        try APIKey.delete(url ?? fileURL)
    }

    /// 화면에 적어도 되는 모양. 앞뒤 네 자만 남긴다.
    ///
    /// 통째로 보여 주면 화면을 찍어 올릴 때 같이 나간다. 그렇다고 전부 가리면 지금 들어
    /// 있는 것이 어제 넣은 그 키인지 알 길이 없어서, 알아볼 만큼만 남긴다.
    public static func redacted(_ key: String) -> String {
        guard key.count > 12 else { return String(repeating: "•", count: max(key.count, 8)) }
        return "\(key.prefix(4))••••••••\(key.suffix(4))"
    }

    // ── 파일 ────────────────────────────────────────────────────────────────

    /// **폴더부터 잠근다.** 홈 아래 새 폴더는 기본이 0755라 그대로 두면 같은 기계의 다른
    /// 계정이 들어와 읽는다. 폴더가 0700이면 원자적 쓰기가 잠깐 만드는 임시 파일도
    /// 그 안에서 보호된다. 제공자 선택(``AIProvider``)도 같은 폴더에 같은 방식으로 쓴다.
    static func write(_ text: String, to url: URL) throws {
        guard let text = clean(text) else { return try delete(url) }
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(),
                               withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try Data(text.utf8).write(to: url, options: .atomic)
        // 원자적 쓰기는 임시 파일을 옮겨 놓는 것이라 권한이 따라오지 않을 수 있다.
        // 쓴 뒤에 한 번 더 잠근다.
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func delete(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    static func clean(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
