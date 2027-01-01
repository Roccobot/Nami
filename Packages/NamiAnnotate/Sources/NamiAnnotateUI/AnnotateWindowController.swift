import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers
import NamiAnnotateCore
import NamiConvertCore

/// The window that edits a picture, ready to be opened from a menu item of an AppKit app.
///
///     let wc = AnnotateWindowController(session: AnnotateSession(url: url, converter: converter) { general })
///     wc.showWindow(nil)
///
/// Keep a reference to the controller while the window is open.
public final class AnnotateWindowController: NSWindowController, NSWindowDelegate {
    public let session: AnnotateSession
    /// Called when the window closes, to release the reference.
    public var onClose: (() -> Void)?

    let model: EditorModel
    private var choice: SaveChoice?
    private var watches: Set<AnyCancellable> = []
    private var stage: StageView { model.stage }
    private var editor: Editor? { session.editor }

    public init(session: AnnotateSession) {
        self.session = session
        model = EditorModel(session: session)
        let window = AnnotateWindow(contentRect: NSRect(x: 0, y: 0, width: 1_280, height: 800),
                                    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                    backing: .buffered, defer: false)
        window.title = session.url.lastPathComponent
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 940, height: 600)
        window.backgroundColor = Skin.pair(0xF7F9FA, 0x1D272C)
        // A window of its own in any app: never a tab of the windows of the app that opens it.
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.toolbar = Self.emptyBar()
        window.toolbarStyle = .unifiedCompact
        window.contentView = NSHostingView(rootView: EditorView(model: model))
        window.center()
        window.delegate = self
        window.keys = self
        model.pick = { [weak self] in self?.pick($0) }
        model.save = { [weak self] in self?.save() }
        model.saveAnother = { [weak self] in self?.saveAnother() }
        stage.makeMenu = { [weak self] in self?.menu(for: $0) ?? NSMenu() }
        stage.onDrop = { [weak self] in self?.lay($0) }
        session.$state.sink { [weak self] state in
            // The new value is published before the session takes it.
            if state == .ready { DispatchQueue.main.async { self?.opened() } }
        }.store(in: &watches)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// It gives the bar of the window its height, and keeps its three buttons in the middle of it.
    private static func emptyBar() -> NSToolbar {
        let bar = NSToolbar(identifier: "NamiAnnotate")
        bar.allowsUserCustomization = false
        bar.showsBaselineSeparator = false
        return bar
    }

    /// The window opens as large as the screen in use allows, and the picture is read.
    public override func showWindow(_ sender: Any?) {
        if let window = window, !window.isVisible { fill(Self.screenInUse()) }
        super.showWindow(sender)
        if session.state == .opening { session.open() }
    }

    /// Gives the window the whole visible area of a screen.
    public func fill(_ screen: NSScreen?) {
        guard let window = window, let area = (screen ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrame(area, display: false)
    }

    private static func screenInUse() -> NSScreen? {
        if let screen = NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen { return screen }
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
    }

    private func opened() {
        guard let editor = editor else { return }
        window?.makeFirstResponder(stage)
        editor.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { self?.window?.isDocumentEdited = self?.session.isDirty ?? false }
        }.store(in: &watches)
        window?.isDocumentEdited = session.isDirty
    }

    // MARK: Window

    // The bar of a window on the full screen would stay over the picture.
    public func windowWillEnterFullScreen(_ notification: Notification) { window?.toolbar = nil }
    public func windowWillExitFullScreen(_ notification: Notification) { window?.toolbar = Self.emptyBar() }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard session.isDirty || session.isSaving else { return true }
        askToClose { [weak self] in if $0 { self?.window?.close() } }
        return false
    }

    public func windowWillClose(_ notification: Notification) {
        if let editor = editor { ColorWindow.shared.leave(editor) }
        session.close()
        onClose?()
    }

    /// There is work that would be lost.
    public var hasUnsavedWork: Bool { session.isDirty || session.isSaving }

    /// Asks what to do with the work that is not in a copy. True when the window can close: nothing is
    /// unsaved, the copy has been written, or the person doesn't want it.
    public func askToClose(_ answer: @escaping (Bool) -> Void) {
        editor?.endTyping()
        editor?.settle()
        if session.isSaving { return whenSaved { [weak self] in self?.askToClose(answer) } }
        guard session.isDirty, let window = window else { return answer(true) }
        // A question is already on screen: that one is to be answered first.
        guard window.attachedSheet == nil else { return answer(false) }
        let alert = NSAlert()
        alert.messageText = T.t("close.question")
        alert.informativeText = T.f("close.detail", session.url.lastPathComponent)
        alert.addButton(withTitle: T.t(session.copy == nil ? "close.save" : "save.update"))
        alert.addButton(withTitle: T.t("close.cancel"))
        let discard = alert.addButton(withTitle: T.t("close.discard"))
        discard.hasDestructiveAction = true
        discard.keyEquivalent = "d"
        discard.keyEquivalentModifierMask = .command
        alert.beginSheetModal(for: window) { [weak self] response in
            switch response {
            // The window of macOS opens once the question has gone.
            case .alertFirstButtonReturn: DispatchQueue.main.async { self?.save(answer) ?? answer(false) }
            case .alertThirdButtonReturn: answer(true)
            default: answer(false)
            }
        }
    }

    private func whenSaved(_ then: @escaping () -> Void) {
        session.$isSaving.filter { !$0 }.first().sink { _ in DispatchQueue.main.async(execute: then) }.store(in: &watches)
    }

    // MARK: Copies

    /// Updates the copy of this window or, the first time, asks where it goes.
    func save(_ done: @escaping (Bool) -> Void = { _ in }) {
        guard session.state == .ready, !session.isSaving else { return done(false) }
        var isFolder: ObjCBool = false
        if let copy = session.copy, FileManager.default.fileExists(atPath: copy.url.deletingLastPathComponent().path, isDirectory: &isFolder), isFolder.boolValue {
            return write(to: copy.url, copy.format, done)
        }
        ask(done)
    }

    func saveAnother() { ask { _ in } }

    private func ask(_ done: @escaping (Bool) -> Void) {
        guard let window = window, session.state == .ready, !session.isSaving, window.attachedSheet == nil else { return done(false) }
        editor?.endTyping()
        let choice = SaveChoice(session: session)
        self.choice = choice
        choice.ask(in: window) { [weak self] picked in
            self?.choice = nil
            guard let self = self, let (url, format) = picked else { return done(false) }
            self.write(to: url, format, done)
        }
    }

    private func write(to url: URL, _ format: EditedFormat, _ done: @escaping (Bool) -> Void) {
        session.save(to: url, format: format) { [weak self] error in
            guard let error = error else {
                AnnotateHost.notify(T.f("save.done", url.lastPathComponent), "checkmark.circle")
                return done(true)
            }
            let isOriginal = error as? EditedImageError == .wouldReplaceOriginal
            self?.tell(isOriginal ? T.t("save.original") : T.f("save.failed", url.lastPathComponent), isOriginal ? "" : error.localizedDescription)
            done(false)
        }
    }

    private func tell(_ text: String, _ detail: String = "") {
        guard let window = window else { return }
        let alert = NSAlert()
        alert.messageText = text
        alert.informativeText = detail
        // A window of macOS may still be closing.
        DispatchQueue.main.async { if window.attachedSheet == nil { alert.beginSheetModal(for: window) } }
    }

    // MARK: Clipboard

    private static let clip = NSPasteboard.PasteboardType(Editor.clipType)

    private func copyMarks() {
        guard let data = editor?.clip() else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setData(data, forType: Self.clip)
    }

    func paste(from board: NSPasteboard = .general) {
        if let data = board.data(forType: Self.clip) {
            editor?.paste(data)
        } else if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            lay(urls)
        } else if let data = board.data(forType: .png) ?? board.data(forType: .tiff), let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            session.lay(image)
        }
    }

    private func canPaste(_ board: NSPasteboard = .general) -> Bool {
        board.availableType(from: [Self.clip, .fileURL, .png, .tiff]) != nil
    }

    /// The whole picture with its marks, to be pasted elsewhere.
    private func copyPicture() {
        guard session.state == .ready else { return }
        session.finished { [weak self] data in
            guard let data = data else { self?.tell(T.t("copy.failed")); return }
            let item = NSPasteboardItem(), tiff = Tiff(data)
            item.setData(data, forType: .png)
            item.setDataProvider(tiff, forTypes: [.tiff])
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([item])
            AnnotateHost.notify(T.t("copy.done"), "doc.on.doc")
        }
    }

    /// The same picture for the apps that don't read PNG, made only when one asks for it.
    private final class Tiff: NSObject, NSPasteboardItemDataProvider {
        private let png: Data
        init(_ png: Data) { self.png = png }
        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            if let data = NSBitmapImageRep(data: png)?.tiffRepresentation { item.setData(data, forType: type) }
        }
    }

    // MARK: Images on top

    func pick(_ tool: Tool) {
        guard let editor = editor else { return }
        if tool == .image { return chooseImage() }
        editor.pick(tool)
        window?.makeFirstResponder(stage)
    }

    private func chooseImage() {
        guard let window = window, window.attachedSheet == nil else { return }
        editor?.endTyping()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = T.t("image.message")
        panel.prompt = T.t("image.place")
        panel.beginSheetModal(for: window) { [weak self] answer in if answer == .OK { self?.lay(panel.urls) } }
    }

    private func lay(_ urls: [URL]) {
        session.lay(urls) { [weak self] failed in
            if let first = failed.first { self?.tell(T.f("open.failed", first)) }
        }
        window?.makeFirstResponder(stage)
    }

    // MARK: Menu

    private func menu(for mark: Mark?) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        guard let editor = editor else { return menu }
        func add(_ name: String, _ key: String = "", _ keys: NSEvent.ModifierFlags = .command, isOn: Bool = true, _ action: @escaping () -> Void) {
            menu.addItem(ActionItem(T.t(name), key, keys, isOn: isOn, action))
        }
        guard mark != nil else {
            add("menu.paste", "v", isOn: canPaste()) { [weak self] in self?.paste() }
            add("menu.selectAll", "a", isOn: !editor.marks.isEmpty) { editor.chooseAll() }
            menu.addItem(.separator())
            add("menu.copyPicture", "c", [.command, .shift]) { [weak self] in self?.copyPicture() }
            return menu
        }
        let ids = editor.selection
        add("menu.front", "]", [.command, .shift]) { editor.reorder(.front) }
        add("menu.forward", "]") { editor.reorder(.forward) }
        add("menu.backward", "[") { editor.reorder(.backward) }
        add("menu.back", "[", [.command, .shift]) { editor.reorder(.back) }
        menu.addItem(.separator())
        add("menu.hide") { editor.setHidden(true, ids) }
        add("menu.lock") { editor.setLocked(true, ids) }
        add("menu.duplicate", "d") { editor.duplicate() }
        menu.addItem(.separator())
        add("menu.copyStyle", "c", [.command, .option]) { editor.copyStyle() }
        add("menu.pasteStyle", "v", [.command, .option], isOn: editor.copiedStyle != nil) { editor.pasteStyle() }
        menu.addItem(.separator())
        add("menu.remove", "\u{8}", []) { editor.remove() }
        return menu
    }

    private final class ActionItem: NSMenuItem {
        private let run: () -> Void
        init(_ title: String, _ key: String, _ keys: NSEvent.ModifierFlags, isOn: Bool, _ run: @escaping () -> Void) {
            self.run = run
            super.init(title: title, action: #selector(act), keyEquivalent: key)
            keyEquivalentModifierMask = keys
            target = self
            isEnabled = isOn
        }
        @available(*, unavailable)
        required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }
        @objc private func act() { run() }
    }

    // MARK: Keys

    /// The words of the picture, or a field of a column, are being typed: the keys are theirs.
    private var isTyping: Bool { window?.firstResponder is NSText }

    /// The keys with Command, before the menus of the app see them. True when one is taken.
    func takes(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags.contains(.command), !flags.contains(.control), window?.attachedSheet == nil else { return false }
        // With Option the keys have other characters, and some keyboards have the brackets only there.
        let plain = event.charactersIgnoringModifiers?.lowercased() ?? "", typed = event.characters(byApplyingModifiers: flags.intersection([.option]))?.lowercased() ?? plain
        let key = typed == "[" || typed == "]" ? typed : plain
        guard session.state == .ready, let editor = editor else {
            if key == "w", flags == .command { window?.performClose(nil); return true }
            return false
        }
        let hasShift = flags.contains(.shift), hasOption = flags.contains(.option)
        switch (key, hasShift, hasOption) {
        case ("w", false, false): window?.performClose(nil)
        case ("s", false, false): save()
        case ("s", true, false): saveAnother()
        case ("0", false, false): stage.zoomToFit()
        case ("1", false, false): stage.zoom(to: 1)
        case ("+", _, false), ("=", _, false): stage.step(isUp: true)
        case ("-", false, false): stage.step(isUp: false)
        case ("c", true, false): copyPicture()
        default:
            if isTyping { return edits(key, hasShift, hasOption) }
            switch (key, hasShift, hasOption) {
            case ("z", false, false): editor.undo()
            case ("z", true, false): editor.redo()
            case ("c", false, false): copyMarks()
            case ("x", false, false): cutMarks()
            case ("v", false, false): paste()
            case ("c", false, true): editor.copyStyle()
            case ("v", false, true): editor.pasteStyle()
            case ("d", false, false): editor.duplicate()
            case ("a", false, false): editor.chooseAll()
            case ("]", let shift, _): editor.reorder(shift ? .front : .forward)
            case ("[", let shift, _): editor.reorder(shift ? .back : .backward)
            default: return false
            }
        }
        return true
    }

    /// The keys of a text that is being typed: the menus of the app may have them for something else.
    private func edits(_ key: String, _ hasShift: Bool, _ hasOption: Bool) -> Bool {
        guard let text = window?.firstResponder as? NSText, !hasOption else { return false }
        switch (key, hasShift) {
        case ("z", false): text.undoManager?.undo()
        case ("z", true): text.undoManager?.redo()
        case ("c", false): text.copy(nil)
        case ("x", false): text.cut(nil)
        case ("v", false): text.paste(nil)
        case ("a", false): text.selectAll(nil)
        // Not for the browser behind.
        case ("d", false): break
        default: return false
        }
        return true
    }

    private func cutMarks() {
        copyMarks()
        editor?.remove()
    }

    /// The keys that reach the window: nothing in it has wanted them. True when one is taken.
    func takesPlain(_ event: NSEvent) -> Bool {
        guard session.state == .ready, let editor = editor, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        let hasShift = event.modifierFlags.contains(.shift), far: CGFloat = hasShift ? 10 : 1
        switch event.keyCode {
        case 51, 117: editor.remove()
        case 53: editor.escape()
        case 48: model.isWide.toggle()
        case 49: stage.holdsHand = true
        case 123: editor.nudge(-far, 0)
        case 124: editor.nudge(far, 0)
        case 125: editor.nudge(0, far)
        case 126: editor.nudge(0, -far)
        case 36, 76:
            guard let m = editor.handled, m.kind.takesWords else { return false }
            editor.startTyping(m.id)
        default:
            guard !hasShift, let key = event.charactersIgnoringModifiers?.uppercased(), let tool = Tool.allCases.first(where: { $0.key == key }) else { return false }
            if !event.isARepeat { pick(tool) }
        }
        return true
    }

    func releases(_ event: NSEvent) { if event.keyCode == 49 { stage.holdsHand = false } }

    // MARK: Items of the menus

    /// The commands of the Edit menu, for the items the app passes on to this window.
    public func run(_ command: EditCommand) {
        if isTyping, let text = window?.firstResponder as? NSText {
            switch command {
            case .undo: text.undoManager?.undo()
            case .redo: text.undoManager?.redo()
            case .copy: text.copy(nil)
            case .cut: text.cut(nil)
            case .paste: text.paste(nil)
            case .selectAll: text.selectAll(nil)
            case .delete: text.delete(nil)
            }
            return
        }
        switch command {
        case .undo: editor?.undo()
        case .redo: editor?.redo()
        case .copy: copyMarks()
        case .cut: cutMarks()
        case .paste: paste()
        case .selectAll: editor?.chooseAll()
        case .delete: editor?.remove()
        }
    }

    /// The command has something to work on.
    public func can(_ command: EditCommand) -> Bool {
        guard session.state == .ready, let editor = editor else { return false }
        if isTyping {
            switch command {
            case .undo: return window?.firstResponder?.undoManager?.canUndo ?? false
            case .redo: return window?.firstResponder?.undoManager?.canRedo ?? false
            default: return true
            }
        }
        switch command {
        case .undo: return editor.canUndo
        case .redo: return editor.canRedo
        case .copy: return !editor.selection.isEmpty
        case .cut, .delete: return editor.canChange
        case .paste: return canPaste()
        case .selectAll: return !editor.marks.isEmpty
        }
    }
}

/// The commands of the Edit menu this window answers to.
public enum EditCommand: CaseIterable, Sendable {
    case undo, redo, copy, cut, paste, selectAll, delete

    /// The command of a standard action of AppKit.
    public init?(_ action: Selector?) {
        switch action {
        case #selector(AnnotateWindow.undo(_:)): self = .undo
        case #selector(AnnotateWindow.redo(_:)): self = .redo
        case #selector(NSText.copy(_:)): self = .copy
        case #selector(NSText.cut(_:)): self = .cut
        case #selector(NSText.paste(_:)): self = .paste
        case #selector(NSResponder.selectAll(_:)): self = .selectAll
        case #selector(NSText.delete(_:)): self = .delete
        default: return nil
        }
    }
}

/// The window takes its keys before the menus of the app, and answers to the standard commands of the Edit menu.
final class AnnotateWindow: NSWindow {
    weak var keys: AnnotateWindowController?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, keys?.takes(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) { if keys?.takesPlain(event) != true { super.keyDown(with: event) } }
    override func keyUp(with event: NSEvent) {
        keys?.releases(event)
        super.keyUp(with: event)
    }

    /// Without a field to go back to, the picture has the keys.
    override func resignKey() {
        super.resignKey()
        keys?.model.stage.holdsHand = false
    }

    /// Esc never closes the window.
    override func cancelOperation(_ sender: Any?) {}

    @objc func undo(_ sender: Any?) { keys?.run(.undo) }
    @objc func redo(_ sender: Any?) { keys?.run(.redo) }
    @objc func copy(_ sender: Any?) { keys?.run(.copy) }
    @objc func cut(_ sender: Any?) { keys?.run(.cut) }
    @objc func paste(_ sender: Any?) { keys?.run(.paste) }
    @objc func delete(_ sender: Any?) { keys?.run(.delete) }
    override func selectAll(_ sender: Any?) { keys?.run(.selectAll) }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        EditCommand(item.action).map { keys?.can($0) ?? false } ?? super.validateMenuItem(item)
    }
}
