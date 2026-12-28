//
//  InAppInterfaceChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks the windows and the texts Nami shows, with windows that nobody
//  sees, and with the option --pictures it saves a picture of each.
//

import Cocoa
import NamiConvertUI

extension InAppChecks {
    /// Set by the option --pictures of run_in_app_checks.py: the folder for the pictures.
    private static let interfacePictures = environment["NAMI_CHECKS_PICTURES"].map { URL(fileURLWithPath: $0) }

    static func interface(_ pane: ViewController) async {
        renameWindow()
        await namesOnScreen(pane)
        trackpad()
        await checkerboards(pane)
        viewIcons(pane)
        settingsWindow()
        settingsFile()
    }

    // MARK: Tools

    private static func every(_ view: NSView?) -> [NSView] {
        guard let view = view else { return [] }
        return [view] + view.subviews.flatMap(every)
    }

    /// A picture of a view on the background of a window, in the light theme and in the dark one.
    /// `fromLayers` draws the layers of the view one by one without smoothing, as the screen shows
    /// the tiles of a checkerboard; otherwise AppKit draws the view, which is right for controls.
    private static func picture(_ view: NSView?, _ name: String, themes: [NSAppearance.Name] = [.aqua, .darkAqua], fromLayers: Bool = false) {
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
            if fromLayers, let layer = view.layer {
                context.cgContext.interpolationQuality = .none
                layer.render(in: context.cgContext)
            } else {
                // Over the background: drawn as it is, a picture replaces what is under its clear parts
                rep.draw(in: area, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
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

    // MARK: Icons of the view switcher

    /// The three layouts have Nami's own icons in the toolbar: template images that keep their
    /// vector form, as large as the SF Symbols next to them.
    private static func viewIcons(_ pane: ViewController) {
        let layouts: [(LayoutType, String)] = [(.justified, "ViewJustified"), (.waterfall, "ViewWaterfall"), (.grid, "ViewGrid")]
        let icons = layouts.map { WindowController.viewIcon(for: $0.0) }
        for ((_, name), icon) in zip(layouts, icons) {
            let vector = icon.representations.contains { !($0 is NSBitmapImageRep) }
            check(NSImage(named: name) != nil && icon.isTemplate && icon.size == NSSize(width: 18, height: 14) && vector
                  && !(icon.accessibilityDescription ?? "").isEmpty,
                  "view icons: \(name) is a template of 18 x 14 points",
                  "size \(icon.size), template \(icon.isTemplate), vector \(vector), described as '\(icon.accessibilityDescription ?? "")'")
        }
        let switcher = pane.view.window?.toolbar?.items.first { $0.itemIdentifier == .viewToggle }?.view as? NSSegmentedControl
        let shown = (0..<(switcher?.segmentCount ?? 0)).compactMap { switcher?.image(forSegment: $0) }
        check(shown.count == 3 && shown.allSatisfy { $0.isTemplate && $0.size == NSSize(width: 18, height: 14) },
              "view icons: the switcher of the toolbar shows the three of them", "\(shown.map { $0.size })")
        picture(switcher, "view-switcher")

        // The three icons alone, as a template draws them, at 1x and at 2x
        guard let directory = interfacePictures else { return }
        let step: CGFloat = 30, margin: CGFloat = 8
        let area = NSRect(x: 0, y: 0, width: margin * 2 + step * 2 + 18, height: margin * 2 + 14)
        for scale in [1, 2] {
            for theme in [NSAppearance.Name.aqua, .darkAqua] {
                guard let pixels = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(area.width) * scale, pixelsHigh: Int(area.height) * scale,
                                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
                else { return check(false, "picture view-icons") }
                pixels.size = area.size
                guard let context = NSGraphicsContext(bitmapImageRep: pixels) else { return check(false, "picture view-icons") }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = context
                NSAppearance(named: theme)?.performAsCurrentDrawingAppearance {
                    NSColor.windowBackgroundColor.setFill()
                    area.fill()
                    for (index, icon) in icons.enumerated() {
                        let place = NSRect(x: margin + CGFloat(index) * step, y: margin, width: icon.size.width, height: icon.size.height)
                        // The shape of the icon, filled with the colour of a toolbar button
                        context.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
                        icon.draw(in: place)
                        NSColor.labelColor.setFill()
                        place.fill(using: .sourceAtop)
                        context.cgContext.endTransparencyLayer()
                    }
                }
                NSGraphicsContext.restoreGraphicsState()
                let file = directory.appendingPathComponent("view-icons-\(scale)x-\(theme == .aqua ? "light" : "dark").png")
                check((try? pixels.representation(using: .png, properties: [:])?.write(to: file)) != nil, "picture \(file.lastPathComponent)")
            }
        }
    }

    // MARK: Settings window

    /// The settings window on two screens smaller than the real one: as wide as it should be, as
    /// tall as the pane or as the screen, in the middle, with a pane that scrolls only where the
    /// screen is lower than it. Nobody sees the window, and nothing clicks: the panes change as
    /// they do after a click on the toolbar.
    private static func settingsWindow() {
        guard let controller = (NSApp.delegate as? AppDelegate)?.settingsWindowController,
              let window = controller.window, let fit = controller.fit, let toolbar = window.toolbar
        else { return check(false, "settings: the window is there") }
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        let key = SettingsWindowFit.widthKey, kept = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.removeObject(forKey: key)
        defer {
            fit.screenArea = nil
            window.orderOut(nil)
            if let kept = kept {
                UserDefaults.standard.set(kept, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        check(window.styleMask.contains(.resizable), "settings: the window can be resized")
        // From the deepest view of every pane the responders end, on show or not
        func ends(_ start: NSResponder) -> Bool {
            var seen = Set<ObjectIdentifier>(), next: NSResponder? = start
            while let responder = next {
                guard seen.insert(ObjectIdentifier(responder)).inserted else { return false }
                next = responder.nextResponder
            }
            return true
        }
        let looping = (NSApp.delegate as? AppDelegate)?.settingsWindowController.window?.contentViewController?.children
            .filter { pane in !(every(pane.view).last.map(ends) ?? true) }.map { String(describing: type(of: $0)) } ?? ["no panes"]
        check(looping.isEmpty, "settings: the responder chain of every pane has an end", "\(looping)")

        func show(_ item: NSToolbarItem) {
            if let action = item.action { NSApp.sendAction(action, to: item.target, from: item) }
        }
        func page() -> (scroll: NSScrollView, pane: NSView)? {
            guard let scroll = window.contentView?.subviews.last as? NSScrollView, let pane = scroll.documentView else { return nil }
            return (scroll, pane)
        }
        func bars() -> CGFloat { window.frame.height - (window.contentView?.frame.height ?? 0) }

        // The visible part of a small laptop screen and of a full HD monitor, without menu bar and Dock
        let real = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let screens: [(name: String, size: NSSize)] = [("1280x720", NSSize(width: 1280, height: 640)), ("1920x1080", NSSize(width: 1920, height: 1000))]
        var paneHeights: [String: [Int]] = [:]
        for screen in screens where screen.size.width <= real.width && screen.size.height <= real.height {
            let area = NSRect(origin: real.origin, size: screen.size)
            fit.screenArea = area
            var report: [String] = [], inPlace = true, sized = true, scrolls = true, grids = true, fromTop = true
            for item in toolbar.items {
                show(item)
                fit.place(inTheMiddleOf: nil)
                guard let (scroll, pane) = page() else { inPlace = false; continue }
                let frame = window.frame, name = item.itemIdentifier.rawValue
                let whole = SettingsWindowFit.height(of: scroll, wide: frame.width)
                let tallest = area.height - bars()
                inPlace = inPlace && area.contains(frame) && abs(frame.midX - area.midX) <= 1 && abs(frame.midY - area.midY) <= 1
                sized = sized && frame.width == SettingsWindowFit.defaultWidth && abs(scroll.frame.height - min(whole, tallest)) <= 1
                // The pane scrolls exactly where the screen is lower than it
                let hidden = pane.frame.height - scroll.contentView.bounds.height
                scrolls = scrolls && (whole > tallest ? hidden > 1 : abs(hidden) <= 1)
                fromTop = fromTop && abs(scroll.contentView.bounds.minY) <= 0.5
                for grid in pane.subviews.compactMap({ $0 as? NSGridView }) {
                    grids = grids && abs(grid.frame.width - (frame.width - 60)) <= 1
                }
                report.append("\(name) \(Int(frame.width))x\(Int(frame.height)), pane \(Int(whole))\(whole > tallest ? ", scrolls" : "")")
                paneHeights[name, default: []].append(Int(whole))
                picture(window.contentView, "settings-\(screen.name)-\(name)", themes: name.lowercased().contains("general") ? [.aqua, .darkAqua] : [.aqua])
            }
            let details = report.joined(separator: "; ")
            check(inPlace, "settings, screen \(screen.name): every pane opens in the middle, inside the screen", details)
            check(sized, "settings, screen \(screen.name): default width, height of the pane or of the screen")
            check(scrolls, "settings, screen \(screen.name): a pane scrolls only where the screen is lower than it")
            check(grids, "settings, screen \(screen.name): the grid of a pane follows the width of the window")
            check(fromTop, "settings, screen \(screen.name): every pane begins from its top")
        }
        // The first time a pane is shown its notes have already wrapped for the width of the window
        let unsettled = paneHeights.filter { Set($0.value).count > 1 }
        check(unsettled.isEmpty, "settings: a pane is as tall the first time as later", "\(unsettled)")

        // The width: what is chosen, within the two limits; a narrower window has taller panes
        guard let first = toolbar.items.first else { return }
        fit.screenArea = NSRect(origin: real.origin, size: NSSize(width: min(real.width, 1920), height: min(real.height, 1000)))
        show(first)
        var heights: [CGFloat: CGFloat] = [:]
        for (chosen, expected) in [(SettingsWindowFit.narrowestWidth, SettingsWindowFit.narrowestWidth), (3000, SettingsWindowFit.widestWidth), (400, SettingsWindowFit.narrowestWidth)] {
            UserDefaults.standard.set(Double(chosen), forKey: key)
            fit.place(inTheMiddleOf: nil)
            heights[window.frame.width] = page().map { SettingsWindowFit.height(of: $0.scroll, wide: window.frame.width) }
            check(window.frame.width == expected, "settings: a width of \(Int(chosen)) gives \(Int(expected))", "\(window.frame.width)")
        }
        let narrow = heights[SettingsWindowFit.narrowestWidth] ?? 0, wide = heights[SettingsWindowFit.widestWidth] ?? 0
        check(narrow > 0 && wide > 0 && wide <= narrow, "settings: a wider window has a pane that is not taller", "\(Int(narrow)) at \(Int(SettingsWindowFit.narrowestWidth)), \(Int(wide)) at \(Int(SettingsWindowFit.widestWidth))")
        picture(window.contentView, "settings-narrowest-general", themes: [.aqua])

        // A drag of the bottom right corner: the width is kept, and so is a height lower than the pane
        UserDefaults.standard.removeObject(forKey: key)
        fit.place(inTheMiddleOf: nil)
        let before = window.frame
        NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: window)
        window.setFrame(NSRect(x: before.minX, y: before.minY + 120, width: 600, height: before.height - 120), display: false)
        NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: window)
        let dragged = window.frame
        check(UserDefaults.standard.double(forKey: key) == 600 && dragged.width == 600 && abs(dragged.height - (before.height - 120)) <= 1,
              "settings: a size given by hand stays", "\(dragged.size) from \(before.size)")
        if toolbar.items.count > 1 {
            show(toolbar.items[1])
            let whole = page().map { SettingsWindowFit.height(of: $0.scroll, wide: 600) } ?? 0
            let tallest = (fit.screenArea?.height ?? 0) - bars()
            check(window.frame.width == 600 && abs((window.contentView?.frame.height ?? 0) - min(whole, tallest)) <= 1,
                  "settings: another pane has its own height at the width chosen", "\(window.frame.size), pane \(Int(whole))")
        }
        show(first)
    }

    // MARK: Settings file

    /// Export, change, import and compare, on the preferences of this copy of the app, which
    /// are put back as they were at the end. Then a file that is refused, and the two buttons.
    private static func settingsFile() {
        guard let domain = Bundle.main.bundleIdentifier else { return }
        let defaults = UserDefaults.standard, home = NSHomeDirectory()
        func stored() -> [String: Any] { defaults.persistentDomain(forName: domain) ?? [:] }
        func isSetting(_ key: String) -> Bool { SettingsFile.kind(of: key) != nil }
        let before = stored()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nami-settings-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            SettingsFile.apply(before.filter { isSetting($0.key) }, current: stored(),
                               set: { defaults.set($1, forKey: $0) }, remove: { defaults.removeObject(forKey: $0) })
            try? FileManager.default.removeItem(at: folder)
        }

        // Settings of every kind with values of their own, some inside the home folder
        let pictures = home + "/Pictures/Nami check"
        defaults.set(true, forKey: "loopBrowsing")
        defaults.set(6.5, forKey: "scrollSensitivity")
        defaults.set(Float(0.8), forKey: "videoVolume")
        defaults.set(pictures + "/Renamer.app", forKey: "renameAppPath")
        defaults.set(URL(fileURLWithPath: pictures, isDirectory: true).absoluteString, forKey: "homeFolder")
        defaults.set([home + "/Movies", "/Volumes/Elsewhere"], forKey: "thumbnailExcludeList")
        defaults.set([["name": "Check", "colorIndex": 3]], forKey: "customLabels")
        defaults.set(Data(#"{"dict":{"isShowThumbnailTag":"true"},"checkOnly":512}"#.utf8), forKey: "CustomStyle_v2_NamiCheck")
        let exported = stored()

        let file = folder.appendingPathComponent("Check.nami")
        do {
            try SettingsTransfer.export(to: file)
        } catch {
            return check(false, "settings file: exported", "\(error)")
        }
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let written = ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any])?["settings"] as? [String: Any] ?? [:]
        let options = ["loopBrowsing", "memUseLimit", "thumbThreadNum", "openLastFolder", "useInternalPlayer", "isShowHiddenFile", "createTabsOnTheFly", "newWindowSize"]
        check(options.allSatisfy { written[$0] != nil } && written.count >= 55,
              "settings file: options never changed are in the file too, with the value at work", "\(written.count) settings")
        check(!text.contains(home + "/") && text.contains("~/Pictures/Nami check/Renamer.app") && text.contains("file://~/Pictures/Nami%20check/"),
              "settings file: paths in the home folder are written with ~")
        check(!["lastFolder", "windowFrame", "NSWindow Frame", "hasNormalExit", "NamiConvert.lastRecipe", "settingsWindowWidth"].contains { text.contains("\"\($0)") },
              "settings file: what belongs to this Mac is not in the file")
        let converter = ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any])?["converter"] as? [String: Any]
        check(converter?["general"] is [String: Any] && converter?["profiles"] is [Any] && converter?.count == 2,
              "settings file: the converter part has the general settings and the profiles", "\(converter?.keys.sorted() ?? [])")
        // A general setting of the converter changed after the export
        let store = BatchConvert.shared.store, autoOrient = store.general.autoOrient
        store.general.autoOrient.toggle()

        // Other values, a setting less, a profile more
        defaults.set(false, forKey: "loopBrowsing")
        defaults.set(1234, forKey: "memUseLimit")
        defaults.set(Float(0.25), forKey: "videoVolume")
        defaults.set(["/elsewhere"], forKey: "thumbnailExcludeList")
        defaults.removeObject(forKey: "homeFolder")
        defaults.removeObject(forKey: "customLabels")
        defaults.removeObject(forKey: "CustomStyle_v2_NamiCheck")
        defaults.set(Data("{}".utf8), forKey: "CustomStyle_v2_NamiOther")

        guard let contents = try? SettingsTransfer.read(file) else { return check(false, "settings file: read back") }
        let changed = SettingsTransfer.apply(contents)
        let after = stored(), inUse = SettingsTransfer.inUse()
        let different = exported.keys.filter { isSetting($0) && !SettingsFile.same(after[$0], exported[$0]) }
        check(different.isEmpty && changed >= 8, "settings file: after the import every setting is as it was exported", "changed \(changed), different: \(different)")
        let extra = after.keys.filter { key in
            isSetting(key) && exported[key] == nil && !(contents.settings[key].map { SettingsFile.same($0, after[key]) } ?? false)
        }
        check(extra.isEmpty && after["CustomStyle_v2_NamiOther"] == nil, "settings file: a setting the file does not have is gone", "\(extra)")
        check(contents.settings.allSatisfy { key, value in
            SettingsFile.same(after[key], value) || (after[key] == nil && SettingsFile.same(inUse[key], value))
        }, "settings file: every entry of the file is at work")
        let untouched = exported.keys.filter { !isSetting($0) && !SettingsFile.same(after[$0], exported[$0]) }
        check(untouched.isEmpty, "settings file: what is not a setting stays as it is", "\(untouched)")
        check((after["videoVolume"] as? Float) == Float(0.8), "settings file: a volume comes back as Nami reads it", "\(String(describing: after["videoVolume"]))")
        check(store.general.autoOrient == autoOrient, "settings file: the general settings of the converter come back with the import")
        check(SettingsTransfer.apply(contents) == 0, "settings file: the same file again changes nothing")

        // Files that are refused, with the reason on show
        let wrong = folder.appendingPathComponent("Wrong.nami")
        for (name, content) in [("not JSON", "hello"), ("a newer layout", #"{"format":"nami-settings","version":99,"settings":{}}"#),
                                ("a wrong value", #"{"format":"nami-settings","version":1,"settings":{"loopBrowsing":"yes"}}"#)] {
            try? Data(content.utf8).write(to: wrong)
            var reason = ""
            do { _ = try SettingsTransfer.read(wrong) } catch { reason = SettingsTransfer.reason(for: error) }
            check(!reason.isEmpty, "settings file: \(name) is refused", reason)
        }

        // The two buttons, last in Settings > Advanced
        guard let controller = (NSApp.delegate as? AppDelegate)?.settingsWindowController, let window = controller.window,
              let item = window.toolbar?.items.first(where: { $0.itemIdentifier.rawValue.lowercased().contains("advanced") }), let action = item.action
        else { return check(false, "settings file: the Advanced pane is there") }
        NSApp.sendAction(action, to: item.target, from: item)
        controller.fit?.place(inTheMiddleOf: nil)
        let buttons = every(window.contentView).compactMap { $0 as? NSButton }.filter { $0.action == #selector(AdvancedSettingsViewController.exportSettings(_:)) || $0.action == #selector(AdvancedSettingsViewController.importSettings(_:)) }
        check(buttons.count == 2 && buttons.allSatisfy { $0.title.hasSuffix("…") && $0.frame.width > 60 }, "settings file: the two buttons are in Settings > Advanced", "\(buttons.map(\.title))")
        picture(window.contentView, "settings-advanced-transfer")
        window.orderOut(nil)
    }

    // MARK: Checkerboard

    /// The large view has the tiles of the grid at full strength; a vector file also has the faint
    /// board over the rest of the view and the outline of its artboard.
    private static func checkerboards(_ pane: ViewController) async {
        let large = pane.largeImageView!
        if !large.isHidden {
            pane.closeLargeImage(0)
            await wait(3) { large.isHidden }
            await wait(0.4)
        }
        let work = folder.deletingLastPathComponent().appendingPathComponent("Boards", isDirectory: true)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        func svg(_ color: String) -> String {
            let discs = (0..<24).map { "<circle cx=\"\(60 + $0 % 6 * 96)\" cy=\"\(60 + $0 / 6 * 80)\" r=\"30\" fill=\"\(color)\"/>" }.joined()
            return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 600 360\">\(discs)</svg>"
        }
        try? svg("#1A2B3C").write(to: work.appendingPathComponent("Dark.svg"), atomically: true, encoding: .utf8)
        try? svg("#FFFFFF").write(to: work.appendingPathComponent("White.svg"), atomically: true, encoding: .utf8)
        try? FileManager.default.copyItem(at: folder.appendingPathComponent("Photo 3.jpg"), to: work.appendingPathComponent("Opaque.jpg"))
        if let glass = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 400, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
           let context = NSGraphicsContext(bitmapImageRep: glass) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: 100, y: 50, width: 400, height: 300)).fill()
            NSGraphicsContext.restoreGraphicsState()
            try? glass.representation(using: .png, properties: [:])?.write(to: work.appendingPathComponent("Glass.png"))
        }
        let wanted = ["Dark.svg", "Glass.png", "Opaque.jpg", "White.svg"]
        pane.switchDirByDirection(direction: .zero, dest: work.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).sorted() == wanted }
        // The thumbnails carry the choice of the tiles
        func thumbnail(_ name: String) -> CustomCollectionViewItem? {
            names(pane).firstIndex(of: name).flatMap { pane.collectionView.item(at: IndexPath(item: $0, section: 0)) as? CustomCollectionViewItem }
        }
        await wait(8) { wanted.allSatisfy { thumbnail($0)?.file.image != nil } }
        await wait(1)
        check(names(pane).sorted() == wanted, "checkerboard: the samples are listed", names(pane).joined(separator: ", "))
        let board = large.transparencyBoard, surround = large.transparencySurround, outline = large.artboardOutline

        for (name, tiles) in [("Dark.svg", CheckerTiles.light), ("White.svg", .dark)] {
            await open(name, in: pane)
            await wait(4) { !board.isHidden && !surround.isHidden }
            await wait(0.6)
            let frame = large.imageView.getIntFrame()
            check(!board.isHidden && board.alphaValue == 1 && board.frame == frame.intersection(large.bounds),
                  "checkerboard, \(name): full on the artboard", "\(board.frame) for \(frame), alpha \(board.alphaValue)")
            check(board.tiles == tiles && thumbnail(name)?.transparencyBoard?.tiles == tiles && thumbnail(name)?.transparencyBoard?.isHidden == false,
                  "checkerboard, \(name): the \(tiles == .light ? "light" : "dark") tiles, as in the grid")
            check(!surround.isHidden && surround.frame == large.bounds && surround.tiles == tiles && abs(surround.alphaValue - LargeImageView.surroundOpacity) < 0.001,
                  "checkerboard, \(name): faint over the rest of the view", "\(surround.frame) in \(large.bounds), alpha \(surround.alphaValue)")
            check(!outline.isHidden && outline.artboard == frame && outline.frame == large.bounds, "checkerboard, \(name): the outline is around the artboard")
            let below = large.subviews.firstIndex(of: surround) ?? -1, tilesAt = large.subviews.firstIndex(of: board) ?? -1
            let line = large.subviews.firstIndex(of: outline) ?? -1, image = large.subviews.firstIndex(of: large.imageView) ?? -1
            check(below >= 0 && below < tilesAt && tilesAt < line && line < image, "checkerboard, \(name): faint board, board, outline and image, from the back")
            picture(large, "checkerboard-\(name.dropLast(4).lowercased())-svg", fromLayers: true)
        }
        large.zoom(direction: 1)
        large.zoom(direction: 1)
        await wait(0.8)
        check(outline.artboard == large.imageView.getIntFrame() && board.frame == large.imageView.getIntFrame().intersection(large.bounds),
              "checkerboard: board and outline follow the zoom", "\(outline.artboard ?? .zero)")

        await open("Glass.png", in: pane)
        await wait(4) { !board.isHidden && surround.isHidden }
        await wait(0.6)
        check(!board.isHidden && board.alphaValue == 1 && board.tiles == .dark && thumbnail("Glass.png")?.transparencyBoard?.tiles == .dark,
              "checkerboard, a white drawing in a PNG: the dark tiles at full strength, as in the grid")
        check(surround.isHidden && outline.isHidden, "checkerboard, a PNG: nothing outside the image")
        picture(large, "checkerboard-png", fromLayers: true)
        await open("Opaque.jpg", in: pane)
        await wait(4) { board.isHidden }
        check(board.isHidden && surround.isHidden && outline.isHidden, "checkerboard, a JPEG: no board")
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
    }
}
