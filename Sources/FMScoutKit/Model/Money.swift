import Foundation

/// Money as the game keeps it, and money as the user reads it.
///
/// Football Manager stores every amount — wages, guide values, budgets — in **pounds**, whatever
/// currency it displays, so amounts from different parts of the save can be compared without
/// converting anything. Only the display converts, and the rate is a database value the user can
/// edit in the pre-game editor, so it belongs in settings rather than in a constant here.
/// Measured against this save: £1 = €1.1567 = about ₩1,900.
public struct Currency: Sendable, Hashable, Codable {
    public let code: String
    public let symbol: String
    /// How many units of this currency one pound buys.
    public let perPound: Double
    /// Whether to group by 만/억/조 rather than thousands and millions.
    public let usesKoreanUnits: Bool

    public init(code: String, symbol: String, perPound: Double, usesKoreanUnits: Bool = false) {
        self.code = code
        self.symbol = symbol
        self.perPound = perPound
        self.usesKoreanUnits = usesKoreanUnits
    }

    /// The game's own unit. Nothing is converted, so nothing can be wrong.
    public static let pound = Currency(code: "GBP", symbol: "£", perPound: 1)
    /// 원화 환산율. **게임 화면과 맞춰 잰 값이다.**
    ///
    /// 뉴캐슬 2027 세이브에서 우리가 읽은 이적 예산 £21,822,771 을 게임은 **409.37억원**
    /// 으로 보여 준다 → 40,937,000,000 ÷ 21,822,771 = **1875.88**.
    ///
    /// 전에는 1900 이었고 근거로 "유벤투스 이적 예산 £23,333,582 가 화면에서 440억대"라는
    /// 주석이 붙어 있었는데 **순환 논거였다** — 그 금액은 다른 세이브의 값이라 지금 화면에서
    /// 확인할 수 없고, 443억이라는 수 자체가 1900 을 곱해 나온 것이다.
    ///
    /// 환율은 게임 DB 값이라 **fmf 로 고치지 않는 한 세이브가 달라도 같다.**
    /// 다시 재야 할 때는 나눗셈 한 번이다 —
    /// **게임 화면의 원화 금액 ÷ 같은 시점에 우리가 읽은 파운드 금액.**
    public static let won = Currency(code: "KRW", symbol: "₩", perPound: 1875.88, usesKoreanUnits: true)
    public static let euro = Currency(code: "EUR", symbol: "€", perPound: 1.1567)

    public static let all: [Currency] = [.won, .euro, .pound]
}

public enum Money {

    /// A short, readable amount — the form used in tables and on cards.
    ///
    /// Korean grouping is by 만 and 억 because that is how the game writes it in Korean, and a
    /// figure like `443억` is what the user is looking at while they read this.
    public static func short(_ pounds: Int, in currency: Currency = .won) -> String {
        let v = Double(pounds) * currency.perPound
        let sign = v < 0 ? "-" : ""
        let a = abs(v)
        let s = currency.symbol

        if currency.usesKoreanUnits {
            switch a {
            case 1e12...:  return "\(sign)\(s)\(trim(a / 1e12))조"
            case 1e8...:   return "\(sign)\(s)\(trim(a / 1e8))억"
            case 1e4...:   return "\(sign)\(s)\(Int((a / 1e4).rounded()).formatted())만"
            default:       return "\(sign)\(s)\(Int(a.rounded()).formatted())"
            }
        }
        switch a {
        case 1e9...:  return "\(sign)\(s)\(trim(a / 1e9))B"
        case 1e6...:  return "\(sign)\(s)\(trim(a / 1e6))M"
        case 1e3...:  return "\(sign)\(s)\(trim(a / 1e3))k"
        default:      return "\(sign)\(s)\(Int(a.rounded()).formatted())"
        }
    }

    /// A wage, which is always weekly in this game.
    public static func weekly(_ pounds: Int, in currency: Currency = .won) -> String {
        short(pounds, in: currency) + "/주"
    }

    /// One decimal below ten, none above — enough to tell 7.4억 from 7.9억 without writing
    /// 443.2억, where the tenth is far below what the game itself is showing.
    private static func trim(_ x: Double) -> String {
        x < 10 ? String(format: "%.1f", x) : String(Int(x.rounded()))
    }
}
