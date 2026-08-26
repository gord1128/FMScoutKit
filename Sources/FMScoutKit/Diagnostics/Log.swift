import Foundation
import OSLog

/// 무엇이 잘못됐는지 나중에 알아낼 수 있게 남기는 자리.
///
/// **없어서 곤란한 쪽은 우리가 아니라 모르는 사용자다.** 이 앱에는 `print` 도
/// `os.Logger` 도 하나 없었다. 혼자 쓸 때는 Xcode 를 붙이면 그만이지만, 내려받아 쓰는
/// 사람이 「안 돼요」라고 할 때 **첨부할 것이 아무것도 없다.**
///
/// ## 무엇을 남기지 않는가
///
/// `os.Logger` 는 문자열 보간을 **기본으로 가린다**(`<private>`). 그 기본을 그대로 쓰고,
/// `privacy: .public` 은 **가려도 아무 뜻이 없는 것**에만 붙인다 — 개수, 갈래 이름,
/// 버전, 걸린 시간, HTTP 상태 코드.
///
/// 절대 남기지 않는 것: **API 키**, **모델에게 보낸 프롬프트와 스쿼드 내용**,
/// 선수·구단 이름. 앞의 둘은 남기면 로그를 첨부하는 순간 함께 나간다.
public enum Log {
    public static let subsystem = "com.hyeonm9.FMScout"

    /// 게임에서 읽어 오는 길 — 명령 배치, 완료 판정, 실패 이유.
    public static let probe = Logger(subsystem: subsystem, category: "probe")
    /// 덤프 해석과 스냅샷 보관.
    public static let snapshot = Logger(subsystem: subsystem, category: "snapshot")
    /// AI 요청. **본문은 남기지 않는다.**
    public static let advisor = Logger(subsystem: subsystem, category: "advisor")
    /// 게임 폴더에 넣고 빼는 일.
    public static let install = Logger(subsystem: subsystem, category: "install")
    /// 앱 자체 — 켜짐, 버전.
    public static let app = Logger(subsystem: subsystem, category: "app")

    /// 이 실행에서 남긴 로그를 사람이 붙여넣을 수 있는 글로 뽑는다.
    ///
    /// **이 프로세스 것만 본다.** 시스템 전체를 읽으려면 별도 권한이 필요하고, 우리가
    /// 알고 싶은 것은 우리 앱이 한 일뿐이다.
    ///
    /// 못 읽으면 `nil` — 로그가 없어서 신고를 못 하는 것보다, 로그 없이라도 신고가
    /// 나가는 편이 낫다. 부르는 쪽이 버전만이라도 싣게 한다.
    public static func recent(minutes: Int = 30, limit: Int = 400) -> String? {
        guard let store = try? OSLogStore(scope: .currentProcessIdentifier) else { return nil }
        let since = store.position(date: Date().addingTimeInterval(-Double(minutes) * 60))
        guard let entries = try? store.getEntries(
            at: since,
            matching: NSPredicate(format: "subsystem == %@", subsystem)) else { return nil }

        let stamp = DateFormatter()
        stamp.dateFormat = "HH:mm:ss"
        var lines: [String] = []
        for case let e as OSLogEntryLog in entries {
            lines.append("\(stamp.string(from: e.date))  \(e.category)  \(e.composedMessage)")
            if lines.count > limit { lines.removeFirst() }
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
