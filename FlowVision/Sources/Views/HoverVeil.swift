//
//  HoverVeil.swift
//  Nami
//
//  The answer of the controls to the pointer, as in the converter: a soft veil on the one under it.
//  `HoverGuide` watches every window of the app as it opens and finds what is under the pointer, so
//  a control needs nothing of its own. A view that is not a control of AppKit, or that wants another
//  shape, says what of it answers (`HoverMarking`); one with an answer of its own is a `HoverOwner`.
//

import Cocoa

/// What shows on the part of a view that is under the pointer.
struct HoverMark: Equatable {
    /// The view that gets it.
    weak var view: NSView?
    /// In the coordinates of that view.
    var area: NSRect
    var radius: CGFloat = 6
    /// How strong it is, on its color.
    var strength: CGFloat = HoverMark.bare
    var ink: NSColor = .labelColor
    /// A line of this width around the area, in place of the veil.
    var line: CGFloat?

    /// On what has no ground of its own, and on a button that has one.
    static let bare: CGFloat = 0.11, raised: CGFloat = 0.07
    /// On the button of the main command, which is in the accent color.
    static let prominent: CGFloat = 0.16

    static func == (one: HoverMark, other: HoverMark) -> Bool {
        one.view === other.view && one.area == other.area && one.radius == other.radius && one.strength == other.strength
            && one.ink == other.ink && one.line == other.line
    }
}

/// A view that says by itself what of it answers to the pointer.
protocol HoverMarking: NSView {
    /// The mark for the pointer at this point of the view; nil where nothing answers.
    func hoverMark(at point: NSPoint) -> HoverMark?
    /// The controls in it do what a click on it does: they have no mark of their own.
    var isOneTarget: Bool { get }
}

extension HoverMarking {
    var isOneTarget: Bool { false }
}

/// A view that already answers to the pointer, with all that is in it.
protocol HoverOwner: NSView {}

// MARK: - The veil

/// Clicks belong to the view below, and so does the pointer.
final class HoverVeil: NSView {
    private let mark: HoverMark

    init(_ mark: HoverMark) {
        self.mark = mark
        super.init(frame: mark.area)
        autoresizingMask = [.width, .height]
        wantsLayer = true
        layer?.cornerRadius = min(mark.radius, min(mark.area.width, mark.area.height) / 2)
        layer?.cornerCurve = .continuous
        alphaValue = 0
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let color = mark.ink.withAlphaComponent(mark.strength).cgColor
        layer?.backgroundColor = mark.line == nil ? color : nil
        layer?.borderColor = mark.line == nil ? nil : color
        layer?.borderWidth = mark.line ?? 0
    }

    /// A row or a thumbnail that goes away, to be used again elsewhere, doesn't take its mark along.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window == nil else { return }
        DispatchQueue.main.async { [weak self] in self?.superview.map(HoverGuide.shared.leave) }
    }

    func fade(in isComing: Bool) {
        NSAnimationContext.runAnimationGroup({
            $0.duration = 0.12
            $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = isComing ? 1 : 0
        }, completionHandler: isComing ? nil : { [weak self] in self?.removeFromSuperview() })
    }
}

// MARK: - The guide

@MainActor
final class HoverGuide: NSObject {
    static let shared = HoverGuide()

    /// Off for the checks that look at the pixels of a window.
    var isOn = true {
        didSet { if !isOn { show(nil) } }
    }
    private(set) var mark: HoverMark?
    private(set) weak var veil: HoverVeil?
    private var monitor: Any?
    private var isWaiting = false

    /// Once, when the app opens.
    func start() {
        guard monitor == nil else { return }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowCame(_:)), name: NSWindow.didBecomeKeyNotification, object: nil)
        center.addObserver(self, selector: #selector(windowFilledScreen(_:)), name: NSWindow.didEnterFullScreenNotification, object: nil)
        center.addObserver(self, selector: #selector(popoverCame(_:)), name: NSPopover.didShowNotification, object: nil)
        center.addObserver(self, selector: #selector(appLeft), name: NSApplication.didResignActiveNotification, object: nil)
        // What scrolls, or changes at a click or at a key, moves under a pointer that stands still
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseUp, .rightMouseUp, .otherMouseUp, .keyUp]) { [weak self] event in
            self?.lookAgainSoon()
            return event
        }
    }

    // MARK: Windows

    /// Follows the pointer in a window: in its bar too, which is above the content.
    func watch(_ window: NSWindow?) {
        guard let window = window, let root = Self.root(of: window), !Self.isForeign(window),
              !root.trackingAreas.contains(where: { $0.owner === self }) else { return }
        root.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    private static func root(of window: NSWindow) -> NSView? { window.contentView?.superview ?? window.contentView }

    /// The converter and the editor have their own answers, and the panels of macOS are of macOS.
    private static func isForeign(_ window: NSWindow) -> Bool {
        window is NSSavePanel || window is NSColorPanel || window is NSFontPanel || BatchConvert.shared.owns(window) || Annotate.shared.owns(window)
    }

    @objc private func windowCame(_ note: Notification) { watch(note.object as? NSWindow) }

    /// In full screen macOS gives the toolbar a window of its own.
    @objc private func windowFilledScreen(_ note: Notification) {
        (note.object as? NSWindow)?.toolbar?.items.lazy.compactMap { $0.view?.window }.prefix(1).forEach(watch)
    }

    @objc private func popoverCame(_ note: Notification) {
        watch((note.object as? NSPopover)?.contentViewController?.view.window)
    }

    @objc private func appLeft() { show(nil) }

    // MARK: Pointer

    @objc(mouseMoved:) func mouseMoved(with event: NSEvent) { follow(event) }
    @objc(mouseEntered:) func mouseEntered(with event: NSEvent) { follow(event) }
    @objc(mouseExited:) func mouseExited(with event: NSEvent) {
        if mark?.view?.window === event.window { show(nil) }
    }

    /// The number of the window that a click would go to. Two windows one over the other both hear
    /// of the pointer.
    private static var numberUnderPointer: Int { NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) }

    private func follow(_ event: NSEvent) {
        guard NSEvent.pressedMouseButtons == 0, let window = event.window, window.windowNumber == Self.numberUnderPointer else { return }
        show(find(in: window, at: event.locationInWindow))
    }

    private func lookAgainSoon() {
        guard !isWaiting else { return }
        isWaiting = true
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isWaiting = false
            guard NSEvent.pressedMouseButtons == 0 else { return }
            let window = NSApp.isActive ? NSApp.window(withWindowNumber: Self.numberUnderPointer) : nil
            self.show(window.flatMap { Self.isForeign($0) ? nil : self.find(in: $0, at: $0.mouseLocationOutsideOfEventStream) })
        }
    }

    /// Puts the mark on its view and takes the one before away.
    func show(_ next: HoverMark?) {
        let next = isOn ? next : nil
        // A view that left the window took its veil along
        guard next != mark || (next != nil && veil?.superview !== next?.view) else { return }
        veil?.fade(in: false)
        veil = nil
        mark = next
        guard let next = next, let view = next.view else { return }
        let veil = HoverVeil(next)
        // Under the text of a row, over a control
        view.addSubview(veil, positioned: view is NSTableRowView ? .below : .above, relativeTo: nil)
        veil.fade(in: true)
        self.veil = veil
    }

    /// Takes the mark off a view at once.
    func leave(_ view: NSView) {
        view.subviews.forEach { if $0 is HoverVeil { $0.removeFromSuperview() } }
        guard mark?.view === view else { return }
        mark = nil
        veil = nil
    }

    // MARK: What answers

    /// The mark for the pointer at this point of a window: the click would go to the same view.
    func find(in window: NSWindow, at point: NSPoint) -> HoverMark? {
        guard Self.takesClicks(window), let root = Self.root(of: window), let hit = root.hitTest(point) else { return nil }
        let views = Array(sequence(first: hit) { $0.superview })
        guard !views.contains(where: { $0 is HoverOwner }) else { return nil }
        if let whole = views.lazy.compactMap({ $0 as? HoverMarking }).first(where: \.isOneTarget) { return whole.hoverMark(at: whole.convert(point, from: nil)) }
        for view in views {
            let place = view.convert(point, from: nil)
            if let view = view as? HoverMarking { return view.hoverMark(at: place) }
            if let mark = Self.mark(of: view, at: place) { return mark }
        }
        return Self.mark(ofTab: hit)
    }

    /// A tab at the top of the settings: macOS draws only the one on show. Its button is a small part
    /// of it, and what macOS draws can be lower than the view that takes the clicks.
    private static func mark(ofTab view: NSView) -> HoverMark? {
        guard let window = view.window, window.toolbarStyle == .preference, let content = window.contentView, !view.isDescendant(of: content),
              let button = view.subviews.lazy.compactMap({ $0 as? NSButton }).first, button.isEnabled, button.state != .on, let around = view.superview else { return nil }
        return HoverMark(view: view, area: view.bounds.intersection(view.convert(around.bounds, from: around)), radius: 8, strength: HoverMark.raised)
    }

    /// Not a window under a sheet, or behind one that waits for an answer.
    private static func takesClicks(_ window: NSWindow) -> Bool {
        guard window.attachedSheet == nil else { return false }
        guard let modal = NSApp.modalWindow else { return true }
        return sequence(first: window) { $0.parent }.contains { $0 === modal }
    }

    private static func mark(of view: NSView, at point: NSPoint) -> HoverMark? {
        if let row = view as? NSTableRowView { return mark(ofRow: row) }
        guard let control = view as? NSControl, control.isEnabled else { return nil }
        switch control {
        case let segments as NSSegmentedControl:
            return mark(ofSegmentOf: segments, at: point)
        case let button as NSButton:
            return mark(ofButton: button)
        case let field as NSTextField:
            // The one being written in has the ring of the focus
            guard field.isEditable, field.isBezeled || field.isBordered, field.currentEditor() == nil else { return nil }
            let area = face(of: field)
            return HoverMark(view: field, area: area, radius: field is NSSearchField ? area.height / 2 : 6, strength: 0.32, line: 1)
        case is NSSlider:
            let area = control.bounds.insetBy(dx: -4, dy: 0)
            return HoverMark(view: control, area: area, radius: min(area.width, area.height) / 2, strength: HoverMark.raised)
        case is NSStepper, is NSColorWell, is NSSwitch, is NSDatePicker:
            return HoverMark(view: control, area: face(of: control), strength: HoverMark.raised)
        default:
            return nil
        }
    }

    /// The part of a control that is drawn, without its shadow.
    static func face(of view: NSView) -> NSRect {
        let edges = view.alignmentRectInsets, bounds = view.bounds
        return NSRect(x: edges.left, y: view.isFlipped ? edges.top : edges.bottom,
                      width: bounds.width - edges.left - edges.right, height: bounds.height - edges.top - edges.bottom)
    }

    private static func mark(ofRow row: NSTableRowView) -> HoverMark? {
        guard let table = row.superview as? NSTableView, !row.isGroupRowStyle, !row.isSelected,
              table.selectionHighlightStyle != .none || table.action != nil else { return nil }
        let isInset = [.inset, .sourceList].contains(table.effectiveStyle)
        return HoverMark(view: row, area: row.bounds.insetBy(dx: isInset ? 10 : 0, dy: 0), radius: isInset ? 6 : 0, strength: HoverMark.raised)
    }

    private static func mark(ofSegmentOf control: NSSegmentedControl, at point: NSPoint) -> HoverMark? {
        let count = control.segmentCount, face = face(of: control)
        guard count > 0, face.contains(point) else { return nil }
        // A width of zero is one that the control finds by itself: the same for all, with icons as large
        let widths = (0..<count).map { control.width(forSegment: $0) }
        let shares = widths.contains(0) ? widths.map { _ in 1 / CGFloat(count) } : widths.map { $0 / widths.reduce(0, +) }
        var area = face
        for (index, share) in shares.enumerated() {
            area.size.width = face.width * share
            if point.x < area.maxX || index == count - 1 {
                return control.isEnabled(forSegment: index) ? HoverMark(view: control, area: area.insetBy(dx: 1, dy: 1), radius: 6, strength: HoverMark.raised) : nil
            }
            area.origin.x = area.maxX
        }
        return nil
    }

    private static func mark(ofButton button: NSButton) -> HoverMark? {
        // macOS draws the border of the ones in the toolbar under the pointer, and the signs in those of the window
        guard !button.showsBorderOnlyWhileMouseInside, !isOfWindow(button) else { return nil }
        var area = face(of: button)
        let isTriangle = button.bezelStyle == .disclosure
        if button.isBordered, !isTriangle {
            // A push button is drawn as tall as its size wants, in the middle of a taller frame
            let own = button.intrinsicContentSize.height
            if isPush(button), own > 0, own < area.height { area = area.insetBy(dx: 0, dy: (area.height - own) / 2) }
            let isMain = button.window?.defaultButtonCell === button.cell || button.bezelColor != nil
            return HoverMark(view: button, area: area, radius: bezelRadius(of: button, height: area.height),
                             strength: isMain ? HoverMark.prominent : HoverMark.raised, ink: isMain ? .white : .labelColor)
        }
        // The color of the icon says what it is on: white over a picture or a dark bar
        let ink = button.contentTintColor?.withAlphaComponent(1) ?? .labelColor
        guard button.imagePosition != .imageOnly, !isTriangle else {
            // An icon: a square of the same size around the small ones, as tall as there is room for
            let side: CGFloat = 24, room = button.superview?.bounds.height ?? side
            area = area.insetBy(dx: -max((side - area.width) / 2, 2), dy: -min(max((side - area.height) / 2, 2), max((room - area.height) / 2, 0)))
            return HoverMark(view: button, area: area, radius: 7, ink: ink)
        }
        // A checkbox, a choice or a link: what is written, not the room left on its right
        let written = button.intrinsicContentSize.width
        if written > 0, written < area.width, button.alignment != .center { area.size.width = written }
        return HoverMark(view: button, area: area.insetBy(dx: -5, dy: -2), radius: 6, ink: ink)
    }

    /// A button made in code has the style 'automatic', which is that of a push button here. It has
    /// no name before macOS 14.
    private static func isPush(_ button: NSButton) -> Bool { button.bezelStyle == .rounded || button.bezelStyle.rawValue == 0 }

    private static func bezelRadius(of button: NSButton, height: CGFloat) -> CGFloat {
        if [.circular, .helpButton].contains(button.bezelStyle) { return height / 2 }
        // From macOS 26 the large buttons, those of the questions among them, have round ends
        if #available(macOS 26.0, *) {
            switch button.borderShape {
            case .capsule, .circle: return height / 2
            case .automatic where [.large, .extraLarge].contains(button.controlSize): return height / 2
            default: break
            }
        }
        return button.controlSize == .small || button.controlSize == .mini ? 5 : 6
    }

    /// Close, minimize and zoom. In full screen they are in the window that macOS makes for the toolbar.
    private static func isOfWindow(_ button: NSButton) -> Bool {
        NSApp.windows.contains { window in
            [.closeButton, .miniaturizeButton, .zoomButton, .documentIconButton].contains { window.standardWindowButton($0) === button }
        }
    }
}

// MARK: - The views of the app

/// A thin frame around a picture, which leaves its colors as they are, and a veil on a folder.
extension CustomCollectionView: HoverMarking {
    func hoverMark(at point: NSPoint) -> HoverMark? {
        var view = hitTest(superview.map { convert(point, to: $0) } ?? point)
        while let part = view, part !== self {
            if let item = part.nextResponder as? CustomCollectionViewItem { return item.hoverMark }
            view = part.superview
        }
        return nil
    }
}

extension CustomCollectionViewItem {
    private static let frameWidth: CGFloat = 2

    /// The selected ones already have a color of their own.
    fileprivate var hoverMark: HoverMark? {
        guard !isSelected else { return nil }
        let type = file.isAlias ? file.aliasActualType : file.type, ext = file.isAlias ? file.aliasActualExt : file.ext
        guard !file.isDir, !file.getThumbFailed, type == .image || type == .video || ext == "pdf" else {
            return HoverMark(view: view, area: view.bounds, radius: max(view.layer?.cornerRadius ?? 0, 6), strength: HoverMark.raised)
        }
        // On the border of the thumbnail where it has one, else on the edge of the picture
        let picture = imageViewObj.frame, out = min(max(picture.minX, 0), Self.frameWidth)
        return HoverMark(view: view, area: picture.insetBy(dx: -out, dy: -out), radius: (imageViewObj.layer?.cornerRadius ?? 0) + out,
                         strength: 0.5, line: Self.frameWidth)
    }
}

/// The folders of the sidebar.
extension CustomTableRowView: HoverMarking {
    func hoverMark(at point: NSPoint) -> HoverMark? {
        // The same shape as the selection
        isSelected || selectionHighlightStyle == .none ? nil
            : HoverMark(view: self, area: bounds.insetBy(dx: 8, dy: 1.5), radius: 4, strength: HoverMark.raised)
    }
}

extension LearnMoreClickableLabel: HoverMarking {
    func hoverMark(at point: NSPoint) -> HoverMark? {
        HoverMark(view: self, area: bounds.insetBy(dx: -4, dy: -2), radius: 5)
    }
}
