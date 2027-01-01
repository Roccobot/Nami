//
//  ViewMenu.swift
//  Nami
//
//  What the View menu has in Nami. The storyboard stays as in FlowVision, and the changes are made
//  here, at launch: full screen comes first, as an option with a check mark; the themes are in the
//  settings (AppTheme.swift), and Change Theme stays; one item with a check mark takes the place of
//  the two sizes at which a small image opens (ViewerOptions.swift); what has its explanation in
//  the settings has no 'Readme...'. The menu of the sort button of the toolbar is here too, before
//  Layout..., and each layout of the thumbnails has a letter.
//

import Cocoa

extension AppDelegate {

    /// To be called once, after Change Theme is in the menu.
    func arrangeViewMenu() {
        ViewerMenuItems.shared.install(in: viewMenu, after: showFinderTagsAndRatingMenuItem)
        SortMenu.shared.install(before: customLayoutStyleMenuItem)

        // 'Activate Pan Scrolling After Zoom' too: a mouse that changes image does it by itself (MouseScroll.swift)
        let panScroll = [activatePanScrollMenuItem, activatePanScrollReadmeMenuItem]
        let themes = [systemThemeMenuItem, lightModeMenuItem, darkModeMenuItem]
        let sizes = [switchToActualSizeMenuItem, switchToFitToWindowMenuItem]
        for item in panScroll + sizes { item.map { remove($0, withSeparatorAbove: true) } }
        for item in themes + [toggleRawUseEmbeddedThumbReadmeMenuItem] { item.map { remove($0) } }

        // Two items that FlowVision hides come before the window on top, with their lines
        if let item = fullScreenMenuItem, let first = viewMenu.items.firstIndex(of: onTopMenuItem) {
            for line in viewMenu.items[..<first] where line.isSeparatorItem { viewMenu.removeItem(line) }
            remove(item, withSeparatorAbove: true)
            viewMenu.insertItem(item, at: 0)
        }
    }

    private func remove(_ item: NSMenuItem, withSeparatorAbove: Bool = false) {
        guard let menu = item.menu else { return }
        let above = menu.index(of: item) - 1
        menu.removeItem(item)
        if withSeparatorAbove, above >= 0, menu.item(at: above)?.isSeparatorItem == true { menu.removeItem(at: above) }
    }

    /// AppKit gives this item its title, Enter or Exit Full Screen, every time it validates the
    /// menu. That comes before the menu opens, so this is the last word.
    func menuWillOpen(_ menu: NSMenu) {
        guard menu == viewMenu else { return }
        // macOS adds the item of its tab bar, which Nami never shows (BrowserWindow.swift)
        for item in menu.items where item.action == #selector(NSWindow.toggleTabBar(_:)) { item.isHidden = true }
        guard let item = fullScreenMenuItem else { return }
        item.title = Self.fullScreenTitle
        item.state = NSApp.mainWindow?.styleMask.contains(.fullScreen) == true ? .on : .off
    }

    static let fullScreenTitle = NSLocalizedString("Full Screen", comment: "View menu and ⋯ menu: item with a check mark while the window is in full screen")

    private var fullScreenMenuItem: NSMenuItem? {
        viewMenu.items.first { $0.action == #selector(NSWindow.toggleFullScreen(_:)) }
    }
}

// MARK: - The layouts of the thumbnails

/// A letter for each layout: in the View menu, and on the keyboard over the thumbnails.
enum ThumbnailLayoutKeys {
    private static let keys: [(layout: LayoutType, key: String)] = [(.grid, "g"), (.justified, "j"), (.waterfall, "c")]

    static func key(of layout: LayoutType) -> String { keys.first { $0.layout == layout }?.key ?? "" }

    static func layout(for key: String) -> LayoutType? { keys.first { $0.key == key }?.layout }
}

extension ViewController {
    func switchLayout(to layout: LayoutType) {
        guard publicVar.profile.layoutType != layout else { return }
        switch layout {
        case .grid: switchToGridView()
        case .justified: switchToJustifiedView()
        case .waterfall: switchToWaterfallView()
        case .detail: break
        }
    }
}

// MARK: - The sort order

/// 'Sort Order' in the View menu: what the sort button of the toolbar opens, for the window in front.
final class SortMenu: NSObject, NSMenuDelegate {
    static let shared = SortMenu()

    let item = NSMenuItem(title: NSLocalizedString("Sort Order", comment: "排序方式"), action: nil, keyEquivalent: "")

    func install(before other: NSMenuItem) {
        guard item.menu == nil, let menu = other.menu else { return }
        let submenu = NSMenu(title: item.title)
        submenu.delegate = self
        item.submenu = submenu
        menu.insertItem(item, at: menu.index(of: other))
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let windows = [NSApp.mainWindow, NSApp.keyWindow].compactMap { $0?.windowController as? WindowController }
        windows.first?.fillSortMenu(menu)
    }

    // None of its items has a key: macOS doesn't have to make it to look for one.
    func menuHasKeyEquivalent(_ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>, action: UnsafeMutablePointer<Selector?>) -> Bool { false }
}
