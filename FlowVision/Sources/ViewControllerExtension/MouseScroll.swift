//
//  MouseScroll.swift
//  Nami
//
//  Every scroll over the large image: which device it comes from and what it does. The rules are
//  in LargeImageZoom.swift (mouse) and LargeImagePan.swift (trackpad). Also the options that let a
//  wheel or a Magic Mouse change image, with their rows in the Actions settings.
//  Up and down zoom unless one of these is on; then, on an image larger than the view, they move
//  it, as for comics and long screenshots. With Command, or with a button of the mouse down, every
//  device zooms. This takes the place of two options of FlowVision, taken away here: the wheel that
//  zooms and 'Activate Pan Scrolling After Zoom'.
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
}

/// What a pane remembers between one scroll event and the next.
struct MouseScroll {
    var device = ScrollDeviceReader()
    var clicks = WheelClicks()
    var magicMouse = MagicMouseScroll()
    var glide = GlideZoom()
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

        func zoomOfWheel() -> ScrollPlan {
            let raw = event.cgEvent?.getDoubleValueField(.scrollWheelEventRawDeltaAxis1) ?? 0
            let clicks = mouseScroll.clicks.count(deltaY: event.scrollingDeltaY, raw: raw, isPrecise: event.hasPreciseScrollingDeltas, at: event.timestamp)
            return isImage && clicks != 0 ? .clicks(clicks) : .none
        }

        if publicVar.isLeftMouseDown || publicVar.isRightMouseDown || event.modifierFlags.contains(.command) {
            trackpadScroll.spend()
            mouseScroll.magicMouse.spend()
            if device == .wheel { return zoomOfWheel() }
            return isImage && event.scrollingDeltaY != 0 ? .glide(event.scrollingDeltaY) : .none
        }

        let isLarger = isImage && LargeImagePan.overflows(image: imageView.frame.size, view: largeImageView.bounds.size)
        switch device {
        case .wheel:
            guard MouseOptions.wheelChangesImage else { return zoomOfWheel() }
            let delta = LargeImagePan.wheelDelta(deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY, isPrecise: event.hasPreciseScrollingDeltas,
                                                 image: imageView.frame.size, view: largeImageView.bounds.size)
            return isImage ? delta.map { .pan($0) } ?? .wheel : .wheel
        case .magicMouse:
            let plan = mouseScroll.magicMouse.step(deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY, phase: phase, momentum: momentum,
                                                   use: MouseOptions.magicMouseUse, canPan: isLarger)
            if case .glide = plan, !isImage { return .none }
            return plan
        case .trackpad:
            return trackpadPlan(for: event, isLarger: isLarger)
        }
    }

    /// Moves or changes the image as a scroll asks. The zoom is of LargeImageView.scrollWheel,
    /// which works while the image is edited too. False for a wheel that changes image, which goes
    /// on as in FlowVision.
    func handleScrollPlan(_ event: NSEvent) -> Bool {
        switch scrollPlan(for: event) {
        case .wheel:
            return false
        case .none:
            break
        case .clicks, .glide:
            // A wheel still turning when the button goes up must not change image
            _ = publicVar.timer.intervalSafe(name: "largeImageZoomForbidSwitch", second: -1)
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
        let ratio = imageView.frame.width / actualSize.width
        let target: CGFloat
        switch scrollPlan(for: event) {
        case .clicks(let clicks):
            target = ZoomSteps.ratio(after: clicks, from: ratio, in: largeImageView.zoomRange)
        case .glide(let points):
            target = mouseScroll.glide.move(by: points * globalVar.scrollSensitivityRatio, from: ratio, in: largeImageView.zoomRange)
        default:
            return false
        }
        guard abs(target / ratio - 1) > 1e-9 else { return false }
        let size = CGSize(width: actualSize.width * target, height: actualSize.height * target)
        let pointer = largeImageView.convert(event.locationInWindow, from: nil)
        imageView.frame = CGRect(origin: LargeImagePan.origin(zooming: imageView.frame, to: size, around: pointer, view: largeImageView.bounds.size), size: size)
        largeImageView.syncEditingCanvasFrame()
        largeImageView.calcRatio(isShowPrompt: true)
        return true
    }
}

// MARK: - Large view

extension LargeImageView {

    /// How far the zoom goes, as a ratio to the actual size: the limits of `isExceedZoomLimit`.
    var zoomRange: ClosedRange<CGFloat> {
        let actualSize = customZoomSize(), longSide = max(actualSize.width, actualSize.height, 1)
        return min(0.5, ImageStatusBar.minZoomLongSide / longSide)...max(maxZoomRatio, 0.5)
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

// MARK: - The options of FlowVision

extension AppDelegate {

    /// Takes 'Activate Pan Scrolling After Zoom' and its 'Readme...' out of the menu, with the
    /// separator above them. In code, so the storyboard stays as in FlowVision. To be called once,
    /// at launch.
    func removePanOption() {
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
        [[deviceLabel(NSLocalizedString("Magic Mouse:", comment: "Actions settings: label of the options of the Magic Mouse")), MagicMouseSettings()],
         [deviceLabel(NSLocalizedString("Mouse wheel:", comment: "Actions settings: label of the option of a mouse with a wheel")), WheelSettings()]]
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

/// The checkbox that lets a wheel change image, with its note.
final class WheelSettings: NSStackView {
    init() {
        super.init(frame: .zero)
        let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("Scroll up or down to browse images", comment: "Actions settings: checkbox; a mouse with a wheel changes image, and doesn't zoom, when the wheel turns"),
                                target: self, action: #selector(toggled(_:)))
        checkbox.state = MouseOptions.wheelChangesImage ? .on : .off
        let note = ActionsSettingsViewController.note(NSLocalizedString("With this option off, each click of the wheel zooms in or out. With it on, the wheel moves a zoomed image; to zoom, turn the wheel while holding a mouse button.", comment: "Actions settings: note under the checkbox 'Scroll up or down to browse images'"))
        orientation = .vertical
        alignment = .leading
        spacing = 4
        translatesAutoresizingMaskIntoConstraints = false
        [checkbox, note].forEach(addArrangedSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func toggled(_ sender: NSButton) {
        MouseOptions.wheelChangesImage = sender.state == .on
    }
}

/// The checkbox that lets a Magic Mouse change image, with the choice of the direction.
final class MagicMouseSettings: NSStackView {
    private let sideways = NSButton(radioButtonWithTitle: NSLocalizedString("Change image with ← →", comment: "Actions settings: radio button; the direction in which a finger on a Magic Mouse changes image. No-break space between the arrows"), target: nil, action: nil)
    private let upAndDown = NSButton(radioButtonWithTitle: NSLocalizedString("Change image with ↑ ↓", comment: "Actions settings: radio button; the direction in which a finger on a Magic Mouse changes image. No-break space between the arrows"), target: nil, action: nil)

    init() {
        super.init(frame: .zero)
        let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("Use touch scrolling to browse images", comment: "Actions settings: checkbox; a finger that scrolls on a Magic Mouse changes image"),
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
        let note = ActionsSettingsViewController.note(NSLocalizedString("With this option off, or with ← →, scroll up or down to zoom. With ↑ ↓, scrolling moves a zoomed image.", comment: "Actions settings: note under the options of the Magic Mouse. No-break space between the arrows"))
        orientation = .vertical
        alignment = .leading
        spacing = 4
        translatesAutoresizingMaskIntoConstraints = false
        [checkbox, directions, note].forEach(addArrangedSubview)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func refresh() {
        sideways.state = MouseOptions.magicMouseAxis == .sideways ? .on : .off
        upAndDown.state = MouseOptions.magicMouseAxis == .upAndDown ? .on : .off
        for button in [sideways, upAndDown] { button.isEnabled = MouseOptions.magicMouseChangesImage }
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
