//
//  WindowPlacement.swift
//  Nami
//
//  Where windows go: the window settings of the General pane, the browser window used last,
//  the frame of a window opened with New Window, the check that a saved frame is still on a
//  connected screen, and the middle of the screen for the small windows that wait for an answer.
//

import Cocoa

/// The window settings of the General pane, stored in UserDefaults.
enum WindowOpeningSettings {
    static let createsTabsOnTheFlyKey = "createTabsOnTheFly"
    static let multipleFilesKey = "openMultipleFilesAs"
    static let newWindowSizeKey = "newWindowSize"

    /// From this many tabs on, Multiple tabs asks before opening them.
    static let countToConfirm = 10

    /// What happens when several files are opened together.
    enum MultipleFiles: String, CaseIterable {
        /// The first file opens, and the arrows browse its folder
        case folder
        /// The first file opens, and the arrows browse only the files opened together
        case selection
        /// Each file opens in a tab of its own, in the window used last
        case tabs
    }

    /// The frame of a window opened with New Window.
    enum NewWindowSize: String, CaseIterable {
        /// 70% of the width and of the height of the visible screen area, centered
        case screen70
        /// The whole visible screen area, without entering full screen
        case maximized
    }

    /// On (the default), a file opened from outside goes to a new tab of the window used last;
    /// off, it replaces the file on show in the active tab, or in the active pane of a split tab.
    static var createsTabsOnTheFly: Bool {
        get { UserDefaults.standard.object(forKey: createsTabsOnTheFlyKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: createsTabsOnTheFlyKey) }
    }

    static var multipleFiles: MultipleFiles {
        get { UserDefaults.standard.string(forKey: multipleFilesKey).flatMap(MultipleFiles.init(rawValue:)) ?? .folder }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: multipleFilesKey) }
    }

    static var newWindowSize: NewWindowSize {
        get { UserDefaults.standard.string(forKey: newWindowSizeKey).flatMap(NewWindowSize.init(rawValue:)) ?? .screen70 }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: newWindowSizeKey) }
    }
}

enum WindowPlacement {

    /// `frame` when its center lies on a connected screen. Otherwise (a monitor was detached)
    /// the same size, reduced only when it doesn't fit, centered on the main screen, the one with
    /// the menu bar.
    static func onConnectedScreen(_ frame: NSRect) -> NSRect {
        let screens = NSScreen.screens
        guard let mainScreen = screens.first, frame.width > 0, frame.height > 0 else { return frame }
        let center = NSPoint(x: frame.midX, y: frame.midY)
        if screens.contains(where: { $0.frame.contains(center) }) { return frame }
        log("Saved window frame \(frame) is off every screen: moved to the main screen")
        return centered(frame.size, in: mainScreen.visibleFrame)
    }

    /// The frame of a window opened with New Window, by the setting, on `screen` (the screen of
    /// the window used last) or, without one, on the main screen.
    static func newWindowFrame(on screen: NSScreen?) -> NSRect? {
        guard let screen = screen ?? NSScreen.screens.first else { return nil }
        let area = screen.visibleFrame
        switch WindowOpeningSettings.newWindowSize {
        case .maximized:
            return area
        case .screen70:
            return centered(NSSize(width: (area.width * 0.7).rounded(), height: (area.height * 0.7).rounded()), in: area)
        }
    }

    // MARK: Windows that wait for an answer

    /// The screen of the window that has the keyboard.
    static var screenInUse: NSScreen? {
        NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main
    }

    /// Puts a small window that waits for an answer (Rename, Delete...) in the middle of the screen
    /// in use: the middle of the whole screen, not of what the Dock and the menu bar leave.
    static func putInTheMiddle(_ window: NSWindow) {
        guard let screen = screenInUse else { return window.center() }
        let size = window.frame.size, area = screen.visibleFrame
        // A window as tall as the screen stays clear of the menu bar and of the Dock
        let y = max(area.minY, min(screen.frame.midY - size.height / 2, area.maxY - size.height))
        let origin = NSPoint(x: (screen.frame.midX - size.width / 2).rounded(), y: y.rounded())
        if window.frame.origin != origin { window.setFrameOrigin(origin) }
    }

    /// The same for every alert. macOS puts an alert in the upper part of the screen right before it
    /// shows it, and from there it goes to the middle while it is still out of sight.
    static func putAlertsInTheMiddle() {
        guard alertWatch == nil else { return }
        alertWatch = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: nil, queue: nil) { notification in
            guard let window = notification.object as? NSWindow, !window.isVisible, window === NSApp.modalWindow, !(window is NSSavePanel) else { return }
            putInTheMiddle(window)
        }
    }

    private static var alertWatch: NSObjectProtocol?

    private static func centered(_ size: NSSize, in area: NSRect) -> NSRect {
        let width = min(size.width, area.width)
        let height = min(size.height, area.height)
        return NSRect(x: (area.midX - width / 2).rounded(), y: (area.midY - height / 2).rounded(),
                      width: width, height: height)
    }
}

extension NSAlert {
    /// macOS aligns the icon and the title of an alert with the text on the left; here they are in
    /// the middle. To be called last: the alert is laid out with what it has now.
    func centerIconAndTitle() {
        layout()
        guard let content = window.contentView else { return }
        for view in content.subviews {
            if view is NSImageView {
                view.setFrameOrigin(NSPoint(x: ((content.bounds.width - view.frame.width) / 2).rounded(), y: view.frame.minY))
            } else if let title = view as? NSTextField, title.stringValue == messageText {
                title.alignment = .center
            }
        }
    }
}

/// The browser window used last: the one in front, or the last one active before switching to
/// another app. Settings, log and other windows don't count.
final class LastUsedWindow {
    static let shared = LastUsedWindow()

    private weak var window: NSWindow?

    private init() {
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeMain(_:)),
                                               name: NSWindow.didBecomeMainNotification, object: nil)
    }

    @objc private func windowDidBecomeMain(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window.windowController is WindowController else { return }
        self.window = window
    }

    /// The controller of the window used last, nil when no browser window is open.
    var windowController: WindowController? {
        let open = (NSApp.delegate as? AppDelegate)?.windowControllers.compactMap { $0 as? WindowController } ?? []
        if let window = window, let controller = window.windowController as? WindowController,
           open.contains(controller) {
            // The selected tab of its group, which is the one on show
            if let selected = window.tabGroup?.selectedWindow?.windowController as? WindowController,
               open.contains(selected) {
                return selected
            }
            return controller
        }
        // The window used last was closed: the frontmost browser window, then any
        for window in NSApp.orderedWindows where window.isVisible {
            if let controller = window.windowController as? WindowController, open.contains(controller) {
                return controller
            }
        }
        return open.last
    }
}
