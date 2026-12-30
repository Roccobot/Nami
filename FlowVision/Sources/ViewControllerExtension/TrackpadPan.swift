//
//  TrackpadPan.swift
//  Nami
//
//  The trackpad over the large image: two fingers move it, three fingers change it. The rules of
//  the movement are in LargeImagePan.swift. Also the option that lets two fingers change image,
//  with its row in the Actions settings and the reading of what macOS does with three fingers.
//  macOS hands the three-finger swipe to the apps only when 'Swipe between pages' (System Settings,
//  Trackpad, More Gestures) includes three fingers; as macOS comes, three fingers change Space.
//  A Magic Mouse sends the same events as a trackpad, and is treated as one.
//

import Cocoa

enum TrackpadOptions {
    static let defaultsKey = "twoFingersChangeImage"
    /// Where macOS keeps what a horizontal swipe of three fingers does: the settings of the
    /// built-in trackpad and of a Magic Trackpad, under the same key.
    private static let systemDomains = ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"]
    private static let systemKey = "TrackpadThreeFingerHorizSwipeGesture"
    private static var knownSystemSetting: Bool?
    private static var activation: NSObjectProtocol?

    /// The choice made in the Actions settings: nil until the checkbox is clicked.
    static var chosen: Bool? { UserDefaults.standard.object(forKey: defaultsKey) as? Bool }

    /// Two fingers sideways change image while the whole image is in view. Before any choice it is
    /// on only where macOS doesn't hand the swipe of three fingers to the apps.
    static var twoFingersChangeImage: Bool {
        get { TrackpadDefault.twoFingersChangeImage(chosen: chosen, threeFingersReachApps: threeFingersReachApps) }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    /// Read once, and again after Nami comes back to the front: the settings of macOS can change
    /// only while another app is in front.
    static var threeFingersReachApps: Bool {
        if activation == nil {
            activation = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                knownSystemSetting = nil
            }
        }
        if let known = knownSystemSetting { return known }
        let settings: [Int?] = systemDomains.map { domain in
            CFPreferencesAppSynchronize(domain as CFString)
            return CFPreferencesCopyAppValue(systemKey as CFString, domain as CFString) as? Int
        }
        let reach = TrackpadDefault.threeFingersReachApps(settings: settings)
        knownSystemSetting = reach
        return reach
    }
}

extension ViewController {

    private func isTouch(_ event: NSEvent) -> Bool {
        LargeImagePan.isTouch(precise: event.hasPreciseScrollingDeltas, phase: event.phase, momentum: event.momentumPhase)
    }

    /// Whether a scroll over the large image zooms it, with no mouse button down.
    func scrollZooms(_ event: NSEvent) -> Bool {
        LargeImagePan.zooms(wheelOption: globalVar.scrollMouseWheelToZoom, command: isCommandKeyPressed(), isTouch: isTouch(event))
    }

    /// Handles a two-finger scroll over the large image. False for a mouse wheel, which goes on
    /// as in FlowVision.
    func handleTrackpadScroll(_ event: NSEvent) -> Bool {
        guard isTouch(event), let largeImageView, let imageView = largeImageView.imageView else { return false }
        // With a button down the same scroll zooms (LargeImageView.scrollWheel)
        if publicVar.isLeftMouseDown || publicVar.isRightMouseDown {
            trackpadScroll.spend()
            return true
        }
        let isImage = largeImageView.file.type == .image
        let frame = imageView.frame, view = largeImageView.bounds.size
        let isLarger = isImage && LargeImagePan.overflows(image: frame.size, view: view)
        let step = trackpadScroll.step(deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY,
                                       phase: event.phase, momentum: event.momentumPhase,
                                       canPan: isLarger, canSwitch: !isLarger && TrackpadOptions.twoFingersChangeImage)
        switch step {
        case .none:
            break
        case .pan(let delta):
            imageView.frame.origin = LargeImagePan.origin(from: frame.origin, size: frame.size, view: view, delta: delta)
        case .showLeft:
            showNeighborImage(towardsLeft: true)
        case .showRight:
            showNeighborImage(towardsLeft: false)
        }
        return true
    }

    /// The image on the left is the previous one, on the right in right-to-left languages.
    func showNeighborImage(towardsLeft: Bool) {
        let isRTL = view.userInterfaceLayoutDirection == .rightToLeft
        towardsLeft != isRTL ? previousLargeImage() : nextLargeImage()
    }
}

extension ActionsSettingsViewController {

    /// Adds the option, with a note under it, as a grid row right after the notes on image
    /// viewing. Built in code so the pane's xib stays as in FlowVision. To be called once, from
    /// viewDidLoad.
    func addTrackpadOption() {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView else { return }
        // The separators split the pane in groups: keys, image viewing, gestures and so on
        let separators = (0..<grid.numberOfRows).filter { grid.cell(atColumnIndex: 0, rowIndex: $0).contentView is NSBox }
        let index = separators.count > 1 ? separators[1] : grid.numberOfRows

        let label = NSTextField(labelWithString: NSLocalizedString("Trackpad:", comment: "Actions settings: label of the trackpad option"))
        label.alignment = .right

        let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("Swipe with two fingers to change image", comment: "Actions settings: checkbox; in the large view a horizontal swipe with two fingers goes to the previous or the next image, only while the whole image is in view"),
                                target: self, action: #selector(twoFingersChangeImageToggled(_:)))
        checkbox.state = TrackpadOptions.twoFingersChangeImage ? .on : .off

        let note = NSTextField(wrappingLabelWithString: NSLocalizedString("Three fingers change image if 'Swipe between pages' in macOS includes three fingers; where it doesn't, this option is on until you turn it off. On a zoomed image, two fingers move it.", comment: "Actions settings: note under the checkbox Swipe with two fingers to change image"))
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        // As the notes of the xib: it wraps in the width of its column, which follows the window
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let stack = NSStackView(views: [checkbox, note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        let row = grid.insertRow(at: index, with: [label, stack])
        row.yPlacement = .top
        row.rowAlignment = .firstBaseline
    }

    @objc func twoFingersChangeImageToggled(_ sender: NSButton) {
        TrackpadOptions.twoFingersChangeImage = sender.state == .on
    }
}
