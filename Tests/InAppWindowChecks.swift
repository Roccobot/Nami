//
//  InAppWindowChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks what is around the pictures: the wait of the tooltips, the answer of
//  the controls to the pointer, the title bar that hides and its title, the field for a path, the
//  Information window, the arrows of the videos, the place of the alerts and the menu bar while the
//  converter is in front.
//

import AVFoundation
import Cocoa
import NamiConvertUI

extension InAppChecks {

    /// The checks of this file, by the name that the option --only gives them.
    static let windowParts: [(name: String, run: (ViewController) async -> Void)] = [
        ("tips", { _ in tooltips() }), ("hover", hover), ("bar", titleBar), ("title", title), ("path", pathField), ("info", information),
        ("arrows", videoArrows), ("alerts", { _ in alerts() }), ("menus", converterMenus)
    ]

    // MARK: Tools

    /// Back to the thumbnails, in a folder of its own with these files.
    static func show(_ folder: URL, in pane: ViewController, files: Int) async {
        await closeImage(pane)
        pane.switchDirByDirection(direction: .zero, dest: folder.absoluteString, stackDeep: 0)
        await wait(6) { names(pane).count == files }
        await wait(1)
        check(names(pane).count == files, "the folder \(folder.lastPathComponent) is listed", names(pane).joined(separator: ", "))
    }

    /// Back to the folder of the samples, with as many files as the parts before this one left in it.
    static func showSamples(in pane: ViewController) async {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") }.count) ?? 0
        await show(folder, in: pane, files: files)
    }

    static func closeImage(_ pane: ViewController) async {
        guard !pane.largeImageView.isHidden else { return }
        pane.closeLargeImage(0)
        await wait(3) { pane.largeImageView.isHidden }
        await wait(0.5)
    }

    static func makeFolder(_ name: String, photos: [String] = [], folders: [String] = [], videos: [String] = []) -> URL {
        let made = folder.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        let files = FileManager.default
        try? files.createDirectory(at: made, withIntermediateDirectories: true)
        for (index, photo) in photos.enumerated() {
            try? files.copyItem(at: folder.appendingPathComponent("Photo \(index % 3 + 1).jpg"), to: made.appendingPathComponent(photo))
        }
        for inside in folders { try? files.createDirectory(at: made.appendingPathComponent(inside, isDirectory: true), withIntermediateDirectories: true) }
        for video in videos { try? makeVideo(at: made.appendingPathComponent(video)) }
        return made
    }

    /// Everything that is drawn of a window, its bar too.
    static func root(of window: NSWindow?) -> NSView? { window?.contentView?.superview ?? window?.contentView }

    /// The same as `withKeyWindow`, for as long as something that waits takes.
    static func asKeyWindow(_ window: NSWindow?, _ body: @MainActor () async -> Void) async {
        guard let method = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)) else { return }
        let answer: @convention(block) (NSApplication) -> NSWindow? = { _ in window }
        let kept = method_setImplementation(method, imp_implementationWithBlock(answer))
        await body()
        method_setImplementation(method, kept)
    }

    /// Puts back the preferences that a check changes, which are those of NamiDbg.
    static func keeping(_ keys: [String]) -> () -> Void {
        let defaults = UserDefaults.standard, kept = keys.map { defaults.object(forKey: $0) }
        return { for (key, value) in zip(keys, kept) { value == nil ? defaults.removeObject(forKey: key) : defaults.set(value, forKey: key) } }
    }

    // MARK: Tooltips

    /// They come in a third of the time of macOS: what is registered, and what macOS made of it.
    private static func tooltips() {
        let delay = UserDefaults.standard.integer(forKey: "NSInitialToolTipDelay")
        check(delay == 500, "tips: the tooltips wait for half a second", "\(delay) ms")
        let shared = NSSelectorFromString("sharedToolTipManager")
        guard let kind = NSClassFromString("NSToolTipManager") as? NSObject.Type, kind.responds(to: shared),
              let manager = kind.perform(shared)?.takeUnretainedValue() as? NSObject, let wait = class_getInstanceVariable(kind, "_toolTipDelay")
        else { return note("        tips: this macOS has another manager of the tooltips, the wait it uses is not read") }
        let used = Unmanaged.passUnretained(manager).toOpaque().load(fromByteOffset: ivar_getOffset(wait), as: Double.self)
        check(abs(used - 0.5) < 0.01, "tips: macOS uses that wait", "\(used) s")
    }

    // MARK: Answers to the pointer

    /// The controls on show in a window that a click would work on, each with a point of its own. Not
    /// the ones that another view covers, nor the color in use, which a click leaves as it is.
    private static func controls(in window: NSWindow, notIn covered: NSView? = nil) -> [(control: NSControl, point: NSPoint)] {
        let system = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton, .documentIconButton].compactMap { window.standardWindowButton($0) }
        return every(root(of: window)).compactMap { view in
            guard let control = view as? NSControl, control.isEnabled, !control.isHiddenOrHasHiddenAncestor, !(control is NSScroller), !system.contains(where: { $0 === control }),
                  covered.map(control.isDescendant) != true, (control as? TintPill)?.state != .on,
                  !sequence(first: view, next: { $0.superview }).contains(where: { $0 is HoverOwner }) else { return nil }
            switch control {
            // macOS has an answer of its own for the buttons of a toolbar
            case let button as NSButton:
                let isTabOnShow = button.state == .on && window.contentView.map(button.isDescendant) == false
                if button.showsBorderOnlyWhileMouseInside || isTabOnShow { return nil }
            case let field as NSTextField: if !field.isEditable || !(field.isBezeled || field.isBordered) || field.currentEditor() != nil { return nil }
            case is NSSlider, is NSSegmentedControl, is NSStepper, is NSColorWell, is NSSwitch, is NSDatePicker: break
            default: return nil
            }
            // What is scrolled out of sight can't be clicked. The visible part of a view can go past its edges
            let seen = control.visibleRect.intersection(control.bounds)
            guard seen.width > 6, seen.height > 6 else { return nil }
            // On the left, where a checkbox has its box and its text
            let point = NSPoint(x: control is NSButton && !(control as! NSButton).isBordered ? seen.minX + min(seen.width / 2, 10) : seen.midX, y: seen.midY)
            return (control, control.convert(point, to: nil))
        }
    }

    private static func describe(_ view: NSView?) -> String {
        guard let view = view else { return "nothing" }
        let text = (view as? NSButton)?.title ?? (view as? NSTextField)?.stringValue ?? view.accessibilityLabel() ?? ""
        return "\(type(of: view))\(text.isEmpty ? view.toolTip.map { " '\($0.prefix(24))'" } ?? "" : " '\(text.prefix(24))'")"
    }

    /// Every control of a window answers, and the answer is on the control under the pointer. With
    /// --pictures the window is drawn with all the marks together.
    private static func checkMarks(of window: NSWindow, _ name: String, least: Int, notIn covered: NSView? = nil) {
        root(of: window)?.layoutSubtreeIfNeeded()
        let found = controls(in: window, notIn: covered)
        var silent: [String] = [], elsewhere: [String] = [], marks: [HoverMark] = []
        for (control, point) in found {
            guard let mark = HoverGuide.shared.find(in: window, at: point) else {
                silent.append(describe(control))
                continue
            }
            // The triangle of a title that opens as a whole gives the title, the button of a tab gives the tab
            let isPart = window.contentView.map(control.isDescendant) == false
                || sequence(first: control as NSView, next: { $0.superview }).contains { ($0 as? HoverMarking)?.isOneTarget == true }
            if mark.view !== control, !(isPart && mark.view.map(control.isDescendant) == true) { elsewhere.append("\(describe(control)) gives \(describe(mark.view))") }
            // The area is around the point, in the view that has the mark
            if let view = mark.view, !mark.area.insetBy(dx: -1, dy: -1).contains(view.convert(point, from: nil)) { elsewhere.append("\(describe(control)): \(mark.area)") }
            marks.append(mark)
        }
        check(found.count >= least, "hover: \(name) has its controls", "\(found.count)")
        check(silent.isEmpty, "hover: every control of \(name) answers to the pointer", silent.joined(separator: ", "))
        check(elsewhere.isEmpty, "hover: in \(name) the answer is on the control under the pointer", elsewhere.joined(separator: ", "))
        guard interfacePictures != nil else { return }
        let veils = marks.compactMap { mark -> HoverVeil? in
            guard let view = mark.view else { return nil }
            let veil = HoverVeil(mark)
            view.addSubview(veil, positioned: view is NSTableRowView ? .below : .above, relativeTo: nil)
            veil.alphaValue = 1
            return veil
        }
        picture(root(of: window), "hover-\(name.replacingOccurrences(of: " ", with: "-"))")
        veils.forEach { $0.removeFromSuperview() }
    }

    /// The settings with the windows of their buttons, Rename, the thumbnails, the sidebar and the
    /// viewer: what is under the pointer gets one mark, and only where a click does something.
    private static func hover(_ pane: ViewController) async {
        guard let delegate = NSApp.delegate as? AppDelegate, let settings = delegate.settingsWindowController.window, let window = pane.view.window
        else { return check(false, "hover: the windows are there") }
        let guide = HoverGuide.shared, controller = delegate.settingsWindowController
        settings.alphaValue = 0
        settings.ignoresMouseEvents = true
        let panes: [(name: String, least: Int, open: () -> Void)] = [
            ("general", 12, { controller.open(pane: .general) }), ("custom", 20, { controller.open(pane: .custom) }), ("actions", 12, { controller.open(pane: .actions) }),
            ("advanced", 4, { controller.open(pane: .advanced) }), ("info", 1, { controller.open(pane: .info) })
        ]
        for one in panes {
            one.open()
            await wait(0.4)
            checkMarks(of: settings, "settings \(one.name)", least: one.least)
            for button in every(settings.contentView).compactMap({ $0 as? SettingsWindowButton }) {
                let inside = button.subwindow
                inside.alphaValue = 0
                inside.ignoresMouseEvents = true
                inside.open(over: settings)
                await wait(0.3)
                checkMarks(of: inside, "window of \(button.title.filter { $0.isLetter || $0 == " " })", least: 0)
                inside.cancelOperation(nil)
                check(!inside.isVisible && NSApp.orderedWindows.first { $0 === settings || $0 === window } === settings, "hover: \(button.title) closes on the settings, not on the main window")
            }
            // The sheet with the options of the thumbnails: the window under it doesn't answer
            if let layout = every(settings.contentView).compactMap({ $0 as? LayoutButton }).first {
                let point = layout.convert(NSPoint(x: layout.bounds.midX, y: layout.bounds.midY), to: nil)
                layout.performClick(nil)
                await wait(1) { settings.attachedSheet != nil }
                await wait(0.4)
                if let sheet = settings.attachedSheet {
                    checkMarks(of: sheet, "sheet of Layout", least: 8)
                    check(guide.find(in: settings, at: point) == nil, "hover: a window under a sheet does not answer")
                    settings.endSheet(sheet, returnCode: .cancel)
                    await wait(1) { settings.attachedSheet == nil }
                    check(guide.find(in: settings, at: point)?.view === layout, "hover: without the sheet it answers again")
                } else {
                    check(false, "hover: the button Layout opens its sheet")
                }
            }
        }
        // As when the window comes in front
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: settings)
        check(root(of: settings)?.trackingAreas.filter { $0.owner === guide }.count == 1, "hover: a window that comes in front is followed, once")
        settings.orderOut(nil)

        for subject in [RenameDialog.Subject.file, .batch] {
            let panel = RenameDialog(original: "Photo 1.jpg", subject: subject).makePanel()
            panel.makeFirstResponder(nil)
            checkMarks(of: panel, "Rename \(subject)", least: 3)
            if #available(macOS 26.0, *), let cancel = every(panel.contentView).compactMap({ $0 as? NSButton }).first(where: { $0.controlSize == .large && $0.cell !== panel.defaultButtonCell }) {
                let mark = guide.find(in: panel, at: cancel.convert(NSPoint(x: cancel.bounds.midX, y: cancel.bounds.midY), to: nil))
                check(mark?.area.height == cancel.intrinsicContentSize.height && mark?.radius == (mark?.area.height ?? 0) / 2, "hover: the veil of a large button has its height and its round ends",
                      "\(mark?.area ?? .zero), radius \(mark?.radius ?? 0)")
            }
            panel.close()
        }

        // The thumbnails: a frame on a photo, a veil on a folder, nothing on what is selected
        let place = makeFolder("Hover", photos: ["A.jpg", "B.jpg", "C.jpg"], folders: ["Folder"], videos: ["Clip.mp4"])
        await show(place, in: pane, files: 5)
        pane.collectionView.deselectAll(nil)
        func item(_ name: String) -> CustomCollectionViewItem? {
            names(pane).firstIndex(of: name).flatMap { pane.collectionView.item(at: IndexPath(item: $0, section: 0)) as? CustomCollectionViewItem }
        }
        func mark(_ name: String) -> HoverMark? {
            guard let view = item(name)?.view else { return nil }
            return guide.find(in: window, at: view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil))
        }
        for name in ["A.jpg", "Clip.mp4"] {
            let found = mark(name), frame = item(name)?.imageViewObj.frame ?? .zero
            check(found?.view === item(name)?.view && found?.line == 2 && found?.area.insetBy(dx: -0.5, dy: -0.5).contains(frame) == true && (found?.area.width ?? 0) - frame.width <= 4.5,
                  "hover: \(name) gets a thin frame on its edge", "\(found?.area ?? .zero) around \(frame)")
        }
        let folderMark = mark("Folder")
        check(folderMark?.view === item("Folder")?.view && folderMark?.line == nil && folderMark?.strength == HoverMark.raised, "hover: a folder gets a veil")
        if let index = names(pane).firstIndex(of: "A.jpg") {
            pane.collectionView.selectItems(at: [IndexPath(item: index, section: 0)], scrollPosition: [])
            pane.collectionView.delegate?.collectionView?(pane.collectionView, didSelectItemsAt: [IndexPath(item: index, section: 0)])
            check(mark("A.jpg") == nil, "hover: a selected photo keeps its own color alone")
            pane.collectionView.deselectAll(nil)
        }
        if let table = pane.outlineView, let row = (0..<table.numberOfRows).first(where: { !table.isRowSelected($0) && !table.visibleRect.intersection(table.rect(ofRow: $0)).isEmpty }) {
            let area = table.rect(ofRow: row), found = guide.find(in: window, at: table.convert(NSPoint(x: area.midX, y: area.midY), to: nil))
            check(found?.view is NSTableRowView && found?.line == nil, "hover: a folder of the sidebar gets a veil", describe(found?.view))
        } else {
            note("        hover: the sidebar has no folder on show")
        }
        checkMarks(of: window, "grid", least: 1)

        // One mark at a time, which goes with what it is on
        func veils() -> [NSView] { every(root(of: window)).filter { $0 is HoverVeil } }
        guide.show(mark("A.jpg"))
        guide.show(mark("A.jpg"))
        check(veils().count == 1 && veils().first?.superview === item("A.jpg")?.view, "hover: the photo under the pointer has one mark", "\(veils().count)")
        guide.show(mark("B.jpg"))
        await wait(0.4)
        check(veils().count == 1 && veils().first?.superview === item("B.jpg")?.view && veils().first?.alphaValue == 1, "hover: the next photo takes it over", "\(veils().count)")
        if let view = item("B.jpg")?.view { check(guide.find(in: window, at: view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)) == guide.mark, "hover: the mark takes no click") }
        await open("B.jpg", in: pane)
        checkMarks(of: window, "viewer", least: 1, notIn: pane.outlineView)
        if let table = pane.outlineView {
            let area = table.convert(table.visibleRect.intersection(table.bounds), to: nil)
            check(guide.find(in: window, at: NSPoint(x: area.midX, y: area.maxY - 12)) == nil, "hover: the sidebar does not answer under the image")
        }
        await closeImage(pane)
        guide.show(mark("C.jpg"))
        pane.collectionView.reloadData()
        await wait(0.6)
        check(veils().allSatisfy { $0.superview === guide.mark?.view }, "hover: a thumbnail made again does not keep an old mark", "\(veils().count)")
        guide.isOn = false
        await wait(0.4)
        check(veils().isEmpty && guide.mark == nil, "hover: turned off, no mark is left")
        guide.isOn = true
    }

    // MARK: The title bar

    /// The strip along the top of the window is where the pointer brings the bar back: the real one
    /// must not be there by chance.
    static func keepOffPointer(_ window: NSWindow) {
        guard let area = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        let size = NSSize(width: min(1300, area.width), height: min(760, area.height - 220)), pointer = NSEvent.mouseLocation.y
        let top = pointer > area.maxY - 180 ? area.maxY - 200 : area.maxY
        window.setFrame(NSRect(x: area.minX + 40, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    /// Over an image it always hides, but for the three buttons of macOS; over the thumbnails with its
    /// option. It comes back to a pointer that rests at the top, in a split view and with more tabs too.
    private static func titleBar(_ pane: ViewController) async {
        guard let window = pane.view.window, let controller = window.windowController as? WindowController else { return check(false, "bar: the window is there") }
        // What was chosen when there was a menu with three choices
        let name = folder.deletingLastPathComponent().appendingPathComponent("bar-preferences").path
        if let defaults = UserDefaults(suiteName: name) {
            check(!ToolbarHiding.stored(in: defaults), "bar: before any choice it stays over the thumbnails")
            defaults.set(true, forKey: ToolbarHiding.key)
            check(ToolbarHiding.stored(in: defaults), "bar: with the option on it hides there too")
            for (choice, isOn) in [("never", false), ("viewer", false), ("always", true)] {
                defaults.set(!isOn, forKey: ToolbarHiding.key)
                defaults.set(choice, forKey: ToolbarHiding.oldKey)
                check(ToolbarHiding.stored(in: defaults) == isOn, "bar: who had chosen '\(choice)' in the menu has the option \(isOn ? "on" : "off")")
            }
            defaults.removePersistentDomain(forName: name)
        } else {
            check(false, "bar: preferences of its own")
        }

        let putBack = keeping([ToolbarHiding.key, ToolbarHiding.oldKey]), chosen = ToolbarHiding.isOn, frame = window.frame
        let place = makeFolder("Bar", photos: ["A.jpg", "B.jpg"])
        keepOffPointer(window)
        await show(place, in: pane, files: 2)
        let size = window.frame
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
        func state(hidden: Bool, buttonsStay: Bool = false, _ moment: String) {
            check(controller.hidesTitleBar == hidden && controller.isTitleBarHidden == hidden && controller.isTitleBarShown == !hidden && window.frame == size,
                  "bar: \(hidden ? "hidden" : "on show") \(moment)", "hides \(controller.hidesTitleBar), hidden \(controller.isTitleBarHidden), frame \(window.frame), pointer \(NSEvent.mouseLocation)")
            let seen = buttons.filter { window.standardWindowButton($0).map { !$0.isHiddenOrHasHiddenAncestor } ?? false }.count
            let veils = controller.paneViewControllers.flatMap { [$0.mainScrollView, $0.outlineScrollView] }.flatMap { $0?.topVeils ?? [] }
            check(veils.allSatisfy { $0.isHidden == hidden }, "bar: \(hidden ? "nothing" : "what macOS puts there") over the top of what scrolls \(moment)", "\(veils.filter(\.isHidden).count) of \(veils.count) hidden")
            check(controller.showsWindowButtonsAlone == buttonsStay && seen == (hidden && !buttonsStay ? 0 : 3),
                  "bar: \(hidden && !buttonsStay ? "without" : "with") the three buttons of macOS \(moment)", "\(seen) on show")
        }
        func has(_ identifier: NSToolbarItem.Identifier) -> Bool { window.toolbar?.items.contains { $0.itemIdentifier == identifier } == true }
        func items() -> String { window.toolbar?.items.map(\.itemIdentifier.rawValue).joined(separator: ", ") ?? "none" }
        let ofFolder: [NSToolbarItem.Identifier] = [.sidebar, .favorites, .goBack, .goForward]
        for isOn in [false, true] {
            let choice = isOn ? "on" : "off"
            ToolbarHiding.isOn = isOn
            await wait(0.5)
            state(hidden: isOn, "over the thumbnails with the option \(choice)")
            picture(root(of: window), "bar-grid-\(choice)", themes: [.aqua])
            await open("A.jpg", in: pane)
            state(hidden: true, buttonsStay: true, "over an image with the option \(choice)")
            picture(root(of: window), "bar-viewer-\(choice)", themes: [.aqua])
            check(has(.pathControl) && has(.editPath) && has(.rotateR) && !has(.windowTitle) && !ofFolder.contains(where: has), "bar: over an image it has the path, and not the buttons about folders", items())
            let image = pane.largeImageView.convert(pane.largeImageView.bounds, to: nil)
            check(abs(image.maxY - window.frame.height) < 1, "bar: with the option \(choice) the image has the whole window", "top at \(image.maxY) of \(window.frame.height)")
            if let next = key(124, String(UnicodeScalar(NSRightArrowFunctionKey)!), [.function, .numericPad], in: window) { _ = pane.KeyShortcutManager(event: next) }
            await wait(1)
            state(hidden: true, buttonsStay: true, "over the next image with the option \(choice)")
            window.setFrame(size.insetBy(dx: 60, dy: 20), display: true)
            await wait(0.3)
            window.setFrame(size, display: true)
            await wait(0.3)
            state(hidden: true, buttonsStay: true, "after the window changes its size")
            await closeImage(pane)
            state(hidden: isOn, "back to the thumbnails with the option \(choice)")
            check(has(.viewToggle) && !has(.rotateR) && ofFolder.allSatisfy(has), "bar: with the option \(choice) its buttons are those of the thumbnails", items())
        }

        // The pointer that rests at the top edge brings it back: here the window goes to the pointer
        for isImage in [false, true] {
            let moment = isImage ? "over an image" : "over the thumbnails"
            if isImage { await open("A.jpg", in: pane) }
            let pointer = NSEvent.mouseLocation
            guard let area = window.screen?.visibleFrame, pointer.y < area.maxY - 12 else {
                note("        bar: the pointer is in the menu bar, its return \(moment) is not checked")
                continue
            }
            window.setFrameOrigin(NSPoint(x: pointer.x - window.frame.width / 2, y: pointer.y + 12 - window.frame.height))
            controller.updateTitleBar()
            await wait(0.4)
            let isEarly = controller.isTitleBarShown
            await wait(0.7)
            if NSEvent.mouseLocation == pointer {
                check(!isEarly, "bar: \(moment) a pointer that has just arrived at the top edge brings nothing back")
                check(controller.isTitleBarShown && controller.hidesTitleBar, "bar: \(moment) one that rests there brings it back", "window \(window.frame), pointer \(pointer)")
                picture(root(of: window), "bar-back-\(isImage ? "viewer" : "grid")", themes: [.aqua])
            } else {
                note("        bar: the pointer moved, its return \(moment) is not checked")
            }
            keepOffPointer(window)
            controller.updateTitleBar()
            check(controller.isTitleBarHidden && controller.showsWindowButtonsAlone == isImage, "bar: \(moment) away from there it hides again")
        }
        await closeImage(pane)

        // Two panes: the bar has the buttons of the one in use, and hides when both are on an image
        keepOffPointer(window)
        ToolbarHiding.isOn = false
        await wait(0.4)
        pane.splitPane(direction: .right, folder: place.absoluteString)
        await wait(3) { controller.paneViewControllers.count == 2 }
        if let other = controller.paneViewControllers.first(where: { $0 !== pane }) {
            await wait(6) { names(other).count == 2 }
            await wait(1)
            state(hidden: false, "over two panes of thumbnails")
            await open("A.jpg", in: pane)
            state(hidden: false, "with an image in one pane of two")
            await open("B.jpg", in: other)
            state(hidden: true, buttonsStay: true, "with an image in both panes")
            await closeImage(other)
            state(hidden: false, "when a pane goes back to the thumbnails")
            (window.contentViewController as? PaneContainerViewController)?.closePane(other)
            await wait(3) { controller.paneViewControllers.count == 1 }
            await wait(0.6)
            state(hidden: true, buttonsStay: true, "when the pane left is on an image")
        } else {
            check(false, "bar: the view is split")
        }
        await closeImage(pane)

        // One that waits for its image is not on screen yet: a picture of it cannot be taken
        let waiting = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        waiting.isReleasedWhenClosed = false
        check(waiting.contentView.map { captureSnapshot(of: $0) == nil } == true, "bar: no picture of a window that is not on screen yet")

        // A window made with the option on, and a pane added to it
        ToolbarHiding.isOn = true
        if let fresh = (NSApp.delegate as? AppDelegate)?.createNewWindow(place.absoluteString), let its = fresh.mainViewController, let made = fresh.window {
            keepOffPointer(made)
            await wait(6) { names(its).count == 2 }
            await wait(1)
            its.splitPane(direction: .right, folder: place.absoluteString)
            await wait(3) { fresh.paneViewControllers.count == 2 }
            await wait(1.5)
            let veils = fresh.paneViewControllers.flatMap { [$0.mainScrollView, $0.outlineScrollView] }.flatMap { $0?.topVeils ?? [] }
            if #available(macOS 26.0, *) { check(!veils.isEmpty, "bar: a new window has what macOS puts over the top of what scrolls") }
            check(fresh.isTitleBarHidden && veils.allSatisfy(\.isHidden), "bar: in a new window with two panes it is hidden too", "\(veils.filter(\.isHidden).count) of \(veils.count), bar hidden \(fresh.isTitleBarHidden)")
            made.close()
            await wait(0.5)
        } else {
            check(false, "bar: a new window")
        }
        ToolbarHiding.isOn = false
        await wait(0.4)

        // Two tabs, each with its own bar: what one does must not change the size of the other
        keepOffPointer(window)
        if let tab = (NSApp.delegate as? AppDelegate)?.createNewWindow(place.absoluteString, useCreateWindowShowDelay: true), let behind = tab.window, let its = tab.mainViewController {
            behind.setFrame(window.frame, display: false)
            window.addTabbedWindow(behind, ordered: .above)
            window.tabGroup?.selectedWindow = behind
            await wait(6) { names(its).count == 2 }
            await wait(0.6)
            let tall = window.frame.size
            func both(_ moment: String) {
                check(window.frame.size == tall && behind.frame.size == tall, "bar: two tabs keep their size \(moment)", "\(window.frame.size) and \(behind.frame.size), before \(tall)")
            }
            await open("A.jpg", in: its)
            both("with an image in the second")
            check(tab.isTitleBarHidden && !controller.hidesTitleBar, "bar: it hides in the tab with the image alone")
            window.tabGroup?.selectedWindow = window
            await wait(0.6)
            both("back to the first")
            check(controller.isTitleBarShown, "bar: on show in the tab with the thumbnails")
            for isOn in [true, false, true, false] {
                ToolbarHiding.isOn = isOn
                await wait(0.5)
                both("with the option \(isOn ? "on" : "off")")
            }
            window.tabGroup?.selectedWindow = behind
            await wait(0.6)
            both("on the second again")
            check(tab.isTitleBarHidden && tab.showsWindowButtonsAlone, "bar: still hidden in the tab with the image", "shown \(tab.isTitleBarShown), three buttons alone \(tab.showsWindowButtonsAlone)")
            behind.close()
            await wait(0.6)
        } else {
            check(false, "bar: a second tab opens")
        }
        ToolbarHiding.isOn = chosen
        putBack()
        window.setFrame(frame, display: true)
        await wait(0.4)
    }

    /// In the middle of the window, not of the room between the buttons.
    private static func title(_ pane: ViewController) async {
        let room = NSRect(x: 0, y: 0, width: 600, height: 20)
        func placed(_ width: CGFloat, around center: CGFloat) -> NSRect { ToolbarTitle.place(width: width, height: 16, center: center, in: room) }
        check(placed(200, around: 300) == NSRect(x: 200, y: 2, width: 200, height: 16), "title: it stands around the center of the window", "\(placed(200, around: 300))")
        check(placed(200, around: 40).minX == 0 && placed(200, around: 580).maxX == 600, "title: next to a button it moves aside")
        check(placed(900, around: 300) == NSRect(x: 0, y: 2, width: 600, height: 16), "title: a long one takes all the room", "\(placed(900, around: 300))")

        guard let window = pane.view.window, let controller = window.windowController as? WindowController else { return check(false, "title: the window is there") }
        let putBack = keeping([ToolbarHiding.key, ToolbarHiding.oldKey]), chosen = ToolbarHiding.isOn, frame = window.frame
        let path = "isWindowTitleUseFullPath", usesPath = pane.publicVar.profile.getValue(forKey: path)
        ToolbarHiding.isOn = false
        pane.publicVar.profile.setValue(forKey: path, value: "false")
        let long = String(repeating: "A long name ", count: 19) + "end"
        let place = makeFolder("Title", photos: ["Short.jpg"], folders: [long])
        await show(place, in: pane, files: 2)
        controller.updateToolbarSync()
        func shownTitle() -> ToolbarTitle? { window.toolbar?.items.first { $0.itemIdentifier == .windowTitle }?.view as? ToolbarTitle }
        func middle() -> CGFloat { shownTitle().map { $0.convert($0.label.frame, to: nil).midX } ?? -1 }
        func isInTheMiddle(_ moment: String) async {
            for width in [1000, 1301, 1600] as [CGFloat] {
                window.setFrame(NSRect(x: frame.minX, y: frame.minY, width: width, height: 800), display: true)
                await wait(0.5)
                check(abs(middle() - window.frame.width / 2) <= 1 && shownTitle()?.toolTip == nil, "title: \(moment) it is in the middle of a window \(Int(width)) points wide", "\(middle())")
            }
        }
        await isInTheMiddle("over the thumbnails")
        picture(root(of: window), "title-grid")
        if let title = shownTitle() {
            check(title.label.frame.width >= title.label.intrinsicContentSize.width * 1.02 + 4, "title: it has room for the heavier text that macOS draws in a toolbar",
                  "\(title.label.frame.width) for \(title.label.intrinsicContentSize.width)")
        }
        await show(place.appendingPathComponent(long), in: pane, files: 0)
        controller.updateToolbarSync()
        await wait(0.4)
        if let title = shownTitle() {
            check(title.label.frame.width <= title.bounds.width && title.label.stringValue.contains("A long name") && title.toolTip == title.label.stringValue
                    && (title.label.attributedStringValue.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)?.lineBreakMode == .byTruncatingHead,
                  "title: one longer than its room is cut at the start, and its tooltip has it whole", "\(title.label.frame) in \(title.bounds), tooltip of \(title.toolTip?.count ?? 0) characters")
            let middle = NSPoint(x: title.label.frame.midX, y: title.label.frame.midY)
            check(title.hitTest(title.convert(middle, to: title.superview)) === title, "title: the pointer finds one that is cut, so its tooltip can come")
        } else {
            check(false, "title: it is in the toolbar")
        }
        picture(root(of: window), "title-long", themes: [.aqua])
        pane.publicVar.profile.setValue(forKey: path, value: usesPath)
        ToolbarHiding.isOn = chosen
        putBack()
        window.setFrame(frame, display: true)
        controller.updateToolbarSync()
        await wait(0.4)
    }

    // MARK: The field for a path

    /// What the keys do in the field of Go to Folder, where it opens, and where it leads.
    private static func pathField(_ pane: ViewController) async {
        guard let window = pane.view.window, let controller = window.windowController as? WindowController else { return check(false, "path: the window is there") }
        let base = makeFolder("Paths", photos: ["Photo.jpg"], folders: ["Viaggi", "Vini", ".Vault", "Viaggi/Roma", "Viaggi/Rovigo"])
        try? Data("A note".utf8).write(to: base.appendingPathComponent("Vini/note.txt"))
        let trips = base.appendingPathComponent("Viaggi").path, wines = base.appendingPathComponent("Vini").path

        let items = BatchConvert.everyItem(of: NSApp.mainMenu).filter { $0.keyEquivalent.lowercased() == "g" && $0.keyEquivalentModifierMask.contains(.command) }
        check(items.count == 1 && items.first?.action == #selector(AppDelegate.gotoFolder(_:)) && items.first?.keyEquivalentModifierMask == [.command] && items.first?.keyEquivalent == "g",
              "path: Command-G is on Go to Folder alone", items.map(\.title).joined(separator: ", "))

        let key = "isWindowTitleUseFullPath", usesPath = pane.publicVar.profile.getValue(forKey: key), frame = window.frame
        let putBack = keeping([GoToHistory.key, ToolbarHiding.key, ToolbarHiding.oldKey]), chosen = ToolbarHiding.isOn
        ToolbarHiding.isOn = false
        UserDefaults.standard.removeObject(forKey: GoToHistory.key)
        pane.publicVar.profile.setValue(forKey: key, value: "true")
        keepOffPointer(window)
        await show(base, in: pane, files: 3)
        controller.updateToolbarSync()
        await wait(0.6)
        let bar = window.toolbar?.items.map(\.itemIdentifier) ?? []
        check(bar.firstIndex(of: .editPath) == bar.firstIndex(of: .pathControl).map { $0 + 1 }, "path: the pencil is next to the path", bar.map(\.rawValue).joined(separator: ", "))
        let place = controller.pathOnScreen
        check(place != nil && window.frame.contains(place ?? .zero), "path: the toolbar has a path on show", "\(place ?? .zero)")

        final class Gone { var paths: [String] = [] }
        let gone = Gone()
        func open(inTheMiddle: Bool = false) -> GoToPanel {
            let panel = GoToPanel(folder: base.path, favorites: [], showsHidden: false) { gone.paths.append($0) }
            panel.alphaValue = 0
            panel.ignoresMouseEvents = true
            panel.show(over: window, at: inTheMiddle ? nil : place)
            return panel
        }
        func type(_ text: String, in panel: GoToPanel) {
            guard let editor = panel.field.currentEditor() as? NSTextView else { return check(false, "path: the field is being written in") }
            editor.selectAll(nil)
            editor.insertText(text, replacementRange: editor.selectedRange())
        }
        func press(_ command: Selector, in panel: GoToPanel) {
            guard let editor = panel.field.currentEditor() as? NSTextView else { return check(false, "path: the field is being written in") }
            _ = panel.control(panel.field, textView: editor, doCommandBy: command)
        }
        func names(_ paths: [String]) -> String { paths.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ") }

        var panel = open()
        await wait(0.4)
        check(GoToPanel.open === panel && panel.parent === window && panel.field.stringValue == FolderPath.short(base.path) && panel.frame.height == GoToPanel.fieldHeight,
              "path: the field opens with the folder on show, and no list", "\(panel.field.stringValue), \(panel.frame)")
        check(panel.field.currentEditor()?.selectedRange.length == (panel.field.stringValue as NSString).length, "path: the text is selected, to write over it")
        if let place = place { check(abs(panel.frame.midY - place.midY) <= 1 && panel.frame.minX <= place.minX && panel.frame.maxX > place.minX, "path: it is over the path of the toolbar", "\(panel.frame) over \(place)") }
        let top = panel.frame.maxY
        type(base.path + "/v", in: panel)
        await wait(3) { panel.paths.count == 2 }
        check(panel.paths == [trips, wines] && panel.list.selectedRow == 0 && !panel.caption.isHidden, "path: the folders that go on from the text, without the hidden one", names(panel.paths))
        check(panel.frame.maxY == top && panel.frame.height > GoToPanel.fieldHeight + 2 * GoToPanel.rowHeight, "path: the list opens below the field, which stays where it is", "\(panel.frame)")
        picture(panel.contentView, "path-list")
        press(#selector(NSResponder.moveDown(_:)), in: panel)
        press(#selector(NSResponder.moveDown(_:)), in: panel)
        let last = panel.list.selectedRow
        press(#selector(NSResponder.moveUp(_:)), in: panel)
        check(last == 1 && panel.list.selectedRow == 0 && panel.field.stringValue == base.path + "/v", "path: the arrows choose in the list and leave the text as it is", "\(last), then \(panel.list.selectedRow)")
        press(#selector(NSResponder.insertTab(_:)), in: panel)
        await wait(3) { panel.paths.count == 3 }
        check(panel.field.stringValue == FolderPath.short(trips) + "/" && names(panel.paths) == "Viaggi, Roma, Rovigo" && panel.list.selectedRow == 0,
              "path: Tab writes the folder and goes on inside it, with the folder itself first", "\(panel.field.stringValue): \(names(panel.paths))")
        type("nothing here has this name", in: panel)
        await wait(3) { panel.paths.isEmpty }
        check(panel.paths.isEmpty && !panel.caption.isHidden, "path: with no folder the list says so", panel.caption.stringValue)
        picture(panel.contentView, "path-none", themes: [.aqua])
        type("Vini", in: panel)
        await wait(3) { panel.paths.first == wines }
        press(#selector(NSResponder.insertNewline(_:)), in: panel)
        check(gone.paths == [wines] && !panel.isVisible && GoToPanel.open == nil && window.childWindows?.contains(panel) != true, "path: Return goes to the folder and closes the field", names(gone.paths))

        // A path that was copied, a file, the folder already on show
        panel = open()
        type("'" + trips + "/Roma'\n", in: panel)
        await wait(3) { panel.paths.first?.hasSuffix("Roma") == true }
        press(#selector(NSResponder.insertNewline(_:)), in: panel)
        check(gone.paths.last == trips + "/Roma", "path: a path pasted with its quotes works", names(gone.paths))
        panel = open()
        type(base.path + "/Photo.jpg", in: panel)
        press(#selector(NSResponder.insertNewline(_:)), in: panel)
        check(gone.paths.last == base.path + "/Photo.jpg" && !panel.isVisible, "path: Return doesn't wait for the list", names(gone.paths))
        let count = gone.paths.count
        panel = open()
        press(#selector(NSResponder.cancelOperation(_:)), in: panel)
        check(gone.paths.count == count && !panel.isVisible, "path: Esc closes it and goes nowhere")

        // With Command-G it is in the middle of the window, with room for its longest list
        if let room = window.screen?.visibleFrame {
            for low in [false, true] {
                if low { window.setFrameOrigin(NSPoint(x: window.frame.minX, y: room.minY)) }
                panel = open(inTheMiddle: true)
                let wanted = max(window.frame.midY, room.minY + 8 + GoToPanel.tallest - GoToPanel.fieldHeight / 2)
                check(abs(panel.frame.midX - window.frame.midX) <= 1 && abs(panel.frame.midY - wanted) <= 1, "path: Command-G opens it in the middle of the window\(low ? ", or higher for its list" : "")",
                      "\(panel.frame) over \(window.frame)")
                panel.close()
            }
            keepOffPointer(window)
        }

        // The last paths, before anything is typed
        GoToHistory.add(wines)
        GoToHistory.add(trips)
        GoToHistory.add(base.path)
        panel = open()
        await wait(3) { !panel.paths.isEmpty }
        check(panel.paths == [trips, wines] && panel.list.selectedRow == -1 && !panel.caption.isHidden, "path: before anything is typed there are the last paths, without the folder on show", names(panel.paths))
        picture(panel.contentView, "path-recent", themes: [.aqua])
        type("vi", in: panel)
        await wait(3) { panel.list.selectedRow == 0 }
        panel.clearButton.performClick(nil)
        await wait(3) { panel.list.selectedRow == -1 && panel.paths.count == 2 }
        check(panel.field.stringValue.isEmpty && panel.paths == [trips, wines] && panel.clearButton.isHidden, "path: the button empties the field and the last paths come back", names(panel.paths))
        panel.close()

        // Where it leads
        pane.goTo(trips)
        await wait(6) { InAppChecks.names(pane) == ["Roma", "Rovigo"] }
        check(InAppChecks.names(pane) == ["Roma", "Rovigo"] && GoToHistory.paths.first == trips, "path: a folder is shown, and is the first of the last paths", InAppChecks.names(pane).joined(separator: ", "))
        pane.goTo(base.path + "/Photo.jpg")
        await wait(6) { shown(pane) == "Photo.jpg" }
        check(shown(pane) == "Photo.jpg", "path: an image is opened", shown(pane))
        await wait(0.5)
        if let path = window.toolbar?.items.first(where: { $0.itemIdentifier == .pathControl })?.view.flatMap({ every($0).compactMap { $0 as? CustomPathControl }.first }) {
            let last = path.fullPathItems.last
            check(last?.title == "Photo.jpg" && last?.isFile == true && last?.myUrl == nil, "path: over an image it ends with its name", path.fullPathItems.map(\.title).joined(separator: " > "))
            check(path.fullPathItems.dropLast().last?.myUrl?.path == base.path, "path: and the folder before it goes back to the thumbnails")
        } else {
            check(false, "path: over an image the toolbar has it")
        }
        await wait(1)
        pane.goTo(wines + "/note.txt")
        await wait(6) { pane.largeImageView.isHidden && pane.fileDB.curFolder.contains("Vini") }
        check(pane.largeImageView.isHidden && pane.fileDB.curFolder.contains("Vini"), "path: a file that Nami can't open shows its folder", pane.fileDB.curFolder)
        check(CrumbsView.widths([100, 50, 80], in: 300) == [100, 50, 80] && CrumbsView.widths([100, 50, 80], in: 180) == [50, 50, 80], "path: a row too long cuts the longest folders first", "\(CrumbsView.widths([100, 50, 80], in: 180))")

        pane.publicVar.profile.setValue(forKey: key, value: usesPath)
        ToolbarHiding.isOn = chosen
        putBack()
        window.setFrame(frame, display: true)
        controller.updateToolbarSync()
        await wait(0.4)
    }

    // MARK: The Information window

    /// A photo with these fields.
    private static func makePhoto(at url: URL, exif: [CFString: Any], tiff: [CFString: Any], gps: [CFString: Any] = [:]) {
        guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent("Photo 1.jpg") as CFURL, nil),
              let target = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else { return check(false, "info: the photo is made") }
        CGImageDestinationAddImageFromSource(target, source, 0, [kCGImagePropertyExifDictionary: exif, kCGImagePropertyGPSDictionary: gps, kCGImagePropertyTIFFDictionary: tiff] as CFDictionary)
        check(CGImageDestinationFinalize(target), "info: the photo is made")
    }

    /// A photo with something to say about itself.
    private static func makeDetailedPhoto(at url: URL) {
        let exif: [CFString: Any] = [
            kCGImagePropertyExifDateTimeOriginal: "2026:05:04 10:20:30", kCGImagePropertyExifFNumber: 2.8, kCGImagePropertyExifExposureTime: 0.004, kCGImagePropertyExifISOSpeedRatings: [200],
            kCGImagePropertyExifFocalLength: 35, kCGImagePropertyExifFocalLenIn35mmFilm: 52, kCGImagePropertyExifLensModel: "Test lens 35 mm", kCGImagePropertyExifLensMake: "Test maker",
            kCGImagePropertyExifExposureProgram: 3, kCGImagePropertyExifMeteringMode: 5, kCGImagePropertyExifFlash: 16, kCGImagePropertyExifWhiteBalance: 0, kCGImagePropertyExifExposureBiasValue: 0.3,
            kCGImagePropertyExifSceneCaptureType: 0, kCGImagePropertyExifSharpness: 0, kCGImagePropertyExifSaturation: 0, kCGImagePropertyExifContrast: 0, kCGImagePropertyExifBodySerialNumber: "123456"
        ]
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 44.06, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 12.57, kCGImagePropertyGPSLongitudeRef: "E", kCGImagePropertyGPSAltitude: 12]
        let tiff: [CFString: Any] = [kCGImagePropertyTIFFMake: "Test maker", kCGImagePropertyTIFFModel: "Test camera", kCGImagePropertyTIFFSoftware: "Test program 1.0", kCGImagePropertyTIFFArtist: "Test author", kCGImagePropertyTIFFCopyright: "Test author"]
        makePhoto(at: url, exif: exif, tiff: tiff, gps: gps)
    }

    /// The fields a camera fills with spaces, zeros or 'unknown' have no row.
    private static func silentFields(in place: URL) {
        func labels(_ info: ScandaglioInfo) -> [String] {
            info.rows.map(\.label) + (info.extras ?? []).compactMap { if case .row(let row) = $0 { return row.label } else { return nil } }
        }
        func dump(_ info: ScandaglioInfo) -> String {
            (info.extras ?? []).compactMap { if case .block(_, let text) = $0 { return text } else { return nil } }.joined(separator: "\n")
        }
        let keys = ["Exif-FNumber", "Exif-ApertureValue", "Exif-FocalLenIn35mmFilm", "Exif-LensModel", "Exif-CameraModel", "Exif-CameraMaker", "Exif-Software", "Exif-Artist"]
        let names = keys.map { NSLocalizedString($0, comment: "") }
        let silent = place.appendingPathComponent("Silent.jpg"), detailed = place.appendingPathComponent("Detailed.jpg")
        makePhoto(at: silent, exif: [kCGImagePropertyExifFNumber: 0, kCGImagePropertyExifApertureValue: 0, kCGImagePropertyExifFocalLenIn35mmFilm: 0, kCGImagePropertyExifFocalLength: 0,
                                     kCGImagePropertyExifLensModel: "----", kCGImagePropertyExifLensMake: "      "],
                  tiff: [kCGImagePropertyTIFFMake: "Unknown", kCGImagePropertyTIFFModel: "        ", kCGImagePropertyTIFFSoftware: "      ", kCGImagePropertyTIFFArtist: "      "])
        let nothing = ScandaglioReader.read(url: silent, extended: true), something = ScandaglioReader.read(url: detailed, extended: true)
        check(!names.contains(where: labels(nothing).contains), "info: a field without information has no row", names.filter(labels(nothing).contains).joined(separator: ", "))
        check(!labels(nothing).contains(ScandaglioText.shot), "info: and neither has a focal length of zero")
        check(!dump(nothing).contains("Unknown") && !dump(nothing).contains("----") && dump(nothing).range(of: #":\s*"\s*""#, options: .regularExpression) == nil, "info: nor is it among the metadata", String(dump(nothing).prefix(600)))
        check(names.filter { $0 != names[1] }.allSatisfy(labels(something).contains), "info: the same fields with something in them have their row", names.filter { !labels(something).contains($0) }.joined(separator: ", "))
    }

    /// With the coordinates there are the two maps, with few fields and with every one; without them, none.
    private static func maps(of photo: URL) {
        let names = ScandaglioPlace.Map.allCases.map(\.name)
        func buttons(_ info: ScandaglioInfo, _ style: ScandaglioStyle) -> [NSButton] {
            let panel = ScandaglioPanel(style: style), theme = style == .window ? NSAppearance.Name.aqua : .darkAqua
            panel.appearance = NSAppearance(named: theme)
            panel.show(info)
            panel.setFrameSize(panel.fittingSize)
            panel.layoutSubtreeIfNeeded()
            if info.rows.contains(where: { $0.place != nil }) { picture(panel, "info-maps-\(info.name)-\(style)", themes: [theme]) }
            return every(panel).compactMap { $0 as? NSButton }.filter { names.contains($0.title) && !$0.isHiddenOrHasHiddenAncestor }
        }
        let place = ScandaglioPlace(latitude: 44.06, longitude: 12.57), info = ScandaglioReader.read(url: photo)
        check(names == ["Apple Maps", "Google Maps"] && info.rows.first { $0.label == ScandaglioText.coordinates }?.place == place && info.extras == nil, "info: the coordinates have their place", "\(info.rows.compactMap(\.place))")
        check(place?.url(in: .apple)?.absoluteString == "maps://?q=44.060000,12.570000"
                && place?.url(in: .google)?.absoluteString == "https://www.google.com/maps/search/?api=1&query=44.060000%2C12.570000", "info: the two maps get the coordinates")
        for style in [ScandaglioStyle.window, .overlay] {
            let found = buttons(info, style)
            check(found.map(\.title) == names && Set(found.map(\.frame.width)).count == 1 && found.allSatisfy { $0.target != nil && $0.action != nil && $0.isEnabled }, "info: the two maps are among the first fields (\(style))",
                  found.map { "\($0.title) \($0.frame)" }.joined(separator: ", "))
        }
        let nowhere = photo.deletingLastPathComponent().appendingPathComponent("Nowhere.jpg")
        makePhoto(at: nowhere, exif: [:], tiff: [:], gps: [kCGImagePropertyGPSLatitude: 0, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 0, kCGImagePropertyGPSLongitudeRef: "E"])
        for file in [nowhere, folder.appendingPathComponent("Photo 1.jpg")] {
            let info = ScandaglioReader.read(url: file, extended: true)
            check(!info.rows.map(\.label).contains(ScandaglioText.coordinates) && buttons(info, .window).isEmpty, "info: without coordinates there are no maps (\(file.lastPathComponent))")
        }

        // A video that knows its place, as those of a phone
        let video = photo.deletingLastPathComponent().appendingPathComponent("Place.mov")
        try? makeVideo(at: video, halves: true, place: "+44.0600+012.5700+010.000/")
        let filmed = ScandaglioReader.read(url: video)
        check(filmed.rows.compactMap(\.place) == [place].compactMap { $0 } && buttons(filmed, .window).count == 2, "info: a video with coordinates has them and the maps", filmed.rows.map { "\($0.label): \($0.value)" }.joined(separator: ", "))
        check(filmed.rows.contains { $0.label == ScandaglioText.altitude && $0.value.hasPrefix("10 ") }, "info: and its altitude")
    }

    /// It opens whole and with every field, inside the screen; by hand only its height changes.
    private static func information(_ pane: ViewController) async {
        guard let anchor = pane.view.window else { return check(false, "info: the window is there") }
        let file = makeFolder("Info").appendingPathComponent("Detailed.jpg"), overImages = ScandaglioPanel.isExtended
        makeDetailedPhoto(at: file)
        let info = ScandaglioReader.read(url: file, extended: true)
        check((info.extras?.count ?? 0) > 8, "info: the photo has the fields that were behind 'Show more fields'", "\(info.extras?.count ?? 0)")

        // The sample is 1500 x 1000, a ratio that has a name; one that has none has no row
        let labels = info.rows.map(\.label), odd = file.deletingLastPathComponent().appendingPathComponent("Odd.jpg")
        if let image = NSImage(contentsOf: file)?.cgImage(forProposedRect: nil, context: nil, hints: nil)?.cropping(to: CGRect(x: 0, y: 0, width: 1300, height: 1000)),
           let target = CGImageDestinationCreateWithURL(odd as CFURL, "public.jpeg" as CFString, 1, nil) {
            CGImageDestinationAddImage(target, image, nil)
            CGImageDestinationFinalize(target)
        }
        check(info.rows.first { $0.label == ScandaglioText.ratio }?.value == "3:2" && labels.firstIndex(of: ScandaglioText.ratio) == labels.firstIndex(of: ScandaglioText.pixels).map { $0 + 1 },
              "info: the aspect ratio is under the size in pixels", info.rows.prefix(5).map { "\($0.label): \($0.value)" }.joined(separator: ", "))
        let rows = ScandaglioReader.read(url: odd).rows
        check(rows.contains { $0.label == ScandaglioText.pixels } && !rows.contains { $0.label == ScandaglioText.ratio }, "info: 13:10 has no row", rows.map { "\($0.label): \($0.value)" }.joined(separator: ", "))
        silentFields(in: file.deletingLastPathComponent())
        maps(of: file)

        let window = ScandaglioWindowController.present(info, anchorWindow: anchor)
        await wait(0.5)
        guard let panel = every(window.contentView).compactMap({ $0 as? ScandaglioPanel }).first, let scroll = panel.enclosingScrollView, let area = window.screen?.visibleFrame
        else { return check(false, "info: the panel is in its window") }
        func button(_ title: String) -> NSButton? { every(panel).compactMap { $0 as? NSButton }.first { $0.title == title && !$0.isHiddenOrHasHiddenAncestor } }
        func isWhole() -> Bool { panel.frame.height - scroll.contentView.bounds.height <= 1 }
        let whole = window.frame
        check(button(ScandaglioText.showFewerFields) != nil && button(ScandaglioText.showMoreFields) == nil, "info: it opens with every field")
        check(area.contains(whole) && (isWhole() || whole.height >= area.height - 1), "info: it is as tall as the fields, or as the screen", "\(whole) in \(area), panel \(panel.frame.height)")
        check(window.styleMask.contains(.resizable) && window.contentMinSize.width == window.contentMaxSize.width && window.contentMinSize.height <= 160, "info: by hand the height changes and the width doesn't",
              "from \(window.contentMinSize) to \(window.contentMaxSize)")
        picture(window.contentView, "info-whole")
        checkMarks(of: window, "Information", least: 1)

        window.setContentSize(NSSize(width: window.contentMinSize.width, height: 200))
        await wait(0.3)
        check(!isWhole() && scroll.hasVerticalScroller && abs(scroll.contentView.bounds.width - panel.frame.width) < 20, "info: lower, it scrolls", "\(scroll.contentView.bounds.size), panel \(panel.frame.size)")
        picture(window.contentView, "info-low", themes: [.aqua])
        window.setContentSize(window.contentMaxSize)
        await wait(0.3)

        button(ScandaglioText.showFewerFields)?.performClick(nil)
        await wait(0.5)
        check(window.frame.height < whole.height && abs(window.frame.maxY - whole.maxY) <= 1 && isWhole() && button(ScandaglioText.showMoreFields) != nil, "info: with fewer fields it is lower, its top stays", "\(whole.height) to \(window.frame.height)")
        check(ScandaglioPanel.isExtended == overImages, "info: the panel over the images keeps its own choice")
        let other = ScandaglioWindowController.present(info, anchorWindow: anchor)
        await wait(0.5)
        check(abs(other.frame.height - whole.height) <= 1 && other.frame.origin != window.frame.origin, "info: the next window has every field again", "\(other.frame)")
        button(ScandaglioText.showMoreFields)?.performClick(nil)
        await wait(0.5)
        check(abs(window.frame.height - whole.height) <= 1 && area.contains(window.frame), "info: and so has the first one, asked for them", "\(window.frame)")
        window.close()
        // An invisible window gets no keys: this is what macOS calls for Esc when no view takes it
        other.cancelOperation(nil)
        check(!other.isVisible, "info: Esc closes it")
        other.close()
    }

    // MARK: The arrows of a video

    /// Playing, the arrows are of the video: ten seconds and the volume. Still, they are those of an
    /// image, and with Shift they are of the video again.
    private static func videoArrows(_ pane: ViewController) async {
        let large = pane.largeImageView!, putBack = keeping(["videoVolume"]), volume = globalVar.videoVolume
        await show(makeFolder("Arrows", photos: ["A.jpg", "Z.jpg"], videos: ["Clip.mp4"]), in: pane, files: 3)
        let left: (UInt16, Int) = (123, NSLeftArrowFunctionKey), right: (UInt16, Int) = (124, NSRightArrowFunctionKey)
        let down: (UInt16, Int) = (125, NSDownArrowFunctionKey), up: (UInt16, Int) = (126, NSUpArrowFunctionKey)
        // The same key twice in a tenth of a second counts once
        func press(_ arrow: (code: UInt16, character: Int), _ modifiers: NSEvent.ModifierFlags = []) async {
            await wait(0.15)
            if let event = key(arrow.code, String(UnicodeScalar(arrow.character)!), modifiers.union([.function, .numericPad]), in: pane.view.window) { _ = pane.KeyShortcutManager(event: event) }
        }
        func press(_ code: UInt16, _ character: String) async {
            await wait(0.15)
            if let event = key(code, character, in: pane.view.window) { _ = pane.KeyShortcutManager(event: event) }
        }
        func time() -> Double { large.queuePlayer.map { CMTimeGetSeconds($0.currentTime()) } ?? -1 }
        func level() -> Int { Int(((large.queuePlayer?.volume ?? 0) * 10).rounded()) }
        func isAt(_ seconds: Double) async -> Bool { await wait(2) { abs(time() - seconds) < 0.7 } }
        /// From the start, so slow that the time almost stands still.
        func play() async {
            await wait(3) { large.isVideoPlaying }
            large.queuePlayer?.rate = 0.02
            large.queuePlayer?.volume = 0.5
            await large.queuePlayer?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }

        await open("Clip.mp4", in: pane)
        await play()
        check(large.isVideoPlaying && time() < 0.7, "arrows: the video plays from its start", "\(time()) s")
        await press(right)
        var isThere = await isAt(10)
        check(isThere && shown(pane) == "Clip.mp4", "arrows: playing, right goes ten seconds on", "\(time()) s, \(shown(pane))")
        await press(left)
        isThere = await isAt(0)
        check(isThere && shown(pane) == "Clip.mp4", "arrows: playing, left goes ten seconds back", "\(time()) s, \(shown(pane))")
        await press(up)
        let louder = level()
        await press(down)
        await press(down)
        check(louder == 6 && level() == 4 && shown(pane) == "Clip.mp4", "arrows: playing, up and down are the volume", "\(louder), then \(level())")
        let width = large.imageView.frame.width
        await press(24, "=")
        check(level() == 5 && large.imageView.frame.width == width, "arrows: playing, + is the volume", "\(level())")
        await press(right, .command)
        await wait(1.2)
        check(shown(pane) == "Z.jpg", "arrows: playing, with Command they go to the last file", shown(pane))
        await press(left)
        await wait(1.2)
        check(shown(pane) == "Clip.mp4", "arrows: on an image left is the file before", shown(pane))

        await play()
        await press(49, " ")
        await wait(1) { !large.isVideoPlaying }
        check(!large.isVideoPlaying && shown(pane) == "Clip.mp4", "arrows: Space pauses the video")
        await press(right, .shift)
        isThere = await isAt(10)
        check(isThere && shown(pane) == "Clip.mp4" && !large.isVideoPlaying, "arrows: still, with Shift they go through the video", "\(time()) s")
        await press(up, .shift)
        check(level() == 6 && shown(pane) == "Clip.mp4", "arrows: still, with Shift they are the volume", "\(level())")
        await press(24, "=")
        check(level() == 6 && large.imageView.frame.width > width, "arrows: still, + zooms as on an image", "\(width) to \(large.imageView.frame.width)")
        await press(27, "-")
        check(level() == 6 && abs(large.imageView.frame.width - width) < 2, "arrows: and - zooms back", "\(large.imageView.frame.width)")
        await press(right)
        await wait(1.2)
        check(shown(pane) == "Z.jpg", "arrows: still, right is the next file", shown(pane))
        for (arrow, name, words) in [(left, "A.jpg", "left"), (up, "A.jpg", "up"), (down, "Z.jpg", "down")] {
            await open("Clip.mp4", in: pane)
            await play()
            large.pauseVideo()
            large.queuePlayer?.rate = 0
            await press(arrow)
            await wait(1.2)
            check(shown(pane) == name, "arrows: still, \(words) is the \(name == "A.jpg" ? "file before" : "next file")", shown(pane))
        }
        await closeImage(pane)
        globalVar.videoVolume = volume
        putBack()
    }

    // MARK: Alerts

    /// In the middle of the screen in use, before anybody sees them.
    private static func alerts() {
        guard let screen = WindowPlacement.screenInUse else { return check(false, "alerts: there is a screen") }
        func isInTheMiddle(_ frame: NSRect) -> Bool { abs(frame.midX - screen.frame.midX) <= 1 && abs(frame.midY - screen.frame.midY) <= 1 }
        let alert = NSAlert()
        alert.messageText = "A question that nobody sees"
        alert.informativeText = "It is there to be measured."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let window = alert.window
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        final class Seen { var first: NSRect?, last = NSRect.zero }
        let seen = Seen()
        // As the question about what is deleted: the icon and the title in the middle
        alert.centerIconAndTitle()
        // Where it is at the moment it comes on screen
        let watch = window.observe(\.isVisible, options: [.new]) { window, _ in if window.isVisible, seen.first == nil { seen.first = window.frame } }
        let timer = Timer(timeInterval: 0.3, repeats: false) { _ in
            MainActor.assumeIsolated {
                seen.last = window.frame
                let inside = window.contentView?.bounds ?? .zero, parts = window.contentView?.subviews ?? []
                let icon = parts.first { $0 is NSImageView }, title = parts.compactMap { $0 as? NSTextField }.first { $0.stringValue == alert.messageText }
                check(icon.map { abs($0.frame.midX - inside.midX) <= 1 } == true && title?.alignment == .center && title.map { abs($0.frame.midX - inside.midX) <= 1 } == true,
                      "alerts: an icon and a title in the middle stay there on screen", "\(icon?.frame ?? .zero), \(title?.frame ?? .zero) in \(inside)")
                checkMarks(of: window, "alert", least: 2)
                NSApp.abortModal()
            }
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        _ = alert.runModal()
        window.orderOut(nil)
        watch.invalidate()
        check(isInTheMiddle(seen.last), "alerts: a question is in the middle of the screen", "\(seen.last) in \(screen.frame)")
        check(seen.first.map(isInTheMiddle) ?? true, "alerts: it comes there at once", "\(seen.first ?? .zero)")

        let panel = RenameDialog(original: "Photo 1.jpg", subject: .file).makePanel()
        WindowPlacement.putInTheMiddle(panel)
        check(isInTheMiddle(panel.frame), "alerts: and so is Rename", "\(panel.frame)")
        panel.close()
        let tall = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: screen.visibleFrame.height - 40), styleMask: [.titled], backing: .buffered, defer: true)
        tall.isReleasedWhenClosed = false
        WindowPlacement.putInTheMiddle(tall)
        check(screen.visibleFrame.contains(tall.frame), "alerts: one almost as tall as the screen is clear of the menu bar and of the Dock", "\(tall.frame) in \(screen.visibleFrame)")
        tall.close()
    }

    // MARK: The menu bar of the converter

    /// With the converter in front the menu bar has Nami, Window and Help; the keys of the others go on working.
    private static func converterMenus(_ pane: ViewController) async {
        guard let bar = NSApp.mainMenu, let browser = pane.view.window else { return check(false, "menus: the menu bar is there") }
        func shownMenus() -> [String] { bar.items.filter { !$0.isHidden }.map { $0.submenu?.title ?? $0.title } }
        func isShort() -> Bool {
            let left = bar.items.filter { !$0.isHidden }
            return left.count == 3 && left.first === bar.items.first && left.contains { $0.submenu === NSApp.windowsMenu } && left.contains { $0.submenu === NSApp.helpMenu }
        }
        func come(_ window: NSWindow) async {
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
            await wait(0.3)
        }
        check(NSApp.windowsMenu != nil && NSApp.helpMenu != nil, "menus: macOS knows which are Window and Help")
        let before = shownMenus(), putBack = keeping([BatchConvert.recipeKey])
        BatchConvert.shared.show()
        await wait(0.6)
        guard let controller = NSApp.windows.filter(\.isVisible).compactMap({ $0.windowController as? NamiConvertWindowController }).first, let conversion = controller.window
        else { return check(false, "menus: the converter opens") }
        await asKeyWindow(conversion) {
            await come(conversion)
            check(isShort(), "menus: with the converter in front there are Nami, Window and Help", shownMenus().joined(separator: ", "))
            // The Help menu has a window of its own for the field that searches, which takes the keys
            let search = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            search.isReleasedWhenClosed = false
            await asKeyWindow(search) { await come(search) }
            check(isShort(), "menus: they stay so while the Help menu is open", shownMenus().joined(separator: ", "))
            check(root(of: conversion)?.trackingAreas.contains { $0.owner === HoverGuide.shared } == false, "menus: the converter keeps its own answers to the pointer")
            controller.model.panel = .resize
            @MainActor func field() -> NSTextField? { every(conversion.contentView).compactMap { $0 as? NSTextField }.first { $0.isEditable && !$0.isHiddenOrHasHiddenAncestor && $0.stringValue.count > 2 } }
            await wait(4) { field() != nil }
            if let field = field(), conversion.makeFirstResponder(field), let editor = field.currentEditor() {
                editor.selectedRange = NSRange(location: 0, length: 0)
                let isTaken = key(0, "a", .command, in: conversion).map { NSApp.mainMenu?.performKeyEquivalent(with: $0) == true } == true
                check(isTaken && editor.selectedRange.length == (field.stringValue as NSString).length, "menus: Command-A still selects the text of a field", "\(editor.selectedRange) of '\(field.stringValue)'")
                conversion.makeFirstResponder(nil)
            } else {
                check(false, "menus: the converter has a field to write in")
            }
        }
        await asKeyWindow(browser) {
            await come(browser)
            check(shownMenus() == before, "menus: with a browser window in front they are all back", shownMenus().joined(separator: ", "))
        }
        await asKeyWindow(conversion) {
            await come(conversion)
            check(isShort(), "menus: and fewer again with the converter", shownMenus().joined(separator: ", "))
            conversion.close()
            await wait(0.4)
        }
        check(shownMenus() == before && !BatchConvert.shared.isWindowOpen, "menus: once the converter is closed they are all back", shownMenus().joined(separator: ", "))
        putBack()
    }
}
