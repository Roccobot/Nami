//
//  ViewerOptions.swift
//  Nami
//
//  The options of the large view that Nami adds, in the Viewer pane of the settings: the
//  status bar under the image, small images, the navigator, the pixels above 100%, what 100% is on a
//  Retina display and the pauses of the zoom. Those that a key or a menu can change too go to every
//  window at once, and the settings follow. The background is in BackgroundOptions.swift.
//

import Cocoa

enum ViewerOptions {
    static let pausesAtFitKey = "zoomPausesAtFit"
    static let pausesAtActualSizeKey = "zoomPausesAtActualSize"
    static let statusBarKey = "showsImageStatusBar"
    static let navigatorKey = "showsNavigator"
    static let logicalPixelsKey = "actualSizeInLogicalPixels"
    static let sharpPixelsKey = "sharpPixelsOnZoom"
    static let enlargeKey = "isLargeImageFitWindow"
    static let thumbnailOfRAWKey = "isRawUseEmbeddedThumb"

    /// Posted after an option changes, wherever it was changed.
    static let changed = Notification.Name("NamiViewerOptionsChanged")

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

    /// The status bar under the large image (ImageStatusBar.swift).
    static var showsStatusBar: Bool {
        get { isOn(statusBarKey, before: true) }
        set {
            UserDefaults.standard.set(newValue, forKey: statusBarKey)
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

    /// Above 100% the pixels of an image keep their edges (SharpPixels.swift).
    static var sharpensPixels: Bool {
        get { isOn(sharpPixelsKey, before: true) }
        set {
            UserDefaults.standard.set(newValue, forKey: sharpPixelsKey)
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
        for pane in panes where pane.publicVar.isInLargeView && pane.largeImageView.canZoom {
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

    func toggleImageStatusBar() {
        ViewerOptions.showsStatusBar.toggle()
        largeImageView.showInfo(ViewerOptions.showsStatusBar
            ? NSLocalizedString("Status bar on", comment: "Notice over the large image, after the key B")
            : NSLocalizedString("Status bar off", comment: "Notice over the large image, after the key B"))
    }

    func toggleSmallImages() {
        ViewerOptions.enlargesSmallImages.toggle()
        largeImageView.showInfo(ViewerOptions.enlargesSmallImages
            ? NSLocalizedString("Small images enlarged", comment: "Notice over the large image, after the key G: images smaller than the window open as large as the window")
            : NSLocalizedString("Small images at 100%", comment: "Notice over the large image, after the key G: images smaller than the window open at their actual size"))
    }

    /// Whether the image open has more light than a standard display shows, and macOS can show it.
    var showsHDRImage: Bool {
        guard #available(macOS 14.0, *), publicVar.isInLargeView, largeImageView.file.type == .image, largeImageView.file.imageInfo?.isHDR == true else { return false }
        return !(globalVar.HandledRawExtensions.contains(largeImageView.file.ext.lowercased()) && publicVar.isRawUseEmbeddedThumb)
    }

    func toggleHDR() {
        (view.window?.windowController as? WindowController)?.toggleEnableHDR(nil)
        largeImageView.showInfo(publicVar.isEnableHDR
            ? NSLocalizedString("HDR on", comment: "Notice over the large image, after the key H")
            : NSLocalizedString("HDR off", comment: "Notice over the large image, after the key H"))
    }
}

/// The items of the View menu for the large view that Nami adds, with the keys that work in the view:
/// the two sizes of the zoom; with a check mark each, the status bar, the navigator, small images and
/// HDR; the slide show. All that the toolbar has over an image is in a menu too, because there the
/// toolbar hides by itself (TitleBarAutoHide.swift).
final class ViewerMenuItems: NSObject {
    static let shared = ViewerMenuItems()

    private let navigator = NSMenuItem(title: NSLocalizedString("Show Navigator", comment: "View menu: shows or hides the small copy of an image larger than the window"), action: #selector(toggleNavigator(_:)), keyEquivalent: "v")
    private let statusBar = NSMenuItem(title: NSLocalizedString("Show Status Bar", comment: "View menu: shows or hides the bar under the large image"), action: #selector(toggleStatusBar(_:)), keyEquivalent: "b")

    private let smallImages = NSMenuItem(title: ViewerOptions.enlargeTitle, action: #selector(toggleSmallImages(_:)), keyEquivalent: "g")
    private let fit = NSMenuItem(title: NSLocalizedString("Fit to Window", comment: "View menu: zooms the large image so that all of it fits the window"), action: #selector(zoomToFit(_:)), keyEquivalent: "x")
    private let actualSize = NSMenuItem(title: NSLocalizedString("Show at 100%", comment: "View menu: zooms the large image to its actual size"), action: #selector(zoomToActualSize(_:)), keyEquivalent: "z")
    private let hdr = NSMenuItem(title: NSLocalizedString("Enable HDR", comment: "启用HDR"), action: #selector(toggleHDR(_:)), keyEquivalent: "h")
    private let slideShow = NSMenuItem(title: "", action: #selector(toggleSlideShow(_:)), keyEquivalent: "p")
    private var items: [NSMenuItem] { [statusBar, navigator, smallImages, fit, actualSize, hdr, slideShow] }

    func install(in menu: NSMenu, after item: NSMenuItem) {
        guard navigator.menu == nil, let place = menu.items.firstIndex(of: item) else { return }
        for (index, item) in items.enumerated() {
            item.keyEquivalentModifierMask = item === slideShow ? [.command, .option] : []
            item.target = self
            menu.insertItem(item, at: place + 1 + index)
        }
    }

    /// Called every time the menu opens, or looks for a key.
    func update(isInLargeView: Bool) {
        for item in items { item.isHidden = !isInLargeView }
        // Over the thumbnails the same letter is of the grid
        smallImages.keyEquivalent = isInLargeView ? "g" : ""
        navigator.state = ViewerOptions.showsNavigator ? .on : .off
        statusBar.state = ViewerOptions.showsStatusBar ? .on : .off
        smallImages.state = ViewerOptions.enlargesSmallImages ? .on : .off
        let pane = getMainViewController(), isImage = isInLargeView && pane?.largeImageView.file.type == .image
        hdr.isHidden = pane?.showsHDRImage != true
        hdr.state = pane?.publicVar.isEnableHDR == true ? .on : .off
        slideShow.isHidden = !isImage
        slideShow.title = pane?.isAutoPlaying == true
            ? NSLocalizedString("Disable Automatic Play", comment: "停止自动播放")
            : NSLocalizedString("Enable Automatic Play", comment: "启用自动播放")
    }

    @objc private func toggleHDR(_ sender: Any?) { getMainViewController()?.toggleHDR() }

    @objc private func toggleSlideShow(_ sender: Any?) { getMainViewController()?.toggleAutoPlay() }

    @objc private func zoomToFit(_ sender: Any?) { getMainViewController()?.largeImageView.zoomFit() }

    @objc private func zoomToActualSize(_ sender: Any?) { getMainViewController()?.largeImageView.zoom100() }

    @objc private func toggleNavigator(_ sender: Any?) { ViewerOptions.showsNavigator.toggle() }

    @objc private func toggleStatusBar(_ sender: Any?) { ViewerOptions.showsStatusBar.toggle() }

    @objc private func toggleSmallImages(_ sender: Any?) { ViewerOptions.enlargesSmallImages.toggle() }
}

// MARK: - Settings

extension ViewerOptions {
    static let enlargeTitle = NSLocalizedString("Enlarge small images", comment: "Viewer settings: checkbox, and View menu: item with a check mark; an image smaller than the window opens as large as the window")

    /// The rows of the options in the Viewer pane, from the top.
    static func rows() -> [(label: String, content: NSView)] {
        func note(_ text: String) -> NSTextField { ActionsSettingsViewController.note(text) }
        func column(_ views: [NSView]) -> NSStackView { SettingsLayout.column(views, spacing: 4) }

        let bar = column([
            InfoButton.beside(OptionCheckbox(NSLocalizedString("Show under the image", comment: "Viewer settings: checkbox after 'Status bar:'"), value: { showsStatusBar }, change: { showsStatusBar = $0 }),
                              NSLocalizedString("On the left, position in the folder, name, type and size of the file; on the right, dimensions and zoom. Point at the size to see the exact number of bytes, at the dimensions to see the print size too. Without the status bar, the zoom shows up over the image for a moment when it changes.", comment: "Viewer settings: text of the ⓘ next to the checkbox 'Show under the image' of the status bar")),
            note(NSLocalizedString("Press 'B' to show or hide it on the fly.", comment: "Viewer settings: note under the checkbox 'Show under the image' of the status bar"))
        ])
        let view = column([
            OptionCheckbox(enlargeTitle, value: { enlargesSmallImages }, change: { enlargesSmallImages = $0 }),
            note(NSLocalizedString("Press 'G' to toggle it on the fly.", comment: "Viewer settings: note under the checkbox 'Enlarge small images'")),
            InfoButton.beside(OptionCheckbox(NSLocalizedString("Show the navigator", comment: "Viewer settings: checkbox; the small copy of an image larger than the window, to move around it"), value: { showsNavigator }, change: { showsNavigator = $0 }),
                              NSLocalizedString("The navigator is a small copy of the image, in the top right corner. It shows up when the image is larger than the window: click or drag on it to move around.", comment: "Viewer settings: text of the ⓘ next to the checkbox 'Show the navigator'")),
            note(NSLocalizedString("Press 'V' to show or hide it on the fly.", comment: "Viewer settings: note under the checkbox 'Show the navigator'")),
            InfoButton.beside(OptionCheckbox(NSLocalizedString("Sharp pixels above 100%", comment: "Viewer settings: checkbox; above 100% the pixels of an image show as squares with sharp edges"), value: { sharpensPixels }, change: { sharpensPixels = $0 }),
                              NSLocalizedString("When you zoom in above 100%, you see the actual pixels of the image, as small squares: it helps you check sharpness and retouching. When this is off, they blend and the image looks softer. Vector files and videos don't change.", comment: "Viewer settings: text of the ⓘ next to the checkbox 'Sharp pixels above 100%'")),
            InfoButton.beside(OptionCheckbox(NSLocalizedString("RAW Uses Exif Embedded Thumbnail", comment: "RAW使用Exif内嵌缩略图"), value: { usesThumbnailOfRAW }, change: { usesThumbnailOfRAW = $0 }),
                              NSLocalizedString("raw-use-embeded-info", comment: "raw使用exif内嵌缩略图替代浏览的说明..."))
        ])
        for note in [1, 3, 4] { view.setCustomSpacing(10, after: view.arrangedSubviews[note]) }
        let pixels = InfoButton.beside(
            OptionMenu([NSLocalizedString("Physical pixels", comment: "Viewer settings, HiDPI displays: at 100% a pixel of the image matches a pixel of the display"),
                        NSLocalizedString("Logical pixels", comment: "Viewer settings, HiDPI displays: at 100% the image is larger on a Retina display")], value: { usesLogicalPixels ? 1 : 0 }, change: { usesLogicalPixels = $0 == 1 }),
            NSLocalizedString("With physical pixels, at 100% a pixel of the image matches a pixel of the display. With logical pixels, the image is larger on high-density ('Retina') displays.", comment: "Viewer settings: text of the ⓘ next to the menu 'HiDPI displays'"))
        let pauses = column([
            OptionCheckbox(NSLocalizedString("When it fits the window", comment: "Viewer settings: checkbox after 'Brief zoom pause:', the size at which the whole image fits the window"), value: { pausesAtFit }, change: { pausesAtFit = $0 }),
            OptionCheckbox(NSLocalizedString("At 100%", comment: "Viewer settings: checkbox after 'Brief zoom pause:'"), value: { pausesAtActualSize }, change: { pausesAtActualSize = $0 })
        ])
        return [
            (NSLocalizedString("Status bar:", comment: "Viewer settings: label of the checkbox 'Show under the image'"), bar),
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
