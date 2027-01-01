import Foundation
import CoreGraphics
import CoreText

/// The fonts of the words: ten that come with the module, which are then the same on every Mac, and
/// those installed on this one.
public enum Faces {
    /// The ones of the module, in the order they are shown.
    public static let own = ["Roboto", "Archivo Narrow", "Literata", "Playfair Display", "Anton",
                             "Comfortaa", "DynaPuff", "Grandstander", "Lobster", "Caveat"]

    private struct Files {
        let upright: String
        var italic: String?
        /// The file has a weight that can be changed.
        var hasWeights = true
    }

    private static let files: [String: Files] = [
        "Roboto": Files(upright: "Roboto", italic: "Roboto-Italic"),
        "Archivo Narrow": Files(upright: "ArchivoNarrow", italic: "ArchivoNarrow-Italic"),
        "Literata": Files(upright: "Literata", italic: "Literata-Italic"),
        "Playfair Display": Files(upright: "PlayfairDisplay", italic: "PlayfairDisplay-Italic"),
        "Anton": Files(upright: "Anton", hasWeights: false),
        "Comfortaa": Files(upright: "Comfortaa"),
        "DynaPuff": Files(upright: "DynaPuff"),
        "Grandstander": Files(upright: "Grandstander", italic: "Grandstander-Italic"),
        "Lobster": Files(upright: "Lobster", hasWeights: false),
        "Caveat": Files(upright: "Caveat")
    ]

    /// A font, and what it lacks: a bold that is not there is drawn with a line around the letters,
    /// an italic with a slant.
    public struct Cut {
        public let font: CTFont
        public let needsBold: Bool
    }

    private struct Key: Hashable { let face: String; let bold: Bool; let italic: Bool }
    private struct Recipe { let descriptor: CTFontDescriptor; let slant: Bool; let needsBold: Bool }
    private static var known: [Key: Recipe] = [:]
    private static let lock = NSLock()

    /// The slant of an italic that a font does not have: 12 degrees.
    private static let slant = CGAffineTransform(a: 1, b: 0, c: tan(12 * .pi / 180), d: 1, tx: 0, ty: 0)
    private static let weightAxis = 0x7767_6874 // wght

    /// The bundle with the files of the fonts.
    static let folder = Bundle.module.url(forResource: "Fonts", withExtension: nil)

    public static func cut(_ face: String, bold: Bool, italic: Bool, size: CGFloat) -> Cut {
        let recipe = self.recipe(Key(face: face, bold: bold, italic: italic))
        var matrix = slant
        let font = recipe.slant ? CTFontCreateWithFontDescriptor(recipe.descriptor, size, &matrix)
            : CTFontCreateWithFontDescriptor(recipe.descriptor, size, nil)
        return Cut(font: font, needsBold: recipe.needsBold)
    }

    private static func recipe(_ key: Key) -> Recipe {
        lock.lock(); defer { lock.unlock() }
        if let r = known[key] { return r }
        let r = ownRecipe(key) ?? installedRecipe(key)
        known[key] = r
        return r
    }

    private static func ownRecipe(_ key: Key) -> Recipe? {
        guard let files = files[key.face], let folder = folder else { return nil }
        let name = key.italic ? files.italic ?? files.upright : files.upright
        guard let list = CTFontManagerCreateFontDescriptorsFromURL(folder.appendingPathComponent(name + ".ttf") as CFURL) as? [CTFontDescriptor],
              var descriptor = list.first else { return nil }
        if files.hasWeights {
            let weight = [weightAxis: key.bold ? 700 : 400] as CFDictionary
            descriptor = CTFontDescriptorCreateCopyWithAttributes(descriptor, [kCTFontVariationAttribute: weight] as CFDictionary)
        }
        return Recipe(descriptor: descriptor, slant: key.italic && files.italic == nil, needsBold: key.bold && !files.hasWeights)
    }

    private static func installedRecipe(_ key: Key) -> Recipe {
        let plain = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: key.face] as CFDictionary)
        // A font that is not on this Mac gives way to the first of the module.
        let base = CTFontCreateWithFontDescriptor(plain, 100, nil)
        guard (CTFontCopyFamilyName(base) as String).caseInsensitiveCompare(key.face) == .orderedSame else {
            if key.face != own[0], let r = ownRecipe(Key(face: own[0], bold: key.bold, italic: key.italic)) { return r }
            return Recipe(descriptor: plain, slant: key.italic, needsBold: key.bold)
        }
        var traits: CTFontSymbolicTraits = []
        if key.bold { traits.insert(.traitBold) }
        if key.italic { traits.insert(.traitItalic) }
        var font = base
        for wanted in [traits, traits.intersection(.traitBold), traits.intersection(.traitItalic)] where !wanted.isEmpty {
            if let f = CTFontCreateCopyWithSymbolicTraits(base, 100, nil, wanted, [.traitBold, .traitItalic]),
               CTFontGetSymbolicTraits(f).isSuperset(of: wanted) { font = f; break }
        }
        let has = CTFontGetSymbolicTraits(font)
        return Recipe(descriptor: CTFontCopyFontDescriptor(font), slant: key.italic && !has.contains(.traitItalic),
                      needsBold: key.bold && !has.contains(.traitBold))
    }

    /// The font can write its own name in Latin letters: a font of symbols can't.
    public static func writesLatin(_ face: String) -> Bool {
        let font = cut(face, bold: false, italic: false, size: 12).font
        var letters = Array("Aag".utf16), glyphs = [CGGlyph](repeating: 0, count: 3)
        return CTFontGetGlyphsForCharacters(font, &letters, &glyphs, 3) && CTFontGetSymbolicTraits(font).rawValue >> 28 != 12
    }
}
