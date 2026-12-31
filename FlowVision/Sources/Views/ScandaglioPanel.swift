//
//  ScandaglioPanel.swift
//  Nami
//
//  Scandaglio: the panel that shows a ScandaglioInfo as AIV shows it. Each row has the label on
//  the left (secondary text, one line) and the value on the right, aligned to the edge and
//  wrapping when needed, with a faint rule between rows. The file name sits at the bottom in an
//  accent pill of up to three lines, cut in the middle with the extension kept and in bold.
//  Clicking a value copies it; clicking the pill copies the name.
//

import Cocoa

enum ScandaglioStyle {
    /// In its own window, with the system colors.
    case window
    /// Over the large image, white on dark frosted glass.
    case overlay

    /// Labels and headings. Over the glass they keep 4.5:1 even on a white image.
    var secondaryText: NSColor {
        self == .window ? .secondaryLabelColor : NSColor.white.withAlphaComponent(ScandaglioGlass.secondaryTextAlpha)
    }
}

/// The dark tint over the blurred image. With the material counted as if it let a white image
/// through untouched, the title and the values reach 6.2:1 and the labels 4.7:1
/// (Tests/run_viewer_checks.py); the material only darkens it further.
enum ScandaglioGlass {
    static let tintAlpha: CGFloat = 0.62
    static let secondaryTextAlpha: CGFloat = 0.8
}

final class ScandaglioPanel: NSView {

    static let contentWidth: CGFloat = 292
    static let inset: CGFloat = 14

    let style: ScandaglioStyle
    private let stack = NSStackView()
    private let rowsStack = NSStackView()
    private let pill: ScandaglioNamePill
    private var titleField: NSTextField?
    private let moreButton = NSButton(title: "", target: nil, action: nil)
    private let extrasStack = NSStackView()
    private var info: ScandaglioInfo?
    private var extrasLoading: URL?

    /// Called when the panel changes height on its own (more or fewer fields), so a window can follow.
    var onLayoutChange: (() -> Void)?
    /// The view that holds the panel over the large image. It shows when the panel is on, which is
    /// the user's choice, and has room, which is not and leaves that choice alone.
    weak var host: NSView?

    override var isHidden: Bool {
        didSet { updateHost() }
    }

    /// Whether the large view is big enough for the panel.
    var hasRoom = true {
        didSet { if hasRoom != oldValue { updateHost() } }
    }

    private func updateHost() {
        host?.isHidden = isHidden || !hasRoom
    }

    /// The panel without the extended fields, which scroll when they do not fit.
    private(set) var leastHeight: CGFloat = 0
    /// Called when `leastHeight` changes with the file on show.
    var onLeastHeightChange: (() -> Void)?

    private func measure() {
        guard style == .overlay else { return }
        var height = fittingSize.height
        if !extrasStack.isHidden {
            height -= extrasStack.fittingSize.height + stack.customSpacing(after: extrasStack)
        }
        guard height != leastHeight else { return }
        leastHeight = height
        onLeastHeightChange?()
    }

    private static let extendedKey = "ScandaglioExtended"
    private static let extendedChanged = Notification.Name("ScandaglioExtendedChanged")

    /// More or fewer fields over the large image, kept across launches.
    static var isExtended: Bool {
        get { UserDefaults.standard.bool(forKey: extendedKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: extendedKey)
            NotificationCenter.default.post(name: extendedChanged, object: nil)
        }
    }

    /// A window opens with every field, and its button changes that window alone.
    private var windowHasEveryField = true

    private var hasEveryField: Bool { style == .overlay ? Self.isExtended : windowHasEveryField }

    private var loadedKey: String?
    private var ticket = 0
    private let ticketLock = NSLock()
    private static let queue = DispatchQueue(label: "Nami.Scandaglio", qos: .userInitiated)

    init(style: ScandaglioStyle) {
        self.style = style
        self.pill = ScandaglioNamePill(room: Self.contentWidth)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        if style == .overlay {
            wantsLayer = true
            layer?.backgroundColor = NSColor.black.withAlphaComponent(ScandaglioGlass.tintAlpha).cgColor
            layer?.cornerRadius = 12
        }

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 0

        if style == .overlay {
            let title = NSTextField(labelWithString: ScandaglioText.information)
            title.font = .systemFont(ofSize: 13, weight: .semibold)
            title.textColor = .white
            stack.addArrangedSubview(title)
            stack.setCustomSpacing(6, after: title)
            titleField = title
        }
        stack.addArrangedSubview(rowsStack)
        stack.setCustomSpacing(6, after: rowsStack)
        moreButton.isBordered = false
        moreButton.imagePosition = .imageTrailing
        moreButton.focusRingType = .none
        moreButton.target = self
        moreButton.action = #selector(toggleExtended)
        stack.addArrangedSubview(moreButton)
        stack.setCustomSpacing(10, after: moreButton)
        extrasStack.orientation = .vertical
        extrasStack.alignment = .leading
        extrasStack.spacing = 0
        stack.addArrangedSubview(extrasStack)
        stack.setCustomSpacing(12, after: extrasStack)
        stack.addArrangedSubview(pill)
        addSubview(stack)
        if style == .overlay {
            NotificationCenter.default.addObserver(self, selector: #selector(extendedDidChange), name: Self.extendedChanged, object: nil)
        }

        let inset = Self.inset
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            stack.widthAnchor.constraint(equalToConstant: Self.contentWidth),
            rowsStack.widthAnchor.constraint(equalTo: stack.widthAnchor),
            moreButton.centerXAnchor.constraint(equalTo: stack.centerXAnchor),
            extrasStack.widthAnchor.constraint(equalTo: stack.widthAnchor),
            pill.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        applyExtended()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    func show(_ info: ScandaglioInfo) {
        for view in rowsStack.arrangedSubviews {
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for (at, row) in info.rows.enumerated() {
            if at > 0 {
                let rule = ScandaglioRule(style: style)
                rowsStack.addArrangedSubview(rule)
                rule.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
            }
            let view = ScandaglioRowView(row: row, style: style, width: Self.contentWidth)
            rowsStack.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
        }
        pill.name = info.name
        self.info = info
        buildExtras(info.extras ?? [])
        applyExtended()
        invalidateIntrinsicContentSize()
        measure()
    }

    // MARK: More fields

    @objc private func toggleExtended() {
        guard style == .window else { return Self.isExtended.toggle() }
        windowHasEveryField.toggle()
        extendedDidChange()
    }

    @objc private func extendedDidChange() {
        applyExtended()
        onLayoutChange?()
    }

    private func applyExtended() {
        let on = hasEveryField
        let title = on ? ScandaglioText.showFewerFields : ScandaglioText.showMoreFields
        moreButton.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: style == .window ? NSColor.controlAccentColor : NSColor.white,
        ])
        moreButton.image = NSImage(systemSymbolName: on ? "chevron.up" : "chevron.down", accessibilityDescription: nil)
        moreButton.contentTintColor = style == .window ? .controlAccentColor : .white
        moreButton.isHidden = info == nil
        extrasStack.isHidden = !on
        if on, let info, info.extras == nil, extrasLoading != info.url {
            loadExtras(info.url)
        }
    }

    /// Reads the extended information of the file on screen, off the main thread.
    private func loadExtras(_ url: URL) {
        extrasLoading = url
        Self.queue.async { [weak self] in
            let extras = ScandaglioReader.extras(url: url)
            DispatchQueue.main.async {
                guard let self, self.extrasLoading == url else { return }
                self.extrasLoading = nil
                guard self.info?.url == url else { return }
                self.info?.extras = extras
                self.buildExtras(extras)
                self.onLayoutChange?()
            }
        }
    }

    private func buildExtras(_ extras: [ScandaglioExtra]) {
        for view in extrasStack.arrangedSubviews {
            extrasStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        var afterRow = false
        func add(_ view: NSView, spaceBefore: CGFloat = 0) {
            if spaceBefore > 0, let last = extrasStack.arrangedSubviews.last {
                extrasStack.setCustomSpacing(spaceBefore, after: last)
            }
            extrasStack.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: extrasStack.widthAnchor).isActive = true
        }
        func rule() {
            if afterRow { add(ScandaglioRule(style: style)) }
        }
        for item in extras {
            switch item {
            case .row(let row):
                rule()
                add(ScandaglioRowView(row: row, style: style, width: Self.contentWidth))
                afterRow = true
            case .location(let latitude, let longitude):
                rule()
                add(ScandaglioLocationRow(latitude: latitude, longitude: longitude, style: style))
                afterRow = true
            case .heading(let title):
                let label = NSTextField(labelWithString: title.uppercased())
                label.font = .systemFont(ofSize: 10, weight: .semibold)
                label.textColor = style.secondaryText
                label.translatesAutoresizingMaskIntoConstraints = false
                add(label, spaceBefore: 12)
                extrasStack.setCustomSpacing(2, after: label)
                afterRow = false
            case .block(let title, let text):
                // The collapsible block of Nami's info window, as it was.
                let section = FileInfoSectionView(section: FileInfoSection(
                    title: title, kind: .textBlock(text, monospace: true), collapsible: true, initiallyCollapsed: true))
                add(section, spaceBefore: 12)
                afterRow = false
            }
        }
    }

    /// Reads `url` off the main thread and shows it; the same unchanged file is not read again,
    /// and a read that a newer one has overtaken is dropped.
    func load(url: URL?) {
        guard let url, url.isFileURL else { return }
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let key = "\(url.path)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(values?.fileSize ?? -1)"
        if key == loadedKey { return }
        let extended = hasEveryField
        loadedKey = key
        ticketLock.lock()
        ticket += 1
        let mine = ticket
        ticketLock.unlock()
        Self.queue.async { [weak self] in
            guard let self, self.isCurrent(mine) else { return }
            let info = ScandaglioReader.read(url: url, extended: extended)
            DispatchQueue.main.async {
                if self.isCurrent(mine) { self.show(info) }
            }
        }
    }

    private func isCurrent(_ value: Int) -> Bool {
        ticketLock.lock()
        defer { ticketLock.unlock() }
        return value == ticket
    }

    // Over the large image the card keeps its clicks, so they do not reach the image below.
    override func mouseDown(with event: NSEvent) { if style == .window { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) { if style == .window { super.mouseUp(with: event) } }
    override func mouseDragged(with event: NSEvent) { if style == .window { super.mouseDragged(with: event) } }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Copies `text` and confirms it with a toast in the active window.
    static func copy(_ text: String, notice: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        Toast.shared.show(notice, symbol: "doc.on.doc")
    }

    /// A path that wraps only between one folder and the next: a zero-width space after each
    /// slash, a word joiner between the other characters.
    static func pathBreaks(_ path: String) -> String {
        var out = ""
        let chars = Array(path)
        for (at, c) in chars.enumerated() {
            out.append(c)
            guard at + 1 < chars.count else { break }
            if c == "/" && at > 0 {
                out.append("\u{200B}")
            } else if chars[at + 1] != "/" {
                out.append("\u{2060}")
            }
        }
        return out
    }
}

// MARK: - Row

private final class ScandaglioRowView: NSView {

    init(row: ScandaglioRow, style: ScandaglioStyle, width: CGFloat) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: row.label)
        label.font = .systemFont(ofSize: 11)
        label.textColor = style.secondaryText
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        let gap: CGFloat = 10
        let font = NSFont.systemFont(ofSize: 13)
        let room = max(60, width - ceil(label.intrinsicContentSize.width) - gap)
        var text = row.value
        // The detail goes in parentheses only when the whole row stays on one line
        if let detail = row.detail {
            let full = "\(row.value) (\(detail))"
            if ceil(NSAttributedString(string: full, attributes: [.font: font]).size().width) + 4 <= room { text = full }
        }
        let value = ScandaglioValueField(wrappingLabelWithString: row.isPath ? ScandaglioPanel.pathBreaks(text) : text)
        value.copyText = text
        value.font = font
        value.textColor = style == .window ? .labelColor : .white
        value.alignment = .right
        value.lineBreakMode = .byWordWrapping
        value.maximumNumberOfLines = 0
        value.isSelectable = false
        value.translatesAutoresizingMaskIntoConstraints = false
        value.preferredMaxLayoutWidth = room
        value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        value.setAccessibilityLabel(row.label)
        value.setAccessibilityValue(text)

        addSubview(label)
        addSubview(value)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            value.trailingAnchor.constraint(equalTo: trailingAnchor),
            value.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: gap),
            value.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            value.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            label.firstBaselineAnchor.constraint(equalTo: value.firstBaselineAnchor),
            label.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 5),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }
}

/// The place of a photo: the button opens the coordinates in Maps, as the old EXIF overlay did.
private final class ScandaglioLocationRow: NSView {
    private let latitude: Double
    private let longitude: Double

    init(latitude: Double, longitude: Double, style: ScandaglioStyle) {
        self.latitude = latitude
        self.longitude = longitude
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let label = NSTextField(labelWithString: NSLocalizedString("Location", comment: "位置"))
        label.font = .systemFont(ofSize: 11)
        label.textColor = style.secondaryText
        label.translatesAutoresizingMaskIntoConstraints = false
        let button = NSButton(title: NSLocalizedString("Open in Map", comment: "在地图中打开"), target: self, action: #selector(openInMap))
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        button.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        addSubview(button)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            button.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    @objc private func openInMap() {
        if let url = URL(string: "http://maps.apple.com/?q=\(latitude),\(longitude)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// A value that copies itself on click, without a highlight: it is a table to read.
private final class ScandaglioValueField: NSTextField, HoverMarking {
    var copyText = ""

    func hoverMark(at point: NSPoint) -> HoverMark? {
        HoverMark(view: self, area: bounds.insetBy(dx: -5, dy: -2), radius: 5, ink: textColor?.withAlphaComponent(1) ?? .labelColor)
    }

    override func mouseDown(with event: NSEvent) {
        ScandaglioPanel.copy(copyText, notice: ScandaglioText.valueCopied)
    }
    override func mouseUp(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func accessibilityPerformPress() -> Bool {
        ScandaglioPanel.copy(copyText, notice: ScandaglioText.valueCopied)
        return true
    }
}

/// The rule between two rows, fainter than a separator.
private final class ScandaglioRule: NSView {
    private let style: ScandaglioStyle

    init(style: ScandaglioStyle) {
        self.style = style
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        heightAnchor.constraint(equalToConstant: 1).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = style == .window
            ? NSColor.separatorColor.withAlphaComponent(0.55).cgColor
            : NSColor.white.withAlphaComponent(0.15).cgColor
    }
}

// MARK: - Name pill

private final class ScandaglioNamePill: NSView, HoverMarking {

    private static let lines = 3
    private static let sidePad: CGFloat = 16
    private static let topPad: CGFloat = 7
    private let field = NSTextField(wrappingLabelWithString: "")
    private let room: CGFloat

    var name = "" {
        didSet {
            field.attributedStringValue = Self.fitted(name, room: room - Self.sidePad * 2)
            setAccessibilityLabel(name)
        }
    }

    init(room: CGFloat) {
        self.room = room
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        field.translatesAutoresizingMaskIntoConstraints = false
        field.isSelectable = false
        field.maximumNumberOfLines = Self.lines
        field.lineBreakMode = .byWordWrapping
        field.alignment = .center
        field.preferredMaxLayoutWidth = room - Self.sidePad * 2
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.sidePad),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.sidePad),
            field.topAnchor.constraint(equalTo: topAnchor, constant: Self.topPad),
            field.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.topPad),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        layer?.cornerRadius = bounds.height / 2
    }
    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
    }

    func hoverMark(at point: NSPoint) -> HoverMark? {
        HoverMark(view: self, area: bounds, radius: bounds.height / 2, strength: HoverMark.prominent, ink: .white)
    }

    override func mouseDown(with event: NSEvent) { ScandaglioPanel.copy(name, notice: ScandaglioText.nameCopied) }
    override func mouseUp(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func accessibilityPerformPress() -> Bool {
        ScandaglioPanel.copy(name, notice: ScandaglioText.nameCopied)
        return true
    }

    /// The name in up to three lines, as AIV fits it: first the whole name at full size, then a
    /// little smaller and tighter (down to 80%), then cut in the middle with '... ' before the
    /// extension, which stays whole and bold.
    static func fitted(_ name: String, room: CGFloat) -> NSAttributedString {
        let dot = name.lastIndex(of: ".")
        let hasExt = dot != nil && dot != name.startIndex
        let body = hasExt ? String(name[..<dot!]) : name
        // Word joiners keep the extension in one piece; a zero-width space before it lets the line break there.
        let ext = hasExt ? String(name[dot!...]).map(String.init).joined(separator: "\u{2060}") : ""

        func compose(_ head: String, scale: CGFloat, tight: Bool) -> NSAttributedString {
            let size = 14 * scale
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byWordWrapping
            var base: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: size, weight: .medium),
                .foregroundColor: NSColor.white,
                .paragraphStyle: paragraph,
            ]
            if tight { base[.kern] = -0.02 * size }
            let text = NSMutableAttributedString(string: head, attributes: base)
            if !ext.isEmpty {
                text.append(NSAttributedString(string: "\u{200B}", attributes: base))
                var bold = base
                bold[.font] = NSFont.systemFont(ofSize: size, weight: .black)
                text.append(NSAttributedString(string: ext, attributes: bold))
            }
            return text
        }

        let cell = NSTextFieldCell(textCell: "")
        cell.wraps = true
        cell.lineBreakMode = .byWordWrapping
        func height(_ text: NSAttributedString) -> CGFloat {
            cell.attributedStringValue = text
            return cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: room, height: 10_000)).height
        }
        func fits(_ text: NSAttributedString, scale: CGFloat) -> Bool {
            let font = NSFont.systemFont(ofSize: 14 * scale, weight: .black)
            let line = NSLayoutManager().defaultLineHeight(for: font)
            let one = height(NSAttributedString(string: "Ag", attributes: [.font: font]))
            return height(text) <= one + line * CGFloat(lines - 1) + 0.5
        }

        let steps: [(CGFloat, Bool)] = [(1, false)] + stride(from: 1.0, through: 0.799, by: -0.05).map { (CGFloat($0), true) }
        for (scale, tight) in steps {
            let whole = compose(body, scale: scale, tight: tight)
            if fits(whole, scale: scale) { return whole }
        }
        let chars = Array(body)
        var low = 0, high = chars.count
        while low < high {
            let mid = (low + high + 1) / 2
            if fits(compose(String(chars.prefix(mid)) + "... ", scale: 1, tight: false), scale: 1) { low = mid } else { high = mid - 1 }
        }
        return compose(String(chars.prefix(low)) + "... ", scale: 1, tight: false)
    }
}
