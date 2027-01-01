import Foundation
import CoreGraphics

/// A color of the palette, in sRGB.
public struct Ink: Hashable, Codable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) { self.red = red; self.green = green; self.blue = blue }

    public init(_ value: UInt32) {
        self.init(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    public init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(value)
    }

    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let ink = Ink(hex: text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a color: \(text)"))
        }
        self = ink
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(hex)
    }

    public static let white = Ink(0xFFFFFF)
    public static let black = Ink(0x000000)

    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    public func color(alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: Self.space, components: [CGFloat(red) / 255, CGFloat(green) / 255, CGFloat(blue) / 255, alpha])!
    }
}

/// The colors on offer.
public enum Palette {
    /// Lines, fills and words.
    public static let inks = [0xFF4C3F, 0xFF8A00, 0xFFBF00, 0x5ACB8C, 0x00C2C7, 0x3EB7FF,
                              0x1F3FA8, 0x846AE2, 0xCC6898, 0xFFFFFF, 0xB3B3B3, 0x000000].map { Ink($0) }
    /// The strips behind a text: dark, for the white words that are there at first.
    public static let grounds = [0xA3408F, 0x1F5FA8, 0x1E7A4A, 0xB3261E, 0xB35400, 0xC2185B,
                                 0x6D4C41, 0x5B6B1E, 0x00796B, 0x3949AB, 0x455A64, 0x262626].map { Ink($0) }
    /// Pills, and the tint of a blurred panel.
    public static let pills = [0xFF4B3D, 0xFF5A00, 0xFF1F8E, 0xD500F9, 0x6B2BFF, 0x2962FF, 0x009E9E, 0x00A651].map { Ink($0) }
}

// MARK: - Lightness

extension Ink {
    /// How far the lightness slider goes, in HSL lightness: a color never gets to black or to white,
    /// unless it starts beyond these ends.
    static let darkest = 0.08
    static let lightest = 0.92

    /// Hue in turns, saturation and lightness, from 0 to 1.
    var hsl: (h: Double, s: Double, l: Double) {
        let r = Double(red) / 255, g = Double(green) / 255, b = Double(blue) / 255
        let high = max(r, g, b), low = min(r, g, b), d = high - low, l = (high + low) / 2
        guard d > 0 else { return (0, 0, l) }
        let s = d / (1 - abs(2 * l - 1))
        let h: Double
        switch high {
        case r: h = ((g - b) / d + 6).truncatingRemainder(dividingBy: 6)
        case g: h = (b - r) / d + 2
        default: h = (r - g) / d + 4
        }
        return (h / 6, min(s, 1), l)
    }

    init(h: Double, s: Double, l: Double) {
        let c = (1 - abs(2 * l - 1)) * s, x = c * (1 - abs((h * 6).truncatingRemainder(dividingBy: 2) - 1)), m = l - c / 2
        let (r, g, b): (Double, Double, Double)
        switch Int(h * 6) % 6 {
        case 0: (r, g, b) = (c, x, 0)
        case 1: (r, g, b) = (x, c, 0)
        case 2: (r, g, b) = (0, c, x)
        case 3: (r, g, b) = (0, x, c)
        case 4: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        func byte(_ v: Double) -> UInt8 { UInt8(min(max(((v + m) * 255).rounded(), 0), 255)) }
        self.init(red: byte(r), green: byte(g), blue: byte(b))
    }

    /// The same hue and saturation, lighter (to 1) or darker (to -1).
    public func lit(_ amount: Double) -> Ink {
        guard amount != 0 else { return self }
        let k = min(max(amount, -1), 1), c = hsl
        let l = k > 0 ? c.l + (max(Self.lightest, c.l) - c.l) * k : c.l + (c.l - min(Self.darkest, c.l)) * k
        return Ink(h: c.h, s: c.s, l: l)
    }
}

// MARK: - Contrast

extension Ink {
    /// The contrast the words need on what is behind them: that of large text in WCAG.
    public static let readableContrast = 3.0
    /// How far a strip is from the picture under it, in CIELAB, to stand out.
    public static let standOutDistance = 20.0

    private var linear: (Double, Double, Double) {
        func c(_ v: UInt8) -> Double {
            let x = Double(v) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return (c(red), c(green), c(blue))
    }

    var luminance: Double {
        let (r, g, b) = linear
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    public func contrast(with other: Ink) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    var lab: (l: Double, a: Double, b: Double) {
        let (r, g, b) = linear
        func f(_ t: Double) -> Double { t > 216.0 / 24_389 ? cbrt(t) : (24_389.0 / 27 * t + 16) / 116 }
        let x = f((0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047)
        let y = f(0.2126729 * r + 0.7151522 * g + 0.0721750 * b)
        let z = f((0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883)
        return (116 * y - 16, 500 * (x - y), 200 * (y - z))
    }

    public func distance(to other: Ink) -> Double {
        let p = lab, q = other.lab
        return ((p.l - q.l) * (p.l - q.l) + (p.a - q.a) * (p.a - q.a) + (p.b - q.b) * (p.b - q.b)).squareRoot()
    }

    /// This color over another one.
    func over(_ under: Ink, alpha: Double) -> Ink {
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) * alpha + Double(b) * (1 - alpha)).rounded()) }
        return Ink(red: mix(red, under.red), green: mix(green, under.green), blue: mix(blue, under.blue))
    }

    /// A strip of this color stands out from the picture under it, and words of `words` can be read on it.
    public func works(under words: Ink, over picture: Ink) -> Bool {
        contrast(with: words) >= Self.readableContrast && distance(to: picture) >= Self.standOutDistance
    }

    /// This color, lighter or darker as little as it takes to be read on `ground`; white or black where
    /// no lightness of it is enough.
    public func readable(on ground: Ink) -> Ink {
        guard contrast(with: ground) < Self.readableContrast else { return self }
        let wantsLight = Ink.white.contrast(with: ground) >= Ink.black.contrast(with: ground)
        let c = hsl
        var l = c.l
        while l > 0, l < 1 {
            l = min(max(l + (wantsLight ? 0.01 : -0.01), 0), 1)
            let candidate = Ink(h: c.h, s: c.s, l: l)
            if candidate.contrast(with: ground) >= Self.readableContrast { return candidate }
        }
        return wantsLight ? .white : .black
    }

    /// The color of words that get a strip of color `ground` behind them: white or black turn into the one
    /// that reads better, another color stays as long as it can be read.
    public func onStrip(_ ground: Ink) -> Ink {
        let better = Ink.white.contrast(with: ground) >= Ink.black.contrast(with: ground) ? Ink.white : .black
        if self == .white || self == .black { return better }
        return contrast(with: ground) >= Self.readableContrast ? self : better
    }
}
