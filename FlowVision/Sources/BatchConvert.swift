//
//  BatchConvert.swift
//  Nami
//
//  File > Convert... (Command-U) and the same item of the context menus: the
//  window of NamiConvert (Packages/NamiConvert), which converts images in batches through a
//  resize and an ordered chain of actions. Nami has one such window: asked again, it comes to the
//  front and takes the files selected then. The parameters in use when the window closes are the
//  ones the next window opens with. The general settings of the converter and its profiles are in
//  the File Conversion tab of the settings of Nami. How Nami uses the module is in docs/Convert.md.
//

import Cocoa
import Combine
import NamiConvertCore
import NamiConvertUI

@MainActor
final class BatchConvert: NSObject {
    static let shared = BatchConvert()

    /// The parameters left by the last window, as the JSON of a recipe.
    static let recipeKey = "NamiConvert.lastRecipe"

    /// One engine for the whole app: its limits on memory and on files at a time hold for
    /// everything Nami converts. Vector files are drawn the way the viewer draws them.
    private lazy var converter = NamiConverter(options: .init(vectorRasterizer: BatchConvert.drawVector))

    /// Opens the settings of Nami on the pane of the converter. Set at launch.
    var openConverterSettings: (() -> Void)?

    /// The general settings and the profiles of the converter. The general settings that the
    /// last window kept in its recipe, when they had no place of their own, pass to it once.
    var store: ConverterStore {
        ConverterStore.shared.adoptGeneral(of: Self.savedRecipe().output)
        return .shared
    }
    private var controller: NamiConvertWindowController?
    /// The window is on screen or in the Dock. A window closed while its batch is being stopped
    /// keeps its controller until the files in progress are finished.
    private(set) var isWindowOpen = false
    private var batchEnd: AnyCancellable?
    private var quitAfterBatch: AnyCancellable?

    /// A batch is running, or its files in progress are being finished after a stop.
    var isConverting: Bool { controller?.isConverting ?? false }

    /// The conversion window, or a sheet or a popover of it.
    func owns(_ window: NSWindow) -> Bool {
        guard let own = controller?.window else { return false }
        return window === own || window.sheetParent === own || window.parent === own
    }

    /// The conversion window is the one taking the keys.
    var isWindowKey: Bool { NSApp.keyWindow.map(owns) ?? false }

    /// The menus of the menu bar that are out of sight while the conversion window is in front.
    private var hiddenMenus: [NSMenuItem] = []
    private var keyWindowWatch: NSObjectProtocol?

    static var menuTitle: String {
        NSLocalizedString("Convert…", comment: "File menu and context menus: opens the batch conversion window on the selected files")
    }

    /// Command-U.
    static let menuKey = "u"
    static let menuKeyModifiers: NSEvent.ModifierFlags = [.command]

    // MARK: - Menus

    /// File > Convert... (Command-U), right above Print. The item targets this
    /// object, which leaves it always enabled: AppDelegate disables its own items when no
    /// browser window is main, and the window also opens empty, to take files dragged onto it.
    func installMenuItem() {
        let items = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
        guard let printItem = items.first(where: { $0.action == #selector(AppDelegate.filePrint(_:)) }),
              let menu = printItem.menu else { return }
        // The storyboard still has the Format menu of the Xcode template, hidden, where Underline
        // has these keys: AppKit leaves a second item with the keys of another without any.
        for other in Self.everyItem(of: NSApp.mainMenu) where other.keyEquivalent == Self.menuKey && other.keyEquivalentModifierMask == Self.menuKeyModifiers {
            other.keyEquivalent = ""
        }
        let item = NSMenuItem(title: Self.menuTitle, action: #selector(convertSelection(_:)), keyEquivalent: Self.menuKey)
        item.keyEquivalentModifierMask = Self.menuKeyModifiers
        item.target = self
        menu.insertItem(item, at: menu.index(of: printItem))
    }

    /// With the conversion window in front the menu bar has what concerns it: Nami, Window and Help.
    /// The other menus are for the browser. Their keys still work, so a text field keeps copy and paste.
    private func updateMenuBar() {
        guard let bar = NSApp.mainMenu else { return }
        if isWindowOpen && isWindowKey {
            guard hiddenMenus.isEmpty else { return }
            hiddenMenus = bar.items.dropFirst().filter { !$0.isHidden && $0.submenu !== NSApp.windowsMenu && $0.submenu !== NSApp.helpMenu }
            hiddenMenus.forEach { $0.isHidden = true }
        } else {
            hiddenMenus.forEach { $0.isHidden = false }
            hiddenMenus = []
        }
    }

    /// Follows the window in front from the first time the conversion window opens. A panel for the
    /// files, which is no part of any window, and Nami in the background change nothing.
    private func watchKeyWindow() {
        guard keyWindowWatch == nil else { return }
        keyWindowWatch = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] notification in
            let isPanel = notification.object is NSSavePanel
            MainActor.assumeIsolated { if !isPanel { self?.updateMenuBar() } }
        }
    }

    /// The items of a menu and of its submenus, at every depth.
    static func everyItem(of menu: NSMenu?) -> [NSMenuItem] {
        (menu?.items ?? []).flatMap { [$0] + everyItem(of: $0.submenu) }
    }

    /// The item of a context menu for these files and folders, or nil when none of them is a
    /// folder or an image the converter takes. It is dimmed while a batch is running, when the
    /// list of the window can't change.
    func contextMenuItem(for urls: [URL]) -> NSMenuItem? {
        let urls = Self.resolvingAliases(urls)
        guard Self.hasSomethingToConvert(urls) else { return nil }
        let item = NSMenuItem(title: Self.menuTitle, action: #selector(convertRepresentedFiles(_:)), keyEquivalent: Self.menuKey)
        item.keyEquivalentModifierMask = Self.menuKeyModifiers
        item.target = self
        item.representedObject = urls
        item.isEnabled = !isConverting
        return item
    }

    /// Gives the items of a context menu their target, as the browser and the viewer do once
    /// their menu is built, and leaves the conversion item its own.
    static func setTarget(_ target: AnyObject, forItemsOf menu: NSMenu) {
        for item in menu.items where item.target !== shared { item.target = target }
    }

    /// One of these is a folder or an image the converter takes.
    private static func hasSomethingToConvert(_ urls: [URL]) -> Bool {
        urls.contains { $0.hasDirectoryPath || isConvertibleImage($0) }
    }

    /// A Finder alias stands for the file or the folder it points to, as in the browser of Nami.
    /// It stays as it is when it can't be read without downloading it from iCloud, mounting a
    /// disk or asking the person. Symbolic links are left to the converter.
    static func resolvingAliases(_ urls: [URL]) -> [URL] {
        urls.map { url in
            guard let values = try? url.resourceValues(forKeys: [.isAliasFileKey, .isSymbolicLinkKey]),
                  values.isAliasFile == true, values.isSymbolicLink != true,
                  ICloudScanContext.fileContentAvailable(at: url),
                  let target = try? URL(resolvingAliasFileAt: url, options: [.withoutUI, .withoutMounting]) else { return url }
            return target
        }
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
    /// its list. A new window opens on its options; one already open shows the list with the files
    /// that come in. The files of a batch that took the whole list leave it first: what the person
    /// selects now is what the next batch converts. They stay, with their results, when the
    /// selection has nothing to convert. While a batch is running the list stays as it is.
    func show(adding urls: [URL] = []) {
        let wasOpen = isWindowOpen
        let controller = self.controller ?? makeController()
        isWindowOpen = true
        batchEnd = nil
        let model = controller.model
        let urls = Self.resolvingAliases(urls)
        let keepsResults = model.summary != nil && !Self.hasSomethingToConvert(urls)
        if !urls.isEmpty && !model.isRunning && !keepsResults {
            if model.summary != nil && model.convertedWholeList { model.removeAllInputs() }
            if wasOpen { model.addShowing(urls) } else { model.add(urls) }
        }
        if controller.window?.isMiniaturized == true { controller.window?.deminiaturize(nil) }
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func makeController() -> NamiConvertWindowController {
        let recipe = Self.savedRecipe()
        _ = store
        watchKeyWindow()
        // The preview has the ground of the large view (TransparencyBoards.swift)
        ConverterLooks.makeGround = { ConverterGround(frame: .zero) }
        let controller = NamiConvertWindowController(urls: [], recipe: recipe, converter: converter)
        controller.onClose = { [weak self] in self?.windowClosed() }
        controller.model.onOpenSettings = { [weak self] in self?.openConverterSettings?() }
        self.controller = controller
        return controller
    }

    // MARK: - Vector files

    /// Longest a drawing is waited for. A file that keeps the renderer busy beyond it is not converted.
    private static let vectorTimeout: TimeInterval = 60

    /// Draws a vector file with the renderer of the viewer, which also draws the files AppKit
    /// refuses. Called by the converter away from the main thread; the renderer answers on it.
    private static let drawVector: VectorRasterizer = { url, longestSide in
        guard !Thread.isMainThread, let document = SVGDocument.load(url) else { return VectorImages.appKit(url, longestSide) }
        let natural = Double(max(document.size.width, document.size.height))
        let length = min(longestSide.map(Double.init) ?? natural.rounded(), Double(SVGBitmap.longestSide))
        let region = SVGRegion(fitting: document.size, length: max(length, 1))
        let isDone = DispatchSemaphore(value: 0)
        let result = DrawnVector()
        DispatchQueue.main.async {
            result.task = SVGRenderer.render(document, region, priority: .large) { bitmap in
                result.image = bitmap?.makeImage()
                isDone.signal()
            }
        }
        guard isDone.wait(timeout: .now() + vectorTimeout) == .success else {
            DispatchQueue.main.async { result.task?.cancel() }
            return nil
        }
        return result.image ?? VectorImages.appKit(url, longestSide)
    }

    /// What a drawing asked from another thread leaves: written on the main thread, read after it has answered.
    private final class DrawnVector: @unchecked Sendable {
        var image: CGImage?
        var task: SVGRenderTask?
    }

    private func windowClosed() {
        guard let controller = controller else { return }
        isWindowOpen = false
        updateMenuBar()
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

    /// The recipe the last window left, without the two choices that can make files disappear:
    /// replacing the files that exist and writing over the originals are chosen anew in every
    /// window, so that a choice made for one folder never acts on another days later.
    private static func savedRecipe() -> Recipe {
        guard let data = UserDefaults.standard.data(forKey: recipeKey),
              var recipe = try? Recipe(jsonData: data) else { return Recipe() }
        if recipe.output.conflictPolicy == .replace { recipe.output.conflictPolicy = OutputSettings().conflictPolicy }
        recipe.output.allowOverwritingOriginals = false
        return recipe
    }

    /// Keeps the parameters of the window for the next one. Called when the window closes and
    /// when Nami quits.
    func saveRecipe() {
        guard let recipe = controller?.model.recipe, let data = try? recipe.jsonData() else { return }
        UserDefaults.standard.set(data, forKey: Self.recipeKey)
    }

    // MARK: - Quit

    /// The answer of Nami to a request to quit. With a batch running it asks first; after a yes
    /// the files in progress are finished, then Nami quits: a file is never left half written.
    func shouldTerminate() -> NSApplication.TerminateReply {
        guard let controller = controller, controller.isConverting else { return .terminateNow }
        guard confirmStop(of: controller) else { return .terminateCancel }
        guard controller.isConverting else { return .terminateNow }
        whenBatchEnds(controller) { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    /// For a quit that has something to prepare first (Relaunch.swift): true when Nami can quit
    /// now. With a batch running it asks, as for any quit; after a yes it calls `then` once the
    /// files in progress are finished. It returns false then, and when the person keeps converting.
    func quitsAtOnce(orAfterBatch then: @escaping () -> Void) -> Bool {
        guard let controller = controller, controller.isConverting else { return true }
        guard confirmStop(of: controller) else { return false }
        guard controller.isConverting else { return true }
        whenBatchEnds(controller, then)
        return false
    }

    /// Asks whether to stop the batch and quit, and stops it after a yes. False when the person
    /// keeps converting. A batch that is already being stopped has had its answer.
    private func confirmStop(of controller: NamiConvertWindowController) -> Bool {
        guard !controller.model.isStopping else { return true }
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Stop the conversion and quit Nami?", comment: "Question when Nami is asked to quit while a batch conversion is running")
        alert.informativeText = NSLocalizedString("The files in progress will be finished. The others won't be converted.", comment: "Detail of the question asked when Nami quits while a batch conversion is running")
        // The answer that changes nothing is the default one.
        alert.addButton(withTitle: NSLocalizedString("Keep Converting", comment: "Button: Nami stays open and the batch conversion goes on"))
        alert.addButton(withTitle: NSLocalizedString("Stop and Quit", comment: "Button: stops the batch conversion, then quits Nami"))
        guard alert.runModal() == .alertSecondButtonReturn else { return false }
        // The batch may have ended while the question was on screen: stop() then does nothing.
        controller.model.stop()
        return true
    }

    /// Calls `then` once the files in progress are finished. One wait at a time: a new one
    /// replaces the one before.
    private func whenBatchEnds(_ controller: NamiConvertWindowController, _ then: @escaping () -> Void) {
        quitAfterBatch = controller.model.$isRunning.filter { !$0 }.first().sink { _ in
            // The new value is published before the model takes it.
            DispatchQueue.main.async(execute: then)
        }
    }
}
