//
//  BatchConvert.swift
//  Nami
//
//  File > Convert Images... (Control-Command-C) and the same item of the context menus: the
//  window of NamiConvert (Packages/NamiConvert), which converts images in batches through an
//  ordered chain of actions. Nami has one such window: asked again, it comes to the front and
//  takes the files selected then. The chain and the output settings in use when the window
//  closes are the ones the next window opens with. How Nami uses the module is in
//  docs/Convert.md.
//

import Cocoa
import Combine
import NamiConvertCore
import NamiConvertUI

@MainActor
final class BatchConvert: NSObject {
    static let shared = BatchConvert()

    /// The chain of actions and the output settings left by the last window, as the JSON of a preset.
    static let recipeKey = "NamiConvert.lastRecipe"

    /// One engine for the whole app: its limits on memory and on files at a time hold for
    /// everything Nami converts.
    private lazy var converter = NamiConverter()
    private var controller: NamiConvertWindowController?
    /// The window is on screen or in the Dock. A window closed while its batch is being stopped
    /// keeps its controller until the files in progress are finished.
    private(set) var isWindowOpen = false
    private var batchEnd: AnyCancellable?
    private var quitAfterBatch: AnyCancellable?

    /// A batch is running, or its files in progress are being finished after a stop.
    var isConverting: Bool { controller?.isConverting ?? false }

    static var menuTitle: String {
        NSLocalizedString("Convert Images…", comment: "File menu and context menus: opens the batch conversion window on the selected files")
    }

    /// Control-Command-C, in the family of the keys of the other items Nami adds to the menus.
    static let menuKey = "c"
    static let menuKeyModifiers: NSEvent.ModifierFlags = [.control, .command]

    // MARK: - Menus

    /// File > Convert Images... (Control-Command-C), right above Print. The item targets this
    /// object, which leaves it always enabled: AppDelegate disables its own items when no
    /// browser window is main, and the window also opens empty, to take files dragged onto it.
    func installMenuItem() {
        let items = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
        guard let printItem = items.first(where: { $0.action == #selector(AppDelegate.filePrint(_:)) }),
              let menu = printItem.menu else { return }
        // The storyboard still has the Format menu of the Xcode template, hidden, where Copy Ruler
        // has these keys: AppKit leaves a second item with the keys of another without any.
        for other in Self.everyItem(of: NSApp.mainMenu) where other.keyEquivalent == Self.menuKey && other.keyEquivalentModifierMask == Self.menuKeyModifiers {
            other.keyEquivalent = ""
        }
        let item = NSMenuItem(title: Self.menuTitle, action: #selector(convertSelection(_:)), keyEquivalent: Self.menuKey)
        item.keyEquivalentModifierMask = Self.menuKeyModifiers
        item.target = self
        menu.insertItem(item, at: menu.index(of: printItem))
    }

    /// The items of a menu and of its submenus, at every depth.
    static func everyItem(of menu: NSMenu?) -> [NSMenuItem] {
        (menu?.items ?? []).flatMap { [$0] + everyItem(of: $0.submenu) }
    }

    /// The item of a context menu for these files and folders, or nil when none of them is a
    /// folder or an image the converter takes. It is dimmed while a batch is running, when the
    /// list of the window can't change.
    func contextMenuItem(for urls: [URL]) -> NSMenuItem? {
        guard urls.contains(where: { $0.hasDirectoryPath || isConvertibleImage($0) }) else { return nil }
        let item = NSMenuItem(title: Self.menuTitle, action: #selector(convertRepresentedFiles(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = urls
        item.isEnabled = !isConverting
        return item
    }

    /// The selection of the browser window in front, or the file its viewer shows.
    @objc func convertSelection(_ sender: Any?) {
        show(adding: getMainViewController()?.publicVar.selectedUrls() ?? [])
    }

    @objc private func convertRepresentedFiles(_ sender: NSMenuItem) {
        show(adding: sender.representedObject as? [URL] ?? [])
    }

    // MARK: - Window

    /// Opens the window on these files and folders, or brings it to the front and adds them to
    /// its list. The files of a batch that has ended leave the list first: what the person
    /// selects now is what the next batch converts. While a batch is running the list stays as
    /// it is.
    func show(adding urls: [URL] = []) {
        let controller = self.controller ?? makeController()
        isWindowOpen = true
        batchEnd = nil
        let model = controller.model
        if !urls.isEmpty && !model.isRunning {
            if model.summary != nil { model.removeAllInputs() }
            model.tab = .input
            model.add(urls)
        }
        if controller.window?.isMiniaturized == true { controller.window?.deminiaturize(nil) }
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func makeController() -> NamiConvertWindowController {
        let controller = NamiConvertWindowController(urls: [], recipe: Self.savedRecipe(), converter: converter)
        controller.onClose = { [weak self] in self?.windowClosed() }
        self.controller = controller
        return controller
    }

    private func windowClosed() {
        guard let controller = controller else { return }
        isWindowOpen = false
        saveRecipe()
        if controller.isConverting {
            // Closing stops the batch: the controller stays until the files in progress are
            // finished, so that quitting waits for them and the window, asked again, shows them.
            batchEnd = controller.model.$isRunning.filter { !$0 }.first().sink { [weak self] _ in
                // The new value is published before the model takes it.
                DispatchQueue.main.async { self?.releaseClosedWindow() }
            }
        } else {
            releaseClosedWindow()
        }
        // The window counts as one of Nami's for 'quit when the last window closes'
        // (WindowController.windowWillClose leaves Nami open while it is on screen).
        if globalVar.windowNum == 0 && globalVar.terminateAfterLastWindowClosed {
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    private func releaseClosedWindow() {
        batchEnd = nil
        guard !isWindowOpen, !isConverting else { return }
        controller = nil
    }

    // MARK: - Last recipe

    private static func savedRecipe() -> Recipe {
        guard let data = UserDefaults.standard.data(forKey: recipeKey),
              let recipe = try? Recipe(jsonData: data) else { return Recipe() }
        return recipe
    }

    /// Keeps the chain of actions and the output settings of the window for the next one. Called
    /// when the window closes and when Nami quits.
    func saveRecipe() {
        guard let recipe = controller?.model.recipe, let data = try? recipe.jsonData() else { return }
        UserDefaults.standard.set(data, forKey: Self.recipeKey)
    }

    // MARK: - Quit

    /// The answer of Nami to a request to quit. With a batch running it asks first; after a yes
    /// the files in progress are finished, then Nami quits: a file is never left half written.
    func shouldTerminate() -> NSApplication.TerminateReply {
        guard let controller = controller, controller.isConverting else { return .terminateNow }
        if !controller.model.isStopping {
            let alert = NSAlert()
            alert.messageText = NSLocalizedString("Stop the conversion and quit Nami?", comment: "Question when Nami is asked to quit while a batch conversion is running")
            alert.informativeText = NSLocalizedString("The files in progress will be finished. The others won't be converted.", comment: "Detail of the question asked when Nami quits while a batch conversion is running")
            // The answer that changes nothing is the default one.
            alert.addButton(withTitle: NSLocalizedString("Keep Converting", comment: "Button: Nami stays open and the batch conversion goes on"))
            alert.addButton(withTitle: NSLocalizedString("Stop and Quit", comment: "Button: stops the batch conversion, then quits Nami"))
            guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
            // The batch may have ended while the question was on screen.
            guard controller.isConverting else { return .terminateNow }
            controller.model.stop()
        }
        quitAfterBatch = controller.model.$isRunning.filter { !$0 }.first().sink { _ in
            DispatchQueue.main.async { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        return .terminateLater
    }
}
