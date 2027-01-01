import Foundation
import CoreGraphics
import CoreText

/// Words broken into lines and measured. The work is always done at one size, whatever the zoom or the
/// pixels of the file, so that the lines break at the same places everywhere.
public struct Lettering {
    /// The size of the picture the letters are measured on: the points of its longest side.
    public static let board: CGFloat = 2000
    /// From a line to the next, and the height of a line alone, in sizes of the letters.
    public static let step: CGFloat = 1.3
    static let lone: CGFloat = 1.25
    /// The room at the ends of the strip behind a line.
    static let pad: CGFloat = 0.35

    public struct Line {
        let line: CTLine
        /// Width of the letters, without the spaces at the end.
        public let width: CGFloat
        public let text: String
    }

    public let lines: [Line]
    /// Size of the letters.
    public let size: CGFloat
    /// Twice the distance from the baseline to the middle of the letters.
    public let core: CGFloat
    let needsBold: Bool
    let font: CTFont

    public var width: CGFloat { lines.map(\.width).max() ?? 0 }
    public var step: CGFloat { size * Self.step }
    public var height: CGFloat { CGFloat(max(lines.count, 1)) * step }

    /// The baseline of a line, from the middle of all the lines.
    public func baseline(_ i: Int) -> CGFloat { (CGFloat(i) - CGFloat(lines.count - 1) / 2) * step + core / 2 }

    /// Where a line starts, from the middle of a block as wide as `block`.
    func start(_ i: Int, _ alignment: Look.Alignment, block: CGFloat) -> CGFloat {
        switch alignment {
        case .left: return -block / 2
        case .center: return -lines[i].width / 2
        case .right: return block / 2 - lines[i].width
        }
    }

    // MARK: Making

    private static func attributes(_ font: CTFont) -> CFDictionary {
        [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: true] as CFDictionary
    }

    /// The words at a size, broken where the person broke them and, with a `room`, where a line would
    /// be wider than it.
    public init(_ words: String, look: Look, size: CGFloat, room: CGFloat? = nil) {
        let cut = Faces.cut(look.face, bold: look.isBold, italic: look.isItalic, size: size * Self.board)
        self.size = size
        font = cut.font
        needsBold = cut.needsBold
        core = Self.core(words, font: cut.font) / Self.board
        let attributes = Self.attributes(cut.font)
        var lines: [Line] = []
        func add(_ line: CTLine, _ text: String) {
            let width = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
            lines.append(Line(line: line, width: max(0, CGFloat(width)) / Self.board, text: text))
        }
        for paragraph in words.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let string = CFAttributedStringCreate(nil, paragraph as CFString, attributes)!
            guard let room = room, !paragraph.isEmpty else {
                add(CTLineCreateWithAttributedString(string), paragraph)
                continue
            }
            let setter = CTTypesetterCreateWithAttributedString(string), all = paragraph as NSString
            var from = 0
            while from < all.length {
                let count = max(1, CTTypesetterSuggestLineBreak(setter, from, Double(max(room, 0) * Self.board)))
                add(CTTypesetterCreateLine(setter, CFRange(location: from, length: count)), all.substring(with: NSRange(location: from, length: count)))
                from += count
            }
        }
        self.lines = lines
    }

    /// A line is centered on the middle of its small letters when they are the most, otherwise on that
    /// of the capitals. Measured on the letters, which may not stand on the baseline.
    private static func core(_ words: String, font: CTFont) -> CGFloat {
        var small = 0, tall = 0
        for c in words { if c.isLowercase { small += 1 } else if c.isUppercase || c.isNumber { tall += 1 } }
        var letter = Array((small > tall ? "x" : "H").utf16), glyph = CGGlyph(0)
        guard CTFontGetGlyphsForCharacters(font, &letter, &glyph, 1) else { return CTFontGetCapHeight(font) }
        let box = CTFontGetBoundingRectsForGlyphs(font, .default, &glyph, nil, 1)
        return box.isEmpty ? CTFontGetCapHeight(font) : box.minY + box.maxY
    }

    // MARK: Filling a room

    private struct FitKey: Hashable { let words: String; let look: Look; let width: CGFloat; let height: CGFloat }
    private static var fits: [FitKey: CGFloat] = [:]
    private static let lock = NSLock()

    /// A word wider than the room is not broken to make larger letters.
    private func isInside(_ room: CGSize) -> Bool {
        let tall = (CGFloat(lines.count - 1) * Self.step + Self.lone) * size
        guard tall <= room.height, width <= room.width * 1.0001 else { return false }
        for (line, next) in zip(lines, lines.dropFirst()) where !line.text.isEmpty && !next.text.isEmpty {
            // A break inside a word: the line ends with a letter and the next one starts with one.
            if let a = line.text.unicodeScalars.last, let b = next.text.unicodeScalars.first,
               CharacterSet.alphanumerics.contains(a), CharacterSet.alphanumerics.contains(b), a.value < 0x2E80, b.value < 0x2E80, line.isBroken { return false }
        }
        return true
    }

    /// The largest size at which the words stay in a room.
    static func size(filling room: CGSize, words: String, look: Look) -> CGFloat {
        guard room.width > 0, room.height > 0, !words.isEmpty else { return Look.leastLetters }
        let key = FitKey(words: words, look: look.onlyLetters, width: room.width, height: room.height)
        lock.lock()
        let found = fits[key]
        lock.unlock()
        if let found = found { return found }
        var low: CGFloat = 0.002, high = min(room.height / lone, 2)
        if Lettering(words, look: look, size: high, room: room.width).isInside(room) { low = high } else {
            for _ in 0..<16 where high - low > 0.0002 * high {
                let middle = (low + high) / 2
                if Lettering(words, look: look, size: middle, room: room.width).isInside(room) { low = middle } else { high = middle }
            }
        }
        lock.lock()
        if fits.count > 400 { fits.removeAll() }
        fits[key] = low
        lock.unlock()
        return low
    }
}

extension Lettering.Line {
    /// The line was ended by its width, not by the person: its text is followed by more of the paragraph.
    var isBroken: Bool { CTLineGetStringRange(line).length == (text as NSString).length && text.last.map { !$0.isWhitespace } ?? false }
}

extension Look {
    /// What changes the shape of the words, alone.
    var onlyLetters: Look {
        var look = Look()
        look.face = face; look.isBold = isBold; look.isItalic = isItalic
        return look
    }
}

// MARK: - The words of a mark

extension Mark {
    /// The words as they are drawn, or nil when there are none.
    public var lettering: Lettering? {
        if kind == .text { return Lettering(words, look: look, size: look.size, room: wrap) }
        guard kind.takesWords, !words.isEmpty else { return nil }
        let room = wordsRoom
        let size = max(Lettering.size(filling: room, words: words, look: look), Look.leastLetters)
        return Lettering(words, look: look, size: size, room: max(room.width, 0.001))
    }

    /// The room a strip takes around the words of a text.
    private var stripRoom: CGSize {
        look.hasGround ? CGSize(width: 2 * Lettering.pad * look.size, height: 0.12 * look.size) : .zero
    }

    /// The width of the lines of a text: the one it wraps at, or that of the longest line.
    var block: CGFloat { max(size.width - stripRoom.width, 0) }

    /// The size its words give to a text.
    func measured() -> CGSize {
        let l = Lettering(words, look: look, size: look.size, room: wrap), room = stripRoom
        return CGSize(width: max(wrap ?? l.width, look.size * 0.5) + room.width, height: l.height + room.height)
    }

    /// Brings the box to what its words need: a text is as large as its words, and a shape too small for
    /// them grows downwards. `keepingTop` leaves a text where its first line starts.
    public mutating func settle(keepingTop: Bool = false) {
        if kind == .text {
            let old = size, new = measured()
            guard old != new else { return }
            size = new
            guard keepingTop, old != .zero else { return }
            let across: CGFloat
            switch look.alignment {
            case .left: across = (new.width - old.width) / 2
            case .center: across = 0
            case .right: across = (old.width - new.width) / 2
            }
            center = center + CGPoint(x: across, y: (new.height - old.height) / 2).turned(angle)
        } else if kind.takesWords, !words.isEmpty {
            guard Lettering.size(filling: wordsRoom, words: words, look: look) < Look.leastLetters else { return }
            let old = size.height
            // The room grows with the height, a little less: a few steps are enough.
            for _ in 0..<8 {
                let room = wordsRoom, needed = Lettering(words, look: look, size: Look.leastLetters, room: max(room.width, 0.001))
                let tall = (CGFloat(needed.lines.count - 1) * Lettering.step + Lettering.lone) * Look.leastLetters
                guard tall > room.height + 1e-6 else { break }
                size.height += (tall - room.height) * (kind == .ellipse ? 1.42 : 1.05)
            }
            center = center + CGPoint(x: 0, y: (size.height - old) / 2).turned(angle)
        }
    }

    /// The same box with other letters: a text takes the size at which it fills the box it had.
    mutating func refit() {
        guard kind == .text else { return settle() }
        let box = hold ?? size, room = stripRoom
        hold = box
        if wrap == nil {
            let one = Lettering(words, look: look, size: 0.05)
            guard one.width > 0 else { return settle() }
            // The strip grows with the letters, so its room is counted in sizes of them.
            let k = look.size > 0 ? 1 / look.size : 0
            let wide = one.width / 0.05 + room.width * k, tall = one.height / 0.05 + room.height * k
            look.size = min(max(min(box.width / wide, box.height / tall), Look.sizes.lowerBound), Look.sizes.upperBound)
        }
        settle()
    }
}

/// How the words of a mark are laid, for a field that lets a person type them in their place.
public struct WordsPlace {
    public let font: CTFont
    public let needsBold: Bool
    /// From a line to the next, and from the top of a line to its baseline.
    public let step: CGFloat
    public let baseline: CGFloat
    public let lines: Int
    /// Width of the lines, and the one they wrap at.
    public let block: CGFloat
    public let room: CGFloat?
}

extension Mark {
    public var wordsPlace: WordsPlace {
        var m = self
        if words.isEmpty { m.words = "A" }
        let l = m.lettering ?? Lettering(m.words, look: look, size: look.size), isText = kind == .text
        return WordsPlace(font: l.font, needsBold: l.needsBold, step: l.step, baseline: (l.step + l.core) / 2, lines: l.lines.count,
                          block: isText ? block : max(wordsRoom.width, 0), room: isText ? wrap : max(wordsRoom.width, 0.001))
    }
}
