//
//  ImageStatusBar.swift
//  Nami
//
//  The bar at the bottom of the large image: position in the folder, name, format and size of the
//  file on the left; pointer coordinates, the buttons for Edit/Annotate and for the information,
//  dimensions and a continuous zoom slider on the right, as in DIV and in Aomidori; the tabs of the
//  window between the two (PanelStrip.swift). It is there while an image or a video is open in the large view, unless the
//  option in the Viewer settings, or the key B, hides it.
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
    private let formatLabel = ImageStatusBar.makeLabel()
    private let sizeLabel = ImageStatusBar.makeLabel()
    private let coordinatesLabel = ImageStatusBar.makeLabel()
    private let zoomLabel = ImageStatusBar.makeLabel()
    private let zoomSlider = NSSlider()
    let dimensionsLabel = ImageStatusBar.makeLabel(primary: true)
    let annotateButton = NSButton()
    let infoButton = NSButton()
    private static let buttonSide: CGFloat = 20
    /// The tabs of the window; nil with none to show.
    private(set) var panelStrip: PanelStrip?

    /// Left fields in display order
    private var leftLabels: [NSTextField] {
        [positionLabel, nameLabel, formatLabel, sizeLabel]
    }

    // The file on show
    private var fileKey = ""
    private var fileURL: URL?
    private var isVideo = false
    /// Whether what is on show can be zoomed: not a video that Nami doesn't play.
    private var hasZoom: Bool { largeImageView?.canZoom ?? false }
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

        for label in leftLabels + [coordinatesLabel, dimensionsLabel, zoomLabel] {
            addSubview(label)
        }
        nameLabel.lineBreakMode = .byTruncatingMiddle
        coordinatesLabel.alignment = .right
        zoomLabel.alignment = .right
        zoomLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .bold)
        zoomLabel.textColor = .labelColor

        zoomSlider.controlSize = .small
        zoomSlider.isContinuous = true
        // Arrow keys keep browsing images instead of moving the knob
        zoomSlider.refusesFirstResponder = true
        zoomSlider.target = self
        zoomSlider.action = #selector(zoomSliderChanged(_:))
        setZoomHelp()
        addSubview(zoomSlider)

        for button in [annotateButton, infoButton] {
            button.title = ""
            button.isBordered = false
            button.imagePosition = .imageOnly
            button.contentTintColor = .secondaryLabelColor
            button.refusesFirstResponder = true
            button.target = self
            addSubview(button)
        }
        setSymbol("pencil.tip.crop.circle", on: annotateButton, title: NSLocalizedString("Edit/Annotate", comment: "The editor of an image: menu item without its dots, and tooltip of its button in the status bar"))
        annotateButton.action = #selector(annotate(_:))
        infoButton.action = #selector(toggleInfo(_:))
        refreshInfoButton()

        isHidden = !ViewerOptions.showsStatusBar
        NotificationCenter.default.addObserver(self, selector: #selector(optionsDidChange(_:)), name: ViewerOptions.changed, object: nil)

        layoutFields()
    }

    /// The bar comes or goes, and leaves its room to the image or takes it back.
    @objc private func optionsDidChange(_ notification: Notification) {
        isHidden = !ViewerOptions.showsStatusBar
        layoutLargeImageView()
        refreshZoom()
        layoutFields()
    }

    // MARK: - Buttons and tabs

    private func setSymbol(_ name: String, on button: NSButton, title: String) {
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: title)?.withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
        button.toolTip = title
        button.setAccessibilityLabel(title)
    }

    /// Full while the information is over the image.
    func refreshInfoButton() {
        let isOn = largeImageView.flatMap { getViewController($0) }?.publicVar.isShowExif ?? false
        setSymbol(isOn ? "info.circle.fill" : "info.circle", on: infoButton, title: NSLocalizedString("Show Info", comment: "显示信息"))
    }

    @objc private func toggleInfo(_ sender: Any?) { largeImageView?.actShowExif() }

    @objc private func annotate(_ sender: Any?) { Annotate.shared.open(for: largeImageView.flatMap { URL(string: $0.file.path) }.map { [$0] } ?? []) }

    func showPanels(_ panels: [NSWindow]) {
        if panels.isEmpty {
            guard let strip = panelStrip else { return }
            panelStrip = nil
            strip.removeFromSuperview()
        } else {
            let strip = panelStrip ?? PanelStrip(.pill)
            if panelStrip == nil {
                panelStrip = strip
                addSubview(strip)
            }
            strip.show(panels)
        }
        layoutFields()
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
    func update(file: FileModel, size: NSSize?, indexInfo: String) {
        let key = "\(file.path)#\(file.ver)"
        if key != fileKey {
            fileKey = key
            properties = nil
            fileBytes = nil
            detailsRequestedKey = ""
        }
        fileURL = URL(string: file.path)
        isVideo = file.type == .video
        // Dimensions and coordinates follow the image as shown, rotation included
        userRotation = file.rotate
        if let size, !file.isGetImageSizeFail, ImageFacts.pixels(width: size.width, height: size.height) != nil {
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
        formatLabel.stringValue = Self.formatName(fileURL?.pathExtension ?? "")

        requestDetailsIfNeeded()
        renderFacts()
    }

    /// The name of a format as people write it: the extension of the file, and JPG for its longer form.
    private static func formatName(_ fileExtension: String) -> String {
        let name = fileExtension.uppercased()
        return name == "JPEG" ? "JPG" : name
    }

    /// A video turns out to be one that Nami doesn't play, or that one leaves its place to another.
    func zoomDidChange() {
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
            var help = !isVideo && properties.flatMap(Self.bitsPerPixel) != nil
                ? String(format: NSLocalizedString("Width × height (aspect ratio), %d bits per pixel", comment: "Status bar under the large image: tooltip of the image dimensions, such as 6000×4000px (3:2); %d is the color depth"), properties.flatMap(Self.bitsPerPixel) ?? 0)
                : NSLocalizedString("Width × height (aspect ratio)", comment: "Status bar under the large image: tooltip of the dimensions of a video or of an image without color depth")
            if !isVideo {
                let (dpiX, dpiY) = printResolution()
                let printSize = String(format: NSLocalizedString("Print size at %1$d DPI: %2$@", comment: "Status bar under the large image: first line of the tooltip of the image dimensions; %1$d is the resolution read from the file, 72 when it has none, %2$@ the size, such as 50.80×33.87 cm"),
                                   ImageFacts.whole(dpiX) ?? 72, decimal(size.width / dpiX * 2.54) + "×" + decimal(size.height / dpiY * 2.54) + " cm")
                help = printSize + "\n" + help
            }
            // In pixels, with their proportions: 6000×4000px (3:2)
            dimensionsLabel.stringValue = "\(width)×\(height)px (\(ImageFacts.ratioText(width: size.width, height: size.height)))"
            dimensionsLabel.toolTip = help
            coordinatesReservedWidth = Self.textWidth("X: \(max(width - 1, 0)), Y: \(max(height - 1, 0))")
        } else {
            coordinatesReservedWidth = 0
            dimensionsLabel.stringValue = ""
            dimensionsLabel.toolTip = nil
        }

        if !isVideo, isPointerInsideImage, let window {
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
        guard !isVideo, isPointerInsideImage, let view = largeImageView, let imageView = view.imageView,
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

    /// Lays the fields out by hand. When the bar is too narrow they give way one at a time, the less
    /// important first; the name, which can be cut in the middle, takes what is left. The tabs are at
    /// the center, or as near to it as what is on the two sides lets them.
    private func layoutFields() {
        let width = bounds.width
        let height = bounds.height
        separator.frame = NSRect(x: 0, y: height - 1, width: width, height: 1)
        let centerY = (height - 1) / 2

        let nameNatural = nameLabel.stringValue.isEmpty ? 0 : naturalWidth(nameLabel)
        var nameWidth = min(nameNatural, nameKeptWidth)
        var showsFormat = !formatLabel.stringValue.isEmpty
        var showsSize = !sizeLabel.stringValue.isEmpty
        var showsPosition = !positionLabel.stringValue.isEmpty
        var showsCoordinates = !isVideo && coordinatesReservedWidth > 0
        var sliderWidth = hasZoom ? sliderPreferredWidth : 0
        var showsDimensions = !dimensionsLabel.stringValue.isEmpty
        let buttons = isVideo ? [infoButton] : [annotateButton, infoButton]
        let buttonsWidth = CGFloat(buttons.count) * Self.buttonSide
        var stripWidth = panelStrip?.naturalWidth ?? 0
        func needed() -> CGFloat {
            var pieces = [nameWidth]
            if showsPosition { pieces.append(naturalWidth(positionLabel)) }
            if showsFormat { pieces.append(naturalWidth(formatLabel)) }
            if showsSize { pieces.append(naturalWidth(sizeLabel)) }
            if showsDimensions { pieces.append(naturalWidth(dimensionsLabel)) }
            if showsCoordinates { pieces.append(coordinatesReservedWidth) }
            if panelStrip != nil { pieces.append(stripWidth) }
            pieces.append(buttonsWidth)
            if hasZoom { pieces.append(sliderWidth + sliderGap + zoomLabelWidth) }
            return pieces.reduce(0, +) + spacing * CGFloat(pieces.count - 1) + 2 * margin
        }
        let ways: [() -> Void] = [
            { showsCoordinates = false }, { showsSize = false }, { showsPosition = false }, { sliderWidth = min(sliderWidth, self.sliderMinWidth) },
            { stripWidth = max(min(stripWidth, self.panelStrip?.smallestWidth ?? 0), stripWidth + width - needed()) },
            { showsFormat = false }, { nameWidth = min(nameNatural, self.nameMinWidth) }, { showsDimensions = false }
        ]
        for giveWay in ways where needed() > width { giveWay() }
        var nameRoom = nameWidth + width - needed()
        if panelStrip != nil {
            // A long name doesn't push the tabs off the center
            let others = [(showsPosition, positionLabel), (showsFormat, formatLabel), (showsSize, sizeLabel)].reduce(0) { $0 + ($1.0 ? naturalWidth($1.1) + spacing : 0) }
            nameRoom = min(nameRoom, max(nameWidth, (width - stripWidth) / 2 - margin - spacing - others))
        }
        nameWidth = max(0, min(nameNatural, nameRoom))

        var x = margin
        for (label, isShown) in zip(leftLabels, [showsPosition, true, showsFormat, showsSize]) {
            label.isHidden = !isShown
            guard isShown else { continue }
            let labelWidth = label === nameLabel ? nameWidth : naturalWidth(label)
            place(label, x: x, width: labelWidth, height: ceil(label.intrinsicContentSize.height), centerY: centerY)
            x += labelWidth + spacing
        }
        let leftEnd = x

        zoomLabel.isHidden = !hasZoom
        zoomSlider.isHidden = !hasZoom
        coordinatesLabel.isHidden = !showsCoordinates
        dimensionsLabel.isHidden = !showsDimensions
        x = width - margin
        if hasZoom {
            x -= zoomLabelWidth
            place(zoomLabel, x: x, width: zoomLabelWidth, height: ceil(zoomLabel.intrinsicContentSize.height), centerY: centerY)
            x -= sliderGap + sliderWidth
            place(zoomSlider, x: x, width: sliderWidth, height: ceil(zoomSlider.cell?.cellSize.height ?? 16), centerY: centerY)
            x -= spacing
        }
        if showsDimensions {
            x -= naturalWidth(dimensionsLabel)
            place(dimensionsLabel, x: x, width: naturalWidth(dimensionsLabel), height: ceil(dimensionsLabel.intrinsicContentSize.height), centerY: centerY)
            // The buttons are about what is next to them
            x -= spacing / 2
        }
        annotateButton.isHidden = isVideo
        for button in buttons.reversed() {
            x -= Self.buttonSide
            place(button, x: x, width: Self.buttonSide, height: Self.buttonSide, centerY: centerY)
        }
        x -= spacing
        if showsCoordinates {
            x -= coordinatesReservedWidth
            place(coordinatesLabel, x: x, width: coordinatesReservedWidth,
                  height: ceil(coordinatesLabel.intrinsicContentSize.height), centerY: centerY)
            x -= spacing
        }
        if let strip = panelStrip {
            let start = max(min((width - stripWidth) / 2, x - stripWidth), leftEnd)
            place(strip, x: start, width: min(stripWidth, max(0, x - start)), height: PanelStrip.pillHeight, centerY: centerY)
        }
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
    var imageStatusBarHeight: CGFloat { ViewerOptions.showsStatusBar ? ImageStatusBar.height : 0 }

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
