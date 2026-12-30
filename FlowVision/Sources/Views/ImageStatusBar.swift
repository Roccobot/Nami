//
//  ImageStatusBar.swift
//  Nami
//
//  The bar at the bottom of the large image: position in the folder, name, file size,
//  dimensions and print size on the left; pointer coordinates and a continuous zoom slider on
//  the right. It is there while an image or a video is open in the large view, unless the option
//  in the Viewer settings hides it; the same option can reduce it to the zoom and, on its left,
//  the little that DIV and Aomidori show (ImageSummary.swift). The key B goes through the three.
//

import Cocoa
import ImageIO

/// Status bar under the large image.
///
/// It lives inside the large image background effect view, which is shown, hidden and faded
/// together with the large image view wherever that happens, so the bar follows it with no
/// extra code. `ViewController.setupImageStatusBar()` shortens the large image view by
/// `height`, so the image is laid out above the bar and never under it.
final class ImageStatusBar: NSVisualEffectView {

    static let height: CGFloat = 26

    /// The lower limit of `LargeImageView.isExceedZoomLimit`: half of the actual size or a longer
    /// side of 200 points, whichever is smaller. The upper one is `LargeImageView.maxZoomRatio`.
    static let minZoomLongSide: CGFloat = 200

    /// How close to a rest of the zoom the knob has to be, in points, to stop there.
    private static let restReach = 3.0

    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)

    private let margin: CGFloat = 10
    private let spacing: CGFloat = 16
    private let sliderGap: CGFloat = 6
    private let sliderPreferredWidth: CGFloat = 140
    private let sliderMinWidth: CGFloat = 60
    private let nameMinWidth: CGFloat = 60
    /// The name keeps up to this width before the less important fields give way
    private let nameKeptWidth: CGFloat = 240

    private weak var largeImageView: LargeImageView?
    private var pointerTrackingArea: NSTrackingArea?
    private var isPointerInsideImage = false
    private var isApplyingSliderZoom = false
    private var regenerateTimer: Timer?

    private let separator = NSBox()
    private let positionLabel = ImageStatusBar.makeLabel()
    private let nameLabel = ImageStatusBar.makeLabel(primary: true)
    private let sizeLabel = ImageStatusBar.makeLabel()
    private let dimensionsLabel = ImageStatusBar.makeLabel()
    private let printLabel = ImageStatusBar.makeLabel()
    private let coordinatesLabel = ImageStatusBar.makeLabel()
    private let zoomLabel = ImageStatusBar.makeLabel()
    private let zoomSlider = NSSlider()
    let summary = ImageSummaryView()

    /// Left fields in display order
    private var leftLabels: [NSTextField] {
        [positionLabel, nameLabel, sizeLabel, dimensionsLabel, printLabel]
    }

    /// Left fields in the order they give way when the bar is too narrow (the name never does)
    private var droppableLabels: [NSTextField] {
        [printLabel, sizeLabel, positionLabel, dimensionsLabel]
    }

    // The file on show
    private var fileKey = ""
    private var fileURL: URL?
    private var isVideo = false
    private var hasZoom = false
    private var pixelSize: NSSize?
    private var userRotation = 0
    private var properties: [String: Any]?
    private var fileBytes: Int?
    private var detailsRequestedKey = ""
    private var coordinatesReservedWidth: CGFloat = 0

    /// The digits of the highest percentage the image can reach: the label always has room for it.
    private var zoomDigits = 4 {
        didSet {
            guard zoomDigits != oldValue else { return }
            layoutFields()
        }
    }
    private var zoomLabelWidth: CGFloat {
        Self.textWidth(String(repeating: "0", count: zoomDigits) + "%", font: zoomLabel.font ?? Self.font)
    }

    private lazy var decimalFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale.current
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        regenerateTimer?.invalidate()
        if let area = pointerTrackingArea {
            largeImageView?.imageView?.removeTrackingArea(area)
        }
    }

    private func commonInit() {
        material = .titlebar
        blendingMode = .withinWindow
        state = .followsWindowActiveState

        separator.boxType = .separator
        addSubview(separator)

        for label in leftLabels + [coordinatesLabel, zoomLabel] {
            addSubview(label)
        }
        nameLabel.lineBreakMode = .byTruncatingMiddle
        coordinatesLabel.alignment = .right
        zoomLabel.alignment = .right

        zoomSlider.controlSize = .small
        zoomSlider.isContinuous = true
        // Arrow keys keep browsing images instead of moving the knob
        zoomSlider.refusesFirstResponder = true
        zoomSlider.target = self
        zoomSlider.action = #selector(zoomSliderChanged(_:))
        setZoomHelp()
        addSubview(zoomSlider)

        summary.pixelsButton.target = self
        summary.pixelsButton.action = #selector(pixelsClicked(_:))
        addSubview(summary)
        isHidden = ViewerOptions.statusBar == .none
        NotificationCenter.default.addObserver(self, selector: #selector(optionsDidChange(_:)), name: ViewerOptions.changed, object: nil)

        layoutFields()
    }

    /// The bar changes, comes or goes, and leaves its room to the image or takes it back.
    @objc private func optionsDidChange(_ notification: Notification) {
        isHidden = ViewerOptions.statusBar == .none
        layoutLargeImageView()
        refreshZoom()
        layoutFields()
    }

    @objc private func pixelsClicked(_ sender: Any?) {
        largeImageView.flatMap(getViewController)?.togglePixels()
    }

    private func setZoomHelp() {
        let zoomHelp = NSLocalizedString("Zoom level", comment: "Status bar under the large image: tooltip of the zoom slider")
        zoomSlider.toolTip = zoomHelp
        zoomSlider.setAccessibilityLabel(zoomHelp)
    }

    private static func makeLabel(primary: Bool = false) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = font
        label.textColor = primary ? .labelColor : .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        return label
    }

    private static func textWidth(_ text: String, font: NSFont = ImageStatusBar.font) -> CGFloat {
        // The same padding a label adds around its text
        ceil((text as NSString).size(withAttributes: [.font: font]).width) + 4
    }

    // MARK: - Wiring

    /// Call once the bar is in the background effect view. From then on the bar sets the frame
    /// of the large image view (the background minus the bar), follows zoom changes made by any
    /// means (wheel, pinch, keys, fit to window, this slider) through the frame of the image
    /// view, and the pointer over the image through a tracking area on it.
    func attach(to largeImageView: LargeImageView) {
        self.largeImageView = largeImageView

        // Driven by the background frame rather than by autoresizing, whose margins can be
        // lost when the pane gets shorter than the bar
        largeImageView.autoresizingMask = []
        // The bar sits below the large image view: a zoomed image must not draw over it
        largeImageView.clipsToBounds = true
        if let background = superview {
            background.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(backgroundFrameDidChange(_:)),
                                                   name: NSView.frameDidChangeNotification, object: background)
        }
        layoutLargeImageView()

        guard let imageView = largeImageView.imageView else { return }
        imageView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(imageFrameDidChange(_:)),
                                               name: NSView.frameDidChangeNotification, object: imageView)
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .mouseMoved, .activeInActiveApp, .inVisibleRect],
                                  owner: self, userInfo: nil)
        imageView.addTrackingArea(area)
        pointerTrackingArea = area
    }

    @objc private func backgroundFrameDidChange(_ notification: Notification) {
        layoutLargeImageView()
    }

    /// The large image view covers the background except the bar at its bottom.
    private func layoutLargeImageView() {
        guard let background = superview, let view = largeImageView,
              let container = view.superview else { return }
        var frame = container.convert(background.frame, from: background.superview)
        let inset = isHidden ? 0 : min(Self.height, frame.height)
        if !container.isFlipped {
            frame.origin.y += inset
        }
        frame.size.height -= inset
        if view.frame != frame {
            view.frame = frame
        }
    }

    /// Shows the facts of `file`; `indexInfo` is the position shown in the window title,
    /// such as `(3/11)`.
    func update(file: FileModel, indexInfo: String) {
        let key = "\(file.path)#\(file.ver)"
        if key != fileKey {
            fileKey = key
            properties = nil
            fileBytes = nil
            detailsRequestedKey = ""
        }
        fileURL = URL(string: file.path)
        isVideo = file.type == .video
        hasZoom = file.type == .image
        // Dimensions and coordinates follow the image as shown, rotation included
        userRotation = isVideo ? 0 : file.rotate
        if let size = file.originalSize, !file.isGetImageSizeFail, ImageFacts.pixels(width: size.width, height: size.height) != nil {
            pixelSize = userRotation % 2 == 1 ? NSSize(width: size.height, height: size.width) : size
        } else {
            pixelSize = nil
        }
        if let known = file.imageInfo?.properties, !known.isEmpty {
            properties = known
        }
        if let bytes = file.fileSize {
            fileBytes = bytes
        }

        positionLabel.stringValue = indexInfo.trimmingCharacters(in: CharacterSet(charactersIn: "() "))
        let name = FileNameRules.onScreen(fileURL?.lastPathComponent ?? (file.path as NSString).lastPathComponent)
        nameLabel.stringValue = name
        nameLabel.toolTip = name

        requestDetailsIfNeeded()
        renderFacts()
    }

    /// Reads the image properties and the file size off the main thread when the file list
    /// did not have them yet.
    private func requestDetailsIfNeeded() {
        let needsProperties = !isVideo && properties == nil
        let needsBytes = fileBytes == nil
        guard needsProperties || needsBytes, detailsRequestedKey != fileKey,
              let url = fileURL, url.isFileURL else { return }
        detailsRequestedKey = fileKey
        let key = fileKey
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let target = (try? URL(resolvingAliasFileAt: url)) ?? url
            var loadedProperties: [String: Any]?
            if needsProperties, let source = CGImageSourceCreateWithURL(target as CFURL, nil) {
                loadedProperties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
            }
            var loadedBytes: Int?
            if needsBytes {
                loadedBytes = (try? FileManager.default.attributesOfItem(atPath: target.path))?[.size] as? Int
            }
            DispatchQueue.main.async {
                guard let self, self.fileKey == key else { return }
                if let loadedProperties { self.properties = loadedProperties }
                if let loadedBytes { self.fileBytes = loadedBytes }
                self.renderFacts()
            }
        }
    }

    // MARK: - Facts

    private func renderFacts() {
        sizeLabel.stringValue = fileBytes.map(formatBytes) ?? ""
        sizeLabel.toolTip = fileBytes.map { ImageFacts.bytesText($0) }

        if let size = pixelSize {
            let width = Int(size.width.rounded())
            let height = Int(size.height.rounded())
            var text = "\(width)×\(height)"
            var help = NSLocalizedString("Width × height (aspect ratio)", comment: "Status bar under the large image: tooltip of the dimensions of a video or of an image without color depth")
            if !isVideo, let bits = properties.flatMap(Self.bitsPerPixel) {
                text += "×\(bits)"
                help = NSLocalizedString("Width × height × bits per pixel (aspect ratio)", comment: "Status bar under the large image: tooltip of the image dimensions, such as 6000×4000×24 (3:2)")
            }
            text += " (" + ImageFacts.ratioText(width: size.width, height: size.height) + ")"
            dimensionsLabel.stringValue = text
            dimensionsLabel.toolTip = help

            if isVideo {
                printLabel.stringValue = ""
                printLabel.toolTip = nil
            } else {
                let (dpiX, dpiY) = printResolution()
                printLabel.stringValue = decimal(size.width / dpiX * 2.54) + "×" + decimal(size.height / dpiY * 2.54) + " cm"
                printLabel.toolTip = String(format: NSLocalizedString("Print size at %d DPI", comment: "Status bar under the large image: tooltip of the print size in centimeters; %d is the resolution read from the file, 72 when it has none"),
                                            ImageFacts.whole(dpiX) ?? 72)
            }
            coordinatesReservedWidth = Self.textWidth("X: \(max(width - 1, 0)), Y: \(max(height - 1, 0))")
        } else {
            dimensionsLabel.stringValue = ""
            dimensionsLabel.toolTip = nil
            printLabel.stringValue = ""
            printLabel.toolTip = nil
            coordinatesReservedWidth = 0
        }
        summary.show(format: ImageSummaryView.formatName(fileURL?.pathExtension ?? ""), size: fileBytes.map(formatBytes),
                     dimensions: pixelSize.map { "\(Int($0.width.rounded()))×\(Int($0.height.rounded()))" })
        summary.pixelsButton.isHidden = !hasZoom

        if hasZoom, isPointerInsideImage, let window {
            updateCoordinates(locationInWindow: window.mouseLocationOutsideOfEventStream)
        } else {
            coordinatesLabel.stringValue = ""
        }
        refreshZoom()
        layoutFields()
    }

    /// Bits per pixel from the image properties: bits per channel times the channels, or the
    /// index size for palette images.
    private static func bitsPerPixel(_ properties: [String: Any]) -> Int? {
        guard let depth = (properties[kCGImagePropertyDepth as String] as? NSNumber)?.intValue, depth > 0 else { return nil }
        if (properties[kCGImagePropertyIsIndexed as String] as? NSNumber)?.boolValue == true {
            return depth
        }
        let channelsByModel: [String: Int] = [
            kCGImagePropertyColorModelGray as String: 1,
            kCGImagePropertyColorModelRGB as String: 3,
            kCGImagePropertyColorModelLab as String: 3,
            kCGImagePropertyColorModelCMYK as String: 4,
        ]
        guard let model = properties[kCGImagePropertyColorModel as String] as? String,
              var channels = channelsByModel[model] else { return nil }
        if (properties[kCGImagePropertyHasAlpha as String] as? NSNumber)?.boolValue == true {
            channels += 1
        }
        return depth * channels
    }

    /// Horizontal and vertical DPI of the image as shown, 72 when the file has none.
    private func printResolution() -> (CGFloat, CGFloat) {
        func dpi(_ key: CFString) -> CGFloat? {
            guard let value = (properties?[key as String] as? NSNumber)?.doubleValue,
                  value.isFinite, value > 0 else { return nil }
            return CGFloat(value)
        }
        let storedX = dpi(kCGImagePropertyDPIWidth)
        let storedY = dpi(kCGImagePropertyDPIHeight)
        var x = storedX ?? storedY ?? 72
        var y = storedY ?? storedX ?? 72
        // The DPI refer to the stored pixels: swap them when the image is shown turned sideways
        let orientation = (properties?[kCGImagePropertyOrientation as String] as? NSNumber)?.intValue ?? 1
        if (5...8).contains(orientation) != (userRotation % 2 == 1) {
            swap(&x, &y)
        }
        return (x, y)
    }

    private func decimal(_ value: CGFloat) -> String {
        decimalFormatter.string(from: NSNumber(value: Double(value))) ?? String(format: "%.2f", Double(value))
    }

    /// As everywhere in Nami, the Finder's way (readableFileSize, ImageProcess.swift).
    private func formatBytes(_ bytes: Int) -> String {
        readableFileSize(bytes)
    }

    // MARK: - Zoom

    private func refreshZoom(updateSlider: Bool = true) {
        guard hasZoom, let view = largeImageView, let imageView = view.imageView else {
            zoomLabel.stringValue = ""
            return
        }
        let actualSize = view.customZoomSize()
        let width = imageView.frame.width
        guard actualSize.width > 0, actualSize.height > 0, width > 0 else {
            zoomLabel.stringValue = ""
            return
        }
        let ratio = width / actualSize.width
        zoomLabel.stringValue = "\(Int((ratio * 100).rounded()))%"
        guard updateSlider else { return }
        // Logarithmic scale: the same knob travel doubles or halves the zoom anywhere
        let range = view.zoomRange
        zoomDigits = max(4, String(Int((range.upperBound * 100).rounded())).count)
        zoomSlider.minValue = Double(log2(range.lowerBound))
        zoomSlider.maxValue = Double(log2(range.upperBound))
        zoomSlider.doubleValue = Double(log2(min(max(ratio, range.lowerBound), range.upperBound)))
    }

    @objc private func imageFrameDidChange(_ notification: Notification) {
        refreshZoom(updateSlider: !isApplyingSliderZoom)
        if isPointerInsideImage, let window {
            updateCoordinates(locationInWindow: window.mouseLocationOutsideOfEventStream)
        }
    }

    @objc private func zoomSliderChanged(_ sender: NSSlider) {
        guard hasZoom, let view = largeImageView else { return }
        isApplyingSliderZoom = true
        view.zoom(to: ratio(under: sender, of: view), around: NSPoint(x: view.bounds.midX, y: view.bounds.midY), isShowPrompt: false)
        isApplyingSliderZoom = false
        refreshZoom(updateSlider: false)

        // Load the sharp image once the zoom settles, at once when the knob is released
        regenerateTimer?.invalidate()
        regenerateTimer = nil
        if NSApp.currentEvent?.type == .leftMouseUp {
            regenerateImage()
        } else {
            let timer = Timer(timeInterval: 0.3, repeats: false) { [weak self] _ in
                self?.regenerateImage()
            }
            RunLoop.main.add(timer, forMode: .common)
            regenerateTimer = timer
        }
    }

    /// The zoom under the knob: near a rest (ZoomRests) it is the rest itself.
    private func ratio(under slider: NSSlider, of view: LargeImageView) -> CGFloat {
        let value = slider.doubleValue
        let point = (slider.maxValue - slider.minValue) / Double(max(slider.bounds.width - 16, 1))
        let near = view.zoomRests.ratios.min { abs(Double(log2($0)) - value) < abs(Double(log2($1)) - value) }
        if let near, abs(Double(log2(near)) - value) <= Self.restReach * point { return near }
        return pow(2, CGFloat(value))
    }

    private func regenerateImage() {
        regenerateTimer?.invalidate()
        regenerateTimer = nil
        guard let view = largeImageView, view.file.type == .image,
              let viewController = getViewController(view),
              viewController.publicVar.isInLargeView else { return }
        viewController.changeLargeImage(firstShowThumb: false, resetSize: false, triggeredByLongPress: false, isByZoom: true)
    }

    // MARK: - Pointer coordinates

    override func mouseEntered(with event: NSEvent) {
        guard event.trackingArea === pointerTrackingArea else {
            super.mouseEntered(with: event)
            return
        }
        isPointerInsideImage = true
        updateCoordinates(locationInWindow: event.locationInWindow)
    }

    override func mouseMoved(with event: NSEvent) {
        // Only the tracking area on the image view sends mouse moves here
        guard isPointerInsideImage else { return }
        updateCoordinates(locationInWindow: event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        guard event.trackingArea === pointerTrackingArea else {
            super.mouseExited(with: event)
            return
        }
        isPointerInsideImage = false
        coordinatesLabel.stringValue = ""
    }

    /// Pixel of the image as shown under the pointer, from its top left corner.
    private func updateCoordinates(locationInWindow: NSPoint) {
        guard hasZoom, isPointerInsideImage, let view = largeImageView, let imageView = view.imageView,
              let size = pixelSize else {
            coordinatesLabel.stringValue = ""
            return
        }
        let frame = imageView.frame
        let point = view.convert(locationInWindow, from: nil)
        guard frame.width > 0, frame.height > 0, frame.contains(point) else {
            coordinatesLabel.stringValue = ""
            return
        }
        let width = Int(size.width.rounded())
        let height = Int(size.height.rounded())
        let x = Int(((point.x - frame.minX) / frame.width * size.width).rounded(.down))
        let y = Int(((frame.maxY - point.y) / frame.height * size.height).rounded(.down))
        coordinatesLabel.stringValue = "X: \(min(max(x, 0), width - 1)), Y: \(min(max(y, 0), height - 1))"
    }

    // MARK: - Layout

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        layoutFields()
    }

    /// The width a label needs to draw its whole text: the cell adds 2 points on each side, which
    /// intrinsicContentSize leaves out, so that width alone truncates the last characters.
    private func naturalWidth(_ label: NSTextField) -> CGFloat {
        ceil(label.cell?.cellSize.width ?? label.intrinsicContentSize.width + 4)
    }

    private func place(_ view: NSView, x: CGFloat, width: CGFloat, height: CGFloat, centerY: CGFloat) {
        view.frame = NSRect(x: round(x), y: round(centerY - height / 2), width: max(0, round(width)), height: height)
    }

    /// Lays the fields out by hand. When the bar is too narrow, the left fields give way in the
    /// order of `droppableLabels`, then the name truncates in the middle, then the coordinates
    /// go and the slider shortens.
    private func layoutFields() {
        let width = bounds.width
        let height = bounds.height
        separator.frame = NSRect(x: 0, y: height - 1, width: width, height: 1)
        let centerY = (height - 1) / 2

        let isInfoBar = ViewerOptions.statusBar == .info
        summary.isHidden = !isInfoBar
        zoomLabel.font = isInfoBar ? ImageSummaryView.bold : Self.font
        zoomLabel.textColor = isInfoBar ? .labelColor : .secondaryLabelColor
        guard !isInfoBar else {
            (leftLabels + [coordinatesLabel]).forEach { $0.isHidden = true }
            let zoomLeft = layoutZoom(sliderWidth: min(sliderPreferredWidth, max(sliderMinWidth, width / 4)), centerY: centerY)
            summary.frame = NSRect(x: margin, y: 0, width: max(0, zoomLeft - margin - (hasZoom ? spacing : 0)), height: height - 1)
            return
        }

        var coordinatesWidth = hasZoom ? coordinatesReservedWidth : 0
        var sliderWidth = hasZoom ? sliderPreferredWidth : 0
        func rightWidth() -> CGFloat {
            guard hasZoom else { return 0 }
            return zoomLabelWidth + sliderGap + sliderWidth + (coordinatesWidth > 0 ? spacing + coordinatesWidth : 0) + spacing
        }

        var visible = leftLabels.filter { $0 === nameLabel || !$0.stringValue.isEmpty }
        func leftWidth(nameWidth: CGFloat) -> CGFloat {
            let others = visible.filter { $0 !== nameLabel }.reduce(CGFloat(0)) { $0 + naturalWidth($1) }
            return others + nameWidth + spacing * CGFloat(max(visible.count - 1, 0))
        }

        let nameNatural = nameLabel.stringValue.isEmpty ? 0 : naturalWidth(nameLabel)
        var available = width - 2 * margin - rightWidth()
        let keptName = min(nameNatural, nameKeptWidth)
        for label in droppableLabels where leftWidth(nameWidth: keptName) > available {
            visible.removeAll { $0 === label }
        }
        let minName = min(nameNatural, nameMinWidth)
        if leftWidth(nameWidth: minName) > available, coordinatesWidth > 0 {
            coordinatesWidth = 0
            available = width - 2 * margin - rightWidth()
        }
        if leftWidth(nameWidth: minName) > available, hasZoom {
            sliderWidth = max(sliderMinWidth, sliderWidth - (leftWidth(nameWidth: minName) - available))
            available = width - 2 * margin - rightWidth()
        }
        let nameWidth = max(0, min(nameNatural, available - leftWidth(nameWidth: 0)))

        var x = margin
        for label in leftLabels {
            guard visible.contains(where: { $0 === label }) else {
                label.isHidden = true
                continue
            }
            let labelWidth = label === nameLabel ? nameWidth : naturalWidth(label)
            place(label, x: x, width: labelWidth, height: ceil(label.intrinsicContentSize.height), centerY: centerY)
            label.isHidden = false
            x += labelWidth + spacing
        }

        coordinatesLabel.isHidden = !hasZoom || coordinatesWidth == 0
        let zoomLeft = layoutZoom(sliderWidth: sliderWidth, centerY: centerY)
        if hasZoom, coordinatesWidth > 0 {
            place(coordinatesLabel, x: zoomLeft - spacing - coordinatesWidth, width: coordinatesWidth,
                  height: ceil(coordinatesLabel.intrinsicContentSize.height), centerY: centerY)
        }
    }

    /// The slider and, last on the right, the percentage: in the full status bar and in the info bar.
    /// Returns where they begin.
    private func layoutZoom(sliderWidth: CGFloat, centerY: CGFloat) -> CGFloat {
        zoomLabel.isHidden = !hasZoom
        zoomSlider.isHidden = !hasZoom
        var left = bounds.width - margin
        guard hasZoom else { return left }
        left -= zoomLabelWidth
        place(zoomLabel, x: left, width: zoomLabelWidth, height: ceil(zoomLabel.intrinsicContentSize.height), centerY: centerY)
        left -= sliderGap + sliderWidth
        place(zoomSlider, x: left, width: sliderWidth, height: ceil(zoomSlider.cell?.cellSize.height ?? 16), centerY: centerY)
        return left
    }
}

// MARK: - View controller

extension ViewController {
    /// Puts the status bar at the bottom of the large image background and shortens the large
    /// image view by its height, so the image is always laid out above the bar.
    func setupImageStatusBar() {
        guard imageStatusBar == nil,
              let effectView = largeImageBgEffectView,
              let largeImageView else { return }
        let bar = ImageStatusBar(frame: NSRect(x: 0, y: 0, width: effectView.bounds.width, height: ImageStatusBar.height))
        bar.autoresizingMask = [.width, .maxYMargin]
        effectView.addSubview(bar)
        bar.attach(to: largeImageView)
    }

    /// The room the bar takes under the image: none while it is hidden.
    var imageStatusBarHeight: CGFloat { ViewerOptions.statusBar == .none ? 0 : ImageStatusBar.height }

    var imageStatusBar: ImageStatusBar? {
        largeImageBgEffectView?.subviews.lazy.compactMap { $0 as? ImageStatusBar }.first
    }
}

// MARK: - Background effect view

extension CustomEffectView {
    /// Keeps the status bar above views added later, such as the black background overlay of
    /// `LargeImageView.enableBlackBg()`.
    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        guard !(subview is ImageStatusBar),
              let bar = subviews.last(where: { $0 is ImageStatusBar }),
              subviews.last !== bar else { return }
        addSubview(bar, positioned: .above, relativeTo: nil)
    }
}
