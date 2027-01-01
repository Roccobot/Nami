//
//  InAppAnnotateChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks File > Edit/Annotate...: what the item, its keys, the context menus and
//  the pencil of the status bar open and refuse, the menu bar with the editor in front, the Edit menu,
//  the copies it writes beside an original that stays as it is, and the question about unsaved work.
//  What the editor draws is checked by the tests of Packages/NamiAnnotate.
//

import Cocoa
import NamiAnnotateCore
import NamiAnnotateUI
import NamiConvertCore
import NamiConvertUI

extension InAppChecks {

    /// The checks of this file, by the name that the option --only gives them.
    static let annotateParts: [(name: String, run: (ViewController) async -> Void)] = [("annotate", annotate)]

    private static func editors() -> [AnnotateWindowController] {
        NSApp.windows.filter(\.isVisible).compactMap { $0.windowController as? AnnotateWindowController }
    }

    /// The same as `withKeyWindow`, with the main window too: the menus act on that one.
    static func withFrontWindow(_ window: NSWindow, _ body: () -> Void) {
        guard let method = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.mainWindow)) else { return body() }
        let answer: @convention(block) (NSApplication) -> NSWindow? = { _ in window }
        let kept = method_setImplementation(method, imp_implementationWithBlock(answer))
        defer { method_setImplementation(method, kept) }
        withKeyWindow(window, body)
    }

    private static func annotate(_ pane: ViewController) async {
        guard let browser = pane.view.window, let bar = NSApp.mainMenu else { return check(false, "annotate: the window is there") }
        let putBack = keeping(["Annotate.folder", "Annotate.format", "Annotate.webpLossless", "Annotate.webpQuality"]), isItalian = Bundle.main.preferredLocalizations.first == "it"
        let place = makeFolder("Sketches", photos: ["A.jpg", "B.jpg"], videos: ["Clip.mp4"])
        await show(place, in: pane, files: 3)
        func url(_ name: String) -> URL { place.appendingPathComponent(name) }
        func choose(_ wanted: [String]) { pane.collectionView.selectionIndexPaths = Set(wanted.compactMap { names(pane).firstIndex(of: $0) }.map { IndexPath(item: $0, section: 0) }) }

        // The item and its keys
        let item = BatchConvert.everyItem(of: bar).first { $0.action == #selector(Annotate.editSelection(_:)) }
        check(item?.title == (isItalian ? "Modifica/Annota…" : "Edit/Annotate…"), "annotate: the item is in the menu", item?.title ?? "no item")
        let above = item.flatMap { found in found.menu.flatMap { $0.item(at: $0.index(of: found) - 1) } }
        check(above?.action == #selector(BatchConvert.convertSelection(_:)), "annotate: right below Convert...", above?.title ?? "nothing above")
        let sameKeys = BatchConvert.everyItem(of: bar).filter { $0.keyEquivalent == "e" && $0.keyEquivalentModifierMask == [.command] }
        check(sameKeys.count == 1 && sameKeys.first === item, "annotate: Command-E is of this item alone", sameKeys.map(\.title).joined(separator: ", "))
        func pressKeys() { withFrontWindow(browser) { _ = key(14, "e", .command, in: browser).map { bar.performKeyEquivalent(with: $0) } } }

        // What it refuses
        let notice = isItalian ? "Seleziona o visualizza una sola immagine per modificarla" : "Select or open a single image to edit it"
        func isNoticeShown() -> Bool { every(browser.contentView).contains { ($0 as? NSTextField)?.stringValue == notice } }
        choose(["Clip.mp4"])
        pressKeys()
        await wait(0.5)
        check(editors().isEmpty && !isNoticeShown(), "annotate: on a video the keys do nothing")
        choose([])
        pressKeys()
        await wait(0.5)
        check(editors().isEmpty && !isNoticeShown(), "annotate: nor without a selection")
        choose(["A.jpg", "B.jpg"])
        pressKeys()
        await wait(1, until: isNoticeShown)
        check(editors().isEmpty && isNoticeShown(), "annotate: with two images a notice says what to do")
        check(Annotate.shared.contextMenuItem(for: [url("A.jpg")])?.isEnabled == true, "annotate: the context menu has it for an image")
        check(Annotate.shared.contextMenuItem(for: [url("A.jpg"), url("B.jpg")]) == nil && Annotate.shared.contextMenuItem(for: [url("Clip.mp4")]) == nil && Annotate.shared.contextMenuItem(for: [place]) == nil,
              "annotate: and not for two, for a video or for a folder")

        // The window
        func shownMenus() -> [String] { bar.items.filter { !$0.isHidden }.map { $0.submenu?.title ?? $0.title } }
        let menus = shownMenus(), original = try? Data(contentsOf: url("A.jpg")), dates = try? FileManager.default.attributesOfItem(atPath: url("A.jpg").path)[.modificationDate] as? Date
        choose(["A.jpg"])
        pressKeys()
        await wait(8) { editors().first?.session.state == .ready }
        guard let controller = editors().first, let window = controller.window, let editor = controller.session.editor else { return check(false, "annotate: the window opens") }
        await wait(0.5)
        check(editors().count == 1 && controller.session.url.lastPathComponent == "A.jpg" && controller.session.state == .ready, "annotate: one image selected, and its window opens", "\(controller.session.state)")
        check(window.tabGroup.map { $0.windows.count == 1 } ?? true, "annotate: it is no panel of the browser")
        pressKeys()
        await wait(0.5)
        check(editors().count == 1, "annotate: asked again, the same window")
        check(!controller.hasUnsavedWork && Annotate.shared.canQuit, "annotate: nothing to save yet")

        func come(_ window: NSWindow) async {
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
            await wait(0.3)
        }
        var others: [String] = []
        await asKeyWindow(window) {
            await come(window)
            let left = bar.items.filter { !$0.isHidden }
            others = shownMenus()
            check(left.count == 4 && left.contains { $0.submenu === NSApp.windowsMenu } && left.contains { $0.submenu === NSApp.helpMenu }, "annotate: with the editor in front there are Nami, Edit, Window and Help", others.joined(separator: ", "))
            let travel = left.compactMap(\.submenu).flatMap(\.items).filter { ["undo:", "redo:"].contains($0.action.map(NSStringFromSelector) ?? "") && !$0.isHidden }
            check(travel.count == 2, "annotate: Edit has Undo and Redo", travel.map(\.title).joined(separator: ", "))

            // A mark, and the Edit menu of Nami on it
            @MainActor func can(_ action: Selector) -> Bool { Annotate.shared.validates(action) == true }
            check(!can(#selector(AppDelegate.editDelete(_:))), "annotate: nothing is selected, nothing can be deleted")
            editor.pick(.rectangle)
            editor.press(at: CGPoint(x: 0.2, y: 0.2))
            editor.drag(to: CGPoint(x: 0.5, y: 0.4))
            editor.drag(to: CGPoint(x: 0.6, y: 0.5))
            editor.release()
            check(editor.marks.count == 1 && controller.hasUnsavedWork && !Annotate.shared.canQuit, "annotate: a shape is drawn, and there is work to save", "\(editor.marks.count)")
            check(can(#selector(AppDelegate.editDelete(_:))) && can(NSSelectorFromString("undo:")) && !can(NSSelectorFromString("redo:")), "annotate: Delete and Undo have something to do")
            let listed = names(pane)
            (NSApp.delegate as? AppDelegate)?.editDelete(NSMenuItem())
            await wait(0.4)
            check(editor.marks.isEmpty && names(pane) == listed && FileManager.default.fileExists(atPath: url("A.jpg").path), "annotate: Delete takes the shape away, and not the file behind", "\(editor.marks.count); \(names(pane).joined(separator: ", "))")
            controller.run(.undo)
            check(editor.marks.count == 1, "annotate: Undo brings it back")
        }
        picture(window.contentView, "annotate")

        // The copies
        func save(_ name: String, _ format: EditedFormat) async -> Error? {
            var answer: Error?, isDone = false
            controller.session.save(to: url(name), format: format) { answer = $0; isDone = true }
            await wait(20) { isDone }
            check(isDone, "annotate: the copy \(name) has an answer")
            return answer
        }
        for (name, format, type) in [("A copy.png", EditedFormat.png, "public.png"), ("A copy.webp", .webp(lossless: false, quality: 80), "org.webmproject.webp")] {
            let problem = await save(name, format)
            let source = CGImageSourceCreateWithURL(url(name) as CFURL, nil), image = source.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }, size = controller.session.source?.pixelSize ?? .zero
            check(problem == nil && source.flatMap(CGImageSourceGetType) as String? == type && image.map { CGSize(width: $0.width, height: $0.height) } == size,
                  "annotate: \(name) is written, as large as the original", "\(problem.map { "\($0)" } ?? "no error"), \(image?.width ?? 0) x \(image?.height ?? 0)")
        }
        check(!controller.hasUnsavedWork && controller.session.copy?.url.lastPathComponent == "A copy.webp", "annotate: the work is saved, and Save updates the last copy")
        let refused = await save("A.jpg", .png)
        check(refused as? EditedImageError == .wouldReplaceOriginal, "annotate: the original is refused as a destination", "\(refused.map { "\($0)" } ?? "no error")")
        let now = try? FileManager.default.attributesOfItem(atPath: url("A.jpg").path)[.modificationDate] as? Date
        check(original != nil && (try? Data(contentsOf: url("A.jpg"))) == original && now == dates, "annotate: the original has the same bytes and the same date")
        await wait(6) { names(pane).count == 5 }
        check(names(pane).count == 5, "annotate: the copies appear among the thumbnails", names(pane).joined(separator: ", "))

        // The question before the work is lost
        editor.chooseAll()
        editor.nudge(20, 0)
        editor.settle()
        check(controller.hasUnsavedWork, "annotate: a shape that moves is work to save again")
        for (button, goes) in [(isItalian ? "Annulla" : "Cancel", false), (isItalian ? "Non salvare" : "Don't save", true)] {
            var answer: Bool?
            Annotate.shared.review { answer = $0 }
            window.attachedSheet?.alphaValue = 0
            await wait(3) { window.attachedSheet != nil || answer != nil }
            guard let sheet = window.attachedSheet else { check(false, "annotate: a question comes before the work is lost"); continue }
            sheet.alphaValue = 0
            let buttons = every(sheet.contentView).compactMap { $0 as? NSButton }.filter { !$0.title.isEmpty }
            check(buttons.count == 3 && answer == nil, "annotate: a question comes before the work is lost", buttons.map(\.title).joined(separator: ", "))
            guard let chosen = buttons.first(where: { $0.title == button }) else { check(false, "annotate: the question has \(button)"); continue }
            chosen.performClick(nil)
            await wait(3) { answer != nil }
            await wait(0.5)
            check(answer == goes && editors().isEmpty == goes, "annotate: \(button) \(goes ? "closes the window" : "goes back to it")", "\(answer.map { "\($0)" } ?? "no answer"), windows \(editors().count)")
        }
        await asKeyWindow(browser) { await come(browser) }
        check(shownMenus() == menus && !Annotate.shared.isWindowOpen, "annotate: once the editor is closed the menus are all back", shownMenus().joined(separator: ", "))

        // From the viewer
        await open("B.jpg", in: pane)
        pane.imageStatusBar?.annotateButton.performClick(nil)
        await wait(8) { editors().first?.session.state == .ready }
        check(editors().first?.session.url.lastPathComponent == "B.jpg", "annotate: the pencil of the status bar opens the image on show", editors().first?.session.url.lastPathComponent ?? "no window")
        editors().forEach { $0.window?.close() }
        await wait(0.5)
        pressKeys()
        await wait(8) { editors().first?.session.state == .ready }
        check(editors().first?.session.url.lastPathComponent == "B.jpg", "annotate: and so do the keys", editors().first?.session.url.lastPathComponent ?? "no window")
        editors().forEach { $0.window?.close() }
        await wait(0.5)
        check(!Annotate.shared.isWindowOpen, "annotate: a window without work closes at once")
        await asKeyWindow(browser) { await come(browser) }
        await closeImage(pane)
        await show(folder, in: pane, files: (try? FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") }.count) ?? 0)
        putBack()
    }
}
