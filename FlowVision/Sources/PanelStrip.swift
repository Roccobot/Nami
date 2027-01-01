//
//  PanelStrip.swift
//  Nami
//
//  The tabs of a window, at the bottom: a pill at the center of the status bar while the window shows
//  an image or a video, a bar as wide as the window under the thumbnails and under a split view. With a
//  tab alone there is nothing to choose, and nothing shows. The tabs are windows of macOS in a group
//  (BrowserWindow.swift), each with a strip of its own where it is the one on show: a click on another
//  brings that window to the front.
//
//  A tab dragged along the strip takes another place; dragged away from it, it goes to the strip of
//  another window, or becomes a window where it is dropped. Files held on a tab open it.
//

import Cocoa

// MARK: - The group

enum PanelOrder {
    static func panels(of window: NSWindow?) -> [NSWindow] {
        guard let window = window else { return [] }
        return window.tabGroup?.windows ?? [window]
    }

    /// Gives the tabs of a group their order. AppKit takes a tab from one place to another only if it
    /// leaves the group first, and the one on show can't leave without a flash: the others move
    /// around it.
    static func arrange(_ group: NSWindowTabGroup, as wanted: [NSWindow]) {
        guard Set(wanted.map { ObjectIdentifier($0) }) == Set(group.windows.map { ObjectIdentifier($0) }) else { return }
        for index in wanted.indices {
            for _ in wanted where group.windows[index] !== wanted[index] {
                let isOnShow = wanted[index] === group.selectedWindow
                let moving = isOnShow ? group.windows[index] : wanted[index]
                group.removeWindow(moving)
                group.insertWindow(moving, at: isOnShow ? group.windows.count : index)
            }
        }
    }

    /// Takes a tab to a place of the group of a window, its own or another one.
    static func bring(_ panel: NSWindow, to window: NSWindow, at place: Int) {
        guard let group = window.tabGroup else { return }
        if group.windows.contains(panel) {
            let before = group.windows.prefix(place).filter { $0 !== panel }.count
            var order = group.windows.filter { $0 !== panel }
            order.insert(panel, at: min(before, order.count))
            arrange(group, as: order)
            return
        }
        if let old = panel.tabGroup, old.windows.count > 1 { old.removeWindow(panel) }
        group.insertWindow(panel, at: min(max(place, 0), group.windows.count))
        panel.makeKeyAndOrderFront(nil)
    }

    /// Makes a tab a window of its own. With a point of the screen, the one where it is dropped, the
    /// bottom of the window goes there, and the window stays on that screen.
    static func detach(_ panel: NSWindow, at point: NSPoint? = nil) {
        guard let group = panel.tabGroup, group.windows.count > 1 else { return }
        var frame = panel.frame
        group.removeWindow(panel)
        if let point = point {
            frame.origin = NSPoint(x: point.x - frame.width / 2, y: point.y - PanelBar.height / 2)
        } else {
            frame.origin = NSPoint(x: frame.minX + 24, y: frame.minY - 24)
        }
        let screens = NSScreen.screens
        if let room = (point.flatMap { point in screens.first { $0.frame.contains(point) } } ?? panel.screen ?? screens.first)?.visibleFrame {
            frame.origin.x = max(room.minX, min(frame.minX, room.maxX - frame.width))
            frame.origin.y = min(max(frame.minY, room.minY), room.maxY - frame.height)
        }
        panel.setFrameOrigin(frame.origin)
        // Ordered to the front it would join the tabs of the window in front
        let mode = panel.tabbingMode
        panel.tabbingMode = .disallowed
        panel.makeKeyAndOrderFront(nil)
        panel.tabbingMode = mode
    }
}

/// A tab on its way out of a strip. Meanwhile every window has a strip to take it, those with one tab
/// too.
enum PanelDrag {
    static let type = NSPasteboard.PasteboardType("com.roccobot.nami.panel")
    private(set) static weak var panel: NSWindow? {
        didSet { for case let controller as WindowController in NSApp.windows.map(\.windowController) { controller.settlePanels() } }
    }

    static func begin(_ panel: NSWindow) { self.panel = panel }
    static func end() { panel = nil }
}

// MARK: - Where the tabs are

extension WindowController {
    /// Puts the tabs where they go for what the window shows, or takes them away.
    func settlePanels() {
        guard let window = window, let container = paneContainer else { return }
        let panels = PanelOrder.panels(of: window)
        let isShown = panels.count > 1 || (PanelDrag.panel != nil && PanelDrag.panel !== window)
        // Over images alone the title bar keeps its three buttons (TitleBarAutoHide.swift)
        let isOnStatusBar = keepsWindowButtons && !container.isSplit
        container.showPanels(isShown && !isOnStatusBar ? panels : [])
        for pane in container.panes { pane.imageStatusBar?.showPanels(isShown && isOnStatusBar ? panels : []) }
    }

    /// The strip on show.
    var panelStrip: PanelStrip? {
        paneContainer?.panelBar?.strip ?? mainViewController?.imageStatusBar?.panelStrip
    }

    /// Whether a point of the window is on the tabs.
    func isPointOnPanels(_ point: NSPoint) -> Bool {
        let view: NSView? = paneContainer?.panelBar ?? mainViewController?.imageStatusBar?.panelStrip
        guard let view = view, !view.isHiddenOrHasHiddenAncestor else { return false }
        return view.bounds.contains(view.convert(point, from: nil))
    }
}

/// The bar under the thumbnails: the tabs, and the button for a new one.
final class PanelBar: NSVisualEffectView {
    static let height: CGFloat = 32

    let strip = PanelStrip(.bar)
    private let line = NSBox()
    private let plus = NSButton()

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .titlebar
        blendingMode = .withinWindow
        state = .followsWindowActiveState
        line.boxType = .separator
        let title = NSLocalizedString("New Tab", comment: "新标签页")
        plus.image = NSImage(systemSymbolName: "plus", accessibilityDescription: title)?.withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
        plus.title = ""
        plus.isBordered = false
        plus.contentTintColor = .secondaryLabelColor
        plus.refusesFirstResponder = true
        plus.toolTip = title
        plus.target = self
        plus.action = #selector(addPanel(_:))
        [line, strip, plus].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func addPanel(_ sender: Any?) { (window?.windowController as? WindowController)?.newtabAction(sender) }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        placeParts()
    }

    func placeParts() {
        let middle = (bounds.height - 1) / 2, side: CGFloat = 24, margin: CGFloat = 8
        line.frame = NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
        plus.frame = NSRect(x: bounds.width - margin - side, y: middle - side / 2, width: side, height: side)
        strip.frame = NSRect(x: margin, y: middle - side / 2, width: max(0, plus.frame.minX - 4 - margin), height: side)
    }
}

// MARK: - The strip

final class PanelStrip: NSView, HoverOwner, NSDraggingSource {
    enum Style { case pill, bar }

    let style: Style
    private(set) var tabs: [PanelTab] = []
    /// Of all the tabs, when they don't fit: how much of them is past the left edge.
    private var offset: CGFloat = 0
    private var hovered: PanelTab? {
        didSet {
            guard hovered !== oldValue else { return }
            oldValue?.isHovered = false
            hovered?.isHovered = true
        }
    }
    /// Where a tab of another window, or of this one, would go.
    private var dropPlace: Int? {
        didSet { if dropPlace != oldValue { layoutMark() } }
    }
    private let mark = NSBox()
    private var spring: (tab: PanelTab, since: Date)?

    static let pillHeight: CGFloat = 20
    /// Between the edge of the strip and the tabs.
    private static let inset: CGFloat = 1
    private static let pillTab: ClosedRange<CGFloat> = 72...140
    /// Under this width of a tab the strip scrolls.
    private var narrowest: CGFloat { style == .pill ? 44 : 90 }

    init(_ style: Style) {
        self.style = style
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerCurve = .continuous
        mark.boxType = .custom
        mark.borderWidth = 0
        mark.fillColor = .controlAccentColor
        mark.cornerRadius = 1
        mark.isHidden = true
        addSubview(mark)
        registerForDraggedTypes([PanelDrag.type, .fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.tabGroup)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.cornerRadius = bounds.height / 2
        layer?.backgroundColor = NSColor(name: nil) { $0.isDarkPanel ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.13) }.cgColor
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityChildren() -> [Any]? { tabs }

    /// The clicks are all of the strip, which knows where the tabs are while they move.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, let superview = superview, bounds.contains(convert(point, from: superview)) else { return nil }
        return self
    }

    // MARK: Tabs

    func show(_ panels: [NSWindow]) {
        guard !panels.isEmpty else { return }
        let old = tabs
        tabs = panels.map { panel in old.first { $0.panel === panel } ?? PanelTab(panel, isSmall: style == .pill) }
        for tab in old where !tabs.contains(tab) { tab.removeFromSuperview() }
        for tab in tabs {
            if tab.superview !== self { addSubview(tab, positioned: .below, relativeTo: mark) }
            tab.isChosen = tab.panel === window
            tab.title = tab.panel?.title ?? ""
        }
        if let tab = hovered, !tabs.contains(tab) { hovered = nil }
        layoutTabs(showingChosen: true)
    }

    /// As wide as the longest name asks, the same for every tab.
    var naturalWidth: CGFloat {
        let widest = tabs.map(\.naturalWidth).max() ?? 0
        return CGFloat(tabs.count) * min(max(widest, Self.pillTab.lowerBound), Self.pillTab.upperBound) + 2 * Self.inset
    }

    /// Narrower than this the pill is of no use.
    var smallestWidth: CGFloat { CGFloat(min(tabs.count, 3)) * narrowest + 2 * Self.inset }

    private var tabWidth: CGFloat { max(narrowest, (bounds.width - 2 * Self.inset) / CGFloat(max(tabs.count, 1))) }
    private var longestOffset: CGFloat { max(0, tabWidth * CGFloat(tabs.count) + 2 * Self.inset - bounds.width) }

    private func frame(at index: Int) -> NSRect {
        NSRect(x: Self.inset + CGFloat(index) * tabWidth - offset, y: 0, width: tabWidth, height: bounds.height)
    }

    private func layoutTabs(showingChosen: Bool = false, animated: Bool = false, except moving: PanelTab? = nil) {
        guard !tabs.isEmpty, bounds.width > 0 else { return }
        if showingChosen, let chosen = tabs.firstIndex(where: \.isChosen) {
            let start = CGFloat(chosen) * tabWidth
            offset = min(max(offset, start + tabWidth + 2 * Self.inset - bounds.width), start)
        }
        offset = min(max(offset, 0), longestOffset)
        let chosen = tabs.firstIndex(where: \.isChosen)
        for (index, tab) in tabs.enumerated() {
            // A line between two tabs that the one on show doesn't divide
            tab.hasLine = index > 0 && index != chosen && index - 1 != chosen && moving == nil
            guard tab !== moving else { continue }
            let frame = self.frame(at: index)
            if animated, tab.frame != frame {
                NSAnimationContext.runAnimationGroup {
                    $0.duration = 0.18
                    $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    tab.animator().frame = frame
                }
            } else {
                tab.frame = frame
            }
        }
        refreshTips()
    }

    private func layoutMark() {
        mark.isHidden = dropPlace == nil
        guard let place = dropPlace else { return }
        mark.frame = NSRect(x: min(max(frame(at: place).minX - 1, 2), bounds.width - 4), y: 3, width: 2, height: bounds.height - 6)
    }

    override func setFrameSize(_ newSize: NSSize) {
        let isNew = newSize != frame.size
        super.setFrameSize(newSize)
        guard isNew else { return }
        needsDisplay = true
        layoutTabs(showingChosen: true)
    }

    private func tab(at point: NSPoint) -> PanelTab? { tabs.first { $0.frame.contains(point) } }

    private func choose(_ tab: PanelTab) {
        guard !tab.isChosen else { return }
        tab.panel?.makeKeyAndOrderFront(nil)
    }

    private func close(_ tab: PanelTab) { tab.panel?.close() }

    // MARK: The whole names

    private func refreshTips() {
        removeAllToolTips()
        for tab in tabs where tab.isCut { addToolTip(tab.frame.intersection(bounds), owner: self, userData: nil) }
    }

    @objc func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        tab(at: point)?.title ?? ""
    }

    // MARK: Pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self && $0.options.contains(.mouseMoved) }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { follow(event) }
    override func mouseMoved(with event: NSEvent) { follow(event) }
    override func mouseExited(with event: NSEvent) { hovered = nil }

    private func follow(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        hovered = bounds.contains(point) ? tab(at: point) : nil
        hovered?.isOnCross = hovered?.isPointOnCross(point) ?? false
    }

    override func scrollWheel(with event: NSEvent) {
        guard longestOffset > 0 else { return }
        let along = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
        offset -= along * (event.hasPreciseScrollingDeltas ? 1 : 12)
        layoutTabs()
        follow(event)
    }

    override func otherMouseDown(with event: NSEvent) {}

    /// The middle button closes, as in a browser.
    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2, let tab = tab(at: convert(event.locationInWindow, from: nil)) else { return }
        close(tab)
    }

    override func mouseDown(with event: NSEvent) {
        let start = convert(event.locationInWindow, from: nil)
        guard let window = window, let tab = tab(at: start) else { return }
        let isOnCross = tab.isHovered && tab.isPointOnCross(start)
        let grip = start.x - tab.frame.minX
        var isMoving = false
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let point = convert(next.locationInWindow, from: nil)
            if next.type == .leftMouseUp {
                if isMoving { return settle() }
                if !isOnCross { return choose(tab) }
                if tab.isPointOnCross(point) { close(tab) }
                return
            }
            guard !isOnCross, isMoving || abs(point.x - start.x) > 4 || abs(point.y - start.y) > 4 else { continue }
            // Out of the strip it goes wherever it is taken; not from full screen, where no other window is
            if tabs.count > 1, !window.styleMask.contains(.fullScreen), abs(point.y - bounds.midY) > bounds.height / 2 + 24 {
                return leave(tab, with: next)
            }
            guard tabs.count > 1 else { continue }
            if !isMoving {
                isMoving = true
                tab.isMoving = true
                addSubview(tab, positioned: .below, relativeTo: mark)
            }
            move(tab, to: point.x - grip)
        }
    }

    /// Slides a tab with the pointer, and the others out of its way.
    private func move(_ tab: PanelTab, to x: CGFloat) {
        tab.frame.origin.x = min(max(x, Self.inset), bounds.width - Self.inset - tab.frame.width)
        let place = min(max(Int((tab.frame.midX + offset - Self.inset) / tabWidth), 0), tabs.count - 1)
        guard let now = tabs.firstIndex(of: tab), now != place else { return }
        tabs.remove(at: now)
        tabs.insert(tab, at: place)
        layoutTabs(animated: true, except: tab)
    }

    /// The tabs of the group take the order they have on the strip.
    private func settle() {
        tabs.forEach { $0.isMoving = false }
        layoutTabs(animated: true)
        guard let group = window?.tabGroup else { return }
        PanelOrder.arrange(group, as: tabs.compactMap(\.panel))
    }

    // MARK: Dragging a tab away

    private func leave(_ tab: PanelTab, with event: NSEvent) {
        guard let panel = tab.panel else { return }
        // In the strip it goes back where it was
        show(PanelOrder.panels(of: window))
        tab.isMoving = false
        let item = NSPasteboardItem()
        item.setString(String(panel.windowNumber), forType: PanelDrag.type)
        let dragged = NSDraggingItem(pasteboardWriter: item)
        let point = convert(event.locationInWindow, from: nil)
        dragged.setDraggingFrame(NSRect(x: point.x - tab.frame.width / 2, y: point.y - tab.frame.height / 2, width: tab.frame.width, height: tab.frame.height), contents: tab.picture)
        PanelDrag.begin(panel)
        tab.alphaValue = 0.35
        beginDraggingSession(with: [dragged], event: event, source: self).animatesToStartingPositionsOnCancelOrFail = false
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let panel = PanelDrag.panel
        PanelDrag.end()
        tabs.forEach { $0.alphaValue = 1 }
        // With the button still down it ended with Esc
        guard operation.isEmpty, NSEvent.pressedMouseButtons & 1 == 0, let panel = panel else { return }
        DispatchQueue.main.async { PanelOrder.detach(panel, at: screenPoint) }
    }

    // MARK: Taking a tab, and files held on one

    private func place(of sender: NSDraggingInfo) -> Int {
        let x = convert(sender.draggingLocation, from: nil).x + offset - Self.inset
        return min(max(Int((x / tabWidth).rounded()), 0), tabs.count)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if PanelDrag.panel != nil, sender.draggingPasteboard.types?.contains(PanelDrag.type) == true {
            dropPlace = place(of: sender)
            return .move
        }
        guard let tab = tab(at: convert(sender.draggingLocation, from: nil)), !tab.isChosen else {
            spring = nil
            hovered = nil
            return []
        }
        hovered = tab
        if spring?.tab !== tab { spring = (tab, Date()) }
        if let since = spring?.since, Date().timeIntervalSince(since) >= 0.5 {
            spring = nil
            choose(tab)
        }
        return []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        dropPlace = nil
        spring = nil
        hovered = nil
    }

    override func draggingEnded(_ sender: NSDraggingInfo) { draggingExited(sender) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let panel = PanelDrag.panel, let window = window else { return false }
        let place = place(of: sender)
        // The windows change once the drag is over
        DispatchQueue.main.async { PanelOrder.bring(panel, to: window, at: place) }
        return true
    }

    // MARK: Menu

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let tab = tab(at: convert(event.locationInWindow, from: nil)) else { return nil }
        return menu(of: tab)
    }

    func menu(of tab: PanelTab) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, isEnabled: Bool = true) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = tab.panel
            item.isEnabled = isEnabled
        }
        add(NSLocalizedString("Close Tab", comment: "关闭标签页"), #selector(closePanel(_:)))
        add(NSLocalizedString("Close Other Tabs", comment: "关闭其它标签页"), #selector(closeOtherPanels(_:)), isEnabled: tabs.count > 1)
        menu.addItem(.separator())
        add(NSLocalizedString("Move Tab to New Window", comment: "Menu of a tab: the tab becomes a window of its own"), #selector(detachPanel(_:)), isEnabled: tabs.count > 1)
        return menu
    }

    private func panel(of sender: Any?) -> NSWindow? { (sender as? NSMenuItem)?.representedObject as? NSWindow }

    @objc private func closePanel(_ sender: Any?) { panel(of: sender)?.close() }

    @objc private func closeOtherPanels(_ sender: Any?) {
        guard let kept = panel(of: sender) else { return }
        PanelOrder.panels(of: window).filter { $0 !== kept }.forEach { $0.close() }
    }

    @objc private func detachPanel(_ sender: Any?) { panel(of: sender).map { PanelOrder.detach($0) } }
}

// MARK: - A tab

final class PanelTab: NSView {
    private(set) weak var panel: NSWindow?
    private let isSmall: Bool
    private let label = NSTextField(labelWithString: "")
    private let cross = NSImageView()

    var title = "" {
        didSet {
            guard title != oldValue else { return }
            label.stringValue = title
            needsLayout = true
        }
    }
    /// The one on show in this window.
    var isChosen = false { didSet { if isChosen != oldValue { refresh() } } }
    var isHovered = false { didSet { if isHovered != oldValue { refresh() } } }
    var isOnCross = false { didSet { if isOnCross != oldValue { refresh() } } }
    var isMoving = false { didSet { if isMoving != oldValue { refresh() } } }
    var hasLine = false { didSet { if hasLine != oldValue { needsDisplay = true } } }

    init(_ panel: NSWindow, isSmall: Bool) {
        self.panel = panel
        self.isSmall = isSmall
        super.init(frame: .zero)
        wantsLayer = true
        label.font = .systemFont(ofSize: isSmall ? 10.5 : 11.5, weight: .medium)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingMiddle
        label.setAccessibilityElement(false)
        cross.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: isSmall ? 7 : 8, weight: .bold))
        cross.setAccessibilityElement(false)
        addSubview(label)
        addSubview(cross)
        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilitySubrole(NSAccessibility.Subrole(rawValue: "AXTabButton"))
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var mouseDownCanMoveWindow: Bool { false }

    private func refresh() {
        label.textColor = isChosen ? .labelColor : NSColor.labelColor.withAlphaComponent(0.72)
        cross.isHidden = !isHovered || isMoving
        cross.contentTintColor = isOnCross ? .labelColor : .secondaryLabelColor
        needsLayout = true
        needsDisplay = true
    }

    // MARK: Parts

    private var crossSide: CGFloat { isSmall ? 13 : 16 }
    private var crossArea: NSRect { NSRect(x: isSmall ? 5 : 6, y: (bounds.height - crossSide) / 2, width: crossSide, height: crossSide) }
    private var textWidth: CGFloat { ceil(label.cell?.cellSize.width ?? label.intrinsicContentSize.width) }

    /// For the name and the button that closes, with the same room on the other side.
    var naturalWidth: CGFloat { textWidth + 2 * (crossArea.maxX + 2) }
    /// Whether the name is too long for the tab.
    var isCut: Bool { textWidth > bounds.width - 2 * 8 }

    /// A point of the strip.
    func isPointOnCross(_ point: NSPoint) -> Bool {
        crossArea.insetBy(dx: -2, dy: -2).contains(NSPoint(x: point.x - frame.minX, y: point.y - frame.minY))
    }

    override func layout() {
        super.layout()
        cross.frame = crossArea
        let left = cross.isHidden ? 8 : crossArea.maxX + 2, room = max(0, bounds.width - left - 8)
        let width = min(textWidth, room), height = ceil(label.intrinsicContentSize.height)
        let x = min(max((bounds.width - width) / 2, left), bounds.width - 8 - width)
        label.frame = NSRect(x: x.rounded(), y: ((bounds.height - height) / 2).rounded(), width: width, height: height)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.isDarkPanel
        if hasLine {
            NSColor.labelColor.withAlphaComponent(0.16).setFill()
            NSRect(x: 0, y: bounds.midY - 6, width: 1, height: 12).fill()
        }
        let area = bounds.insetBy(dx: 0.5, dy: 1)
        let shape = NSBezierPath(roundedRect: area, xRadius: area.height / 2, yRadius: area.height / 2)
        if isChosen {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(isDark ? 0.3 : 0.22)
            shadow.shadowBlurRadius = 1
            shadow.shadowOffset = NSSize(width: 0, height: -0.5)
            shadow.set()
            (isDark ? NSColor(white: 0.44, alpha: 1) : .white).setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
        } else if isHovered || isMoving {
            NSColor.labelColor.withAlphaComponent(isMoving ? 0.14 : 0.07).setFill()
            shape.fill()
        }
        if !cross.isHidden, isOnCross {
            NSColor.labelColor.withAlphaComponent(0.12).setFill()
            NSBezierPath(ovalIn: crossArea).fill()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    /// What follows the pointer when the tab leaves its strip: a tab on its own ground.
    var picture: NSImage {
        guard let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return NSImage(size: bounds.size) }
        cacheDisplay(in: bounds, to: bitmap)
        let isDark = effectiveAppearance.isDarkPanel, bounds = self.bounds
        return NSImage(size: bounds.size, flipped: false) { area in
            (isDark ? NSColor(white: 0.3, alpha: 0.92) : NSColor(white: 0.96, alpha: 0.92)).setFill()
            NSBezierPath(roundedRect: area, xRadius: area.height / 2, yRadius: area.height / 2).fill()
            bitmap.draw(in: area)
            return true
        }
    }

    // MARK: Accessibility

    override func accessibilityLabel() -> String? { title }
    override func accessibilityValue() -> Any? { isChosen }
    override func accessibilityPerformPress() -> Bool {
        panel?.makeKeyAndOrderFront(nil)
        return panel != nil
    }
}

private extension NSAppearance {
    var isDarkPanel: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}
