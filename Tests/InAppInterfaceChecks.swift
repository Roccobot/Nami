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
    static let interfacePictures = environment["NAMI_CHECKS_PICTURES"].map { URL(fileURLWithPath: $0) }

    /// The checks of this file, by the name that the option --only gives them.
    static let interfaceParts: [(name: String, run: (ViewController) async -> Void)] = [
        ("rename", { _ in renameWindow() }), ("names", namesOnScreen), ("mouse", { _ in trackpad(); mouse() }),
        ("boards", { pane in
            // Over the glass, whatever the preferences of the copy say
            let isSolid = globalVar.blackBgAlways
            globalVar.blackBgAlways = false
            await checkerboards(pane)
            await artboardNames(pane)
            await artboards(pane)
            globalVar.blackBgAlways = isSolid
            await backgrounds(pane)
            await navigatorOnBoards(pane)
        }),
        ("viewer", viewerOptions), ("icons", { pane in viewIcons(pane) }), ("settings", { _ in settingsLayout(); settingsWindow(); userName(); settingsFile() }), ("finder", finderPreview)
    ]

    // MARK: Tools

    static func every(_ view: NSView?) -> [NSView] {
        guard let view = view else { return [] }
        return [view] + view.subviews.flatMap(every)
    }

    /// A picture of a view on the background of a window, in the light theme and in the dark one.
    /// `fromLayers` draws the layers of the view one by one without smoothing, as the screen shows
    /// the tiles of a checkerboard; otherwise AppKit draws the view, which is right for controls.
    /// `ground` takes the place of that background: a view does not have in itself what lies behind it.
    static func picture(_ view: NSView?, _ name: String, themes: [NSAppearance.Name] = [.aqua, .darkAqua], fromLayers: Bool = false, ground: CGColor? = nil) {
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
                (ground.flatMap { NSColor(cgColor: $0) } ?? NSColor.windowBackgroundColor).setFill()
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

    /// Texts change with the theme a moment after their window does.
    static func settledPicture(_ view: NSView, _ name: String) async {
        guard interfacePictures != nil, let window = view.window else { return }
        let kept = window.appearance
        for theme in [NSAppearance.Name.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: theme)
            await wait(0.3)
            picture(view, name, themes: [theme])
        }
        window.appearance = kept
        await wait(0.1)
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

    // MARK: Mouse

    /// The rows of the Magic Mouse and of the wheel write their choices, and the two options of
    /// FlowVision they replace are gone from the settings and from the menu.
    private static func mouse() {
        let reversed = [true, false].map { MouseOptions.reverseKey(wheelThatBrowses: $0) }
            + [MagicMouseUse.zoom, .sideways, .upAndDown].flatMap { use in [MouseOptions.Axis.sideways, .upAndDown].map { MouseOptions.reverseKey(magicMouse: use, $0) } }
        let keys = [MouseOptions.wheelKey, MouseOptions.magicMouseKey, MouseOptions.magicMouseAxisKey] + reversed
        let defaults = UserDefaults.standard, kept = keys.map { defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, kept) { value == nil ? defaults.removeObject(forKey: key) : defaults.set(value, forKey: key) } }
        keys.forEach(defaults.removeObject)
        let actions = ActionsSettingsViewController(), view = CustomSettingsViewController()
        guard let magicMouse = every(actions.view).compactMap({ $0 as? MagicMouseSettings }).first, let wheel = every(actions.view).compactMap({ $0 as? WheelSettings }).first
        else { return check(false, "mouse: its rows are in the Features settings") }
        func buttons(_ view: NSView) -> [NSButton] { every(view).compactMap { $0 as? NSButton }.filter { !($0 is InfoButton) } }
        let wheelBox = buttons(wheel), mouseBox = buttons(magicMouse)
        guard wheelBox.count == 2, mouseBox.count == 5 else { return check(false, "mouse: two checkboxes for the wheel, three and two radio buttons for the Magic Mouse", "\(wheelBox.count), \(mouseBox.count)") }
        check(wheelBox.map(\.state) == [.off, .off] && mouseBox.map(\.state) == [.off, .on, .off, .off, .off] && mouseBox.map(\.isEnabled) == [true, false, false, false, true],
              "mouse: every option off, left and right chosen, the directions wait for the checkbox")
        wheelBox[1].performClick(nil)
        mouseBox[4].performClick(nil)
        check(reversed.filter(MouseOptions.isReversed) == [MouseOptions.reverseKey(wheelThatBrowses: false), MouseOptions.reverseKey(magicMouse: .zoom, .upAndDown)],
              "mouse: the directions reversed are those of the zoom", reversed.filter(MouseOptions.isReversed).joined(separator: ", "))
        wheelBox[0].performClick(nil)
        mouseBox[0].performClick(nil)
        check(MouseOptions.wheelChangesImage && MouseOptions.magicMouseUse == .sideways && mouseBox.allSatisfy(\.isEnabled), "mouse: the checkboxes write the choice")
        check(wheelBox[1].state == .off && mouseBox[3].state == .off && mouseBox[4].state == .off, "mouse: each use has its own directions")
        mouseBox[2].performClick(nil)
        check(MouseOptions.magicMouseUse == .upAndDown && mouseBox.map(\.state) == [.on, .off, .on, .off, .off], "mouse: up and down chosen")
        let old = NSSelectorFromString("scrollMouseWheelToZoomToggled:")
        check(!buttons(view.view).contains { $0.action == old }, "mouse: no option that lets the wheel zoom")
        func items(_ menu: NSMenu?) -> [NSMenuItem] { (menu?.items ?? []).flatMap { [$0] + items($0.submenu) } }
        let names = ["toggleActivatePanScroll:", "toggleActivatePanScrollReadme:"].map(NSSelectorFromString)
        let left = items(NSApp.mainMenu).filter { item in names.contains { $0 == item.action } }
        check(left.isEmpty, "mouse: no 'Activate Pan Scrolling After Zoom' in the menu", left.map(\.title).joined(separator: ", "))
    }

    // MARK: Icons of the view switcher

    /// The three layouts have Nami's own icons in the toolbar: template images that keep their
    /// vector form, as large as the SF Symbols next to them.
    private static func viewIcons(_ pane: ViewController) {
        let layouts: [(LayoutType, String)] = [(.justified, "ViewJustified"), (.waterfall, "ViewWaterfall"), (.grid, "ViewGrid")]
        let icons = layouts.map { WindowController.viewIcon(for: $0.0) }
        for ((_, name), icon) in zip(layouts, icons) {
            let vector = icon.representations.contains { !($0 is NSBitmapImageRep) }
            check(NSImage(named: name) != nil && icon.isTemplate && icon.size == NSSize(width: 16, height: 12) && vector
                  && !(icon.accessibilityDescription ?? "").isEmpty,
                  "view icons: \(name) is a template of 16 x 12 points",
                  "size \(icon.size), template \(icon.isTemplate), vector \(vector), described as '\(icon.accessibilityDescription ?? "")'")
        }
        let switcher = pane.view.window?.toolbar?.items.first { $0.itemIdentifier == .viewToggle }?.view as? NSSegmentedControl
        let shown = (0..<(switcher?.segmentCount ?? 0)).compactMap { switcher?.image(forSegment: $0) }
        check(shown.count == 3 && shown.allSatisfy { $0.isTemplate && $0.size == NSSize(width: 16, height: 12) },
              "view icons: the switcher of the toolbar shows the three of them", "\(shown.map { $0.size })")
        picture(switcher, "view-switcher")

        // The three icons alone, as a template draws them, at 1x and at 2x
        guard let directory = interfacePictures else { return }
        let step: CGFloat = 30, margin: CGFloat = 8
        let area = NSRect(x: 0, y: 0, width: margin * 2 + step * 2 + 16, height: margin * 2 + 12)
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

    // MARK: What is in the settings

    /// Every row is in the pane and in the place that SettingsLayout gives it, none is left over,
    /// and the three buttons open their windows with everything that was in a pane.
    private static func settingsLayout() {
        guard let delegate = NSApp.delegate as? AppDelegate, let window = delegate.settingsWindowController.window,
              let panes = window.contentViewController?.children else { return check(false, "settings layout: the window is there") }
        func pane<Pane: NSViewController>(_ kind: Pane.Type) -> Pane? { panes.compactMap { $0 as? Pane }.first }
        guard let browsing = pane(GeneralSettingsViewController.self), let viewer = pane(CustomSettingsViewController.self),
              let features = pane(ActionsSettingsViewController.self), let advanced = pane(AdvancedSettingsViewController.self)
        else { return check(false, "settings layout: the panes are there", panes.map { String(describing: type(of: $0)) }.joined(separator: ", ")) }
        let order = window.toolbar?.items.map(\.itemIdentifier.rawValue) ?? []
        check(order == ["general", "custom", "actions", "converter", "advanced", "info"], "settings layout: six panes, in order", order.joined(separator: ", "))
        check(SettingsLayout.leftOver.isEmpty, "settings layout: every row has a place", SettingsLayout.leftOver.joined(separator: ", "))

        /// The rows of a pane without the lines: what each control does, or what it is.
        func rows(_ controller: NSViewController) -> [NSView] {
            guard let grid = every(controller.view).compactMap({ $0 as? NSGridView }).first else { return [] }
            return (0..<grid.numberOfRows).compactMap { row in
                let first = grid.cell(atColumnIndex: 0, rowIndex: row).contentView, second = grid.cell(atColumnIndex: 1, rowIndex: row).contentView
                return first is NSBox ? nil : second === NSGridCell.emptyContentView ? first : second ?? first
            }
        }
        func place(_ view: NSView?, _ rows: [NSView]) -> Int { rows.firstIndex { view?.isDescendant(of: $0) == true } ?? -1 }
        func place(_ action: Selector, _ rows: [NSView]) -> Int { rows.firstIndex { every($0).contains { ($0 as? NSControl)?.action == action } } ?? -1 }
        func place<Kind: NSView>(_ kind: Kind.Type, _ rows: [NSView]) -> Int { rows.firstIndex { $0 is Kind } ?? -1 }
        func place(_ title: String, _ rows: [NSView]) -> Int { rows.firstIndex { every($0).contains { ($0 as? NSButton)?.title == title } } ?? -1 }
        func rising(_ places: [Int]) -> Bool { places.first ?? -1 >= 0 && zip(places, places.dropFirst()).allSatisfy { $0 < $1 } }

        let first = rows(browsing), second = rows(viewer), third = rows(features), last = rows(advanced)
        let hiding = first.indices.dropFirst().first { every(first[$0]).contains { ($0 as? OptionCheckbox)?.title == NSLocalizedString("Auto-hide", comment: "") } } ?? -1
        check(place(browsing.autoHideToolbarCheckbox, first) == -1, "settings layout: the toolbar has a checkbox of Nami, with its explanation")
        let inBrowsing = [place(OptionMenu.self, first), place(viewer.loopBrowsingCheckbox, first), place(viewer.clickEdgeToSwitchImageCheckbox, first), hiding,
                          place(browsing.radioHomeFolder, first), place(#selector(GeneralSettingsViewController.createTabsOnTheFlyToggled(_:)), first),
                          place(LayoutButton.self, first), place(viewer.randomFolderThumbCheckbox, first), place(viewer.thumbnailOfFolderUseStackingCheckbox, first),
                          place(#selector(GeneralSettingsViewController.setAsDefaultApp(_:)), first), place(viewer.useInternalPlayerCheckbox, first)]
        check(rising(inBrowsing) && inBrowsing[0] == 0 && inBrowsing[1] == 1 && inBrowsing[2] == 2 && inBrowsing.last == first.count - 1, "settings layout: General", "\(inBrowsing) of \(first.count)")
        let options = second.indices.filter { !every(second[$0]).filter { $0 is OptionMenu || $0 is OptionCheckbox }.isEmpty }
        check(options == [1, 2, 3, 4], "settings layout: status bar, images, displays and pauses come after the background", "\(options)")
        check(place(viewer.radioGlass, second) == 0 && place(viewer.radioGlassForVideo, second) == 0 && second.count == 5, "settings layout: Viewer, the backgrounds first and nothing else after the options", "\(second.count) rows")
        let buttons = every(third.last).compactMap { $0 as? SettingsWindowButton }
        let inFeatures = [place(features.radioEnterKeyOpen, third), place(features.radioEscKeyGoBack, third), place(#selector(ActionsSettingsViewController.twoFingersChangeImageToggled(_:)), third),
                          place(MagicMouseSettings.self, third), place(WheelSettings.self, third), place(browsing.scrollSensitivitySlider, third), place(viewer.keepFilterStateWhenSwitchFolderCheckbox, third),
                          place(#selector(TaggingSettingsViewController.enableEnhancedIndexToggled(_:)), third)]
        check(rising(inFeatures) && inFeatures[0] == 0 && buttons.count == 2, "settings layout: Features", "\(inFeatures) of \(third.count)")
        if let line = third.last, let grid = line.superview {
            grid.window?.contentView?.layoutSubtreeIfNeeded()
            // As the options above: with their own edge, not in the middle of the pane
            let above = third.dropLast().last.map { $0.convert($0.bounds, to: grid).minX } ?? -100
            check(abs(line.frame.minX - above) <= 3 && Set(buttons.map { $0.convert($0.bounds, to: grid).midY.rounded() }).count == 1, "settings layout: the two buttons of Features are side by side, in line with the options",
                  "\(line.frame), options at \(above)")
        }
        let inAdvanced = [place(browsing.userNameField, last), place(#selector(AdvancedSettingsViewController.exportSettings(_:)), last),
                          place(#selector(GeneralSettingsViewController.openSystemPreferences(_:)), last), place(viewer.usePinyinSearchCheckbox, last), place(SettingsWindowButton.self, last),
                          place(advanced.useFFmpegRadioButton, last), place(advanced.thumbThreadNumStepper, last), place(advanced.thumbThreadNumStepper_External, last), place(advanced.memUseLimitSlider, last),
                          place(NSLocalizedString("Keep thumbnails on the disk", comment: ""), last), place(ThumbStoreRoom.self, last)]
        check(rising(inAdvanced) && inAdvanced[0] == 0 && inAdvanced.last == last.count - 1, "settings layout: Advanced", "\(inAdvanced) of \(last.count)")

        // The long texts are in the ⓘ, the ones of a line stay under their options
        let long = (first + second + last).flatMap(every).compactMap { $0 as? NSTextField }.filter { !$0.isEditable && $0.stringValue.count > 130 }
        check(long.isEmpty, "settings layout: no long text under an option", long.map { String($0.stringValue.prefix(50)) }.joined(separator: " | "))
        let infos = [first, second, third, last].map { rows in rows.flatMap(every).compactMap { $0 as? InfoButton } }
        check(infos.allSatisfy { !$0.isEmpty } && infos.joined().allSatisfy { $0.text.count > 40 && $0.accessibilityHelp() == $0.text }, "settings layout: every ⓘ has its text", infos.map { "\($0.count)" }.joined(separator: ", "))
        [browsing, viewer, features, advanced].forEach { $0.view.layoutSubtreeIfNeeded() }
        let far = infos.joined().filter { info in
            guard let views = (info.superview as? NSStackView)?.arrangedSubviews, let place = views.firstIndex(of: info), place > 0 else { return true }
            let option = views[place - 1]
            let width = type(of: option) == NSView.self ? option.subviews.map(\.frame.maxX).max() ?? 0 : option.fittingSize.width
            return info.frame.minX - (option.frame.minX + width) > 14
        }
        check(far.isEmpty, "settings layout: every ⓘ is next to its option", far.map { "\($0.frame), \($0.text.prefix(30))" }.joined(separator: " | "))
        if let depth = advanced.folderSearchDepthStepper, let row = last.first(where: { depth.isDescendant(of: $0) }), let info = every(row).compactMap({ $0 as? InfoButton }).first {
            let kept = depth.integerValue
            defer { depth.integerValue = kept; _ = depth.target?.perform(depth.action, with: depth) }
            depth.integerValue = 0
            _ = depth.target?.perform(depth.action, with: depth)
            let isRed = info.contentTintColor == .systemRed, warning = info.image?.tiffRepresentation
            depth.integerValue = 2
            _ = depth.target?.perform(depth.action, with: depth)
            check(isRed && info.contentTintColor == .secondaryLabelColor && info.image?.tiffRepresentation != warning, "settings layout: the ⓘ of the search depth is a red ⚠️ at 0 alone", "\(String(describing: info.contentTintColor))")
        } else {
            check(false, "settings layout: the search depth has its ⓘ")
        }

        // The theme, from the settings and from the menu
        if let menu = every(first.first).compactMap({ $0 as? OptionMenu }).first {
            let kept = AppTheme.current
            defer { AppTheme.current = kept }
            menu.menu?.performActionForItem(at: 2)
            check(AppTheme.current == .dark && NSApp.appearance?.name == .darkAqua, "settings layout: the menu 'Theme' changes the theme")
            delegate.switchToLightMode(NSMenuItem())
            check(menu.indexOfSelectedItem == 1 && NSApp.appearance?.name == .aqua, "settings layout: it follows a theme chosen elsewhere")
            delegate.toggleOppositeTheme(nil)
            check(menu.indexOfSelectedItem == 0 && NSApp.appearance == nil, "settings layout: and its key")
        } else {
            check(false, "settings layout: the menu 'Theme' is there")
        }
        let readmes = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items).filter { $0.title.hasPrefix("Readme") || $0.title.hasPrefix("Istruzioni") } ?? []
        check(readmes.isEmpty, "settings layout: no 'Readme...' in the menus", readmes.map(\.title).joined(separator: ", "))
        viewMenu(delegate)

        // The button of the thumbnails opens the window of the View menu, over the settings
        if let button = first.compactMap({ $0 as? LayoutButton }).first {
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            delegate.settingsWindowController.open(pane: .general)
            check(button.isEnabled && button.title == delegate.viewMenu.items.first { $0.action == #selector(AppDelegate.customLayoutStyle(_:)) }?.title, "settings layout: 'Layout…' is the one of the View menu", button.title)
            button.performClick(nil)
            check(window.attachedSheet != nil || window.sheets.count == 1, "settings layout: 'Layout…' opens its options over the settings")
            if let sheet = window.attachedSheet {
                picture(sheet.contentView, "settings-layout-sheet", themes: [.aqua])
                window.endSheet(sheet, returnCode: .cancel)
            }
            window.orderOut(nil)
        } else {
            check(false, "settings layout: 'Layout…' is in General")
        }

        // The windows of the buttons
        let all = buttons + last.compactMap { $0 as? SettingsWindowButton }
        guard all.count == 3 else { return check(false, "settings layout: three buttons open a window", "\(all.map(\.title))") }
        for (button, name) in zip(all, ["labels", "features", "folders"]) {
            let subwindow = button.subwindow
            subwindow.alphaValue = 0
            subwindow.ignoresMouseEvents = true
            button.performClick(nil)
            subwindow.contentView?.layoutSubtreeIfNeeded()
            let page = (subwindow.contentView as? NSScrollView)?.documentView
            let outside = every(page).filter { !$0.isHidden && ($0 is NSControl || $0 is NSTableView) }.filter { !(page?.bounds.insetBy(dx: 10, dy: 10).contains($0.convert($0.bounds, to: page)) ?? false) && $0.enclosingScrollView?.documentView === page }
            let screen = (subwindow.screen ?? NSScreen.main)?.visibleFrame.height ?? 0
            check(subwindow.isVisible && outside.isEmpty && (abs((page?.frame.height ?? 0) - (subwindow.contentView?.frame.height ?? 0)) <= 1 || subwindow.frame.height >= screen - 1),
                  "settings layout: the window '\(subwindow.title)' is as large as what it has", "\(subwindow.frame.size), page \(page?.frame.size ?? .zero), outside \(outside.map { String(describing: type(of: $0)) })")
            picture(subwindow.contentView, "settings-window-\(name)")
            subwindow.cancelOperation(nil)
            check(!subwindow.isVisible, "settings layout: Esc closes the window '\(subwindow.title)'")
        }
        let texts = every(all[1].subwindow.contentView).compactMap { $0 as? NSTextField }.filter { $0.stringValue.count > 60 }
        check(texts.count == 10, "settings layout: the ten texts are in the window of the features", "\(texts.count)")
        check(every(all[0].subwindow.contentView).contains { $0 is CustomTagView } && every(all[0].subwindow.contentView).contains { $0 is LearnMoreClickableLabel }, "settings layout: the labels are in their window")
        check(every(all[2].subwindow.contentView).contains { $0 === viewer.excludeContainerView }, "settings layout: the excluded folders are in their window")
    }

    /// The View menu as it is after it opens: full screen first with its check mark, one item for
    /// small images, no themes but Change Theme, and no line at an end or next to another.
    private static func viewMenu(_ delegate: AppDelegate) {
        guard let menu = delegate.viewMenu else { return check(false, "View menu: it is there") }
        guard let window = delegate.windowControllers.first?.window, let pane = delegate.windowControllers.first?.mainViewController else { return check(false, "View menu: the window is there") }
        func opened(isInLargeView: Bool) -> [NSMenuItem] {
            let isKept = pane.publicVar.isInLargeView
            pane.publicVar.isInLargeView = isInLargeView
            defer { pane.publicVar.isInLargeView = isKept }
            withFrontWindow(window) {
                delegate.menuNeedsUpdate(menu)
                menu.update()
                ViewerMenuItems.shared.update(isInLargeView: isInLargeView)
                delegate.menuWillOpen(menu)
            }
            // AppKit shows one line where two are next to each other
            let shown = menu.items.filter { !$0.isHidden }
            return shown.indices.filter { !shown[$0].isSeparatorItem || $0 + 1 < shown.count && !shown[$0 + 1].isSeparatorItem }.map { shown[$0] }
        }
        for isInLargeView in [false, true] {
            let items = opened(isInLargeView: isInLargeView), titles = items.map { $0.isSeparatorItem ? "-" : $0.title }
            let actions = items.compactMap(\.action).map(NSStringFromSelector)
            note((isInLargeView ? "View menu, large view: " : "View menu, thumbnails: ") + titles.joined(separator: " | "))
            check(actions.first == "toggleFullScreen:" && titles[0] == AppDelegate.fullScreenTitle && items[0].state == .off, "View menu: full screen comes first, without a check mark in a window", titles[0])
            let sort = items.firstIndex { $0 === SortMenu.shared.item }, layout = items.firstIndex { $0 === delegate.customLayoutStyleMenuItem }
            check(isInLargeView ? sort == nil && layout == nil : sort != nil && layout == sort.map { $0 + 1 }, "View menu: the sort orders come right before Layout, over the thumbnails alone", "\(sort ?? -1), \(layout ?? -1)")
            let keys = items.filter { $0.keyEquivalentModifierMask.isEmpty && !$0.keyEquivalent.isEmpty }.map { $0.keyEquivalent.lowercased() }
            check(Set(keys).count == keys.count, "View menu: no key twice", keys.joined(separator: " "))
            check(isInLargeView ? keys.contains("x") && keys.contains("z") : ["g", "j", "c"].allSatisfy(keys.contains), "View menu: a letter for \(isInLargeView ? "each size" : "each layout")", keys.joined(separator: " "))
            check(!actions.contains("toggleTabBar:"), "View menu: no tab bar of macOS")
            let gone = ["useSystemTheme:", "switchToLightMode:", "switchToDarkMode:", "switchToSystemTheme:", "switchLanguage:", "switchToActualSize:", "switchToFitToWindow:"]
            check(!actions.contains { gone.contains($0) } && actions.filter { $0 == "toggleOppositeTheme:" }.count == 1, "View menu: Change Theme alone, no language, no sizes", actions.joined(separator: " "))
            check(actions.contains("toggleSmallImages:") == isInLargeView, "View menu: small images only in the large view")
            check(titles.last != "-" && titles[0] != "-", "View menu: no line at an end", titles.joined(separator: " | "))
            check(Set(titles.filter { $0 != "-" }).count == titles.filter { $0 != "-" }.count, "View menu: no item twice")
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
        /// The labels on the left that wrap, other than where their text asks for a new line, or are cut.
        func squeezed(_ grid: NSGridView) -> [String] {
            (0..<grid.numberOfRows).filter { row in
                // A note through both columns is no label
                let first = grid.cell(atColumnIndex: 0, rowIndex: row).contentView, second = grid.cell(atColumnIndex: 1, rowIndex: row).contentView
                return second != nil && second !== NSGridCell.emptyContentView && second !== first
            }.compactMap { grid.cell(atColumnIndex: 0, rowIndex: $0).contentView as? NSTextField }
                .filter { $0.frame.height > 20 * CGFloat($0.stringValue.components(separatedBy: "\n").count) || $0.frame.width < $0.attributedStringValue.size().width.rounded(.down) }.map(\.stringValue)
        }
        func bars() -> CGFloat { window.frame.height - (window.contentView?.frame.height ?? 0) }

        // The visible part of a small laptop screen and of a full HD monitor, without menu bar and Dock
        let real = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let screens: [(name: String, size: NSSize)] = [("1280x720", NSSize(width: 1280, height: 640)), ("1920x1080", NSSize(width: 1920, height: 1000))]
        var paneHeights: [String: [Int]] = [:]
        for screen in screens where screen.size.width <= real.width && screen.size.height <= real.height {
            let area = NSRect(origin: real.origin, size: screen.size)
            fit.screenArea = area
            var report: [String] = [], inPlace = true, sized = true, scrolls = true, grids = true, fromTop = true, tall: [String] = []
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
                    tall += squeezed(grid)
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
            check(tall.isEmpty, "settings, screen \(screen.name): the labels on the left take one line, uncut", tall.joined(separator: ", "))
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
        for item in toolbar.items {
            show(item)
            fit.place(inTheMiddleOf: nil)
            guard let pane = page()?.pane else { continue }
            let name = item.itemIdentifier.rawValue, grids = pane.subviews.compactMap { $0 as? NSGridView }
            let cut = grids.flatMap(squeezed), room = pane.bounds.insetBy(dx: 28, dy: 0)
            check(cut.isEmpty, "settings: the labels of the pane '\(name)' take one line in the narrowest window", cut.joined(separator: ", "))
            let wide = grids.flatMap(every).filter { $0 is NSButton || $0 is NSTextField || $0 is NSSlider }.filter { let frame = $0.convert($0.alignmentRect(forFrame: $0.bounds), to: pane); return frame.minX < room.minX || frame.maxX > room.maxX }
            check(wide.isEmpty, "settings: nothing goes out of the pane '\(name)' in the narrowest window", wide.map { ($0 as? NSButton)?.title ?? ($0 as? NSTextField)?.stringValue ?? "slider" }.joined(separator: ", "))
            picture(window.contentView, "settings-narrowest-\(name)", themes: [.aqua])
        }
        if let view = toolbar.items.first(where: { $0.itemIdentifier.rawValue.lowercased().contains("custom") }) {
            show(view)
            fit.place(inTheMiddleOf: nil)
            let pane = page()?.pane, room = pane?.bounds.insetBy(dx: 30, dy: 0) ?? .zero
            let pills = every(pane).compactMap { $0 as? TintPill }
            let inside = pills.filter { room.contains($0.convert($0.bounds, to: pane)) }
            check(pills.count == 20 && inside.count == 20, "settings: the color pills fit in the narrowest window", "\(inside.count) of \(pills.count)")
            show(first)
            fit.place(inTheMiddleOf: nil)
        }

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

    // MARK: The name of the person

    /// At the top of the Advanced pane, where it doesn't take the keys by itself: what is typed is kept at every key, and the file of
    /// the exported settings takes its name from it.
    private static func userName() {
        let defaults = UserDefaults.standard, key = "userName", kept = defaults.object(forKey: key)
        defer { defaults.set(kept, forKey: key) }
        guard let controller = (NSApp.delegate as? AppDelegate)?.settingsWindowController, let window = controller.window
        else { return check(false, "your name: the settings window is there") }
        controller.open(pane: .advanced)
        defer { window.orderOut(nil) }
        guard let field = window.contentViewController?.children.compactMap({ $0 as? GeneralSettingsViewController }).first?.userNameField,
              let grid = every(window.contentView).compactMap({ $0 as? NSGridView }).first, field.isDescendant(of: grid)
        else { return check(false, "your name: the field is in the Advanced pane") }
        let option = grid.cell(atColumnIndex: 1, rowIndex: 0).contentView
        check(field.isDescendant(of: option ?? NSView()) && every(option).compactMap { $0 as? InfoButton }.first?.text == NSLocalizedString("Enter your name or nickname: it will be included in the conversion profiles you save.", comment: ""),
              "your name: the first row, with its explanation in the ⓘ")
        check(field.currentEditor() == nil && window.initialFirstResponder !== field, "your name: the pane opens without the keys on the field")
        window.recalculateKeyViewLoop()
        window.selectNextKeyView(nil)
        check(field.currentEditor() == nil, "your name: nor do they get there without the Tab key")
        guard window.makeFirstResponder(field), let editor = field.currentEditor() as? NSTextView else { return check(false, "your name: the field takes the keys") }
        editor.selectAll(nil)
        editor.insertText(" Ada", replacementRange: editor.selectedRange())
        check(defaults.string(forKey: key) == " Ada" && UserName.current == "Ada", "your name: kept while it is typed, used without the spaces around it", "\(defaults.string(forKey: key) ?? "nothing")")
        editor.insertText(" L", replacementRange: NSRange(location: 4, length: 0))
        check(UserName.current == "Ada L" && SettingsFile.proposedName(for: UserName.current).hasPrefix("Ada L_20"), "your name: every key counts", UserName.current)
        picture(window.contentView, "settings-advanced-name")
        editor.selectAll(nil)
        editor.insertText("", replacementRange: editor.selectedRange())
        check(defaults.object(forKey: key) == nil && UserName.current.isEmpty, "your name: an empty field leaves no name")
        window.makeFirstResponder(nil)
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
        defaults.set("Ada", forKey: "userName")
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
        check(written["userName"] as? String == "Ada", "settings file: the name of the person is in the file")
        check(!["lastFolder", "windowFrame", "NSWindow Frame", "hasNormalExit", "NamiConvert.lastRecipe", "settingsWindowWidth"].contains { text.contains("\"\($0)") },
              "settings file: what belongs to this Mac is not in the file")
        let converter = ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any])?["converter"] as? [String: Any]
        check(converter?["general"] is [String: Any] && converter?["profiles"] is [Any] && converter?["showsDestination"] is Bool && converter?.count == 3,
              "settings file: the converter part has the general settings, the folder shown at the end and the profiles", "\(converter?.keys.sorted() ?? [])")
        // A general setting of the converter changed after the export
        let store = BatchConvert.shared.store, autoOrient = store.general.autoOrient
        store.general.autoOrient.toggle()

        // Other values, a setting less, a profile more
        defaults.set(false, forKey: "loopBrowsing")
        defaults.set(1234, forKey: "memUseLimit")
        defaults.set(Float(0.25), forKey: "videoVolume")
        defaults.set(["/elsewhere"], forKey: "thumbnailExcludeList")
        defaults.removeObject(forKey: "homeFolder")
        defaults.removeObject(forKey: "userName")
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

        // The two buttons, first in Settings > Advanced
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

    /// An image that lets something through has one board over the whole view, of the same strength
    /// everywhere, with the tiles of the theme unless they lose the drawing, and a line along each
    /// edge of it. An opaque one has neither.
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
        // A drawing with its own ground, and one kept with gzip
        try? svg("#1A2B3C").replacingOccurrences(of: "<circle cx=\"60\" cy=\"60\"", with: "<rect width=\"600\" height=\"360\" fill=\"#E0C080\"/><circle cx=\"60\" cy=\"60\"")
            .write(to: work.appendingPathComponent("Filled.svg"), atomically: true, encoding: .utf8)
        try? svg("#C0392B").write(to: work.appendingPathComponent("Zipped.svg"), atomically: true, encoding: .utf8)
        let zip = try? Process.run(URL(fileURLWithPath: "/usr/bin/gzip"), arguments: ["-f", "-S", "z", work.appendingPathComponent("Zipped.svg").path])
        zip?.waitUntilExit()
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
        // Two pictures with an alpha channel: one with nothing transparent, one with a hole of two pixels
        func plain(_ name: String, hole: CGRect?) {
            guard let context = CGContext(data: nil, width: 2400, height: 1600, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.setFillColor(CGColor(srgbRed: 0.2, green: 0.5, blue: 0.6, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1600))
            if let hole = hole { context.clear(hole) }
            guard let image = context.makeImage() else { return }
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: work.appendingPathComponent(name))
        }
        plain("Full.png", hole: nil)
        plain("Hole.png", hole: CGRect(x: 1200, y: 800, width: 4, height: 4))
        let wanted = ["Dark.svg", "Filled.svg", "Full.png", "Glass.png", "Hole.png", "Opaque.jpg", "White.svg", "Zipped.svgz"]
        pane.switchDirByDirection(direction: .zero, dest: work.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).sorted() == wanted }
        // The thumbnails carry the choice of the tiles
        func thumbnail(_ name: String) -> CustomCollectionViewItem? {
            names(pane).firstIndex(of: name).flatMap { pane.collectionView.item(at: IndexPath(item: $0, section: 0)) as? CustomCollectionViewItem }
        }
        await wait(8) { wanted.allSatisfy { thumbnail($0)?.file.image != nil } }
        await wait(1)
        check(names(pane).sorted() == wanted, "checkerboard: the samples are listed", names(pane).joined(separator: ", "))
        let ground = large.transparencyGround, theme = NSApp.appearance
        defer { NSApp.appearance = theme }
        // As faint in a theme as in the other, also with the tiles opposite to it
        let opacity = LargeImageView.boardOnGlass

        for isDark in [false, true] {
            NSApp.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            await wait(0.6)
            for (name, tiles) in [("Dark.svg", CheckerTiles.light), ("White.svg", .dark), ("Glass.png", .dark)] {
                let title = "checkerboard, \(name) in the \(isDark ? "dark" : "light") theme"
                await open(name, in: pane)
                await wait(4) { !ground.isHidden && ground.tiles == tiles }
                await wait(0.4)
                let frame = large.imageView.getIntFrame()
                check(!ground.isHidden && ground.frame == large.bounds && ground.board.frame == ground.bounds, "\(title): one board over the whole view", "\(ground.board.frame) in \(large.bounds)")
                check(ground.tiles == tiles && abs(ground.board.alphaValue - opacity) < 0.001, "\(title): the \(tiles == .light ? "light" : "dark") tiles, \(opacity) strong",
                      "\(ground.tiles), \(ground.board.alphaValue)")
                check(thumbnail(name)?.transparencyBoard?.tiles == tiles && thumbnail(name)?.transparencyBoard?.isHidden == false, "\(title): the same tiles in the grid")
                check(ground.lines.image == frame && ground.lines.tiles == tiles, "\(title): the lines follow the edges of the image", "\(ground.lines.image ?? .zero) for \(frame)")
                check(large.artboardNameView.isHidden, "\(title): no name for an artboard without one")
                let below = large.subviews.firstIndex(of: ground) ?? -1, image = large.subviews.firstIndex(of: large.imageView) ?? -1
                check(below >= 0 && below < image, "\(title): the board is behind the image")
                picture(large, "checkerboard-\(name.replacingOccurrences(of: ".", with: "-").lowercased())", themes: [isDark ? .darkAqua : .aqua], fromLayers: true)
            }
            large.zoom(direction: 1)
            large.zoom(direction: 1)
            await wait(0.8)
            check(!ground.isHidden && ground.board.frame == ground.bounds && ground.lines.image == large.imageView.getIntFrame(), "checkerboard: the board stays still while the image is zoomed, and the lines follow it")
        }
        NSApp.appearance = theme
        await wait(0.6)

        await open("Zipped.svgz", in: pane)
        await wait(4) { !ground.isHidden }
        check(large.imageView.isShowingSVG && !ground.isHidden && large.shownOriginalSize == NSSize(width: 600, height: 360) && thumbnail("Zipped.svgz")?.file.image != nil,
              "vector files: an SVG kept with gzip opens as the others", "\(large.shownOriginalSize ?? .zero)")
        await open("Filled.svg", in: pane)
        await wait(4) { large.imageView.vectorDrawing?.facts != nil && ground.isHidden }
        check(ground.isHidden && !ground.isWanted && large.imageView.isShowingSVG, "checkerboard, an SVG with nothing transparent: no board and no lines")
        await open("Full.png", in: pane)
        await wait(1)
        check(ground.isHidden && !ground.isWanted && large.imageView.image?.hasTransparentPixel == false, "checkerboard, a PNG with nothing transparent: no board")
        await open("Hole.png", in: pane)
        await wait(4) { !ground.isHidden }
        check(!ground.isHidden && thumbnail("Hole.png")?.transparencyBoard?.isHidden != false, "checkerboard, a PNG with a hole that its thumbnail misses: the board is there")
        await open("Opaque.jpg", in: pane)
        await wait(4) { ground.isHidden }
        check(ground.isHidden && !ground.isWanted, "checkerboard, a JPEG: no board")
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
    }

    // MARK: Name of the artboard

    /// The name an SVG gives to its artboard: above its top left corner, out of the drawing,
    /// always of the same size, and not there when the name is missing or there is no room.
    private static func artboardNames(_ pane: ViewController) async {
        let large = pane.largeImageView!
        let work = folder.deletingLastPathComponent().appendingPathComponent("Names", isDirectory: true)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        func write(_ name: String, _ root: String, _ body: String) {
            let drawing = "<circle cx=\"300\" cy=\"140\" r=\"90\" fill=\"#2E6F9E\"/><rect x=\"40\" y=\"30\" width=\"120\" height=\"60\" fill=\"#E0A030\"/>"
            try? "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 600 280\" \(root)>\(body)\(drawing)</svg>"
                .write(to: work.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        write("Generic.svg", "id=\"Layer_1\"", "<title>Artboard 1</title>")
        write("Named.svg", "id=\"Livello_1\"", "<title>Marea chiara</title>")
        write("Unnamed.svg", "", "")
        let wanted = ["Generic.svg", "Named.svg", "Unnamed.svg"]
        pane.switchDirByDirection(direction: .zero, dest: work.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).sorted() == wanted }
        await wait(1)
        let label = large.artboardNameView
        await open("Named.svg", in: pane)
        await wait(4) { label.name != nil }
        await wait(0.6)
        for _ in 0..<2 { large.zoom(direction: -1) }
        await wait(0.8)
        func isInPlace() -> Bool {
            let artboard = large.imageView.getIntFrame()
            return !label.isHidden && !label.isCut && abs(label.frame.minX - max(artboard.minX, ArtboardNameView.margin)) < 0.5
                && abs(label.frame.minY - artboard.maxY - ArtboardNameView.gap) < 0.5
                && label.frame.height == ArtboardNameView.height && large.bounds.contains(label.frame)
        }
        check(label.name == "Marea chiara" && isInPlace(), "artboard name: above the top left corner of the artboard",
              "'\(label.name ?? "none")', \(label.frame) for \(large.imageView.getIntFrame()) in \(large.bounds)")
        let order = [large.artboardNameView, large.imageView].compactMap { large.subviews.firstIndex(of: $0) }
        check(order.count == 2 && order[0] < order[1] && label.hitTest(NSPoint(x: label.frame.midX, y: label.frame.midY)) == nil,
              "artboard name: behind the drawing, and clicks go through it")
        picture(large, "artboard-name-glass", fromLayers: true)
        let size = label.frame.size
        large.zoom(direction: -1)
        await wait(0.8)
        check(isInPlace() && label.frame.size == size, "artboard name: it follows the zoom, whole and always of the same size", "\(label.frame)")
        let origin = large.imageView.frame.origin
        large.imageView.setFrameOrigin(NSPoint(x: origin.x + 40, y: origin.y - 30))
        check(isInPlace(), "artboard name: it follows the image that is moved", "\(label.frame)")
        for _ in 0..<14 { large.zoom(direction: 1) }
        await wait(0.8)
        check(label.isHidden && label.name == "Marea chiara", "artboard name: not there when the artboard leaves no room above", "\(large.imageView.getIntFrame())")
        for name in ["Generic.svg", "Unnamed.svg"] {
            await open(name, in: pane)
            for _ in 0..<3 { large.zoom(direction: -1) }
            await wait(0.8)
            check(label.name == nil && label.isHidden, "artboard name, \(name): nothing for a name given by the program or for none", label.name ?? "none")
        }
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
        await wait(0.4)
    }

    // MARK: Artboards

    /// An Illustrator file: one artboard as any drawing, and several one at a time, with the bar
    /// that goes from one to the other.
    private static func artboards(_ pane: ViewController) async {
        let large = pane.largeImageView!, picker = large.artboardPicker
        let work = folder.deletingLastPathComponent().appendingPathComponent("Artboards", isDirectory: true)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let sizes = [CGSize(width: 600, height: 400), CGSize(width: 300, height: 500), CGSize(width: 500, height: 500)]
        func draw(_ name: String, _ sizes: [CGSize]) {
            guard let context = CGContext(work.appendingPathComponent(name) as CFURL, mediaBox: nil, nil) else { return check(false, "artboards: the sample \(name)") }
            for (index, size) in sizes.enumerated() {
                var box = CGRect(origin: .zero, size: size)
                context.beginPage(mediaBox: &box)
                context.setFillColor(red: index == 0 ? 0.75 : 0.1, green: index == 1 ? 0.6 : 0.2, blue: index == 2 ? 0.8 : 0.2, alpha: 1)
                context.fillEllipse(in: box.insetBy(dx: 40, dy: 40))
                context.endPage()
            }
            context.closePDF()
        }
        draw("One.ai", [sizes[0]])
        draw("Three.ai", sizes)
        pane.switchDirByDirection(direction: .zero, dest: work.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).sorted() == ["One.ai", "Three.ai"] }
        await wait(1)
        func thumbnail(_ name: String) -> NSImage? {
            names(pane).firstIndex(of: name).flatMap { pane.collectionView.item(at: IndexPath(item: $0, section: 0)) as? CustomCollectionViewItem }?.file.image
        }
        await wait(6) { thumbnail("One.ai") != nil && thumbnail("Three.ai") != nil }
        check(thumbnail("One.ai") != nil && (thumbnail("Three.ai").map { abs($0.size.width / $0.size.height - 1.5) < 0.02 } ?? false), "artboards: the thumbnail of an Illustrator file is its first artboard",
              "\(thumbnail("One.ai")?.size ?? .zero), \(thumbnail("Three.ai")?.size ?? .zero)")

        await open("One.ai", in: pane)
        await wait(4) { !large.transparencyGround.isHidden }
        check(large.imageView.isShowingSVG && !large.transparencyGround.isHidden && picker.isHidden, "artboards: a file with one opens as an SVG, with no bar")
        await open("Three.ai", in: pane)
        await wait(4) { !picker.isHidden }
        func isOn(_ index: Int) -> Bool {
            let frame = large.imageView.getIntFrame(), size = sizes[index]
            return large.artboard == index && picker.index == index && picker.count == 3 && large.shownOriginalSize == size
                && abs(frame.width / max(frame.height, 1) - size.width / size.height) < 0.02 && large.transparencyGround.lines.image == frame
        }
        let isItalian = Bundle.main.preferredLocalizations.first == "it"
        check(!picker.isHidden && isOn(0) && !picker.previous.isEnabled && picker.next.isEnabled && picker.list.attributedTitle.string.contains(isItalian ? "Tavola 1 di 3" : "Artboard 1 of 3"),
              "artboards: a file with several opens on the first, and says so", "'\(picker.list.attributedTitle.string)', \(large.shownOriginalSize ?? .zero), \(large.imageView.getIntFrame())")
        large.layoutSubtreeIfNeeded()
        check(large.bounds.contains(picker.frame) && abs(picker.frame.midX - large.bounds.midX) <= 1 && picker.frame.minY < 40 && picker.frame.width < 260, "artboards: the bar is at the bottom, in the middle", "\(picker.frame) in \(large.bounds)")
        picture(large, "artboards-first", fromLayers: true)
        picker.next.performClick(nil)
        await wait(4) { isOn(1) }
        await wait(0.8)
        check(isOn(1) && picker.previous.isEnabled && picker.next.isEnabled, "artboards: the arrow goes to the next one, fitted to the view", "\(large.artboard), \(large.shownOriginalSize ?? .zero), \(large.imageView.getIntFrame())")
        check(pane.imageStatusBar?.dimensionsLabel.stringValue.hasPrefix("300×500px") == true, "artboards: the status bar has its size", pane.imageStatusBar?.dimensionsLabel.stringValue ?? "none")
        picture(large, "artboards-second", themes: [.aqua], fromLayers: true)
        let menu = picker.makeList()
        check(menu.items.count == 3 && menu.items.map(\.state) == [.off, .on, .off], "artboards: the list has them all, with a check on the one on show", menu.items.map(\.title).joined(separator: ", "))
        menu.performActionForItem(at: 2)
        await wait(4) { isOn(2) }
        check(isOn(2) && !picker.next.isEnabled, "artboards: chosen from the list, the last one is on show", "\(large.artboard), \(large.shownOriginalSize ?? .zero)")
        large.zoom(direction: 1)
        await wait(0.8)
        check(large.artboard == 2 && picker.index == 2, "artboards: a zoom keeps the one on show")
        picker.previous.performClick(nil)
        await wait(4) { isOn(1) }
        check(isOn(1), "artboards: the other arrow goes back")
        await open("One.ai", in: pane)
        await wait(1)
        check(picker.isHidden && large.artboard == 0, "artboards: no bar on the next file")
        await open("Three.ai", in: pane)
        await wait(4) { !picker.isHidden }
        check(isOn(0), "artboards: a file opened again starts from the first", "\(large.artboard)")
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
        await wait(0.4)
    }

    // MARK: Background

    /// The background of images and videos in the View pane: three choices and ten pills, which
    /// work while the choice uses the solid color and change it at once where it is on show.
    private static func backgrounds(_ pane: ViewController) async {
        let defaults = UserDefaults.standard, large = pane.largeImageView!
        let keys = ["blackBgAlways", "blackBgInFullScreen", "blackBgAlwaysForVideo", "blackBgInFullScreenForVideo", "solidBgLevel", "solidBgLevelForVideo"]
        let kept = keys.map { defaults.object(forKey: $0) }
        let values = (globalVar.blackBgAlways, globalVar.blackBgInFullScreen, globalVar.blackBgAlwaysForVideo, globalVar.blackBgInFullScreenForVideo,
                      globalVar.solidBgLevel, globalVar.solidBgLevelForVideo)
        defer {
            for (key, value) in zip(keys, kept) { defaults.set(value, forKey: key) }
            (globalVar.blackBgAlways, globalVar.blackBgInFullScreen, globalVar.blackBgAlwaysForVideo, globalVar.blackBgInFullScreenForVideo,
             globalVar.solidBgLevel, globalVar.solidBgLevelForVideo) = values
            CustomSettingsViewController.updateBackgrounds()
        }
        check(SolidTint.all.count == 10 && SolidTint.all.first?.level == 128 && SolidTint.all.last == .black
              && zip(SolidTint.all, SolidTint.all.dropFirst()).allSatisfy { (12...16).contains($0.level - $1.level) },
              "background: ten grays in even steps, from 50% to black", SolidTint.all.map { "\($0.level)" }.joined(separator: ", "))
        check(SolidTint.nearest(to: 255).level == 128 && SolidTint.nearest(to: 60).level == 57 && SolidTint.nearest(to: Int.min) == .black, "background: any level gives one of the ten")

        guard let controller = (NSApp.delegate as? AppDelegate)?.settingsWindowController, let window = controller.window else { return check(false, "background: the settings window is there") }
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        controller.open(pane: .custom)
        defer { window.orderOut(nil) }
        guard let view = every(window.contentView).compactMap({ $0.nextResponder as? CustomSettingsViewController }).first,
              let images = view.imageTints, let videos = view.videoTints
        else { return check(false, "background: the pills are in the Viewer pane") }
        let isItalian = Bundle.main.preferredLocalizations.first == "it"
        let radios = [view.radioGlass, view.radioBlack, view.radioFullscreen].compactMap { $0 }
        let titles = isItalian ? ["Vetro satinato", "Colore uniforme", "Vetro nelle finestre, colore uniforme a schermo intero"]
            : ["Frosted Glass", "Solid Color", "Glass in Windows, Solid Color in Full Screen"]
        check(radios.map { $0.title.replacingOccurrences(of: "\u{A0}", with: " ") } == titles, "background: the names of the three choices", radios.map(\.title).joined(separator: " | "))
        let edges = zip([view.radioGlass, view.radioGlassForVideo], [images, videos]).map { radio, row in
            row.convert(row.bounds, to: nil).minX + TintPill.pillInset - (radio.map { $0.convert($0.alignmentRect(forFrame: $0.bounds), to: nil).minX } ?? 0)
        }
        check(edges.allSatisfy { abs($0) <= 1 }, "background: the pills begin where the choices do", "\(edges)")
        func level(_ row: TintPillRow) -> [Int] { row.pills.filter { $0.state == .on }.map(\.tint.level) }

        // Images: glass first
        view.radioGlass.performClick(nil)
        view.radioGlassForVideo.performClick(nil)
        await wait(0.4)
        check(images.pills.count == 10 && !images.pills.contains { $0.isEnabled } && !videos.pills.contains { $0.isEnabled } && abs(images.alphaValue - TintPillRow.disabledOpacity) < 0.01,
              "background, frosted glass: the pills can't be used", "opacity \(images.alphaValue)")
        picture(window.contentView, "settings-background-glass")
        view.radioFullscreen.performClick(nil)
        await wait(0.4)
        check(images.pills.allSatisfy(\.isEnabled) && !videos.pills.contains { $0.isEnabled } && images.alphaValue > 0.99 && radios.map(\.state) == [.off, .off, .on],
              "background, solid color in full screen: the pills of the images work, those of the videos do not")
        view.radioBlack.performClick(nil)
        view.radioBlackForVideo.performClick(nil)
        await wait(0.4)
        check(images.pills.allSatisfy(\.isEnabled) && videos.pills.allSatisfy(\.isEnabled) && radios.map(\.state) == [.off, .on, .off], "background, solid color: the pills work")
        check(level(images) == [values.4] && level(videos) == [values.5], "background: the pill of the color in use is selected", "\(level(images)) \(level(videos))")
        if kept[4] == nil && kept[5] == nil { check(level(images) == [0] && level(videos) == [0], "background: black for who has never chosen a color") }

        // A picture on show follows the choice at once
        let boards = folder.deletingLastPathComponent().appendingPathComponent("Boards", isDirectory: true)
        pane.switchDirByDirection(direction: .zero, dest: boards.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).contains("Glass.png") }
        await wait(1)
        await open("Glass.png", in: pane)
        await wait(0.6)
        // In the dark theme a white drawing has the tiles of the theme, as faint as the ground wants
        let ground = large.transparencyGround, theme = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        defer { NSApp.appearance = theme }
        await wait(0.6)
        func hasBoard(_ opacity: Double) -> Bool { !ground.isHidden && ground.board.frame == large.bounds && ground.tiles == .dark && abs(ground.board.alphaValue - opacity) < 0.001 }
        func shade() -> Int? { large.solidBgColor.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }.map { Int(($0.redComponent * 255).rounded()) } }
        images.pills[9].performClick(nil)
        check(shade() == 0 && hasBoard(LargeImageView.boardOnColor), "background, black behind a PNG: the board of a solid color over the whole view", "gray \(shade() ?? -1), opacity \(ground.board.alphaValue)")
        picture(large, "transparent-png-black", themes: [.darkAqua], fromLayers: true, ground: large.solidBgColor)
        images.pills[0].performClick(nil)
        check(shade() == 128 && globalVar.solidBgLevel == 128 && defaults.integer(forKey: "solidBgLevel") == 128 && level(images) == [128] && level(videos) == [values.5],
              "background: the first pill makes it 50% gray at once, for the images alone", "gray \(shade() ?? -1)")
        await wait(0.3)
        picture(window.contentView, "settings-background-gray")
        picture(large, "transparent-png-gray", themes: [.darkAqua], fromLayers: true, ground: large.solidBgColor)
        view.radioGlass.performClick(nil)
        check(shade() == nil && hasBoard(LargeImageView.boardOnGlass), "background: back to the glass, the board is that of the glass", "opacity \(ground.board.alphaValue)")
        picture(large, "transparent-png-glass", themes: [.darkAqua], fromLayers: true)
        view.radioBlack.performClick(nil)
        check(shade() == 128, "background: the color chosen comes back with the solid color", "gray \(shade() ?? -1)")

        // The keyboard and VoiceOver
        window.makeFirstResponder(images.pills[0])
        if let right = key(124, "\u{F703}", [.function, .numericPad], in: window), let left = key(123, "\u{F702}", [.function, .numericPad], in: window) {
            images.pills[0].keyDown(with: right)
            check(level(images) == [114] && window.firstResponder === images.pills[1] && shade() == 114, "background: the right arrow goes to the next pill and uses it", "\(level(images))")
            images.pills[1].keyDown(with: left)
            images.pills[0].keyDown(with: left)
            check(level(images) == [128] && window.firstResponder === images.pills[0], "background: the left arrow goes back and stops at the first pill", "\(level(images))")
        }
        let read = images.pills.compactMap(\.cell), spoken = read.map { $0.accessibilityLabel() ?? "" }
        check(spoken.first == (isItalian ? "Grigio 50%" : "50% gray") && spoken.last == (isItalian ? "Nero" : "Black") && Set(spoken).count == 10
              && read.allSatisfy { $0.accessibilityRole() == .radioButton } && images.accessibilityRole() == .radioGroup && images.accessibilityLabel()?.isEmpty == false,
              "background: every pill has a name for VoiceOver", spoken.joined(separator: ", "))
        check(read.map { ($0.accessibilityValue() as? NSNumber)?.intValue } == [1] + Array(repeating: 0, count: 9), "background: VoiceOver reads which pill is selected")

        // An SVG has the same board as any other image; the name of its artboard reads on every color
        let namesFolder = folder.deletingLastPathComponent().appendingPathComponent("Names", isDirectory: true)
        pane.switchDirByDirection(direction: .zero, dest: namesFolder.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).contains("Named.svg") }
        await wait(1)
        await open("Named.svg", in: pane)
        for _ in 0..<2 { large.zoom(direction: -1) }
        await wait(1)
        check(shade() == 128 && !ground.isHidden && ground.board.frame == large.bounds && ground.lines.image == large.imageView.getIntFrame() && !large.artboardNameView.isHidden,
              "background, an SVG over a color: the board, the lines and the name of the artboard", "opacity \(ground.board.alphaValue)")
        picture(large, "artboard-name-gray", themes: [.darkAqua], fromLayers: true, ground: large.solidBgColor)
        images.pills[9].performClick(nil)
        picture(large, "artboard-name-black", themes: [.darkAqua], fromLayers: true, ground: large.solidBgColor)

        // Videos have a color of their own, behind a player as large as the video
        pane.switchDirByDirection(direction: .zero, dest: folder.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).contains("Clip.mp4") }
        await wait(1)
        await open("Clip.mp4", in: pane)
        await wait(0.8)
        videos.pills[9].performClick(nil)
        let overBlack = large.videoView?.frame ?? .zero
        check(shade() == 0 && overBlack == large.imageView.getIntFrame(), "background, a video over black: the black is behind the player", "gray \(shade() ?? -1), \(overBlack)")
        videos.pills[0].performClick(nil)
        let player = large.videoView?.frame ?? .zero
        check(shade() == 128 && defaults.integer(forKey: "solidBgLevelForVideo") == 128 && globalVar.solidBgLevel == 0
              && player == overBlack && (player.width < large.bounds.width || player.height < large.bounds.height),
              "background, a video over a gray: the gray is around the video", "gray \(shade() ?? -1), \(player) in \(large.bounds)")
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
    }

    // MARK: Navigator, status bar and options of the viewer

    /// The options with the keys and the buttons people use: what shows in the view follows at once,
    /// in the settings too.
    private static func viewerOptions(_ pane: ViewController) async {
        let defaults = UserDefaults.standard, large = pane.largeImageView!, navigator = large.navigator
        let keys = [ViewerOptions.statusBarKey, ViewerOptions.navigatorKey, ViewerOptions.logicalPixelsKey, ViewerOptions.sharpPixelsKey, ViewerOptions.enlargeKey]
        let kept = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, kept) { value == nil ? defaults.removeObject(forKey: key) : defaults.set(value, forKey: key) }
            pane.publicVar.isLargeImageFitWindow = ViewerOptions.enlargesSmallImages
            NotificationCenter.default.post(name: ViewerOptions.changed, object: nil)
        }
        keys.forEach(defaults.removeObject)
        NotificationCenter.default.post(name: ViewerOptions.changed, object: nil)
        check(ViewerOptions.showsStatusBar && ViewerOptions.showsNavigator && !ViewerOptions.usesLogicalPixels && ViewerOptions.sharpensPixels && ViewerOptions.enlargesSmallImages, "viewer: the options before any choice")

        guard let bar = pane.imageStatusBar, let slider = every(bar).compactMap({ $0 as? NSSlider }).first else { return check(false, "viewer: the status bar is there") }
        // The same key twice in a tenth of a second counts once
        func press(_ code: UInt16, _ character: String) async -> Bool {
            await wait(0.15)
            return key(code, character, in: pane.view.window).map { pane.KeyShortcutManager(event: $0) == nil } ?? false
        }
        func put(_ times: CGFloat) {
            let view = large.bounds.size
            large.imageView.frame = CGRect(x: view.width * (1 - times) / 2, y: view.height * (1 - times) / 2, width: view.width * times, height: view.height * times)
        }
        func percent() -> NSTextField? { every(bar).compactMap { $0 as? NSTextField }.first { !$0.isHidden && $0.stringValue.hasSuffix("%") } }
        func zoomNote() async -> Bool {
            large.ratioView.isHidden = true
            large.zoom(direction: 1)
            await wait(0.1)
            return !large.ratioView.isHidden
        }

        // The navigator
        if !names(pane).contains("Large 2.jpg") {
            pane.switchDirByDirection(direction: .zero, dest: folder.absoluteString, stackDeep: 0)
            await wait(6) { names(pane).contains("Large 2.jpg") }
            await wait(1)
        }
        await open("Large 2.jpg", in: pane)
        put(1)
        check(navigator.isHidden, "navigator: none while the whole image is in view")
        put(3)
        check(!navigator.isHidden && navigator.superview === large && large.bounds.contains(navigator.frame) && navigator.frame.maxX > large.bounds.width - 40, "navigator: in the corner when the image is larger than the view", "\(navigator.frame) in \(large.bounds)")
        await wait(1.5)
        let pixels = navigator.image?.representations.map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? 0
        check(pixels >= 150, "navigator: it shows the image", "\(pixels) pixels")
        check(abs(navigator.shown.midX - navigator.pictureFrame.width / 2) < 1 && abs(navigator.shown.width - navigator.pictureFrame.width / 3) < 1, "navigator: the frame is on the part in view", "\(navigator.shown) in \(navigator.pictureFrame)")
        picture(large, "navigator", fromLayers: true)
        func click(_ x: CGFloat, _ y: CGFloat, _ kind: NSEvent.EventType = .leftMouseDown) {
            let place = navigator.pictureFrame, point = navigator.convert(CGPoint(x: place.minX + place.width * x, y: place.minY + place.height * y), to: nil)
            guard let event = NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: large.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
            let under = large.hitTest(large.superview?.convert(point, from: nil) ?? point)
            check(under === navigator, "navigator: it takes the click", "\(under.map { String(describing: type(of: $0)) } ?? "nothing")")
            kind == .leftMouseDown ? navigator.mouseDown(with: event) : navigator.mouseDragged(with: event)
        }
        click(0, 1)
        check(abs(large.imageView.frame.minX) < 0.5 && abs(large.imageView.frame.maxY - large.bounds.height) < 0.5, "navigator: a click in the top left corner goes there", "\(large.imageView.frame)")
        click(0.5, 0.5, .leftMouseDragged)
        check(abs(large.imageView.frame.midX - large.bounds.midX) < 1 && abs(large.imageView.frame.midY - large.bounds.midY) < 1, "navigator: a drag to the middle comes back", "\(large.imageView.frame)")
        check(await press(9, "v") && navigator.isHidden && !ViewerOptions.showsNavigator, "navigator: 'V' hides it")
        check(await press(9, "v") && !navigator.isHidden && ViewerOptions.showsNavigator, "navigator: 'V' shows it again")

        // The status bar
        let whole = large.frame
        func left() -> [NSTextField] { bar.subviews.compactMap { $0 as? NSTextField }.filter { !$0.isHidden && !$0.stringValue.isEmpty && $0 !== percent() && $0 !== bar.dimensionsLabel && !$0.stringValue.hasPrefix("X:") } }
        check(!bar.isHidden && percent() != nil, "status bar: there, with the zoom", percent()?.stringValue ?? "none")
        check(await !zoomNote(), "status bar: no note with the zoom over the image")
        bar.layoutSubtreeIfNeeded()
        let zoom = percent()?.frame ?? .zero, dimensions = bar.dimensionsLabel, facts = left().map(\.stringValue)
        check(facts.count == 4 && facts[0].contains("/") && facts[1] == "Large 2.jpg" && facts[2] == "JPG" && facts[3].hasSuffix("B") && left().allSatisfy { $0.frame.maxX < dimensions.frame.minX },
              "status bar: position, name, type and size on the left", facts.joined(separator: " | "))
        let bytes = left().last?.toolTip ?? ""
        check(bytes.filter(\.isNumber).count >= 4, "status bar: the exact number of bytes is in the tooltip of the size", bytes)
        check(dimensions.frame.maxX <= slider.frame.minX && slider.frame.maxX <= zoom.minX && bar.bounds.maxX - zoom.maxX < 20 && !slider.isHidden, "status bar: the dimensions on the right, then the slider and the zoom last", "\(dimensions.frame), \(slider.frame), \(zoom), bar \(bar.bounds.width)")
        check(dimensions.stringValue.range(of: "^[0-9]+×[0-9]+px \\([0-9.,]+:[0-9.,]+\\)$", options: .regularExpression) != nil, "status bar: the dimensions with their proportions", dimensions.stringValue)
        let help = (dimensions.toolTip ?? "").components(separatedBy: "\n")
        check(help.count > 1 && help[0].contains(" DPI: ") && help[0].hasSuffix(" cm"), "status bar: the print size is in the tooltip of the dimensions", help.joined(separator: " / "))
        let texts = left() + [dimensions]
        check(texts.allSatisfy { text in !text.font!.fontDescriptor.symbolicTraits.contains(.bold) }, "status bar: only the zoom is in bold")
        await settledPicture(bar, "status-bar")
        let size = bar.frame.size
        for width in stride(from: CGFloat(260), through: 1300, by: 40) {
            bar.setFrameSize(NSSize(width: width, height: size.height))
            bar.layoutSubtreeIfNeeded()
            let shown = bar.subviews.filter { !$0.isHidden && ($0 is NSTextField || $0 is NSSlider) }.sorted { $0.frame.minX < $1.frame.minX }
            let isApart = zip(shown, shown.dropFirst()).allSatisfy { $0.frame.maxX <= $1.frame.minX + 1 }
            let isWhole = shown.allSatisfy { bar.bounds.insetBy(dx: -1, dy: -1).contains($0.frame) }
            if !isApart || !isWhole { check(false, "status bar, \(Int(width)) points wide: nothing is cut or covered", shown.map { "\($0.frame)" }.joined(separator: ", ")) }
            if width == 340 || width == 580 || width == 820 { await settledPicture(bar, "status-bar-\(Int(width))") }
        }
        check(true, "status bar: no field cut or covered from 260 to 1300 points")
        bar.setFrameSize(size)

        // The pixels above 100%: the layer that macOS makes for the image
        func filters() -> [CALayerContentsFilter] { large.imageView.subviews.compactMap(\.layer).filter { $0.contents != nil }.map(\.magnificationFilter) }
        let actual = large.customZoomSize().width / large.bounds.width
        func loadAgain(at times: CGFloat) {
            put(times)
            // As once a zoom has settled: until then the image on show is a copy of the size of the window
            pane.changeLargeImage(firstShowThumb: false, resetSize: false, triggeredByLongPress: false, isByZoom: true)
        }
        loadAgain(at: actual * 3)
        await wait(5) { filters() == [.nearest] }
        check(filters() == [.nearest], "sharp pixels: above 100% the image keeps the edges of its pixels", "\(filters().map(\.rawValue)) at \(percent()?.stringValue ?? "")")
        ViewerOptions.sharpensPixels = false
        check(filters() == [.linear], "sharp pixels: not with the option off")
        ViewerOptions.sharpensPixels = true
        put(actual / 2)
        check(filters() == [.linear], "sharp pixels: nor below 100%")
        put(3)

        // The pixels at 100%
        let scale = pane.view.window?.backingScaleFactor ?? 2, before = large.customZoomSize()
        ViewerOptions.usesLogicalPixels = true
        check(abs(large.customZoomSize().width - before.width * scale) < 1, "viewer: with the logical pixels 100% is \(scale) times as large", "\(before.width) to \(large.customZoomSize().width)")
        ViewerOptions.usesLogicalPixels = false
        check(abs(large.customZoomSize().width - before.width) < 1, "viewer: and back")

        check(await press(11, "b") && !ViewerOptions.showsStatusBar && bar.isHidden && abs(large.frame.height - whole.height - ImageStatusBar.height) < 0.5, "status bar: 'B' hides it, and the image takes its room", "\(whole) to \(large.frame)")
        check(await zoomNote(), "status bar hidden: the zoom shows over the image")
        put(3)
        large.placeZoomNote()
        large.layoutSubtreeIfNeeded()
        check(!navigator.isHidden && large.ratioView.frame.maxY <= navigator.frame.minY, "status bar hidden: the zoom is below the navigator", "\(large.ratioView.frame), \(navigator.frame)")
        check(await press(11, "b") && ViewerOptions.showsStatusBar && !bar.isHidden && large.frame == whole, "status bar: 'B' brings it back")

        // A small image
        let isEnlarged = ViewerOptions.enlargesSmallImages
        check(await press(5, "g") && ViewerOptions.enlargesSmallImages != isEnlarged && pane.publicVar.isLargeImageFitWindow != isEnlarged, "viewer: 'G' changes the size of small images")
        check(await press(5, "g") && ViewerOptions.enlargesSmallImages == isEnlarged, "viewer: and back")

        // The settings follow, and the other way round
        guard let controller = (NSApp.delegate as? AppDelegate)?.settingsWindowController, let window = controller.window else { return check(false, "viewer: the settings window is there") }
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        controller.open(pane: .custom)
        defer { window.orderOut(nil) }
        let menus = every(window.contentView).compactMap { $0 as? OptionMenu }, boxes = every(window.contentView).compactMap { $0 as? OptionCheckbox }
        guard menus.count == 1, boxes.count == 7 else { return check(false, "viewer: the options are in the pane", "\(menus.count) menus, \(boxes.count) checkboxes") }
        _ = await press(11, "b")
        _ = await press(9, "v")
        check(boxes.map(\.state) == [.off, .on, .off, .on, ViewerOptions.usesThumbnailOfRAW ? .on : .off, .on, .on], "viewer: the settings follow the keys", "\(boxes.map(\.state.rawValue))")
        put(3)
        boxes[0].performClick(nil)
        boxes[2].performClick(nil)
        check(ViewerOptions.showsStatusBar && ViewerOptions.showsNavigator && !navigator.isHidden, "viewer: the image follows the settings")
        menus[0].menu?.performActionForItem(at: 1)
        check(ViewerOptions.usesLogicalPixels, "viewer: the menu of the pixels works")
        menus[0].menu?.performActionForItem(at: 0)
        let infos = every(window.contentView).compactMap { $0 as? InfoButton }
        let pages = infos.map { InfoButton.page($0.text).view }
        check(infos.count == 5 && infos.allSatisfy { $0.text.count > 80 } && pages.allSatisfy { $0.frame.width <= InfoButton.widestText + 28 && $0.frame.height < 220 },
              "viewer: the five explanations are next to their options", pages.map { "\($0.frame.size)" }.joined(separator: ", "))
        for (index, page) in pages.enumerated() { picture(page, "settings-info-\(index)", themes: [.aqua]) }
        let usesThumbnail = ViewerOptions.usesThumbnailOfRAW
        boxes[4].performClick(nil)
        check(ViewerOptions.usesThumbnailOfRAW != usesThumbnail && pane.publicVar.isRawUseEmbeddedThumb != usesThumbnail, "viewer: the option of the RAW files is the one of the menu")
        pane.toggleRawUseEmbeddedThumb()
        check(ViewerOptions.usesThumbnailOfRAW == usesThumbnail && boxes[4].state == (usesThumbnail ? .on : .off), "viewer: and the settings follow the menu")

        // The View menu
        ViewerMenuItems.shared.update(isInLargeView: true)
        let items = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items).filter { $0.target === ViewerMenuItems.shared } ?? []
        check(items.count == 7 && items.prefix(3).allSatisfy { !$0.isHidden && $0.state == .on } && items[3...4].allSatisfy { !$0.isHidden && $0.state == .off },
              "viewer: its items in the View menu", items.map { "\($0.title) \($0.isHidden ? "hidden" : "\($0.state.rawValue)")" }.joined(separator: ", "))

        // A video
        await open("Clip.mp4", in: pane)
        await wait(0.5)
        bar.layoutSubtreeIfNeeded()
        check(navigator.isHidden && !slider.isHidden && percent() != nil && left().dropLast().last?.stringValue == "MP4", "status bar, a video: the zoom, as for an image",
              left().map(\.stringValue).joined(separator: " | "))
        check(dimensions.stringValue == "640×360px (16:9)" && dimensions.toolTip?.contains("DPI") == false, "status bar, a video: its dimensions, and no print size", "\(dimensions.stringValue), \(dimensions.toolTip ?? "")")
        await settledPicture(bar, "status-bar-video")
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
    }

    /// The navigator on the files that the checks of the boards make: clear pixels and a drawing.
    private static func navigatorOnBoards(_ pane: ViewController) async {
        let large = pane.largeImageView!, navigator = large.navigator, isShown = ViewerOptions.showsNavigator
        ViewerOptions.showsNavigator = true
        defer { ViewerOptions.showsNavigator = isShown }
        let boards = folder.deletingLastPathComponent().appendingPathComponent("Boards", isDirectory: true)
        pane.switchDirByDirection(direction: .zero, dest: boards.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).contains("Glass.png") }
        await wait(1)
        await open("Glass.png", in: pane)
        large.imageView.frame = CGRect(x: -large.bounds.width / 2, y: -large.bounds.height / 2, width: large.bounds.width * 2, height: large.bounds.height * 2)
        await wait(1)
        check(!navigator.isHidden && !navigator.board.isHidden, "navigator: a checkerboard behind clear pixels")
        picture(navigator, "navigator-clear", themes: [.aqua], fromLayers: true)
        let drawings = folder.deletingLastPathComponent().appendingPathComponent("Names", isDirectory: true)
        pane.switchDirByDirection(direction: .zero, dest: drawings.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).contains("Named.svg") }
        await wait(1)
        await open("Named.svg", in: pane)
        for _ in 0..<12 { large.zoom(direction: 1) }
        await wait(1)
        check(!navigator.isHidden && navigator.image != nil, "navigator: an SVG has it too", "\(large.imageView.frame.size)")
        picture(navigator, "navigator-svg", themes: [.aqua], fromLayers: true)
        pane.closeLargeImage(0)
        await wait(3) { large.isHidden }
        pane.switchDirByDirection(direction: .zero, dest: folder.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).contains("Clip.mp4") }
        await wait(1)
    }

    // MARK: Preview from the Finder

    /// The service 'Preview in Nami': it is declared in the app, and its message opens the panel
    /// on the files of a pasteboard, with the size, the keys and the checkerboard it must have.
    private static func finderPreview(_ pane: ViewController) async {
        let name = ProcessInfo.processInfo.processName
        let service = (Bundle.main.infoDictionary?["NSServices"] as? [[String: Any]])?.first ?? [:]
        let title = (service["NSMenuItem"] as? [String: String])?["default"] ?? ""
        let key = (service["NSKeyEquivalent"] as? [String: String])?["default"] ?? ""
        check(service["NSMessage"] as? String == "previewInNami" && service["NSPortName"] as? String == name
                && service["NSSendFileTypes"] as? [String] == ["public.svg-image", "com.adobe.illustrator.ai-image"] && service["NSRequiredContext"] != nil,
              "preview: the service is declared for SVG and Illustrator files, on the port named after the app", "\(service)")
        check(title == "Preview in \(name)" && key.count == 1 && key == key.uppercased() && key != key.lowercased(),
              "preview: the service has a title with the name of the app and a letter for Shift-Command", "\(title), \(key)")
        func menuTitle(_ language: String) -> String? {
            Bundle.main.path(forResource: "ServicesMenu", ofType: "strings", inDirectory: nil, forLocalization: language)
                .flatMap { NSDictionary(contentsOfFile: $0) }?[title] as? String
        }
        check(menuTitle("it") == "Anteprima in \(name)" && menuTitle("en") == title, "preview: the title of the service is in Italian and in English",
              "\(menuTitle("it") ?? "none") / \(menuTitle("en") ?? "none")")
        check(responds(to: FinderPreview.shared, "previewInNami:userData:error:"), "preview: the provider answers the message of the service")

        func size(_ width: CGFloat, _ height: CGFloat) -> NSSize { NSSize(width: width, height: height) }
        let largeScreen = size(2560, 1415), smallScreen = size(1440, 875)
        check(FinderPreviewPanel.drawingSize(for: size(24, 24), in: largeScreen) == size(640, 640), "preview: an icon of 24 x 24 is drawn 640 x 640")
        check(FinderPreviewPanel.drawingSize(for: size(1600, 900), in: largeScreen) == size(1600, 900), "preview: a drawing longer than 640 points keeps its size")
        check(FinderPreviewPanel.drawingSize(for: size(1600, 900), in: smallScreen) == size(1152, 648)
                && FinderPreviewPanel.drawingSize(for: size(900, 1600), in: smallScreen) == size(394, 700),
              "preview: no side beyond 80% of the screen, with the proportions kept")

        let work = folder.deletingLastPathComponent().appendingPathComponent("Preview", isDirectory: true)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        func write(_ name: String, _ width: Int, _ height: Int, _ body: String) -> URL {
            let url = work.appendingPathComponent(name)
            try? "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(width)\" height=\"\(height)\" viewBox=\"0 0 \(width) \(height)\">\(body)</svg>"
                .write(to: url, atomically: true, encoding: .utf8)
            return url
        }
        func mark(_ color: String) -> String {
            "<circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"none\" stroke=\"\(color)\" stroke-width=\"2\"/>"
                + "<path d=\"M8 12l3 3 5-6\" fill=\"none\" stroke=\"\(color)\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>"
        }
        let colors = ["#1A2B3C", "#C0392B", "#2E86C1", "#27AE60", "#F39C12"]
        let discs = (0..<40).map { "<circle cx=\"\(100 + $0 % 8 * 200)\" cy=\"\(90 + $0 / 8 * 180)\" r=\"70\" fill=\"\(colors[$0 % 5])\"/>" }.joined()
        let icon = write("Icon.svg", 24, 24, mark("#1A2B3C")), wide = write("Wide.svg", 1600, 900, discs)
        let strip = write("Strip.svg", 1200, 40, "<rect x=\"4\" y=\"4\" width=\"1192\" height=\"32\" rx=\"16\" fill=\"#2E86C1\"/>")
        let white = write("White.svg", 24, 24, mark("#FFFFFF"))

        /// Sends the message of the service, with `files` on a pasteboard as the Finder puts them.
        func ask(_ files: [URL]) {
            let pasteboard = NSPasteboard.withUniqueName()
            pasteboard.clearContents()
            pasteboard.writeObjects(files.map { $0 as NSURL })
            var error = NSString()
            FinderPreview.shared.previewInNami(pasteboard, userData: nil, error: &error)
            pasteboard.releaseGlobally()
        }
        func content(_ panel: NSWindow) -> NSSize { panel.contentRect(forFrameRect: panel.frame).size }
        /// A key pressed in the panel, after the browser window had its chance to take it.
        func press(_ keyCode: UInt16, _ characters: String, in panel: NSWindow) {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: panel.windowNumber, context: nil, characters: characters,
                                               charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode) else { return }
            if pane.KeyShortcutManager(event: event) != nil { panel.sendEvent(event) }
        }
        /// The whole panel, title bar included, once the theme has settled on its title.
        func pictures(_ panel: NSWindow, _ name: String) async {
            guard interfacePictures != nil else { return }
            for theme in [NSAppearance.Name.aqua, .darkAqua] {
                panel.appearance = NSAppearance(named: theme)
                await wait(0.3)
                picture(panel.contentView?.superview, name, themes: [theme], fromLayers: true)
            }
            panel.appearance = nil
        }
        let right = (UInt16(124), "\u{F703}"), left = (UInt16(123), "\u{F702}"), esc = (UInt16(53), "\u{1B}")

        ask([icon, wide, strip, white])
        await wait(4) { FinderPreview.shared.panel?.isVisible == true }
        guard let panel = FinderPreview.shared.panel, panel.isVisible else { return check(false, "preview: the message of the service opens the panel") }
        check(panel.title == "Icon.svg" && panel.files.count == 4, "preview: the message of the service opens the panel on the first file", panel.title)
        let visible = panel.screen?.visibleFrame ?? .zero
        let pointer = NSEvent.mouseLocation
        check(abs(panel.frame.midX - visible.midX) <= 1 && abs(panel.frame.midY - visible.midY) <= 1 && NSMouseInRect(pointer, panel.screen?.frame ?? .zero, false),
              "preview: the panel is in the middle of the screen the pointer is on", "\(panel.frame) in \(visible)")
        let side = min(640, (min(visible.width, visible.height) * 0.8).rounded())
        check(content(panel) == size(side, side) && panel.preview.artboard.size == size(side, side),
              "preview, an icon of 24 x 24: a square with a side of \(Int(side)) points", "\(content(panel)) on a screen of \(visible.size)")
        await wait(6) { panel.preview.image != nil }
        let scale = panel.screen?.backingScaleFactor ?? 1
        check(panel.preview.image?.width == Int(side * scale) && panel.preview.image?.height == Int(side * scale),
              "preview, an icon of 24 x 24: drawn at the size of the panel, not enlarged from its 24 pixels",
              "\(panel.preview.image?.width ?? 0) x \(panel.preview.image?.height ?? 0) pixels")
        check(!panel.preview.ground.isHidden && panel.preview.ground.board.frame.size == content(panel) && panel.preview.ground.tiles == .light && panel.preview.ground.lines.image == panel.preview.artboard,
              "preview: the checkerboard is under the whole drawing, with the light tiles under a dark one", "\(panel.preview.ground.board.frame.size), \(panel.preview.ground.tiles)")
        await pictures(panel, "finder-preview-icon")

        press(right.0, right.1, in: panel)
        await wait(4) { panel.title == "Wide.svg" }
        let wideSize = FinderPreviewPanel.drawingSize(for: size(1600, 900), in: visible.size)
        check(panel.title == "Wide.svg" && panel.index == 1, "preview: the right arrow shows the next file", panel.title)
        check(content(panel) == wideSize && abs(content(panel).width / content(panel).height - 16.0 / 9) < 0.005
                && max(wideSize.width, wideSize.height) == min(1600, (visible.width * 0.8).rounded()),
              "preview, a drawing of 1600 x 900: its proportions, as large as the screen allows", "\(content(panel)) on a screen of \(visible.size)")
        await wait(6) { panel.preview.image != nil }
        check(panel.preview.image != nil, "preview: the next file is drawn")
        await pictures(panel, "finder-preview-wide")

        press(right.0, right.1, in: panel)
        await wait(4) { panel.title == "Strip.svg" }
        await wait(6) { panel.preview.image != nil }
        let stripSize = FinderPreviewPanel.drawingSize(for: size(1200, 40), in: visible.size)
        check(panel.preview.artboard.size == stripSize && content(panel).height == FinderPreviewPanel.leastContent.height && panel.preview.ground.board.frame.size == content(panel)
                && panel.preview.ground.lines.image == panel.preview.artboard,
              "preview, a very long drawing: the artboard keeps its proportions, between its lines and on the same board",
              "\(panel.preview.artboard) in \(content(panel))")
        await pictures(panel, "finder-preview-strip")

        press(right.0, right.1, in: panel)
        await wait(4) { panel.title == "White.svg" }
        await wait(6) { panel.preview.image != nil }
        check(panel.preview.ground.tiles == .dark, "preview: the dark tiles under a white drawing")
        await pictures(panel, "finder-preview-white")
        press(right.0, right.1, in: panel)
        await wait(0.4)
        check(panel.title == "White.svg" && panel.index == 3, "preview: the right arrow stops at the last file", panel.title)
        press(left.0, left.1, in: panel)
        await wait(4) { panel.title == "Strip.svg" }
        check(panel.title == "Strip.svg" && panel.index == 2, "preview: the left arrow goes back", panel.title)

        press(esc.0, esc.1, in: panel)
        check(!panel.isVisible && FinderPreview.shared.panel == nil, "preview: Esc closes the panel")

        ask([icon])
        await wait(4) { FinderPreview.shared.panel?.isVisible == true }
        if let again = FinderPreview.shared.panel {
            check(again !== panel && again.files == [icon], "preview: asked again, the service opens a new panel")
            press(49, " ", in: again)
            check(!again.isVisible && FinderPreview.shared.panel == nil, "preview: the space bar closes the panel")
        } else {
            check(false, "preview: asked again, the service opens a new panel")
        }

        ask([work.appendingPathComponent("Missing.svg")])
        await wait(4) { FinderPreview.shared.panel?.isVisible == true }
        if let empty = FinderPreview.shared.panel {
            check(!empty.preview.message.isHidden && !empty.preview.message.stringValue.isEmpty && empty.preview.ground.isHidden && empty.title == "Missing.svg",
                  "preview: a file that can't be read has a message in place of the drawing", empty.preview.message.stringValue)
            await pictures(empty, "finder-preview-missing")
            press(esc.0, esc.1, in: empty)
        } else {
            check(false, "preview: a file that can't be read has a message in place of the drawing")
        }
        ask([folder.appendingPathComponent("Photo 1.jpg")])
        await wait(0.5)
        check(FinderPreview.shared.panel == nil, "preview: no panel for a file that is not a vector drawing")

        // Return leaves the file to a browser window; the list of the recent files is put back
        let recent = NSDocumentController.shared.recentDocumentURLs, before = (NSApp.delegate as? AppDelegate)?.windowControllers ?? []
        ask([wide, icon])
        await wait(4) { FinderPreview.shared.panel?.isVisible == true }
        if let last = FinderPreview.shared.panel {
            press(36, "\r", in: last)
            func isShown() -> Bool {
                (NSApp.delegate as? AppDelegate)?.windowControllers.contains { controller in
                    controller.window?.flowViewController.map { !$0.largeImageView.isHidden && URL(string: $0.largeImageView.file.path)?.lastPathComponent == "Wide.svg" } ?? false
                } ?? false
            }
            await wait(8) { isShown() }
            check(!last.isVisible && FinderPreview.shared.panel == nil && isShown(), "preview: Return closes the panel and opens the file in the large view")
            // That window would be one more tab for the checks that follow
            for made in (NSApp.delegate as? AppDelegate)?.windowControllers ?? [] where !before.contains(where: { $0 === made }) { made.window?.close() }
            await wait(0.5)
        } else {
            check(false, "preview: Return closes the panel and opens the file in the large view")
        }
        NSDocumentController.shared.clearRecentDocuments(nil)
        for url in recent.reversed() { NSDocumentController.shared.noteNewRecentDocumentURL(url) }
    }

    private static func responds(to object: NSObject, _ selector: String) -> Bool {
        object.responds(to: NSSelectorFromString(selector))
    }
}
