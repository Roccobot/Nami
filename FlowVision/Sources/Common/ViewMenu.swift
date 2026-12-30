//
//  ViewMenu.swift
//  Nami
//
//  What the View menu has in Nami. The storyboard stays as in FlowVision, and the changes are made
//  here, at launch: full screen comes first, as an option with a check mark; the themes are in the
//  settings (AppTheme.swift), and Change Theme stays; one item with a check mark takes the place of
//  the two sizes at which a small image opens (ViewerOptions.swift); what has its explanation in
//  the settings has no 'Readme...'.
//

import Cocoa

extension AppDelegate {

    /// To be called once, after Change Theme is in the menu.
    func arrangeViewMenu() {
        ViewerMenuItems.shared.install(in: viewMenu, after: showFinderTagsAndRatingMenuItem)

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
        guard menu == viewMenu, let item = fullScreenMenuItem else { return }
        item.title = Self.fullScreenTitle
        item.state = NSApp.mainWindow?.styleMask.contains(.fullScreen) == true ? .on : .off
    }

    static let fullScreenTitle = NSLocalizedString("Full Screen", comment: "View menu and ⋯ menu: item with a check mark while the window is in full screen")

    private var fullScreenMenuItem: NSMenuItem? {
        viewMenu.items.first { $0.action == #selector(NSWindow.toggleFullScreen(_:)) }
    }
}
