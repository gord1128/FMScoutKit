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
    /// The rate the game shows this save. It rounds its own figures to about four digits, so a
    /// rate good to half a percent already reproduces every number on screen.
    public static let won = Currency(code: "KRW", symbol: "₩", perPound: 1900, usesKoreanUnits: true)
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
