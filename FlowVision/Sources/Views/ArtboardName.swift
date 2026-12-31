//
//  ArtboardName.swift
//  Nami
//
//  The name of the artboard of an SVG: where the file says it, and the small label that shows it
//  above the top left corner of the artboard, as Illustrator does. The large view places the label
//  (TransparencyBoards.swift); the file is read by SVGCanvasView.
//  No app types, so Tests/run_svg_rendering_regression.py compiles it with the files of the SVGs.
//

import Cocoa

/// Reads the name from the file. In this order: the label of the first page of Inkscape; the
/// `<title>` of the root, where Illustrator and Sketch write the name of the artboard; the
/// `aria-label` of the root; its `data-name` or its `id`, which Illustrator takes from the only
/// layer of a drawing. The first one present counts: when it is a name that programs give by
/// themselves (Artboard 1, Untitled, Layer_1), the artboard has no name.
final class ArtboardName: NSObject, XMLParserDelegate {

    /// Not for the main thread: a `<title>` may be anywhere in a large file.
    static func read(_ data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        let reader = ArtboardName(data)
        let parser = XMLParser(data: data)
        parser.delegate = reader
        parser.parse()
        guard reader.isSVG else { return nil }
        for name in [reader.page, reader.title, reader.root["aria-label"]] {
            if let name = name.map(clean), !name.isEmpty { return isGeneric(name) ? nil : name }
        }
        if let name = reader.root["data-name"].map(clean), !name.isEmpty { return isGenericForLayer(name) ? nil : name }
        guard let id = reader.root["id"].map({ clean(decoded($0)) }), !isGenerated(id), !isGenericForLayer(id) else { return nil }
        return id
    }

    // MARK: Reading

    private var hasPages: Bool
    private var hasTitles: Bool
    private var isSVG = false
    private var root: [String: String] = [:]
    private var page: String?
    private var title: String?
    /// The local names of the open elements, from the root.
    private var open: [String] = []
    private var isInTitle = false

    private init(_ data: Data) {
        // Two zeros among the first bytes: UTF-16, where the names below are written in another way
        let isWide = data.prefix(4).contains(0)
        hasPages = isWide || data.range(of: Data("inkscape:page".utf8)) != nil
        hasTitles = isWide || data.range(of: Data("<title".utf8)) != nil || data.range(of: Data(":title".utf8)) != nil
    }

    private static func local(_ name: String) -> String { name.split(separator: ":").last.map(String.init) ?? name }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let name = Self.local(name)
        if open.isEmpty {
            isSVG = name == "svg"
            root = attributes
        } else if name == "title", open.count == 1, title == nil {
            title = ""
            isInTitle = true
        } else if name == "page", open == ["svg", "namedview"], page == nil {
            // Only the first page is on show: without a label of its own, the others do not count
            page = attributes.first { $0.key.hasSuffix(":label") }?.value ?? ""
            hasPages = false
        }
        open.append(name)
        stopIfDone(parser)
    }

    func parser(_ parser: XMLParser, foundCharacters text: String) {
        if isInTitle { title? += text }
    }

    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        if isInTitle { title? += String(decoding: data, as: UTF8.self) }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        open.removeLast()
        if isInTitle, open.count == 1 {
            isInTitle = false
            hasTitles = false
        }
        stopIfDone(parser)
    }

    /// The rest of the file has nothing to add.
    private func stopIfDone(_ parser: XMLParser) {
        if !isSVG || (!hasPages && !isInTitle && (!hasTitles || page?.isEmpty == false)) { parser.abortParsing() }
    }

    // MARK: Names

    /// On one line, without the extension of a file name.
    static func clean(_ name: String) -> String {
        var name = name.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        for end in [".svg", ".svgz", ".ai"] where name.lowercased().hasSuffix(end) && name.count > end.count { name.removeLast(end.count) }
        return String(name.prefix(200))
    }

    /// Illustrator writes the characters that an `id` can't have as _x26_, with their code.
    static func decoded(_ id: String) -> String {
        guard let pattern = try? NSRegularExpression(pattern: "_x([0-9A-Fa-f]{2,6})_") else { return id }
        var result = id
        for match in pattern.matches(in: id, range: NSRange(id.startIndex..., in: id)).reversed() {
            guard let whole = Range(match.range, in: id), let digits = Range(match.range(at: 1), in: id),
                  let scalar = UInt32(id[digits], radix: 16).flatMap(Unicode.Scalar.init) else { continue }
            result.replaceSubrange(whole, with: String(Character(scalar)))
        }
        return result
    }

    /// An `id` made by a program that shortens or numbers them.
    private static func isGenerated(_ id: String) -> Bool {
        id.count < 3 || id.lowercased().hasPrefix("uuid") || id.range(of: "^[0-9a-fA-F-]{16,}$", options: .regularExpression) != nil
    }

    /// Names that say nothing, without numbers, in the languages of the programs that draw.
    private static let generic = joined([
        "artboard", "layer", "page", "frame", "group", "slice", "drawing", "document", "new document", "image", "vector", "graphic",
        "svg", "svg root", "root", "title", "untitled", "unnamed", "no name", "no title", "isolation mode",
        "tavola", "tavola da disegno", "livello", "pagina", "gruppo", "disegno", "documento", "nuovo documento", "immagine",
        "titolo", "senza titolo", "senza nome", "modalita isolamento",
        "plan de travail", "calque", "sans titre", "zeichenflache", "ebene", "unbenannt", "mesa de trabajo", "capa", "sin titulo",
        "prancheta", "camada", "sem titulo",
    ])
    /// The same for a layer, whose name takes the place of the one of the artboard.
    private static let genericForLayer = joined([
        "icon", "icons", "icona", "icone", "content", "contents", "artwork", "shape", "shapes", "outline", "outlines", "background", "sfondo",
    ])

    /// Each name also in one word, as an `id` may have it.
    private static func joined(_ words: [String]) -> Set<String> {
        Set(words + words.map { $0.replacingOccurrences(of: " ", with: "") })
    }

    static func isGeneric(_ name: String) -> Bool { matches(name, generic) }
    static func isGenericForLayer(_ name: String) -> Bool { matches(name, generic) || matches(name, genericForLayer) }

    private static func matches(_ name: String, _ words: Set<String>) -> Bool {
        var text = name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return true }
        // The numbers and the marks of a copy around the name
        text = text.replacingOccurrences(of: "@[0-9.]+x", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "[^\\p{L}\\p{N}\\p{M}]+", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "^[0-9 ]+|([0-9 ]+| (copy|copia|copie|kopie))+$", with: "", options: .regularExpression)
        return words.contains(text) || words.contains(text.replacingOccurrences(of: " ", with: ""))
    }
}

/// The name on screen: white on a dark tag, which reads on any background and on both boards. Its
/// size does not follow the zoom.
final class ArtboardNameView: NSView {
    static let height: CGFloat = 18
    private static let padding: CGFloat = 6
    /// Room that a text field keeps on each side of its text.
    private static let fieldInset: CGFloat = 2
    /// Between the tag and the artboard.
    static let gap: CGFloat = 6
    /// Between the tag and the edges of the room it has.
    static let margin: CGFloat = 4
    /// A name cut shorter than this says nothing.
    private static let leastWidth: CGFloat = 48

    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = CGColor(gray: 0, alpha: 0.6)
        layer?.cornerRadius = 4
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.textColor = .white
        label.lineBreakMode = .byTruncatingTail
        label.cell?.usesSingleLineMode = true
        addSubview(label)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    // Clicks and drops belong to the image.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Whether the name on show is cut short.
    var isCut: Bool { label.cell?.expansionFrame(withFrame: label.bounds, in: label).isEmpty == false }

    /// The name on show, or that would be with more room; nil when the artboard has none.
    var name: String? {
        didSet {
            guard name != oldValue else { return }
            label.stringValue = name ?? ""
        }
    }

    /// Puts the name above the top left corner of `artboard`, in the coordinates of the view
    /// around, and hides it where there is no room. `room` is the part of the view that nothing
    /// covers, and `taken` what is on show inside it.
    func place(above artboard: CGRect?, in room: CGRect, taken: [CGRect] = []) {
        let field = label.cell?.cellSize ?? label.intrinsicContentSize
        let around = Self.padding - Self.fieldInset
        let width = ceil(field.width) + 2 * around
        guard name?.isEmpty == false, let artboard, let frame = Self.frame(width: width, above: artboard, in: room, taken: taken) else {
            isHidden = true
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // On whole pixels, so that the text is sharp
        self.frame = superview?.backingAlignedRect(frame, options: [.alignMinXNearest, .alignMinYNearest, .alignWidthOutward, .alignHeightNearest]) ?? frame
        let height = ceil(field.height)
        label.frame = CGRect(x: around, y: ((Self.height - height) / 2).rounded(), width: self.frame.width - 2 * around, height: height)
        CATransaction.commit()
        isHidden = false
    }

    /// Where a tag of `width` goes, with the y axis upwards; nil without room for it.
    static func frame(width: CGFloat, above artboard: CGRect, in room: CGRect, taken: [CGRect] = []) -> CGRect? {
        guard artboard.width > 0, artboard.height > 0 else { return nil }
        let bottom = artboard.maxY + gap
        guard bottom >= room.minY, bottom + height + margin <= room.maxY else { return nil }
        // On the edge of the artboard; an artboard as wide as the room leaves a margin before the name
        let left = max(artboard.minX, min(room.minX + margin, artboard.minX + margin))
        let available = room.maxX - margin - left
        guard available >= min(width, leastWidth), left + width > room.minX else { return nil }
        let frame = CGRect(x: left, y: bottom, width: min(width, available), height: height)
        return taken.contains { $0.insetBy(dx: -margin, dy: -margin).intersects(frame) } ? nil : frame
    }
}
