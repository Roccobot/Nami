//
//  FootBar.swift
//  Nami
//
//  What is at the bottom of a window. It is the same bar under the thumbnails (PanelBar.swift) and
//  under an image (ImageStatusBar.swift), so that nothing moves from one tab to another: the facts of a
//  file on the left; at the center the tabs of the window, or the path of the folder with a tab alone
//  (PanelStrip.swift), and the button for a new one; on the right the size in pixels and a slider.
//
//  The room of the tabs depends on the width of the window, on how many they are and on the paths of
//  their folders: a tab has the same over its thumbnails and over an image, whatever is selected.
//
//  In a window that gets narrower something gives way at a time: the coordinates of the pointer, the
//  format, the word in the pill with the items selected, half of the slider, the button for a new tab.
//  Only then the paths are cut short, together with the name of the file; last, the other facts.
//

import Cocoa
import ImageIO

class FootBar: NSVisualEffectView {
    static let height: CGFloat = 28
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)

    private static let margin: CGFloat = 10, spacing: CGFloat = 16, buttonSide: CGFloat = 20
    private static let sliderWidth: CGFloat = 120, smallestSlider: CGFloat = 60, sliderGap: CGFloat = 6
    /// A name is cut down to this width before a field next to it goes.
    private static let keptName: CGFloat = 110

    private let separator = NSBox()
    let countPill = CountPill()
    let positionLabel = FootBar.makeLabel(), nameLabel = FootBar.makeLabel(primary: true)
    let formatLabel = FootBar.makeLabel(), sizeLabel = FootBar.makeLabel()
    let coordinatesLabel = FootBar.makeLabel()
    let plus = NSButton()
    let dimensionsLabel = FootBar.makeLabel(primary: true)
    let slider = NSSlider()
    /// At the end of the slider: the percentage of the zoom, or what the slider is about.
    let amountLabel = FootBar.makeLabel(), amountIcon = NSImageView()

    /// The tabs of the window, or the path of the folder; both nil where they are elsewhere.
    private(set) var panelStrip: PanelStrip?
    private(set) var pathLine: PathLine?

    /// The room that the coordinates of the pointer take, 0 without an image under it.
    var coordinatesWidth: CGFloat = 0
    /// Whether the slider has something to do.
    var hasSlider: Bool { true }
    /// The digits of the highest percentage: there is always room for it.
    var amountDigits = 4 { didSet { if amountDigits != oldValue { placeParts() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .titlebar
        blendingMode = .withinWindow
        state = .followsWindowActiveState
        separator.boxType = .separator
        nameLabel.lineBreakMode = .byTruncatingMiddle
        coordinatesLabel.alignment = .right
        dimensionsLabel.alignment = .right
        amountLabel.alignment = .right
        amountLabel.font = Self.amountFont
        amountLabel.textColor = .labelColor
        amountIcon.contentTintColor = .secondaryLabelColor
        amountIcon.imageAlignment = .alignLeft
        amountIcon.setAccessibilityElement(false)

        slider.controlSize = .small
        slider.isContinuous = true
        // The arrow keys go on to another image instead of moving the knob
        slider.refusesFirstResponder = true
        slider.target = self
        slider.action = #selector(slide(_:))

        let title = NSLocalizedString("New Tab", comment: "新标签页")
        plus.image = NSImage(systemSymbolName: "plus", accessibilityDescription: title)?.withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
        plus.title = ""
        plus.isBordered = false
        plus.imagePosition = .imageOnly
        plus.contentTintColor = .secondaryLabelColor
        plus.refusesFirstResponder = true
        plus.toolTip = title
        plus.setAccessibilityLabel(title)
        plus.target = self
        plus.action = #selector(addPanel(_:))
        plus.isHidden = true
        let parts: [NSView] = [separator, countPill, positionLabel, nameLabel, formatLabel, sizeLabel, coordinatesLabel, dimensionsLabel, slider, amountLabel, amountIcon, plus]
        parts.forEach(addSubview)
        placeParts()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func setSliderHelp(_ text: String) {
        slider.toolTip = text
        slider.setAccessibilityLabel(text)
    }

    private static func makeLabel(primary: Bool = false) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = font
        label.textColor = primary ? .labelColor : .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        return label
    }

    /// What the slider does is of each bar.
    @objc func slide(_ sender: NSSlider) {}

    var controller: WindowController? { window?.windowController as? WindowController }

    @objc private func addPanel(_ sender: Any?) { controller?.newtabAction(sender) }

    // MARK: The tabs and the path

    func showFoot(_ foot: PanelFoot?) {
        if case .tabs(let panels)? = foot {
            let strip = panelStrip ?? PanelStrip()
            if panelStrip == nil {
                panelStrip = strip
                addSubview(strip)
            }
            strip.show(panels)
        } else if let strip = panelStrip {
            panelStrip = nil
            strip.hideCard()
            strip.removeFromSuperview()
        }
        if case .path(let place)? = foot {
            let line = pathLine ?? PathLine()
            if pathLine == nil {
                pathLine = line
                line.open = { [weak self] in self?.controller?.showFolder(atPath: $0) }
                line.edit = { [weak self] in self?.controller?.editPathBelow() }
                addSubview(line)
            }
            line.place = place
        } else {
            pathLine?.removeFromSuperview()
            pathLine = nil
        }
        placeParts()
    }

    /// A side of the bar with all its fields, and with those that stay when a path is cut short. The widths
    /// are of a usual image, not of the one on show: the tabs are still while the images change.
    private static let wholeSide = leastSide + plusRoom + sliderWidth - smallestSlider + spacing + textWidth("X: 5999, Y: 3999")
    private static let leastSide = margin + spacing + textWidth("12000×10000px (6:5)") + spacing + smallestSlider + sliderGap + amountWidth(digits: 5)
    private static let plusRoom = 4 + buttonSide
    /// Of the window, how much is for the center when there is little for everything.
    private static let centerShare: CGFloat = 0.56

    /// The room at the center of a bar for its tabs, or for a path alone. The tabs have their whole paths
    /// within 300 points each before the sides have all they need, and beyond that with what is left.
    static func room(for tabs: Int, whole wholeWidth: CGFloat, in width: CGFloat) -> CGFloat {
        let most = width - 2 * leastSide, share = centerShare * width
        guard tabs > 0 else { return max(0, most, min(420, share)).rounded(.down) }
        let count = CGFloat(tabs)
        return max(0, min(min(wholeWidth, PanelTab.widest) * count, most), min(110 * count, share), min(max(wholeWidth, PanelTab.widest) * count, width - 2 * wholeSide)).rounded(.down)
    }

    private static func amountWidth(digits: Int) -> CGFloat { textWidth(String(repeating: "0", count: digits) + "%", font: amountFont) }
    private static let amountFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold)

    // MARK: The facts of a file

    private(set) var fileKey = ""
    private var fileURL: URL?
    private(set) var kind = FileType.notSet
    private(set) var pixelSize: NSSize?
    private var turns = 0
    private var properties: [String: Any]?
    private var fileBytes: Int?
    private var detailsRequestedKey = ""

    /// Shows the facts of a file; `indexInfo` is its position as the title writes it, such as `(3/11)`.
    /// With `readsSize` an image whose size isn't known yet is asked for it.
    func update(file: FileModel, size: NSSize?, indexInfo: String, readsSize: Bool = false) {
        let key = "\(file.path)#\(file.ver)"
        if key != fileKey {
            fileKey = key
            properties = nil
            fileBytes = nil
            pixelSize = nil
            detailsRequestedKey = ""
        }
        fileURL = URL(string: file.path)
        kind = file.type
        // Dimensions and coordinates follow the image as shown, rotation included
        turns = file.rotate
        if let size, !file.isGetImageSizeFail { setPixelSize(size) } else if !readsSize { pixelSize = nil }
        if let known = file.imageInfo?.properties, !known.isEmpty { properties = known }
        if let bytes = file.fileSize, !file.isDir { fileBytes = bytes }

        let name = FileNameRules.onScreen(fileURL?.lastPathComponent ?? (file.path as NSString).lastPathComponent)
        write(position: indexInfo.trimmingCharacters(in: CharacterSet(charactersIn: "() ")), name: name,
              format: file.isDir ? NSLocalizedString("Folder", comment: "文件夹") : Self.formatName(fileURL?.pathExtension ?? ""))
        nameLabel.toolTip = name
        requestDetailsIfNeeded(readsSize: readsSize && !file.isGetImageSizeFail)
        renderFacts()
    }

    /// Shows facts that aren't of a file: how many items there are and what they weigh together.
    /// Of a selection also in fewer words.
    func updateTotal(_ text: String, bytes: Int, selection: [String] = []) {
        fileKey = ""
        fileURL = nil
        kind = .notSet
        pixelSize = nil
        properties = nil
        fileBytes = bytes > 0 && selection.isEmpty ? bytes : nil
        write(position: "", name: text, format: "", count: selection)
        nameLabel.toolTip = nil
        renderFacts()
    }

    private func write(position: String, name: String, format: String, count: [String] = []) {
        positionLabel.stringValue = position
        nameLabel.stringValue = name
        formatLabel.stringValue = format
        countPill.texts = count
    }

    private func setPixelSize(_ size: NSSize) {
        guard ImageFacts.pixels(width: size.width, height: size.height) != nil else { pixelSize = nil; return }
        pixelSize = turns % 2 == 1 ? NSSize(width: size.height, height: size.width) : size
    }

    /// The name of a format as people write it: the extension of the file, and JPG for its longer form.
    private static func formatName(_ fileExtension: String) -> String {
        let name = fileExtension.uppercased()
        return name == "JPEG" ? "JPG" : name
    }

    /// Reads the image properties, the file size and the size in pixels off the main thread when the
    /// file list did not have them yet.
    private func requestDetailsIfNeeded(readsSize: Bool) {
        let needsProperties = [.image, .notSet].contains(kind) && properties == nil
        let needsBytes = kind != .folder && fileBytes == nil
        let needsSize = readsSize && pixelSize == nil && [.image, .video].contains(kind)
        guard needsProperties || needsBytes || needsSize, detailsRequestedKey != fileKey,
              let url = fileURL, url.isFileURL else { return }
        detailsRequestedKey = fileKey
        let key = fileKey
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let target = (try? URL(resolvingAliasFileAt: url)) ?? url
            var loadedProperties: [String: Any]?
            if needsProperties, let source = CGImageSourceCreateWithURL(target as CFURL, nil) {
                loadedProperties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
            }
            let loadedBytes = needsBytes ? (try? FileManager.default.attributesOfItem(atPath: target.path))?[.size] as? Int : nil
            let loadedSize = needsSize ? getImageInfo(url: target, needMetadata: false)?.size : nil
            DispatchQueue.main.async {
                guard let self, self.fileKey == key else { return }
                if let loadedProperties { self.properties = loadedProperties }
                if let loadedBytes { self.fileBytes = loadedBytes }
                if let loadedSize, self.pixelSize == nil { self.setPixelSize(loadedSize) }
                self.renderFacts()
            }
        }
    }

    func renderFacts() {
        sizeLabel.stringValue = fileBytes.map(readableFileSize) ?? ""
        sizeLabel.toolTip = fileBytes.map { ImageFacts.bytesText($0) }
        if let size = pixelSize {
            let isVideo = kind == .video
            let depth = isVideo ? nil : properties.flatMap(Self.bitsPerPixel)
            var help = depth.map { String(format: NSLocalizedString("Width × height (aspect ratio), %d bits per pixel", comment: "Status bar under the large image: tooltip of the image dimensions, such as 6000×4000px (3:2); %d is the color depth"), $0) }
                ?? NSLocalizedString("Width × height (aspect ratio)", comment: "Status bar under the large image: tooltip of the dimensions of a video or of an image without color depth")
            if !isVideo {
                let (dpiX, dpiY) = printResolution()
                let printSize = String(format: NSLocalizedString("Print size at %1$d DPI: %2$@", comment: "Status bar under the large image: first line of the tooltip of the image dimensions; %1$d is the resolution read from the file, 72 when it has none, %2$@ the size, such as 50.80×33.87 cm"),
                                   ImageFacts.whole(dpiX) ?? 72, decimal(size.width / dpiX * 2.54) + "×" + decimal(size.height / dpiY * 2.54) + " cm")
                help = printSize + "\n" + help
            }
            // In pixels, with their proportions: 6000×4000px (3:2)
            dimensionsLabel.stringValue = "\(Int(size.width.rounded()))×\(Int(size.height.rounded()))px (\(ImageFacts.ratioText(width: size.width, height: size.height)))"
            dimensionsLabel.toolTip = help
        } else {
            dimensionsLabel.stringValue = ""
            dimensionsLabel.toolTip = nil
        }
        placeParts()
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
        if (5...8).contains(orientation) != (turns % 2 == 1) {
            swap(&x, &y)
        }
        return (x, y)
    }

    private static let decimals: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private func decimal(_ value: CGFloat) -> String {
        Self.decimals.string(from: NSNumber(value: Double(value))) ?? String(format: "%.2f", Double(value))
    }

    // MARK: Places

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        placeParts()
    }

    static func textWidth(_ text: String, font: NSFont = FootBar.font) -> CGFloat {
        // The same padding a label adds around its text
        ceil((text as NSString).size(withAttributes: [.font: font]).width) + 4
    }

    /// The width a label needs to draw its whole text: the cell adds 2 points on each side, which
    /// intrinsicContentSize leaves out, so that width alone truncates the last characters.
    private func naturalWidth(_ label: NSTextField) -> CGFloat {
        label.stringValue.isEmpty ? 0 : ceil(label.cell?.cellSize.width ?? label.intrinsicContentSize.width + 4)
    }

    /// Most sizes of a photo fit here: the slider has the same width for all of them.
    private static let usualDimensions = textWidth("6000×4000px (3:2)")

    private func place(_ view: NSView, x: CGFloat, width: CGFloat, height: CGFloat) {
        view.frame = NSRect(x: x.rounded(), y: ((bounds.height - 1 - height) / 2).rounded(), width: max(0, width.rounded()), height: height)
    }

    private func place(_ label: NSTextField, x: CGFloat, width: CGFloat) {
        place(label, x: x, width: width, height: ceil(label.intrinsicContentSize.height))
    }

    /// The tabs take their room first. What is on the two sides has the rest, and where it doesn't fit
    /// its fields go one at a time, the less important first.
    func placeParts() {
        let width = bounds.width
        separator.frame = NSRect(x: 0, y: bounds.height - 1, width: width, height: 1)
        var left = Self.margin, right = width - Self.margin
        if let middle: NSView = panelStrip ?? pathLine {
            let room = Self.room(for: panelStrip?.tabs.count ?? 0, whole: panelStrip?.wholeWidth ?? 0, in: width), wide = pathLine?.width(in: room) ?? room
            place(middle, x: (width - wide) / 2, width: wide, height: PanelStrip.height)
            place(plus, x: middle.frame.maxX + 4, width: Self.buttonSide, height: Self.buttonSide)
            plus.isHidden = middle.frame.minX < Self.leastSide + Self.plusRoom
            placeRight(from: (plus.isHidden ? middle : plus).frame.maxX + Self.spacing, to: right)
            right = middle.frame.minX - Self.spacing
        } else {
            plus.isHidden = true
            // Without them the two sides share the bar
            left += min(fullWidth(of: [positionLabel, nameLabel, formatLabel, sizeLabel]), 200) + Self.spacing
            right = placeRight(from: left, to: right) - Self.spacing
        }
        placeLeft(to: right)
    }

    private func fullWidth(of labels: [NSTextField]) -> CGFloat {
        let widths = labels.map(naturalWidth).filter { $0 > 0 }
        return widths.reduce(0, +) + Self.spacing * CGFloat(max(0, widths.count - 1))
    }

    private func placeLeft(to end: CGFloat) {
        let room = max(0, end - Self.margin)
        countPill.isHidden = countPill.texts.isEmpty
        if !countPill.isHidden { place(countPill, x: Self.margin, width: countPill.width(in: room), height: CountPill.height) }

        let fields = [positionLabel, nameLabel, formatLabel, sizeLabel]
        var shown = fields.filter { !$0.stringValue.isEmpty }
        let name = naturalWidth(nameLabel)
        func others() -> CGFloat { shown.filter { $0 !== nameLabel }.reduce(0) { $0 + naturalWidth($1) + Self.spacing } }
        // The name says the format too, if all of it is there; the other two go when it would be too short
        for (label, kept) in [(formatLabel, name), (sizeLabel, min(name, Self.keptName)), (positionLabel, min(name, Self.keptName))] where others() + kept > room {
            shown.removeAll { $0 === label }
        }
        let nameRoom = max(0, min(name, room - others()))
        var x = Self.margin
        for label in fields {
            label.isHidden = !shown.contains { $0 === label }
            guard !label.isHidden else { continue }
            let wide = label === nameLabel ? nameRoom : naturalWidth(label)
            place(label, x: x, width: wide)
            x += wide + Self.spacing
        }
    }

    /// From the right: the slider, the size in pixels, the coordinates of the pointer.
    /// Returns where they begin.
    @discardableResult
    private func placeRight(from start: CGFloat, to end: CGFloat) -> CGFloat {
        let amount = Self.amountWidth(digits: amountDigits)
        let dimensions = max(naturalWidth(dimensionsLabel), Self.usualDimensions)
        var showsCoordinates = coordinatesWidth > 0, showsDimensions = true, showsSlider = hasSlider, showsAmount = hasSlider, wide = Self.sliderWidth
        func needed() -> CGFloat {
            var fields = [showsCoordinates ? coordinatesWidth : 0, showsDimensions ? dimensions : 0, showsAmount ? (showsSlider ? wide + Self.sliderGap : 0) + amount : 0]
            fields.removeAll { $0 == 0 }
            return fields.reduce(0, +) + Self.spacing * CGFloat(max(0, fields.count - 1))
        }
        let room = end - start
        let ways: [() -> Void] = [
            { showsCoordinates = false }, { wide = max(Self.smallestSlider, wide + room - needed()) }, { showsDimensions = false },
            { showsSlider = false }, { showsAmount = false }
        ]
        for giveWay in ways where needed() > room { giveWay() }
        // With the size gone the slider has room again
        if showsSlider, !showsDimensions { wide = min(Self.sliderWidth, wide + room - needed()) }

        var x = end
        if showsAmount {
            x -= amount
            place(amountLabel, x: x, width: amount)
            place(amountIcon, x: x + 2, width: amount - 2, height: 16)
        }
        if showsSlider {
            x -= Self.sliderGap + wide
            place(slider, x: x, width: wide, height: ceil(slider.cell?.cellSize.height ?? 16))
        }
        if showsDimensions {
            x -= dimensions + (x < end ? Self.spacing : 0)
            place(dimensionsLabel, x: x, width: dimensions)
        }
        if showsCoordinates {
            x -= coordinatesWidth + (x < end ? Self.spacing : 0)
            place(coordinatesLabel, x: x, width: coordinatesWidth)
        }
        coordinatesLabel.isHidden = !showsCoordinates
        dimensionsLabel.isHidden = !showsDimensions
        slider.isHidden = !showsSlider
        amountLabel.isHidden = !showsAmount
        amountIcon.isHidden = !showsAmount
        return x
    }
}

// MARK: - How many are selected

/// A turquoise capsule, the only color of the bar, with two or more items selected.
final class CountPill: NSView {
    static let height: CGFloat = 20
    private static let background = NSColor(srgbRed: 0x43 / 255, green: 0xb5 / 255, blue: 0x9e / 255, alpha: 1)
    /// 6.2:1 on the turquoise background, in both themes.
    private static let ink = NSColor(srgbRed: 0, green: 0x29 / 255, blue: 0x2d / 255, alpha: 1)
    private let label = NSTextField(labelWithString: "")

    /// The same in fewer and fewer words.
    var texts: [String] = [] {
        didSet {
            guard texts != oldValue else { return }
            label.stringValue = texts.first ?? ""
            setAccessibilityLabel(texts.first)
            needsLayout = true
        }
    }
    /// What it has room for.
    var text: String { label.stringValue }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Self.background.cgColor
        layer?.cornerRadius = Self.height / 2
        label.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        label.textColor = Self.ink
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func width(of text: String) -> CGFloat {
        label.stringValue = text
        return ceil(label.cell?.cellSize.width ?? 0) + 18
    }

    /// Takes the words that fit in a room, and says how wide it is with them.
    func width(in room: CGFloat) -> CGFloat {
        let text = texts.first { width(of: $0) <= room } ?? texts.last ?? ""
        toolTip = text == texts.first ? nil : texts.first
        return min(room, width(of: text))
    }

    override func layout() {
        super.layout()
        let height = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: 9, y: ((bounds.height - height) / 2).rounded(), width: max(0, bounds.width - 18), height: height)
    }
}
