import Foundation
import NamiAnnotateCore
import NamiConvertCore

/// The texts of the window, from Tools/strings.json.
enum T {
    static let bundle = Bundle.module
    static func t(_ key: String) -> String { NSLocalizedString(key, bundle: bundle, comment: "") }
    static func f(_ key: String, _ args: CVarArg...) -> String { String(format: t(key), locale: .current, arguments: args) }

    static func tool(_ tool: Tool) -> String { t("tool.\(tool.rawValue)") }
    static func kind(_ kind: Mark.Kind) -> String { t("kind.\(kind.rawValue)") }
    static func module(_ kind: ActionKind) -> String { t("module.\(kind.rawValue)") }

    private static let decimal: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 1
        return f
    }()

    static func number(_ v: Double, digits: Int = 1) -> String {
        decimal.maximumFractionDigits = digits
        return decimal.string(from: NSNumber(value: v)) ?? "\(v)"
    }
    /// A share as a percentage, with a decimal where it matters.
    static func percent(_ v: Double, digits: Int = 0) -> String { f("value.percent", number(v * 100, digits: digits)) }
    static func signed(_ v: Double) -> String { (v > 0.004 ? "+" : "") + number((v * 100).rounded(), digits: 0) }
    static func degrees(_ v: Double) -> String { "\(number(v.rounded(), digits: 0))°" }
}
