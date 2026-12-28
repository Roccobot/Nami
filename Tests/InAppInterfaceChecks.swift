//
//  InAppInterfaceChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks the windows and the texts Nami shows, with windows that nobody
//  sees, and with the option --pictures it saves a picture of each.
//

import Cocoa

extension InAppChecks {
    /// Set by the option --pictures of run_in_app_checks.py: the folder for the pictures.
    private static let interfacePictures = environment["NAMI_CHECKS_PICTURES"].map { URL(fileURLWithPath: $0) }

    static func interface(_ pane: ViewController) async {
        renameWindow()
        await namesOnScreen(pane)
        trackpad()
    }

    // MARK: Tools

    private static func every(_ view: NSView?) -> [NSView] {
        guard let view = view else { return [] }
        return [view] + view.subviews.flatMap(every)
    }

    /// A picture of a view on the background of a window, in the light theme and in the dark one.
    private static func picture(_ view: NSView?, _ name: String, themes: [NSAppearance.Name] = [.aqua, .darkAqua]) {
        guard let directory = interfacePictures, let view = view else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let kept = view.window?.appearance
        defer { view.window?.appearance = kept }
        for theme in themes {
            view.window?.appearance = NSAppearance(named: theme)
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds),
                  let pixels = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide, pixelsHigh: rep.pixelsHigh, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            else { return check(false, "picture \(name)") }
            view.cacheDisplay(in: view.bounds, to: rep)
            // The size in points comes first: the context takes its scale from it
            pixels.size = view.bounds.size
            guard let context = NSGraphicsContext(bitmapImageRep: pixels) else { return check(false, "picture \(name)") }
            let area = NSRect(origin: .zero, size: view.bounds.size)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSAppearance(named: theme)?.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                area.fill()
            }
            // Over the background: drawn as it is, a picture replaces what is under its clear parts
            rep.draw(in: area, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            let png = pixels.representation(using: .png, properties: [:])
            let file = directory.appendingPathComponent("\(name)-\(theme == .aqua ? "light" : "dark").png")
            check((try? png?.write(to: file)) != nil, "picture \(file.lastPathComponent)")
        }
    }

    // MARK: Rename

    /// The window of Rename: a centered title and the fields, with no icon and no other text.
    private static func renameWindow() {
        let panel = RenameDialog(original: "Photo 1.jpg", subject: .file).makePanel()
        panel.alphaValue = 0
        let views = every(panel.contentView), fields = panel.fields
        check(!views.contains { $0 is NSImageView }, "rename: the window has no icon")
        let labels = views.compactMap { $0 as? NSTextField }.filter { !$0.isEditable && !$0.isHidden && $0 !== fields.extensionField }.map(\.stringValue)
        check(labels == [NSLocalizedString("Rename", comment: ""), "."], "rename: the title is the only text above the fields", labels.joined(separator: " / "))
        let title = panel.titleLabel
        check(abs(title.frame.midX - (panel.contentView?.bounds.midX ?? 0)) < 0.6 && title.alignment == .center, "rename: the title is centered")
        check((title.font?.pointSize ?? 0) > NSFont.systemFontSize, "rename: the title is larger than the text of the system", "\(title.font?.pointSize ?? 0) pt")
        check(fields.nameField.stringValue == "Photo 1" && fields.extensionField.stringValue == "jpg" && !fields.extensionField.isEnabled,
              "rename: the name alone is edited, the extension is locked on its right",
              "\(fields.nameField.stringValue) + \(fields.extensionField.stringValue)")
        check(panel.okButton.keyEquivalent == "\r" && panel.cancelButton.keyEquivalent == "\u{1b}"
                && panel.okButton.frame.minX > panel.cancelButton.frame.maxX && panel.okButton.frame.minY == panel.cancelButton.frame.minY,
              "rename: OK on the right with Return, Cancel on the left with Esc")
        picture(panel.contentView, "rename-locked")

        let top = panel.frame.maxY, height = panel.frame.height
        fields.toggleLock()
        let note = every(fields).compactMap { $0 as? NSTextField }.first { !$0.isEditable && $0.stringValue.count > 3 }
        check(fields.isUnlocked && fields.extensionField.isEnabled && note?.isHidden == false, "rename: the lock makes the extension a field and shows the note")
        check(panel.frame.maxY == top && panel.frame.height > height, "rename: the note makes the window grow downward", "\(height) then \(panel.frame.height)")
        check((note?.frame.minY ?? 0) + fields.frame.minY > panel.okButton.frame.maxY, "rename: the note is above the buttons")
        picture(panel.contentView, "rename-unlocked")
        fields.toggleLock()
        check(!fields.isUnlocked && fields.extensionField.stringValue == "jpg" && panel.frame.height == height, "rename: locked again, the window is as before")

        let folder = RenameDialog(original: "Holidays.2026", subject: .folder).makePanel()
        check(folder.fields.nameField.stringValue == "Holidays.2026" && !every(folder.contentView).contains { $0 === folder.fields.extensionField },
              "rename: a folder has its whole name in one field")
        let batch = RenameDialog(original: "Photo 1.jpg", subject: .batch).makePanel()
        check(every(batch.contentView).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Photo 1.jpg") && !$0.isEditable },
              "rename: a batch says which item the name is of")
        picture(batch.contentView, "rename-batch", themes: [.aqua])
        for window in [panel, folder, batch] { window.close() }
    }

    // MARK: Names

    /// A ':' in a name on disk is written '/' wherever a person reads the name, as in the Finder;
    /// the paths keep the name of the disk.
    private static func namesOnScreen(_ pane: ViewController) async {
        if !pane.largeImageView.isHidden {
            pane.closeLargeImage(0)
            await wait(3) { pane.largeImageView.isHidden }
            await wait(0.4)
        }
        let work = folder.deletingLastPathComponent().appendingPathComponent("Art:Work", isDirectory: true)
        try? FileManager.default.createDirectory(at: work.appendingPathComponent("Side:B", isDirectory: true), withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: folder.appendingPathComponent("Photo 2.jpg"), to: work.appendingPathComponent("Disc:Cover.jpg"))
        pane.switchDirByDirection(direction: .zero, dest: work.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).sorted() == ["Disc:Cover.jpg", "Side:B"] }
        await wait(1.2)
        check(names(pane).sorted() == ["Disc:Cover.jpg", "Side:B"], "names: the folder with ':' in its names is listed", names(pane).joined(separator: ", "))

        check(pane.publicVar.toolbarTitle == "Art/Work" && pane.view.window?.title == "Art/Work", "names: the title of the window writes the folder with '/'",
              "\(pane.publicVar.toolbarTitle) and \(pane.view.window?.title ?? "no window")")
        let kept = pane.publicVar.profile.isShowThumbnailFilename
        pane.publicVar.profile.isShowThumbnailFilename = true
        pane.collectionView.reloadData()
        await wait(0.8)
        let labels = (0..<pane.collectionView.numberOfItems(inSection: 0)).map {
            (pane.collectionView.item(at: IndexPath(item: $0, section: 0)) as? CustomCollectionViewItem)?.imageNameField.stringValue ?? "no item"
        }
        check(labels.sorted() == ["Disc/Cover.jpg", "Side/B"], "names: the grid writes them with '/'", labels.joined(separator: ", "))
        pane.publicVar.profile.isShowThumbnailFilename = kept
        pane.collectionView.reloadData()
        let path = "file:///Volumes/Disk/Art:Work/Disc:Cover.jpg"
        check(pane.getFileNameForSearch(path: path, useFullPath: false) == "Disc/Cover.jpg", "names: a name is searched as it is written")
        check(FileNameRules.onScreen(lastOf: "file:///VirtualFinderTagsFolder/Work:%20urgent/") == "Work: urgent", "names: a Finder tag keeps its ':'")
        let node = TreeNode(name: "Side:B", fullPath: work.appendingPathComponent("Side:B", isDirectory: true).absoluteString)
        check(node.shownName == "Side/B", "names: the sidebar writes a folder with '/'", node.shownName)

        await open("Disc:Cover.jpg", in: pane)
        check(pane.publicVar.toolbarTitle == "Disc/Cover.jpg" && pane.view.window?.title == "Disc/Cover.jpg", "names: the title of the large view writes the file with '/'",
              "\(pane.publicVar.toolbarTitle) and \(pane.view.window?.title ?? "no window")")
        let inBar = every(pane.imageStatusBar).compactMap { ($0 as? NSTextField)?.stringValue }
        check(inBar.contains("Disc/Cover.jpg") && !inBar.contains { $0.contains(":Cover") }, "names: the status bar writes the file with '/'", inBar.joined(separator: " | "))
        let file = work.appendingPathComponent("Disc:Cover.jpg")
        check(ScandaglioReader.read(url: file).name == "Disc/Cover.jpg", "names: the information panel writes the file with '/'")
        check(URL(string: pane.largeImageView.file.path)?.lastPathComponent == "Disc:Cover.jpg" && FileManager.default.fileExists(atPath: file.path),
              "names: the path of the file is the one of the disk")

        let dialog = RenameDialog(original: "Disc:Cover.jpg", subject: .file)
        let panel = dialog.makePanel()
        check(panel.fields.nameField.stringValue == "Disc/Cover", "names: the rename window writes the name with '/'", panel.fields.nameField.stringValue)
        check(dialog.newName == "Disc:Cover.jpg", "names: the name written back on disk has its ':'", dialog.newName)
        panel.close()
        pane.closeLargeImage(0)
        await wait(3) { pane.largeImageView.isHidden }
    }

    // MARK: Trackpad

    /// Two fingers change image by themselves only where macOS keeps the swipe of three fingers,
    /// and only until someone chooses. The choice NamiDbg had is put back.
    private static func trackpad() {
        let key = TrackpadOptions.defaultsKey, kept = UserDefaults.standard.object(forKey: key)
        defer {
            if let kept = kept {
                UserDefaults.standard.set(kept, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let reach = TrackpadOptions.threeFingersReachApps
        UserDefaults.standard.removeObject(forKey: key)
        check(TrackpadOptions.chosen == nil && TrackpadOptions.twoFingersChangeImage == !reach,
              "trackpad: before any choice two fingers follow macOS", "three fingers reach the apps: \(reach), two fingers change image: \(TrackpadOptions.twoFingersChangeImage)")
        TrackpadOptions.twoFingersChangeImage = false
        check(TrackpadOptions.chosen == false && !TrackpadOptions.twoFingersChangeImage, "trackpad: turned off, it stays off")
        TrackpadOptions.twoFingersChangeImage = true
        check(TrackpadOptions.chosen == true && TrackpadOptions.twoFingersChangeImage, "trackpad: turned on, it stays on")
    }
}
