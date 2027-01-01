//
//  ExternalOpen.swift
//  Nami
//
//  One window, reused for every file opened from outside Nami (Finder, Dock icon, Open...,
//  Open Recent): the file goes to a new tab of the window used last, or replaces the file on
//  show, by the setting 'Create tabs on the fly'. Several files opened together follow 'When
//  opening multiple files'. A new window opens only with File > New Window (Command-N) or the
//  same item of the Dock menu, at the size of the 'New window' setting. Windows always have
//  tabs, also with the toolbar and the tab bar hidden automatically (TitleBarAutoHide.swift).
//

import Cocoa

/// A file or a folder to open, as the file URL the app uses.
struct OpenedItem {
    let url: URL
    let isDirectory: Bool

    /// The file-scheme string of the app, ending with a slash for a folder
    var path: String {
        let string = url.absoluteString
        return isDirectory && !string.hasSuffix("/") ? string + "/" : string
    }

    var isMedia: Bool {
        let ext = url.pathExtension.lowercased()
        return globalVar.HandledImageAndRawExtensions.contains(ext) || globalVar.HandledVideoExtensions.contains(ext)
    }
}

extension AppDelegate {

    // MARK: - New Window

    /// File > New Window (Command-N): the hidden New item of the storyboard calls newDocument:,
    /// which the app doesn't implement, so it becomes New Window. Also starts following the
    /// window used last.
    func installNewWindowMenuItem() {
        _ = LastUsedWindow.shared
        let title = NSLocalizedString("New Window", comment: "File menu and Dock menu: opens a new window")
        let items = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
        if let item = items.first(where: { $0.action == #selector(NSDocumentController.newDocument(_:)) }) {
            item.title = title
            item.action = #selector(openNewWindow(_:))
            item.target = self
            item.keyEquivalent = "n"
            item.keyEquivalentModifierMask = [.command]
            item.isHidden = false
        } else if let fileMenu = items.first(where: { $0.action == #selector(fileNewTab(_:)) })?.menu {
            let item = NSMenuItem(title: title, action: #selector(openNewWindow(_:)), keyEquivalent: "n")
            item.target = self
            fileMenu.insertItem(item, at: 0)
        }
    }

    @objc func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let item = NSMenuItem(title: NSLocalizedString("New Window", comment: "File menu and Dock menu: opens a new window"),
                              action: #selector(openNewWindow(_:)), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return menu
    }

    /// A window of its own, never a tab, at the size of the setting, on the screen of the window
    /// used last. It shows the folder a window shows at launch: the home folder or the last one.
    @IBAction func openNewWindow(_ sender: Any?) {
        let screen = LastUsedWindow.shared.windowController?.window?.screen
        // Without a path, a window that isn't the only one always opens the last folder
        let folder = globalVar.openLastFolder ? nil : globalVar.homeFolder
        guard let controller = createNewWindow(folder, useCreateWindowShowDelay: true) else { return }
        if let frame = WindowPlacement.newWindowFrame(on: screen) {
            controller.window?.setFrame(frame, display: false)
        }
        showUntabbed(controller)
        // From the Dock menu the app can still be in the background
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Shows a window made with useCreateWindowShowDelay as a window of its own: the tabbing
    /// mode 'preferred' would otherwise add it to the tabs of the key window.
    func showUntabbed(_ controller: NSWindowController) {
        guard let window = controller.window else { return }
        let mode = window.tabbingMode
        window.tabbingMode = .disallowed
        controller.showWindow(self)
        window.tabbingMode = mode
    }

    /// Shows a window just made as a tab of the one used last; `inBackground` the tab on show stays the
    /// same. macOS does it by itself with the tabbing mode 'preferred', but not for a window that was
    /// already asked for its tabs (BrowserWindow.swift). Without a window on screen it is one of its own.
    func showAsTab(_ controller: NSWindowController, inBackground: Bool = false) {
        guard let window = controller.window else { return }
        if let front = LastUsedWindow.shared.windowController?.window, front !== window, front.isVisible, !front.isMiniaturized {
            // The size of the tab group from the start, so the large image fits the window
            window.setFrame(front.frame, display: false)
            front.addTabbedWindow(window, ordered: .above)
            if !inBackground { window.makeKeyAndOrderFront(nil) }
        } else if inBackground {
            window.orderBack(nil)
        } else {
            controller.showWindow(self)
        }
    }

    /// Saves the frame of the window used last for the next launch. Quitting doesn't close the
    /// windows, so otherwise the saved frame is the one of the last window closed before.
    func saveLastUsedWindowFrame() {
        guard let controller = LastUsedWindow.shared.windowController, let window = controller.window else { return }
        if window.styleMask.contains(.fullScreen) {
            if let frame = controller.windowFrameBeforeFullScreen {
                UserDefaults.standard.set(NSStringFromRect(frame), forKey: "windowFrame")
            }
            return
        }
        controller.saveWindowState()
    }

    // MARK: - Files and folders opened from outside

    /// The paths of application(_:openFiles:). Returns true once handled.
    func openFromOutside(paths: [String]) -> Bool {
        let urls = paths.compactMap { rawPath -> URL? in
            let path = rawPath == "." ? FileManager.default.currentDirectoryPath : rawPath
            return fileURLPreservingUnicode(path: path)?.resolvingActualFilePath()
        }
        return openFromOutside(urls)
    }

    /// Files and folders opened from outside Nami. Returns true once handled.
    func openFromOutside(_ urls: [URL]) -> Bool {
        let items = urls.map { url -> OpenedItem in
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            return OpenedItem(url: url, isDirectory: isDirectory.boolValue)
        }
        guard let first = items.first else { return true }
        if items.count == 1 {
            openInWindowUsedLast([first], asSelection: false)
            return true
        }
        let mode = WindowOpeningSettings.multipleFiles
        if mode == .tabs {
            openInNewTabs(items)
            return true
        }
        let files = items.filter { !$0.isDirectory }
        if files.isEmpty {
            // Only folders: the first one, as a single folder
            openInWindowUsedLast([first], asSelection: false)
        } else {
            openInWindowUsedLast(files, asSelection: mode == .selection)
        }
        return true
    }

    /// Opens `items` (one item, or the files of a multiple opening) in the window used last: in
    /// a new tab, or in place of the file on show, by the setting. Without windows, one opens
    /// where the last one closed.
    func openInWindowUsedLast(_ items: [OpenedItem], asSelection: Bool) {
        guard let seed = items.first else { return }
        let isNewTab: Bool
        let controller: WindowController
        if let last = LastUsedWindow.shared.windowController, let lastWindow = last.window {
            if lastWindow.isMiniaturized {
                lastWindow.deminiaturize(nil)
            }
            if WindowOpeningSettings.createsTabsOnTheFly {
                guard let tab = createNewWindow(seed.path, useCreateWindowShowDelay: true, isLaunchFromFile: !seed.isDirectory),
                      let window = tab.window else { return }
                // The size of the tab group from the start, so the large image fits the window
                window.setFrame(lastWindow.frame, display: false)
                lastWindow.addTabbedWindow(window, ordered: .above)
                window.makeKeyAndOrderFront(nil)
                controller = tab
                isNewTab = true
            } else {
                lastWindow.makeKeyAndOrderFront(nil)
                controller = last
                isNewTab = false
            }
        } else {
            // As at launch: a window with a file shows once the large image is loaded
            guard let window = createNewWindow(seed.path, useCreateWindowShowDelay: !seed.isDirectory, isLaunchFromFile: !seed.isDirectory) else { return }
            controller = window
            isNewTab = true
        }
        guard let pane = controller.mainViewController else { return }

        if seed.isDirectory {
            // A new window or tab loads the folder by itself
            guard !isNewTab else { return }
            SelectionBrowsing.end(for: pane)
            if pane.publicVar.isInLargeView {
                pane.closeLargeImage(0)
            }
            pane.switchDirByDirection(direction: .zero, dest: seed.path, doCollapse: true, expandLast: true, skip: false, stackDeep: 0)
            return
        }
        show(items, asSelection: asSelection, in: pane)
    }

    /// Shows the first of `files` in the order of the grid of `pane`; with `asSelection` the
    /// arrows browse only the files that share its folder, otherwise the whole folder.
    func show(_ files: [OpenedItem], asSelection: Bool, in pane: ViewController) {
        let media = files.filter(\.isMedia)
        let candidates = sortedInGridOrder(media.isEmpty ? files : media, for: pane)
        guard let first = candidates.first else { return }
        if asSelection && candidates.count > 1 {
            let folder = first.url.deletingLastPathComponent().standardizedFileURL.path
            let together = candidates.filter { $0.url.deletingLastPathComponent().standardizedFileURL.path == folder }
            if together.count < candidates.count {
                log("Selection: \(candidates.count - together.count) files outside the folder of the first one are left out")
            }
            SelectionBrowsing.begin(together.map(\.url), in: pane)
        } else {
            SelectionBrowsing.end(for: pane)
        }
        // As openImageInTargetWindow, on this pane
        let path = getFileSchemeAbsPath(first.path)
        let folderPath = getFileSchemeAbsParentFolderPath(first.path)
        pane.publicVar.openFromFinderPath = path
        pane.OpenLargeImageFromFinder(path: path)
        DispatchQueue.main.async {
            pane.switchDirByDirection(direction: .zero, dest: folderPath, doCollapse: true, expandLast: true, skip: false, stackDeep: 0)
        }
    }

    /// `files` sorted as the grid of `pane` sorts them.
    private func sortedInGridOrder(_ files: [OpenedItem], for pane: ViewController) -> [OpenedItem] {
        guard files.count > 1 else { return files }
        let profile = pane.publicVar.profile
        let seed = pane.publicVar.randomSeed
        // needGetProperties also reads the EXIF data of every image: only the EXIF sorts need it
        let needsExif = [SortType.exifDateA, .exifDateZ, .exifPixelA, .exifPixelZ].contains(profile.sortType)
        let keys: [URLResourceKey] = [.fileSizeKey, .creationDateKey, .contentModificationDateKey, .addedToDirectoryDateKey]
        return files
            .map { item -> (OpenedItem, SortKeyFile) in
                if needsExif {
                    return (item, SortKeyFile(item.path, isInSameDir: true, needGetProperties: true, sortType: profile.sortType,
                                              isSortFolderFirst: profile.isSortFolderFirst, isSortUseFullPath: profile.isSortUseFullPath, randomSeed: seed))
                }
                let values = try? item.url.resourceValues(forKeys: Set(keys))
                return (item, SortKeyFile(item.path, createDate: values?.creationDate ?? Date(), modDate: values?.contentModificationDate ?? Date(),
                                          addDate: values?.addedToDirectoryDate ?? Date(), size: values?.fileSize ?? 0, isInSameDir: true,
                                          sortType: profile.sortType, isSortFolderFirst: profile.isSortFolderFirst,
                                          isSortUseFullPath: profile.isSortUseFullPath, randomSeed: seed))
            }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }

    /// 'Multiple tabs': each item in a tab of its own, in order, in the tab group of the window
    /// used last; from 10 tabs on, a question first, and canceling opens nothing. Without
    /// windows, the first item opens one. The tabs of a restarted Nami come back with no question,
    /// on the one that was on show.
    func openInNewTabs(_ items: [OpenedItem], asksFirst: Bool = true, showing shownIndex: Int? = nil) {
        var anchor = LastUsedWindow.shared.windowController?.window
        if asksFirst && items.count >= WindowOpeningSettings.countToConfirm {
            NSApp.activate(ignoringOtherApps: true)
            let title = String(format: NSLocalizedString("Open %d tabs?", comment: "Question before opening several files, each in a tab of its own; %d is the number of tabs (10 or more)"), items.count)
            let confirmed = showConfirmation(title: title, message: "",
                                             confirmButtonText: NSLocalizedString("Open", comment: "打开"))
            guard confirmed else { return }
        }
        if let window = anchor, window.isMiniaturized {
            window.deminiaturize(nil)
        }
        var lastTab: NSWindow?
        var shownTab: NSWindow?
        for (index, item) in items.enumerated() {
            guard let controller = createNewWindow(item.path, useCreateWindowShowDelay: true, isLaunchFromFile: !item.isDirectory),
                  let window = controller.window else { continue }
            if let group = anchor {
                // The size of the tab group from the start, so the large image fits the window
                window.setFrame(group.frame, display: false)
                (lastTab ?? group).addTabbedWindow(window, ordered: .above)
            } else {
                controller.showWindow(self)
                anchor = window
            }
            lastTab = window
            if index == shownIndex { shownTab = window }
            if !item.isDirectory {
                openImageInTargetWindow(item.path, windowController: controller)
            }
        }
        (shownTab ?? lastTab)?.makeKeyAndOrderFront(nil)
    }
}

extension ViewController {

    /// Files dropped on the large image of this pane. Several files follow 'When opening multiple
    /// files' like files opened from outside, in this pane; one file keeps FlowVision's handling
    /// (returns false). Returns true once handled.
    func openDroppedFiles(_ urls: [URL]) -> Bool {
        SelectionBrowsing.end(for: self)
        guard urls.count > 1, let appDelegate = NSApplication.shared.delegate as? AppDelegate else { return false }
        let items = urls.map { OpenedItem(url: $0, isDirectory: $0.hasDirectoryPath) }
        switch WindowOpeningSettings.multipleFiles {
        case .tabs:
            appDelegate.openInNewTabs(items)
        case .folder, .selection:
            let files = items.filter { !$0.isDirectory && $0.isMedia }
            guard !files.isEmpty else { return false }
            appDelegate.show(files, asSelection: WindowOpeningSettings.multipleFiles == .selection, in: self)
        }
        return true
    }
}
