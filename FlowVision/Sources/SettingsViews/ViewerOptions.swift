//
//  ViewerOptions.swift
//  Nami
//
//  The options of the large view that Nami adds, in the Viewer pane of the settings: the
//  information bar, the navigator, small images, what 100% is on a Retina display and the pauses
//  of the zoom. The background is in BackgroundOptions.swift.
//

import Cocoa

enum ViewerOptions {
    static let pausesAtFitKey = "zoomPausesAtFit"
    static let pausesAtActualSizeKey = "zoomPausesAtActualSize"
    static let infoBarKey = "imageInfoBar"
    static let navigatorKey = "showsNavigator"
    static let logicalPixelsKey = "actualSizeInLogicalPixels"

    private static func isOn(_ key: String, before choice: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? choice
    }

    /// The zoom pauses at the size that fits the view.
    static var pausesAtFit: Bool {
        get { isOn(pausesAtFitKey, before: true) }
        set { UserDefaults.standard.set(newValue, forKey: pausesAtFitKey) }
    }

    /// The zoom pauses at 100%.
    static var pausesAtActualSize: Bool {
        get { isOn(pausesAtActualSizeKey, before: true) }
        set { UserDefaults.standard.set(newValue, forKey: pausesAtActualSizeKey) }
    }
}

// MARK: - Settings

extension ViewerOptions {

    /// The rows of the options in the Viewer pane, from the top.
    static func rows() -> [(label: String, content: NSView)] {
        let pauses = NSStackView(views: [
            OptionCheckbox(NSLocalizedString("Fit to window", comment: "Viewer settings: checkbox after 'Brief zoom pause at:'"), value: { pausesAtFit }, change: { pausesAtFit = $0 }),
            OptionCheckbox(NSLocalizedString("100%", comment: "Viewer settings: checkbox after 'Brief zoom pause at:'"), value: { pausesAtActualSize }, change: { pausesAtActualSize = $0 })
        ])
        pauses.spacing = 16
        pauses.translatesAutoresizingMaskIntoConstraints = false
        return [
            (NSLocalizedString("Brief zoom pause at:", comment: "Viewer settings: label of two checkboxes, the sizes at which the zoom stops for a while before going on"), pauses)
        ]
    }
}

/// A checkbox on an option that can change elsewhere too: it reads the option every time its
/// window comes to the front, and when `ViewerOptions.changed` says so.
final class OptionCheckbox: NSButton {
    private var value: () -> Bool = { false }
    private var change: (Bool) -> Void = { _ in }

    convenience init(_ title: String, value: @escaping () -> Bool, change: @escaping (Bool) -> Void) {
        self.init(checkboxWithTitle: title, target: nil, action: #selector(toggled(_:)))
        self.value = value
        self.change = change
        target = self
        refresh()
    }

    @objc func refresh() {
        state = value() ? .on : .off
    }

    @objc private func toggled(_ sender: NSButton) {
        change(state == .on)
    }
}
