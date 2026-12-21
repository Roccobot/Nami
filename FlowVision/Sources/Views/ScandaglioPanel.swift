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
    /// Over the large image, white on a dark translucent card.
    case overlay
}

final class ScandaglioPanel: NSView {

    static let contentWidth: CGFloat = 292
    static let inset: CGFloat = 14

    let style: ScandaglioStyle
    private let stack = NSStackView()
    private let rowsStack = NSStackView()
    private let pill: ScandaglioNamePill
    private var titleField: NSTextField?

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
            layer?.backgroundColor = NSColor.black.withAlphaComponent(0.55).cgColor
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
        stack.setCustomSpacing(12, after: rowsStack)
        stack.addArrangedSubview(pill)
        addSubview(stack)

        let inset = Self.inset
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            stack.widthAnchor.constraint(equalToConstant: Self.contentWidth),
            rowsStack.widthAnchor.constraint(equalTo: stack.widthAnchor),
            pill.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
    }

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
        invalidateIntrinsicContentSize()
    }

    /// Reads `url` off the main thread and shows it; the same unchanged file is not read again,
    /// and a read that a newer one has overtaken is dropped.
    func load(url: URL?) {
        guard let url, url.isFileURL else { return }
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let key = "\(url.path)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(values?.fileSize ?? -1)"
        if key == loadedKey { return }
        loadedKey = key
        ticketLock.lock()
        ticket += 1
        let mine = ticket
        ticketLock.unlock()
        Self.queue.async { [weak self] in
            guard let self, self.isCurrent(mine) else { return }
            let info = ScandaglioReader.read(url: url)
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
        label.textColor = style == .window ? .secondaryLabelColor : NSColor.white.withAlphaComponent(0.65)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        let gap: CGFloat = 10
        let value = ScandaglioValueField(wrappingLabelWithString: row.isPath ? ScandaglioPanel.pathBreaks(row.value) : row.value)
        value.copyText = row.value
        value.font = .systemFont(ofSize: 13)
        value.textColor = style == .window ? .labelColor : .white
        value.alignment = .right
        value.lineBreakMode = .byWordWrapping
        value.maximumNumberOfLines = 0
        value.isSelectable = false
        value.translatesAutoresizingMaskIntoConstraints = false
        value.preferredMaxLayoutWidth = max(60, width - ceil(label.intrinsicContentSize.width) - gap)
        value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        value.setAccessibilityLabel(row.label)
        value.setAccessibilityValue(row.value)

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

/// A value that copies itself on click, without a highlight: it is a table to read.
private final class ScandaglioValueField: NSTextField {
    var copyText = ""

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

private final class ScandaglioNamePill: NSView {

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
