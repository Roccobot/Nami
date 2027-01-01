//
//  TitleBarAutoHide.swift
//  Nami
//
//  The title bar of a browser window hides and comes back as one piece. Over an image or a video it
//  always hides, and in a window the three buttons of macOS stay, on the image; over the thumbnails
//  it hides only with the option of the General settings. It comes back when the pointer rests at
//  the top edge of the window: one that only passes there, on its way to somewhere, moves nothing.
//  Hiding the toolbar alone (isVisible of NSToolbar) makes the window shorter where the content is
//  below the bar, and goes to every tab of the window, the ones with the thumbnails too. Here the
//  view that holds the whole title bar hides, or what it has beside the three buttons, and the
//  toolbar stays as it is. The tabs are not in it: they are at the bottom (PanelStrip.swift).
//  While the bar hides by itself the content runs under it (fullSizeContentView), so the image
//  never moves; while it stays, the content is below it.
//
//  In full screen macOS moves the title bar to a window of its own. The same view hides there too,
//  three buttons included, and the same strip brings it back: with the option of macOS
//  (autoHideToolbar of NSApplication.PresentationOptions) and a menu bar always on screen, the
//  content goes down as soon as the pointer is near the top, over an empty strip, and the title bar
//  comes only later.
//
//  AppKit has no public name for that view: it is the one two levels above the close button. In
//  a macOS that arranges the title bar in another way, only the toolbar and the window buttons
//  hide.
//
//  macOS blurs the top of what scrolls under a title bar, as high as the bar, and goes on while the
//  bar is hidden: the first row of thumbnails would be under a veil. That view has no public name
//  either: it goes away with the bar, and where there is none nothing changes.
//

import Cocoa

/// Whether the title bar hides by itself over the thumbnails too.
enum ToolbarHiding {
    static let key = "autoHideToolbar"
    /// A menu with three choices: never, over an image alone, always.
    static let oldKey = "titleBarHiding"

    /// The choice in the preferences. Who had the menu on its last choice keeps what it did.
    static func stored(in defaults: UserDefaults = .standard) -> Bool {
        if let choice = defaults.string(forKey: oldKey) { return choice == "always" }
        return defaults.bool(forKey: key)
    }

    /// The choice at work. A new one goes to every window at once.
    static var isOn: Bool {
        get { globalVar.hidesToolbar }
        set {
            guard newValue != isOn else { return }
            globalVar.hidesToolbar = newValue
            UserDefaults.standard.set(newValue, forKey: key)
            UserDefaults.standard.removeObject(forKey: oldKey)
            for case let controller as WindowController in (NSApp.delegate as? AppDelegate)?.windowControllers ?? [] {
                controller.applyTitleBarHiding()
                // The sidebar begins with a line that keeps clear of the bar that comes over it
                controller.paneViewControllers.forEach { $0.refreshTreeView() }
            }
            NotificationCenter.default.post(name: ViewerOptions.changed, object: nil)
        }
    }

    /// The option of the General pane.
    static func option() -> NSView {
        let checkbox = OptionCheckbox(NSLocalizedString("Auto-hide", comment: "General settings: checkbox after the label 'Toolbar:'; the toolbar hides over the thumbnails"), value: { isOn }, change: { isOn = $0 })
        return InfoButton.beside(checkbox, NSLocalizedString("The toolbar of the thumbnails appears when you rest the pointer at the top of the window. Over an image or a video it always works this way.", comment: "General settings: text of the ⓘ next to the checkbox 'Auto-hide'"))
    }
}

extension WindowController {

    /// The strip along the top edge of the window that brings the title bar back.
    static let titleBarRevealHeight: CGFloat = 40
    /// How long the pointer has to rest there.
    static let titleBarRevealDelay: TimeInterval = 0.6

    /// The view that holds the whole title bar. In full screen macOS moves it to a window of its own.
    private var titleBarContainer: NSView? {
        guard let container = window?.standardWindowButton(.closeButton)?.superview?.superview,
              container !== window?.contentView?.superview else { return nil }
        return container
    }

    /// All that the title bar has beside the three buttons: what is next to them, and the grounds
    /// next to the view that holds them.
    private var titleBarParts: [NSView] {
        guard let container = titleBarContainer, let bar = window?.standardWindowButton(.closeButton)?.superview else { return [] }
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window?.standardWindowButton($0) }
        return container.subviews.filter { $0 !== bar } + bar.subviews.filter { part in !buttons.contains { $0 === part } }
    }

    /// How high the title bar is now, hidden or not.
    private var titleBarContainerHeight: CGFloat { titleBarContainer?.bounds.height ?? Self.titleBarRevealHeight }

    /// Keeps the top edge that macOS gave to the window on its way into full screen, as it would be
    /// with the content under the title bar: a window whose bar stays is shorter by the bar.
    func noteFullScreenFrame() {
        guard let window = window else { return }
        fullScreenTop = window.frame.maxY + (hidesTitleBar ? 0 : titleBarContainerHeight)
    }

    /// The tabs of a window go out of full screen together.
    func forgetFullScreenFrame() {
        fullScreenTop = nil
        for case let other as WindowController in (window?.tabbedWindows ?? []).map(\.windowController) { other.fullScreenTop = nil }
    }

    /// In full screen macOS makes room for a title bar that stays only on the way in: an image opened
    /// from the thumbnails would leave that room empty, and the thumbnails after an image would begin
    /// under the bar. A tab comes with the size of the one before it.
    func settleFullScreenFrame() {
        guard let window = window, isInFullScreen else { return }
        let others = (window.tabbedWindows ?? []).lazy.compactMap { ($0.windowController as? WindowController)?.fullScreenTop }
        guard let top = fullScreenTop ?? others.first else { return }
        var frame = window.frame
        frame.size.height = top - (hidesTitleBar ? 0 : titleBarContainerHeight) - frame.minY
        if abs(frame.height - window.frame.height) > 0.5 { window.setFrame(frame, display: false) }
    }

    private var isInFullScreen: Bool { window?.styleMask.contains(.fullScreen) == true }

    /// Whether the title bar hides by itself in this window, as it is now.
    var hidesTitleBar: Bool { window?.styleMask.contains(.fullSizeContentView) == true }

    /// Whether every pane shows an image or a video, or is about to.
    func showsPictures(opening pane: ViewController?) -> Bool {
        let panes = paneViewControllers
        return !panes.isEmpty && panes.allSatisfy { $0 === pane || $0.publicVar.isInLargeView }
    }

    /// Settles the title bar and the tabs for what the window shows now. Before a pane opens an image,
    /// with that pane: the image is then measured for the room it is going to have.
    func applyTitleBarHiding(opening pane: ViewController? = nil) {
        guard let window = window else { return }
        let pictures = showsPictures(opening: pane), hides = pictures || ToolbarHiding.isOn
        keepsWindowButtons = pictures
        // The bar comes back while the content is still under it, then the content goes down
        if !hides {
            // Over the thumbnails again, with their buttons and not with those of the image
            if isTitleBarHidden { updateToolbarSync() }
            showTitleBar()
        }
        // One that is in use stays until the pointer leaves it
        let stays = hidesTitleBar && isTitleBarShown && isPointerAtTitleBar
        if hides != hidesTitleBar {
            let frame = window.frame
            if hides { window.styleMask.insert(.fullSizeContentView) } else { window.styleMask.remove(.fullSizeContentView) }
            if window.frame != frame { window.setFrame(frame, display: false) }
            settleFullScreenFrame()
        }
        if hides, !stays { hideTitleBar() }
        layoutTitleBarGround()
        settlePanels()
    }

    var isTitleBarShown: Bool {
        window?.toolbar?.isVisible == true && titleBarContainer?.isHidden != true && hiddenTitleBarParts.isEmpty
    }

    var isTitleBarHidden: Bool {
        guard let container = titleBarContainer else { return window?.toolbar?.isVisible == false }
        return container.isHidden || !hiddenTitleBarParts.isEmpty
    }

    /// Whether the title bar is hidden but for the three buttons of macOS.
    var showsWindowButtonsAlone: Bool { !hiddenTitleBarParts.isEmpty && titleBarContainer?.isHidden == false }

    /// The height of the title bar when it shows.
    var titleBarHeight: CGFloat { Self.titleBarRevealHeight }

    /// The bottom edge of the title bar on show, on the screen; nil while hidden.
    private var titleBarBottomOnScreen: CGFloat? {
        guard isTitleBarShown, let container = titleBarContainer, let host = container.window else { return nil }
        return host.convertToScreen(container.convert(container.bounds, to: nil)).minY
    }

    /// The same in the coordinates of the window. In full screen the bar is not of this window.
    private var titleBarBottom: CGFloat? {
        guard !isInFullScreen, let bottom = titleBarBottomOnScreen else { return nil }
        return window?.convertPoint(fromScreen: NSPoint(x: 0, y: bottom)).y
    }

    /// How much of a view the title bar on show covers, from the top edge of the view.
    func titleBarOverlap(on view: NSView) -> CGFloat {
        guard let bottom = titleBarBottom else { return 0 }
        return max(0, view.convert(view.bounds, to: nil).maxY - bottom)
    }

    /// Whether a point of the window belongs to the title bar: the strip that brings it back and,
    /// while it shows, the whole of it.
    func isPointInTitleBar(_ point: NSPoint) -> Bool {
        guard let window = window, !isInFullScreen else { return false }
        return point.y > min(window.frame.height - Self.titleBarRevealHeight, titleBarBottom ?? .infinity)
    }

    /// Whether the pointer is at the top edge of the window or on the title bar. In full screen the
    /// menu bar counts too: it is right above, and the pointer comes back from it.
    private var isPointerAtTitleBar: Bool {
        guard let window = window else { return false }
        let pointer = NSEvent.mouseLocation, frame = window.frame
        let top = isInFullScreen ? max(frame.maxY, window.screen?.frame.maxY ?? 0) : frame.maxY
        guard pointer.x >= frame.minX, pointer.x <= frame.maxX, pointer.y <= top else { return false }
        return pointer.y > min(frame.maxY - Self.titleBarRevealHeight, titleBarBottomOnScreen ?? .infinity)
    }

    /// Hides the title bar when the pointer leaves it, and brings it back when it rests at the top
    /// edge of the window. To be called every time the pointer moves: a move starts the wait again.
    func updateTitleBar() {
        titleBarTimer?.invalidate()
        titleBarTimer = nil
        guard hidesTitleBar else { return }
        guard isPointerAtTitleBar else { return hideTitleBar() }
        if isTitleBarShown {
            layoutTitleBarGround()
            watchPointerLeaving()
        } else {
            titleBarTimer = Timer.scheduledTimer(withTimeInterval: Self.titleBarRevealDelay, repeats: false) { [weak self] _ in
                self?.revealTitleBar()
            }
        }
    }

    /// The pointer has rested at the top edge. With a button down it is dragging something.
    private func revealTitleBar() {
        guard hidesTitleBar, isPointerAtTitleBar, NSEvent.pressedMouseButtons == 0 else { return }
        showTitleBar()
        layoutTitleBarGround()
        watchPointerLeaving()
    }

    /// Through the top edge the pointer leaves the window without a last move in it. A menu of the
    /// bar stops this timer while it is open, and a popover holds the bar.
    private func watchPointerLeaving() {
        titleBarTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] timer in
            guard let self = self, self.hidesTitleBar, self.isTitleBarShown, let window = self.window else { return timer.invalidate() }
            guard !window.frame.contains(NSEvent.mouseLocation), !self.isPointerAtTitleBar, window.childWindows?.isEmpty != false else { return }
            self.hideTitleBar()
        }
    }

    /// Hides or shows the title bar as a whole, or all of it but the three buttons. Before it shows,
    /// the toolbar takes its place, so nothing slides on screen. False where that view is not to be
    /// found.
    @discardableResult
    func setTitleBarContainer(hidden: Bool) -> Bool {
        guard let container = titleBarContainer else { return false }
        if !hidden { container.superview?.layoutSubtreeIfNeeded() }
        let parts = hidden && keepsWindowButtons && !isInFullScreen ? titleBarParts : []
        // Only what was on show: a part that macOS keeps hidden stays so when the bar comes back
        let hiding = parts.filter { part in !part.isHidden || hiddenTitleBarParts.contains { $0 === part } }
        for part in hiddenTitleBarParts where !hiding.contains(where: { $0 === part }) { part.isHidden = false }
        for part in hiding { part.isHidden = true }
        hiddenTitleBarParts = hiding
        container.isHidden = hidden && hiding.isEmpty
        if !hidden { (window?.contentViewController as? PaneContainerViewController)?.layoutPaneCloseButtons() }
        layoutTitleBarGround()
        // Again when the toolbar has taken its final height
        if !hidden { DispatchQueue.main.async { [weak self] in self?.layoutTitleBarGround() } }
        return true
    }

    /// Whether the title bar is hidden as it has to be now: whole, or but for the three buttons.
    var isTitleBarHiddenInPlace: Bool {
        guard isTitleBarHidden else { return false }
        guard keepsWindowButtons, !isInFullScreen else { return !showsWindowButtonsAlone }
        return showsWindowButtonsAlone && !titleBarParts.contains { !$0.isHidden }
    }

    /// The veil of macOS over the top of what scrolls is there only while the title bar is.
    func settleTopVeils() {
        let hides = hidesTitleBar && isTitleBarHidden
        for pane in paneViewControllers {
            for scrolling in [pane.mainScrollView, pane.outlineScrollView] {
                for veil in scrolling?.topVeils ?? [] where veil.isHidden != hides { veil.isHidden = hides }
            }
        }
    }

    /// Puts the ground under the title bar on show, and takes it away when it hides.
    func layoutTitleBarGround() {
        settleTopVeils()
        guard let content = window?.contentView else { return }
        let existing = content.subviews.lazy.compactMap { $0 as? TitleBarGround }.first
        guard hidesTitleBar, let bottom = titleBarBottom else {
            existing?.isHidden = true
            return
        }
        let ground = existing ?? TitleBarGround()
        if existing == nil { content.addSubview(ground) }
        let y = content.convert(NSPoint(x: 0, y: bottom), from: nil).y
        let frame = NSRect(x: 0, y: y, width: content.bounds.width, height: content.bounds.maxY - y)
        if ground.frame != frame { ground.frame = frame }
        ground.isHidden = false
    }

    /// Entering or leaving full screen, macOS moves the title bar and can show it again.
    func reapplyTitleBar() {
        if hidesTitleBar { setTitleBarContainer(hidden: false) }
        applyTitleBarHiding()
    }

    /// Every tab is a window with a title bar of its own: the other tabs follow the one on show,
    /// so choosing one doesn't make the bar blink. A bar that always stays, over the thumbnails, says
    /// nothing to those that hide. Just after, because a toolbar takes a few
    /// milliseconds to lay out.
    func matchTitleBarOfOtherTabs() {
        guard let window = window, let tabs = window.tabbedWindows, tabs.count > 1,
              window.tabGroup?.selectedWindow === window else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self = self, self.window?.tabGroup?.selectedWindow === self.window else { return }
            for case let other as WindowController in (self.window?.tabbedWindows ?? []).map(\.windowController) where other !== self && other.hidesTitleBar {
                if self.isTitleBarShown && self.hidesTitleBar { other.showTitleBar() } else { other.hideTitleBar() }
            }
        }
    }
}

extension NSScrollView {
    /// The views with which macOS blurs the content under a title bar.
    var topVeils: [NSView] { subviews.filter { NSStringFromClass(type(of: $0)).contains("ScrollPocket") } }
}

/// What the title bar stands on while it shows over the content. The system draws a ground under
/// a toolbar only over something that scrolls: over a bright photo the name of the file could not
/// be read. Same material and same line as the status bar at the bottom of the image.
final class TitleBarGround: NSVisualEffectView {
    private let line = NSBox()

    init() {
        super.init(frame: .zero)
        material = .titlebar
        blendingMode = .withinWindow
        state = .followsWindowActiveState
        autoresizingMask = [.width, .minYMargin]
        line.boxType = .separator
        line.frame = NSRect(x: 0, y: 0, width: 0, height: 1)
        line.autoresizingMask = [.width, .maxYMargin]
        addSubview(line)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Clicks go to the title bar above it
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
