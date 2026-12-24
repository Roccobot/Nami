//
//  TrackpadPan.swift
//  Nami
//
//  The trackpad over the large image: two fingers move it, three fingers change it. The rules of
//  the movement are in LargeImagePan.swift. Also the option that lets two fingers change image,
//  with its row in the Actions settings.
//  macOS hands the three-finger swipe to the apps only when 'Swipe between pages' (System Settings,
//  Trackpad, More Gestures) includes three fingers; as macOS comes, three fingers change Space.
//  A Magic Mouse sends the same events as a trackpad, and is treated as one.
//

import Cocoa

enum TrackpadOptions {
    static let defaultsKey = "twoFingersChangeImage"

    /// Two fingers sideways change image while the whole image is in view. Off by default.
    static var twoFingersChangeImage: Bool {
        get { UserDefaults.standard.bool(forKey: defaultsKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }
}

extension ViewController {

    /// Handles a two-finger scroll over the large image. False for a mouse wheel, which goes on
    /// as in FlowVision.
    func handleTrackpadScroll(_ event: NSEvent) -> Bool {
        guard LargeImagePan.isTouch(precise: event.hasPreciseScrollingDeltas, phase: event.phase, momentum: event.momentumPhase),
              let largeImageView, let imageView = largeImageView.imageView else { return false }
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

        let note = NSTextField(wrappingLabelWithString: NSLocalizedString("Three fingers change image if 'Swipe between pages' in macOS includes three fingers. On a zoomed image, two fingers move it.", comment: "Actions settings: note under the checkbox Swipe with two fingers to change image"))
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        note.preferredMaxLayoutWidth = 300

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
