//
//  ImageSummary.swift
//  Nami
//
//  The info bar, as in DIV and in Aomidori: the button that goes from the physical to the logical
//  pixels and back, format, file size and dimensions, next to the zoom of the status bar under the
//  large image (ImageStatusBar.swift).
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

    /// `size` as readableFileSize gives it: a number, a space and its unit.
    func show(format: String, size: String?, dimensions: String?) {
        self.format.attributedStringValue = Self.text(bold: format)
        let split = size?.lastIndex { $0.isWhitespace }
        self.size.attributedStringValue = size.map { size in
            split.map { Self.text(String(size[...$0]), bold: String(size[size.index(after: $0)...])) } ?? Self.text(size)
        } ?? NSAttributedString()
        self.dimensions.attributedStringValue = Self.text(dimensions ?? "")
        needsLayout = true
    }

    /// A label with attributes keeps the colors of the theme it was drawn in.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        for label in labels { label.attributedStringValue = NSAttributedString(attributedString: label.attributedStringValue) }
    }

    private static func text(_ regular: String = "", bold: String = "") -> NSAttributedString {
        let text = NSMutableAttributedString(string: regular, attributes: [.font: Self.regular, .foregroundColor: NSColor.labelColor])
        text.append(NSAttributedString(string: bold, attributes: [.font: Self.bold, .foregroundColor: NSColor.labelColor]))
        return text
    }

    /// Everything on show, for the checks.
    var shownText: String {
        labels.filter { !$0.isHidden }.map(\.stringValue).joined(separator: " | ")
    }

    /// From the right edge, next to the zoom, leftwards. Where there is no room for everything, the
    /// file size goes first.
    override func layout() {
        super.layout()
        let button = pixelsButton.isHidden ? 0 : PixelsButton.side + Self.gap
        var shown = labels.filter { !$0.stringValue.isEmpty }
        func whole() -> CGFloat { button + shown.reduce(0) { $0 + width(of: $1) } + Self.gap * CGFloat(max(shown.count - 1, 0)) }
        for label in [size, format, dimensions] where whole() > bounds.width { shown.removeAll { $0 === label } }

        var x = bounds.width - whole()
        pixelsButton.frame = NSRect(x: max(x, 0).rounded(), y: (bounds.midY - PixelsButton.side / 2).rounded(), width: PixelsButton.side, height: PixelsButton.side)
        x += button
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
