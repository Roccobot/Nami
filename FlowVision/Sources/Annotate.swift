//
//  Annotate.swift
//  Nami
//
//  File > Edit/Annotate... (Command-E), the same item of the context menus and the pencil in the
//  status bar of the viewer: the window of NamiAnnotate (Packages/NamiAnnotate), which draws on one
//  image and saves a copy of it. Every image has a window of its own: asked again, that one comes to
//  the front with the work in progress. The originals are never written. The general settings of the
//  converter (metadata, location, dates) hold for these copies too.
//

import Cocoa
import NamiAnnotateCore
import NamiAnnotateUI
import NamiConvertCore
import NamiConvertUI

@MainActor
final class Annotate: NSObject {
    static let shared = Annotate()

    /// The windows on screen or in the Dock.
    private var controllers: [AnnotateWindowController] = []
    /// The looks the person has saved: the same in every window.
    private lazy var shelf = StyleShelf()
    /// Nami is asking about the work in the windows before it quits: a window that closes then quits nothing.
    private var isReviewing = false

    static var menuTitle: String {
        NSLocalizedString("Edit/Annotate…", comment: "File menu and context menus: opens the window that edits and annotates one image")
    }

    /// Command-E.
    static let menuKey = "e"
    static let menuKeyModifiers: NSEvent.ModifierFlags = [.command]

    var isWindowOpen: Bool { !controllers.isEmpty }

    /// One of these windows, or a sheet or a popover of it.
    func owns(_ window: NSWindow) -> Bool { controller(of: window) != nil }

    /// One of these windows is the one taking the keys.
    var isWindowKey: Bool { NSApp.keyWindow.map(owns) ?? false }

    private func controller(of window: NSWindow) -> AnnotateWindowController? {
        controllers.first { c in
            guard let own = c.window else { return false }
            return window === own || window.sheetParent === own || window.parent === own
        }
    }

    // MARK: - Menus

    /// File > Edit/Annotate... (Command-E), right below Convert...: to be called after
    /// BatchConvert.installMenuItem(). The item targets this object, which leaves it always enabled:
    /// with more than one file selected it says what to do.
    func installMenuItem() {
        let items = BatchConvert.everyItem(of: NSApp.mainMenu)
        guard let convert = items.first(where: { $0.action == #selector(BatchConvert.convertSelection(_:)) }), let menu = convert.menu else { return }
        // The storyboard still has the Find menu of the Xcode template, hidden, where 'Use Selection
        // for Find' has these keys: AppKit leaves a second item with the keys of another without any.
        for other in items where other.keyEquivalent == Self.menuKey && other.keyEquivalentModifierMask == Self.menuKeyModifiers {
            other.keyEquivalent = ""
        }
        let item = NSMenuItem(title: Self.menuTitle, action: #selector(editSelection(_:)), keyEquivalent: Self.menuKey)
        item.keyEquivalentModifierMask = Self.menuKeyModifiers
        item.target = self
        menu.insertItem(item, at: menu.index(of: convert) + 1)
    }

    /// The item of a context menu for these files, or nil when they are not a single image.
    func contextMenuItem(for urls: [URL]) -> NSMenuItem? {
        let urls = BatchConvert.resolvingAliases(urls)
        guard urls.count == 1, Self.canEdit(urls[0]) else { return nil }
        let item = NSMenuItem(title: Self.menuTitle, action: #selector(editRepresentedFile(_:)), keyEquivalent: Self.menuKey)
        item.keyEquivalentModifierMask = Self.menuKeyModifiers
        item.target = self
        item.representedObject = urls
        return item
    }

    /// Everything the converter reads, and not a folder or a video.
    static func canEdit(_ url: URL) -> Bool { !url.hasDirectoryPath && isConvertibleImage(url) }

    /// The selection of the browser window in front, or the file its viewer shows.
    @objc func editSelection(_ sender: Any?) {
        open(for: getMainViewController()?.publicVar.selectedUrls() ?? [])
    }

    @objc private func editRepresentedFile(_ sender: NSMenuItem) { open(for: sender.representedObject as? [URL] ?? []) }

    /// Opens the window of one image. More than one file is answered with a notice; a video, a folder
    /// and an empty selection with nothing.
    func open(for urls: [URL]) {
        guard urls.count <= 1 else {
            return Toast.shared.show(NSLocalizedString("Select or open a single image to edit it", comment: "Short notice: Edit/Annotate was asked with more than one file selected"),
                                     symbol: "photo")
        }
        guard let url = BatchConvert.resolvingAliases(urls).first, Self.canEdit(url) else { return }
        show(url)
    }

    // MARK: - Windows

    private func show(_ url: URL) {
        let place = Self.place(url)
        let controller = controllers.first { Self.place($0.session.url) == place } ?? makeController(url)
        if controller.window?.isMiniaturized == true { controller.window?.deminiaturize(nil) }
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private static func place(_ url: URL) -> String { url.standardizedFileURL.resolvingSymlinksInPath().path }

    private func makeController(_ url: URL) -> AnnotateWindowController {
        prepare()
        // One engine for the whole app: its limits on memory hold for what is edited too.
        let session = AnnotateSession(url: url, converter: BatchConvert.shared.converter, general: { BatchConvert.shared.store.general }, shelf: shelf)
        let controller = AnnotateWindowController(session: session)
        controller.onClose = { [weak self, weak controller] in
            guard let self = self, let controller = controller else { return }
            self.windowClosed(controller)
        }
        controllers.append(controller)
        return controller
    }

    /// What Nami lends the editor, so that an image behaves as in the viewer.
    private func prepare() {
        MenuFocus.shared.start()
        ConverterLooks.makeGround = { ConverterGround(frame: .zero) }
        AnnotateHost.sharpensPixels = { ViewerOptions.sharpensPixels }
        AnnotateHost.usesLogicalPixels = { ViewerOptions.usesLogicalPixels }
        AnnotateHost.directed = { MouseOptions.directed($0, of: $1 ? .wheel : .magicMouse) }
        AnnotateHost.notify = { text, symbol in Toast.shared.show(text, symbol: symbol) }
    }

    private func windowClosed(_ controller: AnnotateWindowController) {
        // The window is still closing: its controller goes once it has finished.
        DispatchQueue.main.async { withExtendedLifetime(controller) {} }
        controllers.removeAll { $0 === controller }
        MenuFocus.shared.update()
        // These windows count as windows of Nami for 'quit when the last window closes'.
        guard !isReviewing, !isWindowOpen, !BatchConvert.shared.isWindowOpen, globalVar.windowNum == 0, globalVar.terminateAfterLastWindowClosed else { return }
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    // MARK: - Quit

    /// Nothing would be lost by quitting now.
    var canQuit: Bool { !controllers.contains { $0.hasUnsavedWork } }

    /// Asks about the work of each window, one after the other, and closes the ones that have had
    /// their answer. True when all of them have; false as soon as the person goes back.
    func review(_ answer: @escaping (Bool) -> Void) {
        guard let next = controllers.first(where: { $0.hasUnsavedWork }) else {
            isReviewing = false
            return answer(true)
        }
        isReviewing = true
        if next.window?.isMiniaturized == true { next.window?.deminiaturize(nil) }
        next.window?.makeKeyAndOrderFront(nil)
        next.askToClose { [weak self, weak next] canClose in
            guard let self = self, canClose else {
                self?.isReviewing = false
                return answer(false)
            }
            next?.window?.close()
            // The sheet of this window goes before the next one comes.
            DispatchQueue.main.async { self.review(answer) }
        }
    }

    /// The answer of Nami to a request to quit: the work of these windows first, then `then`, which
    /// is the answer of the rest of the app.
    func shouldTerminate(then: @escaping () -> NSApplication.TerminateReply) -> NSApplication.TerminateReply {
        guard !canQuit else { return then() }
        guard !isReviewing else { return .terminateCancel }
        review { canQuit in
            guard canQuit else { return NSApp.reply(toApplicationShouldTerminate: false) }
            switch then() {
            case .terminateNow: NSApp.reply(toApplicationShouldTerminate: true)
            case .terminateCancel: NSApp.reply(toApplicationShouldTerminate: false)
            // The rest of the app answers by itself.
            default: break
            }
        }
        return .terminateLater
    }

    // MARK: - Edit menu

    /// The commands of the Edit menu of Nami go to its AppDelegate: with one of these windows in
    /// front they are for it. True when the command has been taken.
    func takes(_ action: Selector?) -> Bool {
        guard let controller = NSApp.keyWindow.flatMap(controller(of:)), let command = Self.command(action) else { return false }
        controller.run(command)
        return true
    }

    /// Whether an item of the Edit menu is enabled; nil when it is not for these windows.
    func validates(_ action: Selector?) -> Bool? {
        guard let controller = NSApp.keyWindow.flatMap(controller(of:)), let command = Self.command(action) else { return nil }
        return controller.can(command)
    }

    private static func command(_ action: Selector?) -> EditCommand? {
        switch action {
        case #selector(AppDelegate.editCut(_:)): return .cut
        case #selector(AppDelegate.editCopy(_:)): return .copy
        case #selector(AppDelegate.editPaste(_:)): return .paste
        case #selector(AppDelegate.editDelete(_:)): return .delete
        default: return EditCommand(action)
        }
    }
}

// MARK: - The menu bar

/// The menu bar has what concerns the window in front. With the conversion window: Nami, Window and
/// Help. With a window of Edit/Annotate also the Edit menu, with Undo and Redo, which the browser does
/// not have. The menus out of sight still have their keys.
@MainActor
final class MenuFocus {
    static let shared = MenuFocus()

    private enum Front { case browser, converter, editor }
    private var front = Front.browser
    private var hidden: [NSMenuItem] = []
    private var shown: [NSMenuItem] = []
    private var watch: NSObjectProtocol?

    /// Follows the window in front from the first time one of these windows opens. A panel for the
    /// files or for the colors, which is no part of any window, and Nami in the background change
    /// nothing. Neither does a window that is never the main one: the Help menu has one for its search
    /// field, and it takes the keys as soon as the menu opens.
    func start() {
        guard watch == nil else { return }
        watch = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] notification in
            let window = notification.object as? NSWindow
            MainActor.assumeIsolated {
                guard let self = self, let window = window, !(window is NSSavePanel), !(window is NSColorPanel),
                      window.canBecomeMain || BatchConvert.shared.owns(window) || Annotate.shared.owns(window) else { return }
                self.update(for: window)
            }
        }
    }

    /// Back from another app, the window that takes the keys says so before NSApp knows it.
    func update(for window: NSWindow? = NSApp.keyWindow) {
        let now: Front = window.map(Annotate.shared.owns) == true ? .editor
            : BatchConvert.shared.isWindowOpen && window.map(BatchConvert.shared.owns) == true ? .converter : .browser
        guard now != front, let bar = NSApp.mainMenu else { return }
        front = now
        hidden.forEach { $0.isHidden = false }
        shown.forEach { $0.isHidden = true }
        hidden = []
        shown = []
        guard now != .browser else { return }
        let travel = ["undo:", "redo:"].map { NSSelectorFromString($0) }
        let edit = bar.items.first { item in item.submenu?.items.contains { $0.action.map(travel.contains) ?? false } ?? false }
        hidden = bar.items.dropFirst().filter {
            !$0.isHidden && $0.submenu !== NSApp.windowsMenu && $0.submenu !== NSApp.helpMenu && !(now == .editor && $0 === edit)
        }
        hidden.forEach { $0.isHidden = true }
        guard now == .editor else { return }
        shown = edit?.submenu?.items.filter { $0.isHidden && ($0.action.map(travel.contains) ?? false) } ?? []
        shown.forEach { $0.isHidden = false }
    }
}
