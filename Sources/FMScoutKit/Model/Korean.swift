import Foundation

public extension String {
    /// 이 낱말 뒤에 붙는 **주격** 조사 — `이` 또는 `가`.
    ///
    /// 문자열을 끼워 넣고 조사를 고정으로 적으면 받침 있는 낱말에서 깨진다.
    /// 「안정형 센터백**가** 보는 속성」, 「골**가** 낮은」이 실제로 그랬다.
    /// 한글 음절은 `(코드 - 0xAC00) % 28`이 0이 아니면 받침이 있다.
    ///
    /// 한글이 아닌 글자로 끝나면 `가`로 둔다 — 라틴 표기의 받침은 소리로 정해지는데
    /// 그 판단은 여기서 할 수 없고, 틀린 조사보다 무난한 조사가 낫다.
    var subjectParticle: String { hasFinalConsonant ? "이" : "가" }

    /// **주제격** 조사 — `은` 또는 `는`.
    var topicParticle: String { hasFinalConsonant ? "은" : "는" }

    /// **목적격** 조사 — `을` 또는 `를`.
    var objectParticle: String { hasFinalConsonant ? "을" : "를" }

    private var hasFinalConsonant: Bool {
        guard let last = unicodeScalars.last,
              (0xAC00...0xD7A3).contains(last.value) else { return false }
        return (last.value - 0xAC00) % 28 != 0
    }
}
