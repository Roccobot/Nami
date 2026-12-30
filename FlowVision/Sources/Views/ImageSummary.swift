//
//  ImageSummary.swift
//  Nami
//
//  The info bar, as in DIV and in Aomidori: the button that goes from the physical to the logical
//  pixels and back, format, file size and dimensions. It is the right part of the status bar under
//  the large image (ImageStatusBar.swift), next to the zoom.
//

import Cocoa

final class ImageSummaryView: NSView {
    private static let gap: CGFloat = 14
    static let regular = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    static let bold = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold)

    let pixelsButton = PixelsButton()
    private let format = ImageSummaryView.makeLabel()
    private let size = ImageSummaryView.makeLabel()
    private let dimensions = ImageSummaryView.makeLabel()
    private var labels: [NSTextField] { [format, size, dimensions] }
    /// The fields in the order they go where there is no room for everything.
    private var droppable: [NSTextField] { [size, format, dimensions] }
    static let droppableCount = 3

    override init(frame: NSRect) {
        super.init(frame: frame)
        ([pixelsButton] + labels).forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func makeLabel() -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byClipping
        return label
    }

    /// The name of a format as people write it: the extension of the file, and JPG for its longer form.
    static func formatName(_ fileExtension: String) -> String {
        let name = fileExtension.uppercased()
        return name == "JPEG" ? "JPG" : name
    }

    /// `size` as readableFileSize gives it: a number, a space and its unit. The dimensions are in
    /// pixels, with their proportions: 6000×4000 px (3:2). Each with its tooltip.
    func show(format: String, size: (text: String, help: String)?, dimensions: (text: String, ratio: String, help: String)?) {
        self.format.attributedStringValue = Self.text((format, true))
        let split = size?.text.lastIndex { $0.isWhitespace }
        self.size.attributedStringValue = size.map { size in
            split.map { Self.text((String(size.text[...$0]), false), (String(size.text[size.text.index(after: $0)...]), true)) } ?? Self.text((size.text, false))
        } ?? NSAttributedString()
        self.size.toolTip = size?.help
        self.dimensions.attributedStringValue = dimensions.map { Self.text(($0.text + "\u{A0}", false), ("px", true), (" (\($0.ratio))", false)) } ?? NSAttributedString()
        self.dimensions.toolTip = dimensions?.help
        needsLayout = true
    }

    /// A label with attributes keeps the colors of the theme it was drawn in.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        for label in labels { label.attributedStringValue = NSAttributedString(attributedString: label.attributedStringValue) }
    }

    private static func text(_ pieces: (text: String, isBold: Bool)...) -> NSAttributedString {
        let text = NSMutableAttributedString()
        for piece in pieces {
            text.append(NSAttributedString(string: piece.text, attributes: [.font: piece.isBold ? bold : regular, .foregroundColor: NSColor.labelColor]))
        }
        return text
    }

    /// Everything on show, for the checks.
    var shownText: String {
        labels.filter { !$0.isHidden }.map(\.stringValue).joined(separator: " | ")
    }

    /// The room it takes once the first `count` of the fields that can go are gone.
    func width(dropping count: Int) -> CGFloat {
        let gone = droppable.prefix(count)
        return width(of: labels.filter { label in !label.stringValue.isEmpty && !gone.contains { $0 === label } })
    }

    private func width(of shown: [NSTextField]) -> CGFloat {
        let widths = (pixelsButton.isHidden ? [] : [PixelsButton.side]) + shown.map(width(of:))
        return widths.reduce(0, +) + Self.gap * CGFloat(max(widths.count - 1, 0))
    }

    /// From the right edge, next to the zoom, leftwards.
    override func layout() {
        super.layout()
        var shown = labels.filter { !$0.stringValue.isEmpty }
        for label in droppable where width(of: shown) > bounds.width { shown.removeAll { $0 === label } }

        var x = bounds.width - width(of: shown)
        pixelsButton.frame = NSRect(x: max(x, 0).rounded(), y: (bounds.midY - PixelsButton.side / 2).rounded(), width: PixelsButton.side, height: PixelsButton.side)
        x += pixelsButton.isHidden ? 0 : PixelsButton.side + Self.gap
        for label in labels {
            label.isHidden = !shown.contains { $0 === label }
            guard !label.isHidden else { continue }
            let height = ceil(label.intrinsicContentSize.height)
            label.frame = NSRect(x: x.rounded(), y: (bounds.midY - height / 2).rounded(), width: width(of: label), height: height)
            x += width(of: label) + Self.gap
        }
    }

    /// The cell adds 2 points on each side, which intrinsicContentSize leaves out.
    private func width(of label: NSTextField) -> CGFloat {
        ceil(label.cell?.cellSize.width ?? label.intrinsicContentSize.width + 4)
    }
}

/// A round button with a square, its right half full: ◨.
final class PixelsButton: NSButton {
    static let side: CGFloat = 16
    private static let squareSide: CGFloat = 8
    private var isUnderPointer = false { didSet { needsDisplay = true } }
    private var pointerArea: NSTrackingArea?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        title = ""
        isBordered = false
        setButtonType(.momentaryChange)
        refusesFirstResponder = true
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: ViewerOptions.changed, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func refresh() {
        toolTip = ViewerOptions.usesLogicalPixels
            ? NSLocalizedString("Logical pixels: at 100% the image is larger on high-density ('Retina') displays. Click to go back to physical pixels.", comment: "Info bar: tooltip of the '◨' button while it uses logical pixels")
            : NSLocalizedString("Physical pixels: at 100% a pixel of the image matches a pixel of the display. Click to use logical pixels.", comment: "Info bar: tooltip of the '◨' button while it uses physical pixels")
        cell?.setAccessibilityLabel(ViewerOptions.usesLogicalPixels ? ViewerOptions.logicalPixels : ViewerOptions.physicalPixels)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerArea { removeTrackingArea(pointerArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self)
        addTrackingArea(area)
        pointerArea = area
    }

    override func mouseEntered(with event: NSEvent) { isUnderPointer = true }
    override func mouseExited(with event: NSEvent) { isUnderPointer = false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.32 : isUnderPointer ? 0.24 : 0.12).setFill()
        NSBezierPath(ovalIn: bounds).fill()
        let square = NSRect(x: bounds.midX - Self.squareSide / 2, y: bounds.midY - Self.squareSide / 2, width: Self.squareSide, height: Self.squareSide)
        NSColor.labelColor.withAlphaComponent(0.75).set()
        square.frame(withWidth: 1)
        NSRect(x: square.midX, y: square.minY + 1, width: square.width / 2 - 1, height: square.height - 2).fill()
    }
}
