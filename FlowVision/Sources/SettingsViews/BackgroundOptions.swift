//
//  BackgroundOptions.swift
//  Nami
//
//  The background of the images and the one of the videos, in the Viewer pane of the settings:
//  frosted glass, a solid color, or glass in windows and the color in full screen. Under the
//  choices a row of ten color pills, from 50% gray to black, picks the solid color, and works only
//  while a choice that shows it is selected. The large view paints it (LargeImageView.swift,
//  determineBlackBg).
//

import Cocoa

/// One of the neutral colors of the solid background.
struct SolidTint: Equatable {
    /// Gray level in sRGB, 0-255. The preferences keep this number.
    let level: Int

    static let black = SolidTint(level: 0)
    /// Ten steps, as even as whole levels allow, from the lightest one.
    static let all = [128, 114, 100, 85, 71, 57, 43, 28, 14, 0].map(SolidTint.init)

    /// The tint closest to a level, whatever a preference holds.
    static func nearest(to level: Int) -> SolidTint {
        let level = min(max(level, 0), 255)
        return all.min { abs($0.level - level) < abs($1.level - level) } ?? .black
    }

    var color: NSColor {
        let gray = CGFloat(level) / 255
        return NSColor(srgbRed: gray, green: gray, blue: gray, alpha: 1)
    }

    /// As a designer reads a gray: how much black it has.
    var blackShare: Int { Int((100 * (1 - Double(level) / 255)).rounded()) }

    var name: String {
        if self == .black { return NSLocalizedString("Black", comment: "Viewer settings, solid color of the background: name of the last pill") }
        return String(format: NSLocalizedString("%d%% gray", comment: "Viewer settings, solid color of the background: name of a pill, a gray with this share of black, from 50 to 94"), blackShare)
    }
}

/// A pill of one color. It is a radio button: the pills next to it are the other choices, the
/// arrow keys move among them, and VoiceOver reads its name and whether it is selected.
final class TintPill: NSButton, HoverMarking {
    static let size = NSSize(width: 28, height: 20)
    /// Room for the ring of the pill selected.
    static let pillInset: CGFloat = 3
    private static let ringWidth: CGFloat = 2

    let tint: SolidTint

    init(_ tint: SolidTint, target: AnyObject?, action: Selector?) {
        self.tint = tint
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setButtonType(.radio)
        title = ""
        self.target = target
        self.action = action
        let hex = String(format: "#%02X%02X%02X", tint.level, tint.level, tint.level)
        toolTip = "\(tint.name), \(hex)"
        // The cell is what VoiceOver reads of a button
        cell?.setAccessibilityLabel(tint.name)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override var intrinsicContentSize: NSSize { Self.size }
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }

    private var pill: NSRect { bounds.insetBy(dx: Self.pillInset, dy: Self.pillInset) }

    /// The ring of the one selected, fainter.
    func hoverMark(at point: NSPoint) -> HoverMark? {
        state == .on || !isEnabled ? nil : HoverMark(view: self, area: bounds, radius: bounds.height / 2, strength: 0.35, line: Self.ringWidth)
    }

    override func draw(_ dirtyRect: NSRect) {
        let fill = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)
        (isHighlighted ? tint.color.blended(withFraction: 0.25, of: .white) ?? tint.color : tint.color).setFill()
        fill.fill()
        // A thin line keeps a pill apart from a pane of its own color
        let line = pill.insetBy(dx: 0.5, dy: 0.5)
        let edge = NSBezierPath(roundedRect: line, xRadius: line.height / 2, yRadius: line.height / 2)
        NSColor.labelColor.withAlphaComponent(0.25).setStroke()
        edge.stroke()
        guard state == .on else { return }
        let around = bounds.insetBy(dx: Self.ringWidth / 2, dy: Self.ringWidth / 2)
        let ring = NSBezierPath(roundedRect: around, xRadius: around.height / 2, yRadius: around.height / 2)
        ring.lineWidth = Self.ringWidth
        NSColor.labelColor.setStroke()
        ring.stroke()
    }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }

    /// Tab stops once in the row, on the pill selected.
    override var canBecomeKeyView: Bool { super.canBecomeKeyView && state == .on }

    override func keyDown(with event: NSEvent) {
        let isMirrored = userInterfaceLayoutDirection == .rightToLeft
        switch event.specialKey {
        case .leftArrow?: move(by: isMirrored ? 1 : -1)
        case .rightArrow?: move(by: isMirrored ? -1 : 1)
        case .upArrow?: move(by: -1)
        case .downArrow?: move(by: 1)
        default: super.keyDown(with: event)
        }
    }

    private func move(by step: Int) {
        guard let row = superview as? NSStackView, let place = row.arrangedSubviews.firstIndex(of: self),
              row.arrangedSubviews.indices.contains(place + step), let next = row.arrangedSubviews[place + step] as? TintPill else { return }
        window?.makeFirstResponder(next)
        next.performClick(nil)
    }
}

/// The row of the pills.
final class TintPillRow: NSStackView {
    /// Opacity of a control that can't be used, as AIV has it for its own pills.
    static let disabledOpacity: CGFloat = 0.38

    private let onChoice: (SolidTint) -> Void
    var pills: [TintPill] { arrangedSubviews.compactMap { $0 as? TintPill } }

    init(selected: SolidTint, label: String, onChoice: @escaping (SolidTint) -> Void) {
        self.onChoice = onChoice
        super.init(frame: .zero)
        orientation = .horizontal
        spacing = 0
        translatesAutoresizingMaskIntoConstraints = false
        for tint in SolidTint.all {
            let pill = TintPill(tint, target: self, action: #selector(chosen(_:)))
            pill.state = tint == selected ? .on : .off
            addArrangedSubview(pill)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    @objc private func chosen(_ sender: TintPill) {
        for pill in pills { pill.state = pill === sender ? .on : .off }
        onChoice(sender.tint)
    }

    /// The pills fade when the choice above does not use them.
    func setEnabled(_ isEnabled: Bool, animated: Bool) {
        for pill in pills { pill.isEnabled = isEnabled }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.15 : 0
            (animated ? animator() : self).alphaValue = isEnabled ? 1 : Self.disabledOpacity
        }
    }
}

extension CustomSettingsViewController {

    /// The three choices of each background one under the other, as their titles need, and the
    /// pills below them. The xib has the buttons side by side, in a view of a fixed width.
    func addBackgroundOptions() {
        imageTints = stackBackground([radioGlass, radioBlack, radioFullscreen], selected: SolidTint.nearest(to: globalVar.solidBgLevel),
                                     label: NSLocalizedString("Solid background color for images", comment: "Viewer settings: name of the row of color pills for VoiceOver")) { tint in
            globalVar.solidBgLevel = tint.level
            UserDefaults.standard.set(tint.level, forKey: "solidBgLevel")
            Self.updateBackgrounds()
        }
        videoTints = stackBackground([radioGlassForVideo, radioBlackForVideo, radioFullscreenForVideo], selected: SolidTint.nearest(to: globalVar.solidBgLevelForVideo),
                                     label: NSLocalizedString("Solid background color for videos", comment: "Viewer settings: name of the row of color pills for VoiceOver")) { tint in
            globalVar.solidBgLevelForVideo = tint.level
            UserDefaults.standard.set(tint.level, forKey: "solidBgLevelForVideo")
            Self.updateBackgrounds()
        }
        enableTints(animated: false)
    }

    /// The pills work while the choice above them shows the solid color, everywhere or in full screen.
    func enableTints(animated: Bool = true) {
        imageTints?.setEnabled(globalVar.blackBgAlways || globalVar.blackBgInFullScreen, animated: animated)
        videoTints?.setEnabled(globalVar.blackBgAlwaysForVideo || globalVar.blackBgInFullScreenForVideo, animated: animated)
    }

    /// Every large view takes the background of the settings at once.
    static func updateBackgrounds() {
        guard let appDelegate = NSApplication.shared.delegate as? AppDelegate else { return }
        for windowController in appDelegate.windowControllers {
            for viewController in windowController.paneViewControllers {
                viewController.largeImageView.determineBlackBg()
            }
        }
    }

    private func stackBackground(_ radios: [NSButton], selected: SolidTint, label: String, onChoice: @escaping (SolidTint) -> Void) -> TintPillRow? {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView, let box = radios.first?.superview,
              let cell = grid.cell(for: box), let row = cell.row, let title = row.cell(at: 0).contentView else { return nil }
        for radio in radios {
            radio.translatesAutoresizingMaskIntoConstraints = false
            radio.imagePosition = .imageLeading
            radio.alignment = .natural
            // A title longer than the column goes on in a second line
            radio.cell?.wraps = true
            radio.lineBreakMode = .byWordWrapping
            radio.title = Self.keepingEndTogether(radio.title)
            radio.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        let choices = NSStackView(views: radios)
        choices.orientation = .vertical
        choices.alignment = .leading
        choices.spacing = 8
        let pills = TintPillRow(selected: selected, label: label, onChoice: onChoice)
        // The first pill lines up with the radio buttons, and its ring goes past them
        let place = NSView(), ring = TintPill.pillInset
        place.addSubview(pills)
        NSLayoutConstraint.activate([
            pills.leadingAnchor.constraint(equalTo: place.leadingAnchor, constant: -ring),
            pills.trailingAnchor.constraint(equalTo: place.trailingAnchor, constant: ring),
            pills.topAnchor.constraint(equalTo: place.topAnchor, constant: -ring),
            pills.bottomAnchor.constraint(equalTo: place.bottomAnchor, constant: ring)
        ])
        choices.addArrangedSubview(place)
        choices.setCustomSpacing(10, after: radios[radios.count - 1])
        choices.translatesAutoresizingMaskIntoConstraints = false
        cell.contentView = choices
        box.removeFromSuperview()
        // The label of the row stays on the line of the first choice
        row.cell(at: 0).yPlacement = .none
        row.cell(at: 0).customPlacementConstraints = [title.firstBaselineAnchor.constraint(equalTo: radios[0].firstBaselineAnchor)]
        return pills
    }

    /// The last three words of a title stay on the same line, so that a line never has one alone.
    private static func keepingEndTogether(_ title: String) -> String {
        let words = title.components(separatedBy: " ")
        guard words.count > 5 else { return title }
        return words.dropLast(3).joined(separator: " ") + " " + words.suffix(3).joined(separator: "\u{A0}")
    }
}
