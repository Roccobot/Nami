//
//  ImageFacts.swift
//  Nami
//
//  Facts of an image or a video written the same way in the status bar and in the information
//  panel: the aspect ratio as A:B, the weight in bytes, and whole numbers from values read in a
//  file, which can be damaged. Foundation only, so Tests/run_viewer_checks.py compiles it alone.
//

import Foundation

enum ImageFacts {

    // MARK: Aspect ratio

    /// Ratios with a name of their own, that a size close to them takes: 1366 x 768 is 16:9.
    /// Neighbors are at least 2.5% apart (13:6 and 20:9), over three times the tolerance.
    static let familiarRatios: [(Int, Int)] = [
        (1, 1), (6, 5), (5, 4), (4, 3), (7, 5), (3, 2), (8, 5), (5, 3), (16, 9), (2, 1),
        (13, 6), (20, 9), (7, 3), (5, 2), (3, 1), (32, 9), (4, 1),
    ]

    /// How far a size may be from a familiar ratio, as a share of the ratio. Sizes miss it for
    /// three reasons: the sensor has a few spare pixels (6000 x 4002, 0.05%; 4288 x 2848, 0.38%),
    /// a resize rounds the short side (1000 x 667, 0.05%), a codec wants sides in multiples of 8
    /// or 16 (848 x 480, 0.63%; 1920 x 1088, 0.74%). It has to stay under the 1.0% between 7:5
    /// and an A4 page (1.4142), which is a shape of its own.
    static let ratioTolerance = 0.0075

    /// The aspect ratio as A:B, the first number for the width: the exact reduction when its terms
    /// are small, a familiar ratio within the tolerance, else decimals to 1 (1,85:1, or 1:1,85
    /// when the height is the long side). Empty without a valid size.
    static func ratioText(width: Double, height: Double, locale: Locale = .current) -> String {
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { return "" }
        let long = max(width, height), short = min(width, height)
        func oriented(_ a: String, _ b: String) -> String { width >= height ? "\(a):\(b)" : "\(b):\(a)" }

        if let a = whole(long), let b = whole(short), abs(long - Double(a)) < 0.001, abs(short - Double(b)) < 0.001, b > 0 {
            let divisor = gcd(a, b)
            let (x, y) = (a / divisor, b / divisor)
            // Terms up to 20, and the long strips such as 32:9
            if x <= 20 || (x <= 32 && y <= 10) { return oriented(String(x), String(y)) }
        }
        let ratio = long / short
        if let near = familiarRatios.min(by: { distance(ratio, $0) < distance(ratio, $1) }), distance(ratio, near) <= ratioTolerance {
            return oriented(String(near.0), String(near.1))
        }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = ratio < 10 ? 2 : 0
        formatter.maximumFractionDigits = ratio < 10 ? 2 : 0
        return oriented(formatter.string(from: NSNumber(value: ratio)) ?? String(format: "%.2f", ratio), "1")
    }

    /// The same text when the ratio is a familiar one, nil when it is not: 16:9, and not 17:11 or 1,85:1.
    static func familiarRatioText(width: Double, height: Double) -> String? {
        let text = ratioText(width: width, height: height)
        return familiarRatios.contains { text == "\($0.0):\($0.1)" || text == "\($0.1):\($0.0)" } ? text : nil
    }

    private static func distance(_ ratio: Double, _ familiar: (Int, Int)) -> Double {
        let exact = Double(familiar.0) / Double(familiar.1)
        return abs(ratio - exact) / exact
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        var (a, b) = (a, b)
        while b != 0 { (a, b) = (b, a % b) }
        return max(a, 1)
    }

    // MARK: Bytes

    /// The weight in bytes, with the thousands separator of the region: 8.412.345 byte.
    static func bytesText(_ bytes: Int, locale: Locale = .current) -> String {
        if bytes == 1 { return NSLocalizedString("1 byte", comment: "Weight of a file of a single byte: tooltip in the status bar under the large image, information panel") }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.maximumFractionDigits = 0
        return String(format: NSLocalizedString("%@ bytes", comment: "Weight of a file in bytes, such as 8,412,345 bytes: tooltip of the file size in the status bar under the large image, and in parentheses next to the size in the information panel"),
                      grouped(bytes, formatter))
    }

    /// Some regions, Italy among them, leave four digits together (1234, but 12.345): here they
    /// are always separated. NumberFormatter has a setting for it only from macOS 15.
    private static func grouped(_ value: Int, _ formatter: NumberFormatter) -> String {
        guard var text = formatter.string(from: NSNumber(value: value)) else { return String(value) }
        if (1000..<10_000).contains(value), text.count == 4 {
            text.insert(contentsOf: formatter.groupingSeparator, at: text.index(after: text.startIndex))
        }
        return text
    }

    // MARK: Values read in a file

    /// The nearest whole number; nil for infinity, for not a number and for what does not fit an
    /// Int, which would stop the app in a plain conversion.
    static func whole(_ value: Double) -> Int? {
        guard value.isFinite else { return nil }
        return Int(exactly: value.rounded())
    }

    /// The longest side taken as true. ImageIO and AppKit do not check what a file declares.
    static let maxSide = 1_000_000_000.0

    /// Width and height in whole pixels, nil when a side is missing, not a number or absurd.
    static func pixels(width: Double, height: Double) -> (Int, Int)? {
        guard width <= maxSide, height <= maxSide, let w = whole(width), let h = whole(height), w > 0, h > 0 else { return nil }
        return (w, h)
    }

    /// What a text of the metadata says, without the spaces and the control characters that some
    /// cameras fill a field with. Nil when nothing is left, or when what is left stands for a
    /// missing value: a row of dashes, or a word such as 'unknown'.
    static func saying(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.controlCharacters))
        if text.unicodeScalars.allSatisfy(fillers.contains) || missingValues.contains(text.lowercased()) { return nil }
        return text
    }

    private static let fillers = CharacterSet(charactersIn: "-_.?*/ \u{2013}\u{2014}")
    private static let missingValues: Set<String> = ["unknown", "undefined", "unspecified", "none", "null", "(null)", "n/a", "und", "0/0"]

    /// The place that a file declares, nil when it isn't on Earth. Nil for two zeros as well, which is
    /// what a camera without a position writes: that point is in the open sea.
    static func place(latitude: Double, longitude: Double) -> (latitude: Double, longitude: Double)? {
        guard abs(latitude) <= 90, abs(longitude) <= 180, latitude != 0 || longitude != 0 else { return nil }
        return (latitude, longitude)
    }

    /// The place of a video as its container has it, in decimal degrees and with the meters above sea
    /// level when it knows them (ISO 6709): +44.0600+012.5700+010.000/
    static func place(iso6709 text: String) -> (latitude: Double, longitude: Double, altitude: Double?)? {
        let number = #"([+-]\d+(?:\.\d+)?)"#
        guard let pattern = try? NSRegularExpression(pattern: #"^([+-]\d{1,2}(?:\.\d+)?)([+-]\d{1,3}(?:\.\d+)?)"# + number + "?(?:CRS.*)?/?$"),
              let match = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        let values = (1...3).map { Range(match.range(at: $0), in: text).flatMap { Double(text[$0]) } }
        guard let latitude = values[0], let longitude = values[1], Self.place(latitude: latitude, longitude: longitude) != nil else { return nil }
        return (latitude, longitude, values[2])
    }

    /// Meters above sea level. The highest and the lowest place on Earth are 8.849 m and
    /// -10.935 m; the limit leaves room for photos from an airplane, a balloon or a satellite.
    static func altitude(_ meters: Double) -> Int? {
        guard abs(meters) <= 1_000_000 else { return nil }
        return whole(meters)
    }
}

/// The room of the information panel over the large image.
enum ScandaglioRoom {
    /// The space between the panel and the edges of the view.
    static let margin: CGFloat = 15

    /// Whether a panel of at least `least` fits a view of `size` with its margins.
    static func fits(least: CGSize, in size: CGSize) -> Bool {
        size.width >= least.width + margin * 2 && size.height >= least.height + margin * 2
    }
}
