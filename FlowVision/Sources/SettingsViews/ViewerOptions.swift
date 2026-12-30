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
