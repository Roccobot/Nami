//
//  PanelStrip.swift
//  Nami
//
//  What is at the center of the bar at the bottom of a window (Views/FootBar.swift): its tabs, or the
//  path of the folder with a tab alone, which has nothing to choose. The bar is the status bar while the
//  window shows an image or a video, and one of the window under the thumbnails and under a split view.
//  The tabs are windows of macOS in a group (BrowserWindow.swift), each with a strip of its own where it
//  is the one on show: a click on another brings that window to the front.
//
//  A tab looks the same from every other one. With thumbnails it has the path of its folder
//  (Views/PathLine.swift): in the tab on show a click on a folder of it opens the folder. With an image it
//  has the name of the file. Where the path isn't there, or not whole, it is on a card that comes where
//  the pointer rests.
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
            frame.origin = NSPoint(x: point.x - frame.width / 2, y: point.y - FootBar.height / 2)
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

// MARK: - Where they are

/// What is at the bottom of a window.
enum PanelFoot {
    case tabs([NSWindow]), path(PanelPlace)
}

extension ViewController {
    /// The folder on show, or the one of the image on show with the name of the image.
    var panelPlace: PanelPlace? {
        fileDB.lock()
        let shown = fileDB.curFolder
        fileDB.unlock()
        let tags = PathTrail.Step(name: NSLocalizedString("Finder Tags", comment: "Finder标签"), path: "/VirtualFinderTagsFolder")
        func trail(_ path: String) -> PathTrail {
            path.hasPrefix(tags.path) ? PathTrail(path, places: [tags]) : PathTrail(path) { FileNameRules.onScreen($0) }
        }
        if publicVar.isInLargeView, let file = largeImageView?.file, let url = URL(string: file.path), !url.path.isEmpty {
            return PanelPlace(trail: trail(url.deletingLastPathComponent().path), file: FileNameRules.onScreen(url.lastPathComponent))
        }
        guard let path = URL(string: shown)?.path, !path.isEmpty else { return nil }
        return PanelPlace(trail: trail(path), file: nil)
    }
}

extension WindowController {
    /// Puts the tabs, or the path, where they go for what the window shows.
    func settlePanels() {
        guard let window = window, let container = paneContainer else { return }
        let panels = PanelOrder.panels(of: window), place = mainViewController?.panelPlace
        // A window with a tab alone shows it while there is one to take from elsewhere
        let hasTabs = panels.count > 1 || (PanelDrag.panel != nil && PanelDrag.panel !== window)
        let foot = hasTabs ? PanelFoot.tabs(panels) : place.map { .path($0) }
        // Over images alone the title bar keeps its three buttons (TitleBarAutoHide.swift)
        let isOnStatusBar = keepsWindowButtons && !container.isSplit
        container.showFoot(isOnStatusBar ? nil : foot)
        container.panelBar?.scheduleUpdate()
        for pane in container.panes { pane.imageStatusBar?.showFoot(isOnStatusBar ? foot : nil) }
        settledPlace = place
    }

    /// The name of the window says when what it shows changes, but not for a folder with the same name.
    func settlePanelsIfMoved() {
        guard mainViewController?.panelPlace != settledPlace else { return }
        (window as? BrowserWindow)?.lookAtPanels(anew: true)
    }

    /// The bar with the tabs or the path.
    var footBar: FootBar? { paneContainer?.panelBar ?? mainViewController?.imageStatusBar }
    /// The strip on show.
    var panelStrip: PanelStrip? { footBar?.panelStrip }
    /// The path on show, of a tab alone.
    var pathLine: PathLine? { footBar?.pathLine }

    /// Whether a point of the window is on the tabs, on the path or on its card.
    func isPointOnPanels(_ point: NSPoint) -> Bool {
        let views: [NSView?] = [paneContainer?.panelBar ?? panelStrip ?? pathLine, footBar?.plus, panelStrip?.card]
        return views.contains { view in
            guard let view = view, view.window != nil, !view.isHiddenOrHasHiddenAncestor else { return false }
            return view.bounds.contains(view.convert(point, from: nil))
        }
    }

    // MARK: The path

    /// Opens a folder of the path: over an image the thumbnails come back first.
    func showFolder(_ folder: URL) {
        guard let pane = mainViewController else { return }
        if pane.publicVar.isInLargeView {
            pane.fileDB.lock()
            let shown = pane.fileDB.curFolder
            pane.fileDB.unlock()
            pane.closeLargeImage(0)
            // Its thumbnails are already there
            if URL(string: shown)?.path == folder.path { return }
        }
        pane.switchDirByDirection(direction: .zero, dest: folder.absoluteString, doCollapse: true, expandLast: true, skip: false, stackDeep: 0)
    }

    func showFolder(atPath path: String) {
        let address = getFileSchemeAbsPath(path)
        guard let folder = URL(string: address.hasSuffix("/") ? address : address + "/") else { return }
        showFolder(folder)
    }

    /// The field of Go to Folder..., over the path at the bottom.
    func editPathBelow() {
        mainViewController?.showGoToFolder(at: pathBelowOnScreen, goesUp: true)
    }

    /// Where the path of this tab is, on the screen.
    var pathBelowOnScreen: NSRect? {
        let view: NSView? = pathLine ?? panelStrip?.tabs.first(where: \.isChosen)
        guard let view = view, let window = view.window, !view.isHiddenOrHasHiddenAncestor else { return nil }
        return window.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

// MARK: - The strip

final class PanelStrip: NSView, HoverOwner, NSDraggingSource {
    private(set) var tabs: [PanelTab] = []
    /// Of all the tabs, when they don't fit: how much of them is past the left edge.
    private var offset: CGFloat = 0
    private var hovered: PanelTab? {
        didSet {
            guard hovered !== oldValue else { return }
            oldValue?.isHovered = false
            hovered?.isHovered = true
            lookAtCard()
        }
    }
    /// Where a tab of another window, or of this one, would go.
    private var dropPlace: Int? {
        didSet { if dropPlace != oldValue { layoutMark() } }
    }
    private let mark = NSBox()
    private var spring: (tab: PanelTab, since: Date)?

    static let height: CGFloat = 22
    /// Between the edge of the strip and the tabs.
    private static let inset: CGFloat = 1
    /// Under this width of a tab the strip scrolls.
    private static let narrowest: CGFloat = 72

    init() {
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
        tabs = panels.map { panel in old.first { $0.panel === panel } ?? PanelTab(panel) }
        for tab in old where !tabs.contains(tab) { tab.removeFromSuperview() }
        for tab in tabs {
            if tab.superview !== self { addSubview(tab, positioned: .below, relativeTo: mark) }
            tab.isChosen = tab.panel === window
            tab.title = tab.panel?.title ?? ""
            tab.place = (tab.panel?.windowController as? WindowController)?.mainViewController?.panelPlace
        }
        if let tab = hovered, !tabs.contains(tab) { hovered = nil }
        refreshCard()
        layoutTabs(showingChosen: true)
    }

    /// The width that each tab asks for: of the longest of the paths of their folders, over an image too.
    var askedWidth: CGFloat { min(wholeWidth, PanelTab.widest) }
    /// With which every tab has its whole path, its part of the edges of the strip included.
    var wholeWidth: CGFloat { (tabs.map(\.wholeWidth).max() ?? 0) + ceil(2 * Self.inset / CGFloat(max(tabs.count, 1))) }

    private var tabWidth: CGFloat { max(Self.narrowest, (bounds.width - 2 * Self.inset) / CGFloat(max(tabs.count, 1))) }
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

    // MARK: The pencils

    private func refreshTips() {
        removeAllToolTips()
        // A tab without its whole path has a card for it
        for line in tabs.compactMap(\.line) where !line.pencilArea.isEmpty {
            addToolTip(line.convert(line.pencilArea, to: self).intersection(bounds), owner: self, userData: nil)
        }
    }

    @objc func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        guard let line = tab(at: point)?.line else { return "" }
        return line.tip(at: line.convert(point, from: self))
    }

    // MARK: The card with the path

    private(set) var card: PathCard?
    private var cardTimer: Timer?
    /// How long the pointer rests on a tab before the card comes, and how long the card waits for the
    /// pointer that left the tab to reach it.
    static let cardDelay: TimeInterval = 0.5, cardGrace: TimeInterval = 0.35

    private func lookAtCard() {
        cardTimer?.invalidate()
        cardTimer = nil
        if let tab = hovered, tab.hasCard {
            // With one already there the next comes at once
            if card != nil { return showCard(of: tab) }
            cardTimer = .scheduledTimer(withTimeInterval: Self.cardDelay, repeats: false) { [weak self, weak tab] _ in
                guard let self = self, let tab = tab, self.hovered === tab, NSEvent.pressedMouseButtons == 0 else { return }
                self.showCard(of: tab)
            }
        } else if card != nil {
            cardTimer = .scheduledTimer(withTimeInterval: Self.cardGrace, repeats: true) { [weak self] _ in self?.letCardGo() }
        }
    }

    private func letCardGo() {
        if let card = card, let window = window, window.isVisible, card.bounds.insetBy(dx: -4, dy: -8).contains(card.convert(window.mouseLocationOutsideOfEventStream, from: nil)) || hovered?.hasCard == true { return }
        // The field that the pencil opened is over it
        hideCard()
    }

    func showCard(of tab: PanelTab) {
        guard let root = window?.contentView, let panel = tab.panel, let place = tab.place, !isHiddenOrHasHiddenAncestor else { return }
        let card = self.card ?? PathCard()
        self.card = card
        card.line.open = { [weak self, weak panel] path in
            self?.hideCard()
            panel?.makeKeyAndOrderFront(nil)
            (panel?.windowController as? WindowController)?.showFolder(atPath: path)
        }
        card.line.edit = { [weak self, weak tab] in
            self?.hideCard()
            if let tab = tab { self?.edit(tab) }
        }
        card.show(place, of: panel, over: tab.convert(tab.bounds, to: root), in: root)
    }

    func hideCard() {
        cardTimer?.invalidate()
        cardTimer = nil
        card?.removeFromSuperview()
        card = nil
    }

    /// The image of its tab is another one, or the tab is gone.
    private func refreshCard() {
        guard let card = card else { return }
        guard let tab = tabs.first(where: { $0.panel === card.panel }), tab.hasCard else { return hideCard() }
        showCard(of: tab)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { hideCard() }
    }

    /// The pencil: the tab comes to the front, and its path becomes a field.
    private func edit(_ tab: PanelTab) {
        let controller = tab.panel?.windowController as? WindowController
        guard !tab.isChosen else { controller?.editPathBelow(); return }
        tab.panel?.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { controller?.editPathBelow() }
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
        hovered?.line?.hovered = part(at: point)?.part
    }

    /// The pencil of a tab, or a folder of the path of the one on show.
    private func part(at point: NSPoint) -> (line: PathLine, part: PathLine.Part)? {
        guard let tab = tab(at: point), !tab.isPointOnCross(point), let line = tab.line, let part = line.part(at: line.convert(point, from: self)) else { return nil }
        return (line, part)
    }

    override func scrollWheel(with event: NSEvent) {
        guard longestOffset > 0 else { return }
        hideCard()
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
        hideCard()
        let isOnCross = tab.isHovered && tab.isPointOnCross(start), pressed = part(at: start)?.part
        let grip = start.x - tab.frame.minX
        var isMoving = false
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let point = convert(next.locationInWindow, from: nil)
            if next.type == .leftMouseUp {
                if isMoving { return settle() }
                if let pressed = pressed, self.tab(at: point) === tab, part(at: point)?.part == pressed {
                    return pressed == .pencil ? edit(tab) : tab.line?.perform(pressed) ?? ()
                }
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
    private let label = NSTextField(labelWithString: "")
    private let cross = NSImageView()
    /// The path in place of the name, for a folder.
    private(set) var line: PathLine?

    /// What the tab shows.
    var place: PanelPlace? {
        didSet {
            guard place != oldValue else { return }
            if let place = place, place.file == nil {
                let line = self.line ?? PathLine(isInTab: true)
                if self.line == nil { addSubview(line, positioned: .below, relativeTo: cross) }
                self.line = line
                line.isChosen = isChosen
                line.isPointerOver = isHovered && !isMoving
                line.place = place
                line.open = { [weak self] in (self?.panel?.windowController as? WindowController)?.showFolder(atPath: $0) }
            } else {
                line?.removeFromSuperview()
                line = nil
            }
            label.isHidden = line != nil
            needsLayout = true
        }
    }
    /// The name alone, or a path cut short, doesn't say where it is.
    var hasCard: Bool { place != nil && line?.isCut != false && !isOnCross && !isMoving }

    var title = "" {
        didSet {
            guard title != oldValue else { return }
            label.stringValue = title
            needsLayout = true
        }
    }
    /// The one on show in this window.
    var isChosen = false { didSet { if isChosen != oldValue { refresh() } } }
    var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
            if !isHovered { line?.hovered = nil }
            refresh()
        }
    }
    var isOnCross = false { didSet { if isOnCross != oldValue { refresh() } } }
    var isMoving = false { didSet { if isMoving != oldValue { refresh() } } }
    var hasLine = false { didSet { if hasLine != oldValue { needsDisplay = true } } }

    init(_ panel: NSWindow) {
        self.panel = panel
        super.init(frame: .zero)
        wantsLayer = true
        label.font = .systemFont(ofSize: 11, weight: .medium)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingMiddle
        label.setAccessibilityElement(false)
        cross.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 7.5, weight: .bold))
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

    /// A name that is not the chosen one. It follows the theme: asked outside of a drawing,
    /// `withAlphaComponent` gives the color of the theme of that moment, and keeps it.
    static let quiet = NSColor(name: nil) { look in
        var color = NSColor.labelColor
        look.performAsCurrentDrawingAppearance { color = NSColor.labelColor.withAlphaComponent(0.72) }
        return color
    }

    private func refresh() {
        label.textColor = isChosen ? .labelColor : Self.quiet
        line?.isChosen = isChosen
        line?.isPointerOver = isHovered && !isMoving
        cross.isHidden = !isHovered || isMoving
        cross.contentTintColor = isOnCross ? .labelColor : .secondaryLabelColor
        needsLayout = true
        needsDisplay = true
    }

    // MARK: Parts

    /// A tab is never wider than this, and the path of its folder is whole within it.
    static let widest: CGFloat = 300
    private static let narrowestAsked: CGFloat = 120
    var wholeWidth: CGFloat {
        let path = place.map { PathLine.widthInTab(of: $0.trail) } ?? 0
        return max(path + 2 * crossArea.minX + Self.crossSide + 4, Self.narrowestAsked)
    }

    private static let crossSide: CGFloat = 14
    private var crossArea: NSRect { NSRect(x: 5, y: (bounds.height - Self.crossSide) / 2, width: Self.crossSide, height: Self.crossSide) }
    private var textWidth: CGFloat { ceil(label.cell?.cellSize.width ?? label.intrinsicContentSize.width) }

    /// A point of the strip.
    func isPointOnCross(_ point: NSPoint) -> Bool {
        crossArea.insetBy(dx: -2, dy: -2).contains(NSPoint(x: point.x - frame.minX, y: point.y - frame.minY))
    }

    override func layout() {
        super.layout()
        cross.frame = crossArea
        // Between the button that closes and the pencil, which have the same room and come together
        line?.frame = NSRect(x: crossArea.maxX + 4, y: 0, width: max(0, bounds.width - crossArea.maxX - 4 - crossArea.minX), height: bounds.height)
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

    override func accessibilityLabel() -> String? { line?.fullText ?? title }
    override func accessibilityValue() -> Any? { isChosen }
    override func accessibilityPerformPress() -> Bool {
        panel?.makeKeyAndOrderFront(nil)
        return panel != nil
    }
}

private extension NSAppearance {
    var isDarkPanel: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}
