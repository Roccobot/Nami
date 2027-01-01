import Foundation
import CoreGraphics

// The measures of everything drawn are shares of the longest side of the picture: a point is
// (x / longest, y / longest) from the top left corner, and so are thicknesses and letters. The screen
// and the file then have the same drawing at any size, a shape keeps its proportions on a picture that
// is not square, and a mark copied into another picture looks the same there.

/// Something drawn on the picture.
public struct Mark: Identifiable, Equatable, Codable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case freehand, line, arrow, rectangle, ellipse, text, panel, pill, image

        /// It is placed by a center, a size and an angle; the others by their points.
        public var isBox: Bool {
            switch self {
            case .freehand, .line, .arrow: return false
            default: return true
            }
        }

        /// It can hold words.
        public var takesWords: Bool { isBox && self != .image }

        /// It blurs what is under it.
        public var isGlass: Bool { self == .panel || self == .pill }

        public var family: Look.Family {
            switch self {
            case .freehand, .line, .arrow, .rectangle, .ellipse: return .shape
            case .text: return .text
            case .panel: return .panel
            case .pill: return .pill
            case .image: return .image
            }
        }
    }

    public var id: UUID
    public var kind: Kind
    /// The points of a freehand line, or the two ends of a line or an arrow (its head is the second).
    public var points: [CGPoint]
    /// A point an arrow passes through, halfway: without it the arrow is straight.
    public var bend: CGPoint?
    public var center: CGPoint
    public var size: CGSize
    /// Degrees, clockwise.
    public var angle: CGFloat
    public var words: String
    /// The width a text wraps at. Without it the lines are only those the person has made.
    public var wrap: CGFloat?
    /// The box a text keeps while its font changes.
    public var hold: CGSize?
    public var look: Look
    /// The picture laid over this one, and the part of it that is seen, in shares of its sides.
    public var picture: UUID?
    public var pictureName: String
    public var crop: CGRect
    public var isHidden: Bool
    public var isLocked: Bool

    public init(_ kind: Kind, look: Look, points: [CGPoint] = [], center: CGPoint = .zero, size: CGSize = .zero, words: String = "") {
        id = UUID()
        self.kind = kind; self.look = look; self.points = points; self.center = center; self.size = size; self.words = words
        bend = nil; angle = 0; wrap = nil; hold = nil
        picture = nil; pictureName = ""; crop = CGRect(x: 0, y: 0, width: 1, height: 1)
        isHidden = false; isLocked = false
    }

    /// The same mark as another one.
    public func twin() -> Mark {
        var m = self
        m.id = UUID()
        return m
    }

    /// It can be changed: it is seen and it is not locked.
    public var isFree: Bool { !isHidden && !isLocked }

    /// Thickness of the line around it or along it.
    public var stroke: CGFloat {
        switch kind {
        case .freehand, .line, .arrow, .rectangle, .ellipse: return look.width
        case .image: return look.hasEdge ? look.width : 0
        default: return 0
        }
    }
}

/// How a mark looks. Every mark has all of it, and uses the part its kind needs.
public struct Look: Equatable, Hashable, Codable, Sendable {
    /// Marks that share their looks, their styles and the values they start from.
    public enum Family: String, Codable, CaseIterable, Sendable {
        case shape, text, pill, panel, image
        /// The looks of this family can be saved.
        public var hasStyles: Bool { self != .image }
    }

    public enum Alignment: String, Codable, CaseIterable, Sendable { case left, center, right }

    // The line
    public var ink = Palette.inks[0]
    public var light = 0.0
    public var alpha = 0.95
    public var width: CGFloat = 0.01
    public var isDashed = true
    // The fill
    public var fill: Ink? = Palette.inks[0]
    public var fillLight = 0.0
    public var fillAlpha = 0.2
    // The words
    public var face = "Roboto"
    public var isBold = false
    public var isItalic = false
    public var isStruck = false
    public var alignment = Alignment.center
    /// Nil in a shape: the words take the color of its line, light or dark enough to be read.
    public var letters: Ink? = .white
    public var lettersLight = 0.0
    public var lettersAlpha = 1.0
    /// Size of the letters of a text.
    public var size: CGFloat = 0.05
    public var hasGround = false
    public var ground = Palette.grounds[0]
    /// The color of a pill, the tint of a panel, the color over an image.
    public var tint: Ink?
    public var tintAlpha = 0.25
    /// Radius of the blur of a panel, as a share of its longest side.
    public var blur: CGFloat = 0.1
    /// An image has a line around it.
    public var hasEdge = false

    public init() {}

    /// The values a family starts from.
    public static func standard(_ family: Family) -> Look {
        var look = Look()
        switch family {
        case .shape:
            look.letters = nil
        case .text:
            break
        case .pill:
            look.isBold = true
            look.tint = Palette.pills[0]
        case .panel:
            break
        case .image:
            look.alpha = 1
            look.isDashed = false
        }
        return look
    }

    /// Thickness of a line, from 0.1 to 3% of the longest side.
    public static let widths: ClosedRange<CGFloat> = 0.001...0.03
    /// Size of a text.
    public static let sizes: ClosedRange<CGFloat> = 0.01...1.5
    public static let blurs: ClosedRange<CGFloat> = 0.005...0.25
    public static let alphas: ClosedRange<Double> = 0.1...1
    public static let fillAlphas: ClosedRange<Double> = 0.05...1
    public static let tintAlphas: ClosedRange<Double> = 0.05...0.5
    /// The smallest letters in a shape, a pill or a panel: a shape too small for them grows downwards.
    public static let leastLetters: CGFloat = 0.02

    private enum Keys: String, CodingKey {
        case ink, light, alpha, width, isDashed, fill, fillLight, fillAlpha, face, isBold, isItalic, isStruck, alignment
        case letters, lettersLight, lettersAlpha, size, hasGround, ground, tint, tintAlpha, blur, hasEdge
    }

    /// A value that is missing takes the one of `Look()`; the colors that can be absent are, when they are missing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self), d = Look()
        func value<T: Decodable>(_ key: Keys, _ fallback: T) -> T { (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback }
        func within<T: Comparable>(_ v: T, _ range: ClosedRange<T>) -> T { min(max(v, range.lowerBound), range.upperBound) }
        ink = value(.ink, d.ink); light = within(value(.light, d.light), -1...1); alpha = within(value(.alpha, d.alpha), Self.alphas)
        width = within(value(.width, d.width), Self.widths); isDashed = value(.isDashed, d.isDashed)
        fill = (try? c.decodeIfPresent(Ink.self, forKey: .fill)) ?? nil
        fillLight = within(value(.fillLight, d.fillLight), -1...1); fillAlpha = within(value(.fillAlpha, d.fillAlpha), Self.fillAlphas)
        face = value(.face, d.face); isBold = value(.isBold, d.isBold); isItalic = value(.isItalic, d.isItalic)
        isStruck = value(.isStruck, d.isStruck); alignment = value(.alignment, d.alignment)
        letters = (try? c.decodeIfPresent(Ink.self, forKey: .letters)) ?? nil
        lettersLight = within(value(.lettersLight, d.lettersLight), -1...1)
        lettersAlpha = within(value(.lettersAlpha, d.lettersAlpha), Self.alphas)
        size = within(value(.size, d.size), Self.sizes); hasGround = value(.hasGround, d.hasGround); ground = value(.ground, d.ground)
        tint = (try? c.decodeIfPresent(Ink.self, forKey: .tint)) ?? nil
        tintAlpha = within(value(.tintAlpha, d.tintAlpha), Self.tintAlphas); blur = within(value(.blur, d.blur), Self.blurs)
        hasEdge = value(.hasEdge, d.hasEdge)
    }

    /// This look with the values of `other` that matter in both families.
    public func taking(_ other: Look, from: Family, to family: Family) -> Look {
        var look = self
        let hasLine: Set<Family> = [.shape, .image], hasWords: Set<Family> = [.shape, .text, .pill, .panel]
        if hasLine.contains(from), hasLine.contains(family) {
            look.ink = other.ink; look.light = other.light; look.width = other.width; look.isDashed = other.isDashed
            if from == .image { look.hasEdge = other.hasEdge } else if family == .image { look.hasEdge = true }
            if from == family { look.alpha = other.alpha }
        }
        if from == .shape, family == .shape { look.fill = other.fill; look.fillLight = other.fillLight; look.fillAlpha = other.fillAlpha }
        if hasWords.contains(from), hasWords.contains(family) {
            look.face = other.face; look.isBold = other.isBold; look.isItalic = other.isItalic
            look.isStruck = other.isStruck; look.alignment = other.alignment
            // The automatic color is only of the shapes.
            if let letters = other.letters { look.letters = letters } else if family == .shape { look.letters = nil }
            look.lettersLight = other.lettersLight; look.lettersAlpha = other.lettersAlpha
        }
        if from == .text, family == .text { look.size = other.size; look.hasGround = other.hasGround; look.ground = other.ground }
        if [.pill, .panel].contains(from), [.pill, .panel].contains(family), !(family == .pill && other.tint == nil) { look.tint = other.tint }
        if from == .panel, family == .panel { look.blur = other.blur }
        if from == .image, family == .image { look.tint = other.tint; look.tintAlpha = other.tintAlpha }
        return look
    }

    /// The color of the line, with its lightness.
    public var line: Ink { ink.lit(light) }
    /// The color of the words, with their lightness, where one has been chosen.
    public var lettering: Ink? { letters?.lit(lettersLight) }
}
