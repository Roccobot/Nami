//
//  TrackpadPan.swift
//  Nami
//
//  The trackpad over the large image: two fingers move it, three fingers change it. The rules of
//  the movement are in LargeImagePan.swift. Also the option that lets two fingers change image,
//  with its row in the Features settings and the reading of what macOS does with three fingers.
//  macOS hands the three-finger swipe to the apps only when 'Swipe between pages' (System Settings,
//  Trackpad, More Gestures) includes three fingers; as macOS comes, three fingers change Space.
//  A Magic Mouse sends the same events as a trackpad: MouseScroll.swift tells them apart.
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

    /// The choice made in the Features settings: nil until the checkbox is clicked.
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

    /// What a scroll of the trackpad does: it moves an image larger than the view and, with the
    /// option on, changes one in view as a whole.
    func trackpadPlan(for event: NSEvent, isLarger: Bool) -> ScrollPlan {
        switch trackpadScroll.step(deltaX: event.scrollingDeltaX, deltaY: event.scrollingDeltaY,
                                   phase: event.phase, momentum: event.momentumPhase,
                                   canPan: isLarger, canSwitch: !isLarger && TrackpadOptions.twoFingersChangeImage) {
        case .none: return .none
        case .pan(let delta): return .pan(delta)
        case .showLeft: return .showLeft
        case .showRight: return .showRight
        }
    }

    /// The image on the left is the previous one, on the right in right-to-left languages.
    func showNeighborImage(towardsLeft: Bool) {
        let isRTL = view.userInterfaceLayoutDirection == .rightToLeft
        towardsLeft != isRTL ? previousLargeImage() : nextLargeImage()
    }
}

extension ActionsSettingsViewController {

    /// Adds the option, with a note under it, as a grid row right after the notes on image
    /// viewing, and the rows of the mouse below it. Built in code so the pane's xib stays as in
    /// FlowVision. To be called once, from viewDidLoad.
    func addTrackpadOption() {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView else { return }
        // The separators split the pane in groups: keys, image viewing, gestures and so on
        let separators = (0..<grid.numberOfRows).filter { grid.cell(atColumnIndex: 0, rowIndex: $0).contentView is NSBox }
        let index = separators.count > 1 ? separators[1] : grid.numberOfRows

        let label = deviceLabel(NSLocalizedString("Trackpad:", comment: "Features settings: label of the trackpad option"))

        let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("Swipe with two fingers to change image", comment: "Features settings: checkbox; in the large view a horizontal swipe with two fingers goes to the previous or the next image, only while the whole image is in view"),
                                target: self, action: #selector(twoFingersChangeImageToggled(_:)))
        checkbox.state = TrackpadOptions.twoFingersChangeImage ? .on : .off

        let note = Self.note(NSLocalizedString("Three fingers change image if 'Swipe between pages' in macOS includes three fingers; where it doesn't, this option is on until you turn it off. On a zoomed image, two fingers move it.", comment: "Features settings: note under the checkbox Swipe with two fingers to change image"))

        let stack = NSStackView(views: [checkbox, note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        // Then the mouse (MouseScroll.swift)
        for (offset, views) in ([[label, stack]] + mouseRows()).enumerated() {
            let row = grid.insertRow(at: index + offset, with: views)
            row.yPlacement = .top
            row.rowAlignment = .firstBaseline
        }
    }

    @objc func twoFingersChangeImageToggled(_ sender: NSButton) {
        TrackpadOptions.twoFingersChangeImage = sender.state == .on
    }
}
