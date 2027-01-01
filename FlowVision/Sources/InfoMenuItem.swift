//
//  InfoMenuItem.swift
//  Nami
//
//  File > Get Info, right below Edit/Annotate: what the key I and the context menus do. Over the
//  thumbnails it opens the window with the information of what is selected; over an image or a video it
//  shows or hides the panel, by the name that the context menu gives it there.
//

import Cocoa

@MainActor
final class InfoMenuItem: NSObject, NSMenuItemValidation {
    static let shared = InfoMenuItem()

    private let item = NSMenuItem(title: NSLocalizedString("file-rightmenu-get-info", comment: "显示简介"), action: #selector(showInfo(_:)), keyEquivalent: "i")

    /// To be called after Annotate.installMenuItem().
    func install() {
        let items = BatchConvert.everyItem(of: NSApp.mainMenu)
        guard item.menu == nil, let above = items.first(where: { $0.action == #selector(Annotate.editSelection(_:)) }), let menu = above.menu else { return }
        item.keyEquivalentModifierMask = []
        item.target = self
        menu.insertItem(item, at: menu.index(of: above) + 1)
    }

    /// The browser window in front, not one of the converter or of the editor.
    private var pane: ViewController? { BatchConvert.shared.isWindowKey || Annotate.shared.isWindowKey ? nil : getMainViewController() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        let pane = pane, large = pane?.publicVar.isInLargeView == true ? pane?.largeImageView : nil
        item.title = large == nil ? NSLocalizedString("file-rightmenu-get-info", comment: "显示简介")
            : large?.file.type == .video ? NSLocalizedString("Show Video Metadata", comment: "显示视频元数据")
            : NSLocalizedString("Show Exif", comment: "显示Exif信息")
        item.state = large != nil && pane?.publicVar.isShowExif == true ? .on : .off
        return pane?.publicVar.selectedUrls().isEmpty == false
    }

    @objc private func showInfo(_ sender: Any?) {
        guard let pane = pane else { return }
        if pane.publicVar.isInLargeView { pane.largeImageView.actShowExif() } else { pane.handleGetInfo() }
    }
}
