//
//  ViewerOptions.swift
//  Nami
//
//  The options of the large view that Nami adds, in the Viewer pane of the settings: the
//  status bar under the image, small images, the navigator, what 100% is on a Retina display and the pauses
//  of the zoom. Those that a key, a menu or the bar itself can change too go to every window at
//  once, and the settings follow. The background is in BackgroundOptions.swift.
//

import Cocoa

enum ViewerOptions {
    static let pausesAtFitKey = "zoomPausesAtFit"
    static let pausesAtActualSizeKey = "zoomPausesAtActualSize"
    static let statusBarKey = "imageStatusBar"
    static let navigatorKey = "showsNavigator"
    static let logicalPixelsKey = "actualSizeInLogicalPixels"
    static let enlargeKey = "isLargeImageFitWindow"
    static let thumbnailOfRAWKey = "isRawUseEmbeddedThumb"

    /// Posted after an option changes, wherever it was changed.
    static let changed = Notification.Name("NamiViewerOptionsChanged")

    /// The status bar under the large image (ImageStatusBar.swift): with every detail of the file,
    /// with the info bar (ImageSummary.swift) in their place, or none.
    enum StatusBar: String, CaseIterable {
        case full, info, none

        var title: String {
            switch self {
            case .full: return NSLocalizedString("Full", comment: "Viewer settings and View menu, Status bar: the bar with every detail of the file")
            case .info: return NSLocalizedString("Info bar", comment: "Viewer settings, View menu and notice over the large image after the key B: the status bar with format, size, dimensions and zoom only")
            case .none: return NSLocalizedString("Hidden", comment: "Viewer settings and View menu, Status bar: no bar")
            }
        }

        /// What a key that goes through the choices says.
        var notice: String {
            switch self {
            case .full: return NSLocalizedString("Full status bar", comment: "Notice over the large image, after the key B")
            case .info: return title
            case .none: return NSLocalizedString("Status bar hidden", comment: "Notice over the large image, after the key B")
            }
        }

        var next: StatusBar {
            let all = Self.allCases
            return all[(all.firstIndex(of: self)! + 1) % all.count]
        }
    }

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

    static var statusBar: StatusBar {
        get { UserDefaults.standard.string(forKey: statusBarKey).flatMap(StatusBar.init) ?? .full }
        set {
            guard newValue != statusBar else { return }
            UserDefaults.standard.set(newValue.rawValue, forKey: statusBarKey)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    static var showsNavigator: Bool {
        get { isOn(navigatorKey, before: true) }
        set {
            UserDefaults.standard.set(newValue, forKey: navigatorKey)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// At 100% a pixel of the image is as large as a point, and not as a pixel of the screen. The
    /// two are the same on a screen that is not a Retina display.
    static var usesLogicalPixels: Bool {
        get { isOn(logicalPixelsKey, before: false) }
        set {
            guard newValue != usesLogicalPixels else { return }
            UserDefaults.standard.set(newValue, forKey: logicalPixelsKey)
            fitAgain()
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// An image smaller than the window opens as large as the window. FlowVision has it as a
    /// variable of each pane, read when the pane is made.
    static var enlargesSmallImages: Bool {
        get { isOn(enlargeKey, before: true) }
        set {
            UserDefaults.standard.set(newValue, forKey: enlargeKey)
            for pane in panes { pane.publicVar.isLargeImageFitWindow = newValue }
            fitAgain()
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// A RAW file shows the image that the camera made for its preview, which is ready, and not the
    /// one that macOS makes from the data. A variable of each pane too.
    static var usesThumbnailOfRAW: Bool {
        get { isOn(thumbnailOfRAWKey, before: false) }
        set {
            UserDefaults.standard.set(newValue, forKey: thumbnailOfRAWKey)
            for pane in panes {
                pane.publicVar.isRawUseEmbeddedThumb = newValue
                guard pane.publicVar.isInLargeView, pane.largeImageView.file.type == .image else { continue }
                pane.changeLargeImage(firstShowThumb: false, resetSize: false, triggeredByLongPress: false, forceRefresh: true)
                pane.publicVar.updateToolbar()
            }
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    private static var panes: [ViewController] {
        (NSApplication.shared.delegate as? AppDelegate)?.windowControllers.flatMap(\.paneViewControllers) ?? []
    }

    /// Every image open takes the size it would open at now.
    private static func fitAgain() {
        for pane in panes where pane.publicVar.isInLargeView && pane.largeImageView.file.type == .image {
            pane.changeLargeImage(firstShowThumb: false, resetSize: true, triggeredByLongPress: false)
        }
    }
}

// MARK: - Keys and menu

extension ViewController {
    /// The keys of the options, with a notice of what they did.
    func toggleNavigator() {
        ViewerOptions.showsNavigator.toggle()
        largeImageView.showInfo(ViewerOptions.showsNavigator
            ? NSLocalizedString("Navigator on", comment: "Notice over the large image, after the key V")
            : NSLocalizedString("Navigator off", comment: "Notice over the large image, after the key V"))
    }

    func changeStatusBar() {
        ViewerOptions.statusBar = ViewerOptions.statusBar.next
        largeImageView.showInfo(ViewerOptions.statusBar.notice)
    }

    func toggleSmallImages() {
        ViewerOptions.enlargesSmallImages.toggle()
        largeImageView.showInfo(ViewerOptions.enlargesSmallImages
            ? NSLocalizedString("Small images enlarged", comment: "Notice over the large image, after the key G: images smaller than the window open as large as the window")
            : NSLocalizedString("Small images at 100%", comment: "Notice over the large image, after the key G: images smaller than the window open at their actual size"))
    }

    func togglePixels() {
        ViewerOptions.usesLogicalPixels.toggle()
        largeImageView.showInfo(ViewerOptions.usesLogicalPixels ? ViewerOptions.logicalPixels : ViewerOptions.physicalPixels)
    }
}

/// View > Show Navigator and View > Status Bar, for the large view.
final class ViewerMenuItems: NSObject {
    static let shared = ViewerMenuItems()

    private let navigator = NSMenuItem(title: NSLocalizedString("Show Navigator", comment: "View menu: shows or hides the small copy of an image larger than the window"), action: #selector(toggleNavigator(_:)), keyEquivalent: "v")
    private let statusBar = NSMenuItem(title: NSLocalizedString("Status Bar", comment: "View menu: submenu with the choices for the bar under the large image"), action: nil, keyEquivalent: "")

    func install(in menu: NSMenu, after item: NSMenuItem) {
        guard navigator.menu == nil, let place = menu.items.firstIndex(of: item) else { return }
        navigator.keyEquivalentModifierMask = []
        navigator.target = self
        let choices = NSMenu()
        for (index, choice) in ViewerOptions.StatusBar.allCases.enumerated() {
            let item = NSMenuItem(title: choice.title, action: #selector(chooseStatusBar(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
            choices.addItem(item)
        }
        statusBar.submenu = choices
        menu.insertItem(statusBar, at: place + 1)
        menu.insertItem(navigator, at: place + 2)
    }

    /// Called every time the menu opens, or looks for a key.
    func update(isInLargeView: Bool) {
        navigator.isHidden = !isInLargeView
        statusBar.isHidden = !isInLargeView
        navigator.state = ViewerOptions.showsNavigator ? .on : .off
        for (item, choice) in zip(statusBar.submenu?.items ?? [], ViewerOptions.StatusBar.allCases) {
            item.state = choice == ViewerOptions.statusBar ? .on : .off
        }
    }

    @objc private func toggleNavigator(_ sender: Any?) { ViewerOptions.showsNavigator.toggle() }

    @objc private func chooseStatusBar(_ sender: NSMenuItem) {
        ViewerOptions.statusBar = ViewerOptions.StatusBar.allCases[sender.tag]
    }
}

// MARK: - Settings

extension ViewerOptions {
    static let physicalPixels = NSLocalizedString("Physical pixels", comment: "Viewer settings, HiDPI displays, and notice over the large image: at 100% a pixel of the image matches a pixel of the display")
    static let logicalPixels = NSLocalizedString("Logical pixels", comment: "Viewer settings, HiDPI displays, and notice over the large image: at 100% the image is larger on a Retina display")

    /// The rows of the options in the Viewer pane, from the top.
    static func rows() -> [(label: String, content: NSView)] {
        func note(_ text: String) -> NSTextField { ActionsSettingsViewController.note(text) }
        func column(_ views: [NSView]) -> NSStackView { SettingsLayout.column(views, spacing: 4) }

        let bar = column([
            InfoButton.beside(OptionMenu(StatusBar.allCases.map(\.title), value: { StatusBar.allCases.firstIndex(of: statusBar)! }, change: { statusBar = StatusBar.allCases[$0] }),
                              NSLocalizedString("'Full' shows position, name, size, dimensions and print size of the file, the coordinates of the pointer and the zoom. 'Info bar' shows only format, size, dimensions and zoom. With 'Hidden', the zoom shows up over the image for a moment when it changes.", comment: "Viewer settings: text of the ⓘ next to the menu 'Status bar'")),
            note(NSLocalizedString("Press 'B' to change it on the fly.", comment: "Viewer settings: note under the menu 'Status bar'"))
        ])
        let view = column([
            OptionCheckbox(NSLocalizedString("Enlarge small images", comment: "Viewer settings: checkbox; an image smaller than the window opens as large as the window"), value: { enlargesSmallImages }, change: { enlargesSmallImages = $0 }),
            note(NSLocalizedString("Press 'G' to toggle it on the fly.", comment: "Viewer settings: note under the checkbox 'Enlarge small images'")),
            InfoButton.beside(OptionCheckbox(NSLocalizedString("Show the navigator", comment: "Viewer settings: checkbox; the small copy of an image larger than the window, to move around it"), value: { showsNavigator }, change: { showsNavigator = $0 }),
                              NSLocalizedString("The navigator is a small copy of the image, in the top right corner. It shows up when the image is larger than the window: click or drag on it to move around.", comment: "Viewer settings: text of the ⓘ next to the checkbox 'Show the navigator'")),
            note(NSLocalizedString("Press 'V' to show or hide it on the fly.", comment: "Viewer settings: note under the checkbox 'Show the navigator'")),
            InfoButton.beside(OptionCheckbox(NSLocalizedString("RAW Uses Exif Embedded Thumbnail", comment: "RAW使用Exif内嵌缩略图"), value: { usesThumbnailOfRAW }, change: { usesThumbnailOfRAW = $0 }),
                              NSLocalizedString("raw-use-embeded-info", comment: "raw使用exif内嵌缩略图替代浏览的说明..."))
        ])
        for note in [1, 3] { view.setCustomSpacing(10, after: view.arrangedSubviews[note]) }
        let pixels = InfoButton.beside(
            OptionMenu([physicalPixels, logicalPixels], value: { usesLogicalPixels ? 1 : 0 }, change: { usesLogicalPixels = $0 == 1 }),
            NSLocalizedString("With physical pixels, at 100% a pixel of the image matches a pixel of the display. With logical pixels, the image is larger on high-density ('Retina') displays. The '◨' button of the info bar switches between them.", comment: "Viewer settings: text of the ⓘ next to the menu 'HiDPI displays'"))
        let pauses = column([
            OptionCheckbox(NSLocalizedString("When it fits the window", comment: "Viewer settings: checkbox after 'Brief zoom pause:', the size at which the whole image fits the window"), value: { pausesAtFit }, change: { pausesAtFit = $0 }),
            OptionCheckbox(NSLocalizedString("At 100%", comment: "Viewer settings: checkbox after 'Brief zoom pause:'"), value: { pausesAtActualSize }, change: { pausesAtActualSize = $0 })
        ])
        return [
            (NSLocalizedString("Status bar:", comment: "Viewer settings: label of the menu with the choices for the bar under the large image"), bar),
            (NSLocalizedString("Images:", comment: "Viewer settings: label of the options on how the large view shows an image"), view),
            (NSLocalizedString("HiDPI displays:", comment: "Viewer settings: label of the menu 'Physical pixels / Logical pixels', for displays such as Retina"), pixels),
            (NSLocalizedString("Brief zoom pause:", comment: "Viewer settings: label of two checkboxes, the sizes at which the zoom stops for a while before going on"), pauses)
        ]
    }
}

/// A checkbox on an option that can change elsewhere too: it follows `ViewerOptions.changed`.
final class OptionCheckbox: NSButton {
    private var value: () -> Bool = { false }
    private var change: (Bool) -> Void = { _ in }

    convenience init(_ title: String, value: @escaping () -> Bool, change: @escaping (Bool) -> Void) {
        self.init(checkboxWithTitle: title, target: nil, action: #selector(toggled(_:)))
        self.value = value
        self.change = change
        target = self
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: ViewerOptions.changed, object: nil)
    }

    @objc func refresh() {
        state = value() ? .on : .off
    }

    @objc private func toggled(_ sender: NSButton) {
        change(state == .on)
    }
}

/// A pop-up menu on an option, in the same way, or on one that another notification follows.
final class OptionMenu: NSPopUpButton {
    private var value: () -> Int = { 0 }
    private var change: (Int) -> Void = { _ in }

    convenience init(_ titles: [String], follows changeNotice: Notification.Name = ViewerOptions.changed, value: @escaping () -> Int, change: @escaping (Int) -> Void) {
        self.init(frame: .zero, pullsDown: false)
        addItems(withTitles: titles)
        self.value = value
        self.change = change
        target = self
        action = #selector(chosen(_:))
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: changeNotice, object: nil)
    }

    @objc func refresh() {
        selectItem(at: value())
    }

    @objc private func chosen(_ sender: NSPopUpButton) {
        change(indexOfSelectedItem)
    }
}
