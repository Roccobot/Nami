//
//  PathLine.swift
//  Nami
//
//  The path of a folder on one line, at the bottom of the window: with a tab alone it is at the center
//  of the bar (FootBar.swift); with more tabs each has its own (PanelStrip.swift), and a card shows the
//  one of an image, or a path that is cut short (PathCard). A click on a folder opens it,
//  the dots have the folders that there is no room for, and the pencil, there while the pointer is over
//  the path, turns it into the field of Go to Folder... How short a path can be written is in
//  FolderPath.swift.
//

import Cocoa

/// What a tab shows: a folder, or a file in it.
struct PanelPlace: Equatable {
    let trail: PathTrail
    /// The name of the image or of the video on show.
    let file: String?
}

final class PathLine: NSView, HoverOwner {
    enum Part: Equatable { case piece(Int), pencil }

    /// In a tab the pencil is at its right edge; elsewhere it follows the path.
    private let isInTab: Bool
    /// Whether the line ends with the name of the file.
    private let showsFile: Bool
    private let size: CGFloat
    /// A tab narrower than this has room for the name alone: the pencil is on its card.
    private static let leastWithPencil: CGFloat = 80
    var open: (String) -> Void = { _ in }
    var edit: () -> Void = {}

    var place: PanelPlace? { didSet { if place != oldValue { rearrange() } } }
    /// Of the tab on show. In another one only the pencil takes clicks.
    var isChosen = true { didSet { if isChosen != oldValue { rearrange() } } }
    var hovered: Part? { didSet { if hovered != oldValue { needsDisplay = true } } }
    /// Over the path, or the tab it is in: the pencil is drawn only then, and its room is always there.
    var isPointerOver = false { didSet { if isPointerOver != oldValue { needsDisplay = true } } }
    /// The card is there only under the pointer.
    var showsPencil: Bool { place != nil && hasPencil && (isPointerOver || showsFile) }

    private(set) var pieces: [(piece: PathTrail.Piece, area: NSRect)] = []
    private(set) var pencilArea = NSRect.zero
    private var fileArea = NSRect.zero
    /// Whether something of the path is left out.
    private(set) var isCut = false

    static let pencilSide: CGFloat = 16
    private static let gap: CGFloat = 5
    private static let editTitle = NSLocalizedString("Type or paste a path", comment: "Toolbar: tooltip of the pencil next to the path of the folder, which turns the path into a text field")
    private static let dotsTitle = NSLocalizedString("Other folders of the path", comment: "Path at the bottom of the window: tooltip of the three dots, which open a menu with the folders that don't fit")

    init(size: CGFloat = 11, isInTab: Bool = false, showsFile: Bool = false) {
        self.size = size
        self.isInTab = isInTab
        self.showsFile = showsFile
        super.init(frame: .zero)
        setAccessibilityElement(!isInTab)
        setAccessibilityRole(.group)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// A view of its own only where it isn't part of a tab.
    override func hitTest(_ point: NSPoint) -> NSView? { isInTab ? nil : super.hitTest(point) }

    // MARK: Widths

    private func font(isLast: Bool) -> NSFont { .systemFont(ofSize: size, weight: isLast ? .medium : .regular) }

    private func width(_ piece: PathTrail.Piece, isLast: Bool) -> CGFloat {
        (piece.text as NSString).size(withAttributes: [.font: font(isLast: isLast)]).width + (piece.kind == .slash ? 3 : 0)
    }

    private func width(_ pieces: [PathTrail.Piece]) -> CGFloat {
        ceil(pieces.enumerated().reduce(0) { $0 + width($1.element, isLast: isLast($1.offset, of: pieces)) })
    }

    /// In the card the name of the file is the last one.
    private func isLast(_ index: Int, of pieces: [PathTrail.Piece]) -> Bool {
        fileText == nil && index == (pieces.lastIndex { $0.kind != .slash } ?? 0)
    }

    private var fileText: String? { showsFile ? place?.file : nil }
    private var fileWidth: CGFloat {
        guard let text = fileText else { return 0 }
        return ceil((text as NSString).size(withAttributes: [.font: font(isLast: true)]).width) + slashWidth
    }
    private var slashWidth: CGFloat { width(PathTrail.Piece(text: "/", kind: .slash), isLast: false) }
    private var hasPencil: Bool { !isInTab || bounds.width >= Self.leastWithPencil }
    private var pencilRoom: CGFloat { hasPencil ? Self.gap + Self.pencilSide : 0 }
    /// As much before the path, which is at the center also without the pencil. In a tab that is the room of
    /// the button that closes.
    private var leadingRoom: CGFloat { isInTab || showsFile ? 0 : pencilRoom }

    /// For the whole path.
    var naturalWidth: CGFloat { (place?.trail.forms.first.map(width) ?? 0) + fileWidth + leadingRoom + pencilRoom }
    /// What a whole path takes in a tab, with its pencil.
    static func widthInTab(of trail: PathTrail) -> CGFloat {
        measure.place = PanelPlace(trail: trail, file: nil)
        return measure.naturalWidth + gap + pencilSide
    }
    private static let measure = PathLine(isInTab: true)
    /// What it takes of a room: the longest way to write the path that fits there.
    func width(in room: CGFloat) -> CGFloat {
        guard let trail = place?.trail else { return 0 }
        let rest = fileWidth + leadingRoom + pencilRoom
        return min(room, width(fitting(trail, in: room - rest)) + rest)
    }

    private func fitting(_ trail: PathTrail, in room: CGFloat) -> [PathTrail.Piece] { trail.pieces(in: Double(room)) { Double(width($0)) } }

    // MARK: Places

    private func rearrange() {
        arrange()
        needsDisplay = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        let isNew = newSize != frame.size
        super.setFrameSize(newSize)
        if isNew { rearrange() }
    }

    private func arrange() {
        pieces = []
        hovered = nil
        guard let trail = place?.trail, bounds.width > 0 else { return }
        let room = bounds.width - leadingRoom - pencilRoom
        let shown = fitting(trail, in: room - fileWidth), natural = width(shown)
        // A file with a long name leaves the folder its name
        let least = min(natural, 40), tail = min(fileWidth, max(0, room - least)), width = min(natural, max(0, room - tail))
        isCut = shown.count < (trail.forms.first?.count ?? 0) || natural > width || tail < fileWidth
        var x = leadingRoom + ((room - width - tail) / 2).rounded()
        let height = ceil(font(isLast: true).ascender - font(isLast: true).descender) + 1, y = ((bounds.height - height) / 2).rounded()
        for (index, piece) in shown.enumerated() {
            let wide = min(self.width(piece, isLast: isLast(index, of: shown)), max(0, width - (pieces.last.map { $0.area.maxX - pieces[0].area.minX } ?? 0)))
            pieces.append((piece, NSRect(x: x, y: y, width: wide, height: height)))
            x += wide
        }
        fileArea = NSRect(x: x, y: y, width: tail, height: height)
        let pencil = isInTab ? bounds.width - Self.pencilSide : x + tail + Self.gap
        pencilArea = !hasPencil ? .zero : NSRect(x: pencil, y: ((bounds.height - Self.pencilSide) / 2).rounded(), width: Self.pencilSide, height: Self.pencilSide)
        if !isInTab { refreshTips() }
        setAccessibilityLabel(fullText)
        setAccessibilityChildren(isInTab ? nil : accessibilityButtons())
    }

    /// The path and the name of the file, whole.
    var fullText: String {
        guard let place = place else { return "" }
        guard let file = fileText else { return place.trail.text }
        return place.trail.text + (place.trail.text.hasSuffix("/") ? "" : "/") + file
    }

    /// What of the line takes a click at a point of it. The folder on show doesn't, unless an image is
    /// over it.
    func part(at point: NSPoint) -> Part? {
        if hasPencil, pencilArea.insetBy(dx: -2, dy: -2).contains(point) { return .pencil }
        guard isChosen, point.y >= 0, point.y <= bounds.height, let index = pieces.firstIndex(where: { point.x >= $0.area.minX && point.x < $0.area.maxX }) else { return nil }
        return takesClicks(index) ? .piece(index) : nil
    }

    private func takesClicks(_ index: Int) -> Bool {
        switch pieces[index].piece.kind {
        case .slash: return false
        case .dots: return true
        case .folder(let path): return place?.file != nil || path != place?.trail.last.path
        }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        // The card has a picture behind it
        let strong = NSColor.labelColor.withAlphaComponent(isChosen ? 0.9 : 0.72), soft = NSColor.labelColor.withAlphaComponent(showsFile ? 0.75 : 0.58), thin = NSColor.labelColor.withAlphaComponent(showsFile ? 0.5 : 0.36)
        for (index, (piece, area)) in pieces.enumerated() {
            let isLast = isLast(index, of: pieces.map(\.piece)), isHovered = hovered == .piece(index)
            if isHovered { veil(area.insetBy(dx: -3, dy: -1), radius: 4) }
            let color = piece.kind == .slash ? thin : isLast || isHovered ? strong : soft
            write(piece.text, in: piece.kind == .slash ? area.offsetBy(dx: 1.5, dy: 0) : area, font: font(isLast: isLast), color: color, cut: .byTruncatingTail)
        }
        if let file = fileText, fileArea.width > 0 {
            write("/", in: fileArea.offsetBy(dx: 1.5, dy: 0), font: font(isLast: false), color: thin, cut: .byClipping)
            write(file, in: NSRect(x: fileArea.minX + slashWidth, y: fileArea.minY, width: fileArea.width - slashWidth, height: fileArea.height), font: font(isLast: true), color: strong, cut: .byTruncatingMiddle)
        }
        guard showsPencil else { return }
        if hovered == .pencil { veil(pencilArea.insetBy(dx: -1, dy: -1), radius: 9) }
        if let pencil = NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .regular).applying(.init(paletteColors: [hovered == .pencil ? strong : soft]))) {
            pencil.draw(in: NSRect(x: (pencilArea.midX - pencil.size.width / 2).rounded(), y: (pencilArea.midY - pencil.size.height / 2).rounded(), width: pencil.size.width, height: pencil.size.height))
        }
    }

    private func veil(_ area: NSRect, radius: CGFloat) {
        NSColor.labelColor.withAlphaComponent(HoverMark.bare).setFill()
        NSBezierPath(roundedRect: area, xRadius: radius, yRadius: radius).fill()
    }

    private func write(_ text: String, in area: NSRect, font: NSFont, color: NSColor, cut: NSLineBreakMode) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = cut
        // A point more than measured: a text in exactly its width is cut now and then
        (text as NSString).draw(with: NSRect(x: area.minX, y: area.minY, width: area.width + 1, height: area.height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // MARK: Clicks

    func perform(_ part: Part) {
        switch part {
        case .pencil: edit()
        case .piece(let index):
            guard pieces.indices.contains(index) else { return }
            switch pieces[index].piece.kind {
            case .folder(let path): open(path)
            case .dots(let hidden): menu(of: hidden).popUp(positioning: nil, at: NSPoint(x: pieces[index].area.minX - 12, y: bounds.maxY + 4), in: self)
            case .slash: break
            }
        }
    }

    /// The folders that the dots stand for, from the nearest up.
    func menu(of hidden: [PathTrail.Step]) -> NSMenu {
        let menu = NSMenu()
        for step in hidden.reversed() { add(step.name == "~" ? "~/" : step.name, #selector(openItem(_:)), step.path, to: menu) }
        return menu
    }

    private func add(_ title: String, _ action: Selector, _ path: String, to menu: NSMenu) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = path
    }

    override func mouseDown(with event: NSEvent) {
        guard let window = window, let part = part(at: convert(event.locationInWindow, from: nil)) else { return }
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let isOnIt = self.part(at: convert(next.locationInWindow, from: nil)) == part
            hovered = isOnIt ? part : nil
            guard next.type == .leftMouseUp else { continue }
            if isOnIt { perform(part) }
            return
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard case .piece(let index)? = part(at: convert(event.locationInWindow, from: nil)), case .folder(let path) = pieces[index].piece.kind else { return nil }
        let menu = NSMenu()
        add(NSLocalizedString("Open", comment: "打开"), #selector(openItem(_:)), path, to: menu)
        add(NSLocalizedString("Open in New Tab", comment: "在新标签页中打开"), #selector(openItemInNewTab(_:)), path, to: menu)
        menu.addItem(.separator())
        add(NSLocalizedString("Show in Finder", comment: "在Finder中显示"), #selector(showItemInFinder(_:)), path, to: menu)
        add(NSLocalizedString("Copy Path", comment: "复制路径"), #selector(copyPathOfItem(_:)), path, to: menu)
        return menu
    }

    private func path(of sender: Any?) -> String { (sender as? NSMenuItem)?.representedObject as? String ?? "/" }

    @objc private func openItem(_ sender: Any?) { open(path(of: sender)) }

    @objc private func openItemInNewTab(_ sender: Any?) {
        _ = (NSApp.delegate as? AppDelegate)?.createNewWindow(getFileSchemeAbsPath(path(of: sender)), openInBackground: NSEvent.modifierFlags.contains(.command))
    }

    @objc private func showItemInFinder(_ sender: Any?) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path(of: sender))])
    }

    @objc private func copyPathOfItem(_ sender: Any?) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path(of: sender), forType: .string)
    }

    // MARK: Pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self && $0.options.contains(.mouseMoved) }.forEach(removeTrackingArea)
        // In a tab the strip follows the pointer
        guard !isInTab else { return }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { follow(event) }
    override func mouseMoved(with event: NSEvent) { follow(event) }
    override func mouseExited(with event: NSEvent) { leave() }

    private func follow(_ event: NSEvent) {
        isPointerOver = true
        hovered = part(at: convert(event.locationInWindow, from: nil))
    }

    private func leave() {
        isPointerOver = false
        hovered = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { leave() }
    }

    private func refreshTips() {
        removeAllToolTips()
        addToolTip(pencilArea, owner: self, userData: nil)
        for (piece, area) in pieces where isCut || piece.kind != .slash { addToolTip(area, owner: self, userData: nil) }
        if isCut, fileArea.width > 0 { addToolTip(fileArea, owner: self, userData: nil) }
    }

    /// What to say of the part under the pointer: the whole path, where some of it is missing.
    func tip(at point: NSPoint) -> String {
        switch part(at: point) {
        case .pencil?: return Self.editTitle
        case .piece(let index)?: if case .dots = pieces[index].piece.kind { return Self.dotsTitle }
        case nil: break
        }
        return isCut ? fullText : ""
    }

    @objc func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String { tip(at: point) }

    // MARK: Accessibility

    private final class PathButton: NSAccessibilityElement {
        var press: () -> Void = {}
        override func accessibilityPerformPress() -> Bool {
            press()
            return true
        }
    }

    private func accessibilityButtons() -> [Any] {
        func button(_ title: String, _ area: NSRect, _ part: Part) -> PathButton {
            let button = PathButton()
            button.setAccessibilityRole(.button)
            button.setAccessibilityLabel(title)
            button.setAccessibilityParent(self)
            button.setAccessibilityFrameInParentSpace(area)
            button.press = { [weak self] in self?.perform(part) }
            return button
        }
        let folders = pieces.indices.filter(takesClicks).map { index -> PathButton in
            let piece = pieces[index].piece
            if case .dots = piece.kind { return button(Self.dotsTitle, pieces[index].area, .piece(index)) }
            return button(piece.text, pieces[index].area, .piece(index))
        }
        return folders + [button(Self.editTitle, pencilArea, .pencil)]
    }
}

// MARK: - The card

/// Over a tab that has the name of a file, or a path cut short, where the pointer rests: the whole path,
/// with the folders to click and the pencil.
final class PathCard: NSVisualEffectView {
    let line = PathLine(size: 12, showsFile: true)
    /// The tab it is about.
    private(set) weak var panel: NSWindow?
    private static let height: CGFloat = 30, margin: CGFloat = 12
    /// On the dark theme the material is as dark as the thumbnails behind it: a veil sets the card apart.
    private let veil = CALayer()

    init() {
        super.init(frame: .zero)
        material = .menu
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        addSubview(line)
        line.wantsLayer = true
        veil.zPosition = -1
        layer?.addSublayer(veil)
        paint()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func updateLayer() {
        super.updateLayer()
        paint()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paint()
    }

    private func paint() {
        let isDark = effectiveAppearance.isDark
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        veil.backgroundColor = NSColor(white: 1, alpha: isDark ? 0.14 : 0).cgColor
        layer?.borderColor = NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.2 : 0.12).cgColor
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        veil.frame = bounds
        CATransaction.commit()
    }

    /// Over a tab, as wide as the path asks, within the window.
    func show(_ place: PanelPlace, of panel: NSWindow, over tab: NSRect, in root: NSView) {
        self.panel = panel
        line.place = place
        let width = ceil(min(line.width(in: root.bounds.width - 16 - 2 * Self.margin) + 2 * Self.margin, root.bounds.width - 16))
        frame = NSRect(x: min(max(8, tab.midX - width / 2), root.bounds.width - 8 - width).rounded(), y: (tab.maxY + 6).rounded(), width: width, height: Self.height)
        line.frame = NSRect(x: Self.margin, y: 0, width: width - 2 * Self.margin, height: Self.height)
        if superview !== root { root.addSubview(self, positioned: .above, relativeTo: nil) }
    }
}
