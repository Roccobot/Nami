//
//  MouseScroll.swift
//  Nami
//
//  Every scroll over the large image: which device it comes from and what it does. The rules are
//  in LargeImageZoom.swift (mouse) and LargeImagePan.swift (trackpad). Also the options that let a
//  wheel or a Magic Mouse change image, or that reverse their direction, with their rows in the
//  Features settings.
//  Up and down zoom unless one of the first two is on; then, on an image larger than the view, they
//  move it, as for comics and long screenshots, and a mouse zooms with Shift. With Command, or with
//  a button of the mouse down, every device zooms. This takes the place of two options of
//  FlowVision, taken away here: the wheel that zooms and 'Activate Pan Scrolling After Zoom'.
//

import Cocoa

enum MouseOptions {
    enum Axis: String { case sideways, upAndDown }

    static let wheelKey = "wheelChangesImage"
    static let magicMouseKey = "magicMouseChangesImage"
    static let magicMouseAxisKey = "magicMouseAxis"

    /// Up and down with a wheel change image and don't zoom.
    static var wheelChangesImage: Bool {
        get { UserDefaults.standard.bool(forKey: wheelKey) }
        set { UserDefaults.standard.set(newValue, forKey: wheelKey) }
    }

    /// Scrolling on a Magic Mouse changes image, along `magicMouseAxis`.
    static var magicMouseChangesImage: Bool {
        get { UserDefaults.standard.bool(forKey: magicMouseKey) }
        set { UserDefaults.standard.set(newValue, forKey: magicMouseKey) }
    }

    static var magicMouseAxis: Axis {
        get { UserDefaults.standard.string(forKey: magicMouseAxisKey).flatMap(Axis.init) ?? .sideways }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: magicMouseAxisKey) }
    }

    static var magicMouseUse: MagicMouseUse {
        guard magicMouseChangesImage else { return .zoom }
        return magicMouseAxis == .sideways ? .sideways : .upAndDown
    }

    // MARK: The direction. Each use of a mouse has its own choice, as nobody zooms and browses with
    // the same idea of what 'up' is.

    static func reverseKey(magicMouse use: MagicMouseUse, _ axis: Axis) -> String {
        "magicMouseReversed.\(use.rawValue).\(axis.rawValue)"
    }

    static func reverseKey(wheelThatBrowses: Bool) -> String {
        wheelThatBrowses ? "wheelReversed.browse" : "wheelReversed.zoom"
    }

    static func isReversed(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }

    /// A scroll with its axes reversed as the options say, for the use the mouse has now.
    static func directed(_ delta: CGVector, of device: ScrollDevice) -> CGVector {
        switch device {
        case .trackpad:
            return delta
        case .wheel:
            let sign: CGFloat = isReversed(reverseKey(wheelThatBrowses: wheelChangesImage)) ? -1 : 1
            return CGVector(dx: delta.dx * sign, dy: delta.dy * sign)
        case .magicMouse:
            let use = magicMouseUse
            return CGVector(dx: delta.dx * (isReversed(reverseKey(magicMouse: use, .sideways)) ? -1 : 1),
                            dy: delta.dy * (isReversed(reverseKey(magicMouse: use, .upAndDown)) ? -1 : 1))
        }
    }
}

/// What a pane remembers between one scroll event and the next.
struct MouseScroll {
    var device = ScrollDeviceReader()
    var clicks = WheelClicks()
    var magicMouse = MagicMouseScroll()
    var glide = GlideZoom.stroke
    /// The same event is asked about twice: by the monitor of the window and by the large view.
    var last: (event: NSEvent, plan: ScrollPlan)?
}

extension ViewController {

    func scrollPlan(for event: NSEvent) -> ScrollPlan {
        if let last = mouseScroll.last, last.event === event { return last.plan }
        let plan = newScrollPlan(for: event)
        mouseScroll.last = (event, plan)
        return plan
    }

    private func newScrollPlan(for event: NSEvent) -> ScrollPlan {
        guard let largeImageView, let imageView = largeImageView.imageView else { return .none }
        let phase = event.phase, momentum = event.momentumPhase
        let device = mouseScroll.device.device(isTouch: LargeImagePan.isTouch(precise: event.hasPreciseScrollingDeltas, phase: phase, momentum: momentum),
                                               phase: phase, momentum: momentum,
                                               hasFingers: TrackpadFingers.now.areThere(at: event.timestamp))
        let isImage = largeImageView.file.type == .image
        if phase.contains(.began) || phase.contains(.mayBegin) { mouseScroll.glide.begin() }

        // With Shift macOS gives the turn of a wheel as a sideways one: it zooms all the same
        let isShiftDown = event.modifierFlags.contains(.shift) && device != .trackpad
        var delta = CGVector(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY)
        if isShiftDown, abs(delta.dx) > abs(delta.dy) { delta = CGVector(dx: delta.dy, dy: delta.dx) }
        delta = MouseOptions.directed(delta, of: device)

        /// The clicks of the wheel in this event, positive upwards.
        func clicksOfWheel() -> Int {
            func raw(_ field: CGEventField) -> Double { event.cgEvent?.getDoubleValueField(field) ?? 0 }
            let upright = raw(.scrollWheelEventRawDeltaAxis1)
            return mouseScroll.clicks.count(deltaY: delta.dy, raw: upright == 0 && isShiftDown ? raw(.scrollWheelEventRawDeltaAxis2) : upright,
                                            isPrecise: event.hasPreciseScrollingDeltas, at: event.timestamp)
        }

        if publicVar.isLeftMouseDown || publicVar.isRightMouseDown || event.modifierFlags.contains(.command) || isShiftDown {
            trackpadScroll.spend()
            mouseScroll.magicMouse.spend()
            if device == .wheel {
                let clicks = clicksOfWheel()
                return isImage && clicks != 0 ? .clicks(clicks) : .none
            }
            return isImage && delta.dy != 0 ? .glide(delta.dy) : .none
        }

        let isLarger = isImage && LargeImagePan.overflows(image: imageView.frame.size, view: largeImageView.bounds.size)
        switch device {
        case .wheel:
            if MouseOptions.wheelChangesImage, isLarger {
                return LargeImagePan.wheelDelta(deltaX: delta.dx, deltaY: delta.dy, isPrecise: event.hasPreciseScrollingDeltas,
                                                image: imageView.frame.size, view: largeImageView.bounds.size).map { .pan($0) } ?? .none
            }
            let clicks = clicksOfWheel()
            guard clicks != 0 else { return .none }
            return MouseOptions.wheelChangesImage ? .browse(clicks) : isImage ? .clicks(clicks) : .none
        case .magicMouse:
            let plan = mouseScroll.magicMouse.step(deltaX: delta.dx, deltaY: delta.dy, phase: phase, momentum: momentum,
                                                   use: MouseOptions.magicMouseUse, canPan: isLarger)
            if case .glide = plan, !isImage { return .none }
            return plan
        case .trackpad:
            return trackpadPlan(for: event, isLarger: isLarger)
        }
    }

    /// Moves or changes the image as a scroll asks. The zoom is of LargeImageView.scrollWheel,
    /// which works while the image is edited too. Always true: no scroll goes on as in FlowVision.
    func handleScrollPlan(_ event: NSEvent) -> Bool {
        switch scrollPlan(for: event) {
        case .none:
            break
        case .clicks, .glide:
            // A wheel still turning when the key or the button goes up must not change image
            _ = publicVar.timer.intervalSafe(name: "largeImageZoomForbidSwitch", second: -1)
        case .browse(let clicks):
            guard publicVar.timer.intervalSafe(name: "largeImageZoomForbidSwitch", second: 0.4, execute: false) else {
                _ = publicVar.timer.intervalSafe(name: "largeImageZoomForbidSwitch", second: -1)
                break
            }
            for _ in 0..<abs(clicks) { clicks > 0 ? previousLargeImage() : nextLargeImage() }
        case .pan(let delta):
            guard let largeImageView, let imageView = largeImageView.imageView else { break }
            imageView.frame.origin = LargeImagePan.origin(from: imageView.frame.origin, size: imageView.frame.size, view: largeImageView.bounds.size, delta: delta)
        case .showPrevious:
            previousLargeImage()
        case .showNext:
            nextLargeImage()
        case .showLeft:
            showNeighborImage(towardsLeft: true)
        case .showRight:
            showNeighborImage(towardsLeft: false)
        }
        return true
    }

    /// Zooms as a scroll asks, around the pointer and with no animation. False when it asks for
    /// something else, or when the zoom is at its limit.
    func zoomAsScrolled(_ event: NSEvent) -> Bool {
        guard let largeImageView, let imageView = largeImageView.imageView, largeImageView.file.type == .image else { return false }
        let actualSize = largeImageView.customZoomSize()
        guard actualSize.width > 0, actualSize.height > 0, imageView.frame.width > 0 else { return false }
        let ratio = imageView.frame.width / actualSize.width, rests = largeImageView.zoomRests
        let target: CGFloat
        switch scrollPlan(for: event) {
        case .clicks(let clicks):
            target = ZoomSteps.ratio(after: clicks, from: ratio, in: largeImageView.zoomRange, rests: rests)
        case .glide(let points):
            target = mouseScroll.glide.move(by: points * globalVar.scrollSensitivityRatio, from: ratio, in: largeImageView.zoomRange, rests: rests)
        default:
            return false
        }
        return largeImageView.zoom(to: target, around: largeImageView.convert(event.locationInWindow, from: nil))
    }
}

// MARK: - Large view

extension LargeImageView {

    /// How far the zoom goes, as a ratio to the actual size: the limits of `isExceedZoomLimit`.
    var zoomRange: ClosedRange<CGFloat> {
        let actualSize = customZoomSize(), longSide = max(actualSize.width, actualSize.height, 1)
        return min(0.5, ImageStatusBar.minZoomLongSide / longSide)...max(maxZoomRatio, 0.5)
    }

    /// The ratio at which the whole image fills the view, whatever 'Enlarge small images' says; nil
    /// for an image whose size is not known.
    var fitRatio: CGFloat? {
        guard let actualSize = getCurrentImageOriginalSizeInScreenScale(), actualSize.width > 0, actualSize.height > 0 else { return nil }
        return min(bounds.width / actualSize.width, bounds.height / actualSize.height)
    }

    /// Where the zoom pauses, as the options say.
    var zoomRests: ZoomRests {
        ZoomRests(fit: ViewerOptions.pausesAtFit ? fitRatio : nil, actualSize: ViewerOptions.pausesAtActualSize)
    }

    /// The factor of a step of the zoom keys: `factor`, or less when a rest is on the way.
    func stepFactor(_ factor: CGFloat, isUp: Bool) -> CGFloat {
        let actualSize = customZoomSize()
        guard actualSize.width > 0, imageView.frame.width > 0 else { return factor }
        let ratio = imageView.frame.width / actualSize.width
        guard let rest = zoomRests.first(from: ratio, to: isUp ? ratio * factor : ratio / factor) else { return factor }
        return isUp ? rest / ratio : ratio / rest
    }

    /// Zooms to a ratio to the actual size around a point of this view, with no animation. The
    /// caller loads the sharp image afterwards. False when there is nothing to change.
    @discardableResult
    func zoom(to ratio: CGFloat, around point: NSPoint, isShowPrompt: Bool = true) -> Bool {
        guard file.type == .image, let imageView else { return false }
        let actualSize = customZoomSize(), old = imageView.frame
        guard actualSize.width > 0, actualSize.height > 0, old.width > 0, old.height > 0,
              abs(ratio * actualSize.width / old.width - 1) > 1e-9 else { return false }
        let size = CGSize(width: actualSize.width * ratio, height: actualSize.height * ratio)
        imageView.frame = CGRect(origin: LargeImagePan.origin(zooming: old, to: size, around: point, view: bounds.size), size: size)
        syncEditingCanvasFrame()
        calcRatio(isShowPrompt: isShowPrompt)
        return true
    }

    // The touches go to the view under the pointer, or up from it to this one

    override func touchesBegan(with event: NSEvent) {
        TrackpadFingers.read(event)
        super.touchesBegan(with: event)
    }

    override func touchesMoved(with event: NSEvent) {
        TrackpadFingers.read(event)
        super.touchesMoved(with: event)
    }

    override func touchesEnded(with event: NSEvent) {
        TrackpadFingers.read(event)
        super.touchesEnded(with: event)
    }

    override func touchesCancelled(with event: NSEvent) {
        TrackpadFingers.read(event)
        super.touchesCancelled(with: event)
    }
}

/// The fingers on the trackpad now, to tell its scrolls from those of a Magic Mouse. One count for
/// the app: there is one gesture at a time.
enum TrackpadFingers {
    static var now = TrackpadTouches()
    private static var monitor: Any?

    /// Asks macOS for the touches over a view: without a view that wants them they don't arrive.
    /// They are read as they come to the app too, before a view on top of the image, such as the
    /// player of a video, can keep them. The gestures of macOS arrive as before.
    static func watch(over views: NSView...) {
        for view in views { view.allowedTouchTypes = [.indirect] }
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .gesture) { event in
            read(event)
            return event
        }
    }

    static func read(_ event: NSEvent) {
        let touches = event.touches(matching: .any, in: nil).filter { $0.type == .indirect }
        // An event of a gesture without touches says nothing of the fingers
        guard !touches.isEmpty else { return }
        now.read(count: touches.filter { !$0.phase.intersection(.touching).isEmpty }.count, at: event.timestamp)
    }
}

// MARK: - The menu of FlowVision

extension AppDelegate {

    /// Takes 'Activate Pan Scrolling After Zoom' and its 'Readme...' out of the menu, with the
    /// separator above them, and the 'Readme...' of the RAW files, whose text is in the settings.
    /// In code, so the storyboard stays as in FlowVision. To be called once, at launch.
    func removeMenuItems() {
        toggleRawUseEmbeddedThumbReadmeMenuItem.map { $0.menu?.removeItem($0) }
        for item in [activatePanScrollMenuItem, activatePanScrollReadmeMenuItem].compactMap({ $0 }) {
            guard let menu = item.menu else { continue }
            let above = menu.index(of: item) - 1
            menu.removeItem(item)
            if above >= 0, menu.item(at: above)?.isSeparatorItem == true { menu.removeItem(at: above) }
        }
    }
}

// MARK: - Settings

extension CustomSettingsViewController {

    /// Takes away the row of the option of FlowVision that let the wheel zoom. In code, so the
    /// pane's xib stays as in FlowVision. To be called once, from viewDidLoad.
    func removeWheelOption() {
        guard let checkbox = scrollMouseWheelToZoomCheckbox, let grid = checkbox.superview as? NSGridView,
              let row = grid.cell(for: checkbox)?.row else { return }
        grid.removeRow(at: grid.index(of: row))
        checkbox.removeFromSuperview()
        // That row held the first column open: without it a label takes two lines
        for row in 0..<grid.numberOfRows {
            (grid.cell(atColumnIndex: 0, rowIndex: row).contentView as? NSTextField)?.setContentCompressionResistancePriority(.init(999), for: .horizontal)
        }
    }
}

extension ActionsSettingsViewController {

    /// The rows of the Magic Mouse and of the wheel, for the settings grid.
    func mouseRows() -> [[NSView]] {
        [[deviceLabel(NSLocalizedString("Magic Mouse:", comment: "Features settings: label of the options of the Magic Mouse")), MagicMouseSettings()],
         [deviceLabel(NSLocalizedString("Mouse wheel:", comment: "Features settings: label of the option of a mouse with a wheel")), WheelSettings()]]
    }

    func deviceLabel(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        return label
    }

    /// As the notes of the xib: it wraps in the width of its column, which follows the window.
    static func note(_ text: String) -> NSTextField {
        let note = NSTextField(wrappingLabelWithString: text)
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return note
    }
}

/// A checkbox that reverses a direction; `key` is of MouseOptions, and can change with the use of
/// the mouse.
private final class ReverseCheckbox: NSButton {
    var key: String? {
        didSet {
            state = key.map(MouseOptions.isReversed) == true ? .on : .off
            isEnabled = key != nil
        }
    }

    convenience init(_ title: String) {
        self.init(checkboxWithTitle: title, target: nil, action: #selector(toggled(_:)))
        target = self
    }

    @objc private func toggled(_ sender: NSButton) {
        guard let key else { return }
        UserDefaults.standard.set(state == .on, forKey: key)
    }
}

/// The checkbox that lets a wheel change image, the one that reverses it, and their note.
final class WheelSettings: NSStackView {
    private let reverse = ReverseCheckbox(NSLocalizedString("Reverse the wheel direction", comment: "Features settings: checkbox; the wheel of a mouse zooms, or changes image, the other way round"))

    init() {
        super.init(frame: .zero)
        let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("Scroll up or down to browse images", comment: "Features settings: checkbox; a mouse with a wheel changes image, and doesn't zoom, when the wheel turns"),
                                target: self, action: #selector(toggled(_:)))
        checkbox.state = MouseOptions.wheelChangesImage ? .on : .off
        let note = ActionsSettingsViewController.note(NSLocalizedString("When this is off, each click of the wheel zooms in or out. When it's on, each click goes to the previous or the next image: to zoom, hold ⇧ while you turn the wheel, then the wheel alone moves the zoomed image up or down.", comment: "Features settings: note under the checkbox 'Scroll up or down to browse images'"))
        orientation = .vertical
        alignment = .leading
        spacing = 4
        translatesAutoresizingMaskIntoConstraints = false
        [checkbox, reverse, note].forEach(addArrangedSubview)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func refresh() {
        reverse.key = MouseOptions.reverseKey(wheelThatBrowses: MouseOptions.wheelChangesImage)
    }

    @objc private func toggled(_ sender: NSButton) {
        MouseOptions.wheelChangesImage = sender.state == .on
        refresh()
    }
}

/// The checkbox that lets a Magic Mouse change image, the choice of the direction, and the two
/// checkboxes that reverse the axes. Each use of the mouse has its own, and they show those of the
/// use chosen above.
final class MagicMouseSettings: NSStackView {
    private let sideways = NSButton(radioButtonWithTitle: NSLocalizedString("Change image with ← →", comment: "Features settings: radio button; the direction in which a finger on a Magic Mouse changes image. No-break space between the arrows"), target: nil, action: nil)
    private let upAndDown = NSButton(radioButtonWithTitle: NSLocalizedString("Change image with ↑ ↓", comment: "Features settings: radio button; the direction in which a finger on a Magic Mouse changes image. No-break space between the arrows"), target: nil, action: nil)
    private let reverseSideways = ReverseCheckbox(NSLocalizedString("Reverse ← → scrolling", comment: "Features settings: checkbox; scrolling sideways on a Magic Mouse works the other way round. No-break space between the arrows"))
    private let reverseUpAndDown = ReverseCheckbox(NSLocalizedString("Reverse ↑ ↓ scrolling", comment: "Features settings: checkbox; scrolling up and down on a Magic Mouse works the other way round. No-break space between the arrows"))

    init() {
        super.init(frame: .zero)
        let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("Use touch scrolling to browse images", comment: "Features settings: checkbox; a finger that scrolls on a Magic Mouse changes image"),
                                target: self, action: #selector(toggled(_:)))
        checkbox.state = MouseOptions.magicMouseChangesImage ? .on : .off
        for button in [sideways, upAndDown] {
            button.target = self
            button.action = #selector(directionChosen(_:))
        }
        let directions = NSStackView(views: [sideways, upAndDown])
        directions.orientation = .vertical
        directions.alignment = .leading
        directions.spacing = 4
        // Under the title of the checkbox
        directions.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        let note = ActionsSettingsViewController.note(NSLocalizedString("With this option off, or with ← →, scroll up or down to zoom. With ↑ ↓, hold ⇧ while you scroll to zoom, and scroll to move the zoomed image. Nami remembers the reversed directions of each mode.", comment: "Features settings: note under the options of the Magic Mouse. No-break space between the arrows"))
        orientation = .vertical
        alignment = .leading
        spacing = 4
        translatesAutoresizingMaskIntoConstraints = false
        [checkbox, directions, reverseSideways, reverseUpAndDown, note].forEach(addArrangedSubview)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func refresh() {
        sideways.state = MouseOptions.magicMouseAxis == .sideways ? .on : .off
        upAndDown.state = MouseOptions.magicMouseAxis == .upAndDown ? .on : .off
        for button in [sideways, upAndDown] { button.isEnabled = MouseOptions.magicMouseChangesImage }
        // A finger that only zooms does nothing sideways
        let use = MouseOptions.magicMouseUse
        reverseSideways.key = use == .zoom ? nil : MouseOptions.reverseKey(magicMouse: use, .sideways)
        reverseUpAndDown.key = MouseOptions.reverseKey(magicMouse: use, .upAndDown)
    }

    @objc private func toggled(_ sender: NSButton) {
        MouseOptions.magicMouseChangesImage = sender.state == .on
        refresh()
    }

    @objc private func directionChosen(_ sender: NSButton) {
        MouseOptions.magicMouseAxis = sender === sideways ? .sideways : .upAndDown
        refresh()
    }
}
