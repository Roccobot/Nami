//
//  GoToFolder.swift
//  Nami
//
//  Go to Folder... (⌘G) opens a text field in the middle of the window, and the pencil next to the path
//  in the toolbar opens the same field over the path, as the one at the bottom of the window does
//  (Views/PathLine.swift). The folders that go on from what is typed are below it, as in the Finder, or
//  above it at the bottom of the window: the arrows choose one, Tab completes the text, Return goes there, Escape
//  closes. Before anything is typed the list has the last paths gone to. What a text stands for is in
//  FolderPath.swift.
//

import Cocoa

/// The last paths gone to with the field, the newest first.
enum GoToHistory {
    static let key = "goToRecentPaths"
    static let limit = 12

    static var paths: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func add(_ path: String) {
        UserDefaults.standard.set(Array(([path] + paths.filter { $0 != path }).prefix(limit)), forKey: key)
    }
}

extension AppDelegate {

    /// The storyboard has ⌘⇧G here, and ⌘G in the Find menu, which Nami hides.
    func arrangeGoToFolderMenuItem() {
        func items(in menu: NSMenu) -> [NSMenuItem] { menu.items.flatMap { [$0] + ($0.submenu.map(items) ?? []) } }
        for item in NSApp.mainMenu.map(items) ?? [] {
            if item.action == #selector(gotoFolder(_:)) {
                item.keyEquivalent = "g"
                item.keyEquivalentModifierMask = .command
            } else if item.keyEquivalent.lowercased() == "g", item.keyEquivalentModifierMask.contains(.command) {
                item.keyEquivalent = ""
            }
        }
    }
}

extension ViewController {

    /// Opens the field in the middle of the window, or over a path that is on the screen; at the bottom
    /// of the window its list goes up.
    func showGoToFolder(at path: NSRect? = nil, goesUp: Bool = false) {
        guard let window = view.window else { return }
        if let open = GoToPanel.open, open.parent === window {
            open.field.selectText(nil)
            return
        }
        fileDB.lock()
        let shown = fileDB.curFolder
        fileDB.unlock()
        // The folders of the Finder tags are not on the disk
        let folder = shown.hasPrefix("file:///VirtualFinderTagsFolder") ? nil : URL(string: shown)?.path
        let favorites = globalVar.myFavoritesArray.compactMap { URL(string: $0)?.path }
        let panel = GoToPanel(folder: folder, favorites: favorites, showsHidden: publicVar.isShowHiddenFile) { [weak self] in self?.goTo($0) }
        panel.show(over: window, at: path, goesUp: goesUp)
    }

    /// Shows a folder, or opens a file: one that Nami can't open shows the folder it is in.
    func goTo(_ path: String) {
        GoToHistory.add(path)
        var folder = path
        if !FolderPath.isFolder(path) {
            let name = path as NSString
            if publicVar.HandledFileExtensions.contains(name.pathExtension.lowercased()), let controller = view.window?.windowController {
                (NSApp.delegate as? AppDelegate)?.openImageInTargetWindow(getFileSchemeAbsPath(path), windowController: controller)
                return
            }
            folder = name.deletingLastPathComponent
        }
        if publicVar.isInLargeView { closeLargeImage(0) }
        let destination = getFileSchemeAbsPath(folder)
        switchDirByDirection(direction: .zero, dest: destination.hasSuffix("/") ? destination : destination + "/",
                             doCollapse: true, expandLast: true, skip: false, stackDeep: 0)
    }
}

extension WindowController {
    /// Where the path of the toolbar is, on the screen; nil when the toolbar has none or is out of sight.
    var pathOnScreen: NSRect? {
        guard !isTitleBarHidden, let view = window?.toolbar?.items.first(where: { $0.itemIdentifier == .pathControl })?.view,
              let host = view.window, host.isVisible, !view.isHiddenOrHasHiddenAncestor else { return nil }
        return host.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

final class GoToPanel: NSPanel, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private(set) static weak var open: GoToPanel?

    let field = NSTextField()
    let clearButton = NSButton()
    let caption = NSTextField(labelWithString: "")
    let list = NSTableView()
    /// What the list has now.
    private(set) var paths: [String] = []

    private let folder: String?
    private let favorites: [String]
    private let showsHidden: Bool
    private let go: (String) -> Void
    private let line = NSBox()
    private let scroller = NSScrollView()
    /// The text that the list answers to: a new one is searched for away from the main thread.
    private var listedText: String?
    private var search: Search?
    private var isTouched = false
    private var isClosing = false
    /// The field is at the bottom, and the list above it.
    private var goesUp = false

    static let fieldHeight: CGFloat = 36
    static let rowHeight: CGFloat = 24
    private static let captionHeight: CGFloat = 26
    private static let mostRows = 10
    static let tallest = fieldHeight + 1 + captionHeight + CGFloat(mostRows) * rowHeight + 8

    init(folder: String?, favorites: [String], showsHidden: Bool, go: @escaping (String) -> Void) {
        self.folder = folder
        self.favorites = favorites
        self.showsHidden = showsHidden
        self.go = go
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: Self.fieldHeight), styleMask: [.borderless], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.fullScreenAuxiliary]
        title = NSLocalizedString("Go To", comment: "跳转至")
        build()
    }

    // MARK: Parts

    private func build() {
        let ground = NSVisualEffectView()
        ground.material = .menu
        ground.state = .active
        ground.wantsLayer = true
        ground.layer?.cornerRadius = 12
        ground.layer?.cornerCurve = .continuous
        ground.layer?.masksToBounds = true
        contentView = ground

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 14)
        field.cell?.usesSingleLineMode = true
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.placeholderString = NSLocalizedString("Path of a folder or an image", comment: "Go to Folder field: what goes in it, while it is empty")
        field.stringValue = folder.map(FolderPath.short) ?? ""
        field.delegate = self
        field.setAccessibilityLabel(title)

        let clear = NSLocalizedString("Clear the text", comment: "Go to Folder field: tooltip of the button that empties it")
        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: clear)
        clearButton.isBordered = false
        clearButton.imagePosition = .imageOnly
        clearButton.contentTintColor = .secondaryLabelColor
        clearButton.refusesFirstResponder = true
        clearButton.toolTip = clear
        clearButton.target = self
        clearButton.action = #selector(clearText)

        line.boxType = .separator
        caption.font = .systemFont(ofSize: 11, weight: .semibold)
        caption.textColor = .secondaryLabelColor

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("path"))
        column.resizingMask = .autoresizingMask
        list.addTableColumn(column)
        list.headerView = nil
        list.style = .plain
        list.rowHeight = Self.rowHeight
        list.intercellSpacing = .zero
        list.backgroundColor = .clear
        list.refusesFirstResponder = true
        list.allowsEmptySelection = true
        list.dataSource = self
        list.delegate = self
        list.target = self
        list.action = #selector(goToClickedRow)
        list.setAccessibilityLabel(title)
        scroller.documentView = list
        scroller.drawsBackground = false
        scroller.hasVerticalScroller = true
        scroller.autohidesScrollers = true

        for view in [field, clearButton, line, caption, scroller] { ground.addSubview(view) }
    }

    /// Makes the panel as tall as its list. The field stays where it is: at the top, or at the bottom
    /// with the list over it.
    private func fit() {
        let rows = CGFloat(min(paths.count, Self.mostRows)) * Self.rowHeight
        let hasList = !caption.stringValue.isEmpty
        let height = Self.fieldHeight + (hasList ? 1 + Self.captionHeight + rows + 8 : 0)
        let width = frame.width
        setFrame(NSRect(x: frame.minX, y: goesUp ? frame.minY : frame.maxY - height, width: width, height: height), display: true)

        // The bottom of the field, and the top of the list
        let place = goesUp ? 0 : height - Self.fieldHeight, top = goesUp ? height : height - Self.fieldHeight - 1
        let text = ceil(field.intrinsicContentSize.height)
        field.frame = NSRect(x: 14, y: place + (Self.fieldHeight - text) / 2, width: width - 14 - 34, height: text)
        clearButton.frame = NSRect(x: width - 30, y: place + (Self.fieldHeight - 20) / 2, width: 20, height: 20)
        for view in [line, caption, scroller] { view.isHidden = !hasList }
        line.frame = NSRect(x: 0, y: goesUp ? Self.fieldHeight : height - Self.fieldHeight - 1, width: width, height: 1)
        caption.frame = NSRect(x: 14, y: top - Self.captionHeight, width: width - 28, height: 18)
        scroller.frame = NSRect(x: 0, y: top - Self.captionHeight - rows, width: width, height: rows)
        list.tableColumns.first?.width = width
        invalidateShadow()
    }

    // MARK: On the screen

    /// Its field is on `path`, the place of a path on the screen; without one, it is in the middle of
    /// the window, or higher when its longest list would not fit on the screen.
    func show(over window: NSWindow, at path: NSRect?, goesUp: Bool = false) {
        Self.open = self
        let room = window.screen?.visibleFrame ?? window.frame
        self.goesUp = goesUp && path.map { $0.midY - Self.fieldHeight / 2 + Self.tallest <= room.maxY - 8 } == true
        let width = min(max(480, min((path?.width ?? 0) + 48, 760)), room.width - 16)
        // Below the edge of the screen there is nothing to see
        let top = path.map { max($0.midY + Self.fieldHeight / 2, room.minY + Self.fieldHeight + 2) }
            ?? min(max(window.frame.midY + Self.fieldHeight / 2, room.minY + 8 + Self.tallest), room.maxY - 8)
        // The path at the bottom is centered, the one of the toolbar begins at its left edge
        let left = goesUp ? (path ?? window.frame).midX - width / 2 : path.map { $0.minX - 10 } ?? window.frame.midX - width / 2
        setFrame(NSRect(x: min(max(left, room.minX + 8), room.maxX - width - 8).rounded(), y: (top - Self.fieldHeight).rounded(),
                        width: width.rounded(), height: Self.fieldHeight), display: false)
        fit()
        refresh()
        window.addChildWindow(self, ordered: .above)
        // Above the toolbar, which in full screen has a window of its own
        level = .floating
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
        field.selectText(nil)
    }

    override var canBecomeKey: Bool { true }

    // A click anywhere else closes it, as a menu.
    override func resignKey() {
        super.resignKey()
        close()
    }

    override func close() {
        guard !isClosing else { return }
        isClosing = true
        if Self.open === self { Self.open = nil }
        search?.cancel()
        let window = parent
        let wasKey = isKeyWindow
        window?.removeChildWindow(self)
        super.close()
        if wasKey { window?.makeKey() }
    }

    override func cancelOperation(_ sender: Any?) { close() }

    // MARK: The list

    private func refresh() {
        search?.cancel()
        let search = Search()
        self.search = search
        let text = field.stringValue, folder = folder ?? NSHomeDirectory(), showsHidden = showsHidden
        clearButton.isHidden = text.isEmpty
        let isTyped = isTouched && !FolderPath.clean(text).isEmpty
        let last = GoToHistory.paths, favorites = favorites
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let found: [String]
            if isTyped {
                let home = NSHomeDirectory()
                let known = last + favorites + FolderPath.folders(in: home).filter { !$0.hasPrefix(".") }.sorted().map { home + "/" + $0 }
                found = FolderPath.suggestions(for: text, in: folder, others: known.filter { FolderPath.exists($0) }, showsHidden: showsHidden) { search.isCancelled }
            } else {
                found = last.filter { $0 != folder && FolderPath.exists($0) }
            }
            DispatchQueue.main.async {
                guard let self = self, !search.isCancelled else { return }
                self.show(found, for: text, isTyped: isTyped)
            }
        }
    }

    private func show(_ found: [String], for text: String, isTyped: Bool) {
        paths = found
        listedText = text
        if isTyped {
            caption.stringValue = found.isEmpty
                ? NSLocalizedString("No folder found", comment: "Go to Folder field: in place of the list, when no folder goes on from the text")
                : NSLocalizedString("Go to:", comment: "Go to Folder field: over the folders that go on from the text")
        } else {
            caption.stringValue = found.isEmpty ? "" : NSLocalizedString("Recent paths", comment: "Go to Folder field: over the last paths gone to, before anything is typed")
        }
        list.reloadData()
        fit()
        // Return goes to the first folder of the list; nothing is chosen yet among the last paths
        choose(isTyped && !found.isEmpty ? 0 : -1)
    }

    private func choose(_ row: Int) {
        guard paths.indices.contains(row) else { return list.deselectAll(nil) }
        list.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        list.scrollRowToVisible(row)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { paths.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { GoToRow() }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? { CrumbsView(path: paths[row]) }

    @objc private func goToClickedRow() {
        guard paths.indices.contains(list.clickedRow) else { return }
        leave(for: paths[list.clickedRow])
    }

    // MARK: The field

    func controlTextDidChange(_ notification: Notification) {
        isTouched = true
        refresh()
    }

    @objc private func clearText() {
        field.stringValue = ""
        isTouched = false
        makeFirstResponder(field)
        refresh()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.moveDown(_:)):
            choose(min(list.selectedRow + 1, paths.count - 1))
        case #selector(NSResponder.moveUp(_:)):
            choose(max(list.selectedRow - 1, 0))
        case #selector(NSResponder.insertTab(_:)):
            complete()
        case #selector(NSResponder.insertBacktab(_:)):
            break
        case #selector(NSResponder.insertNewline(_:)):
            accept()
        case #selector(NSResponder.cancelOperation(_:)):
            close()
        default:
            return false
        }
        return true
    }

    /// Writes the folder chosen in the list, ready for the name of one inside it.
    func complete() {
        guard let path = paths.indices.contains(list.selectedRow) ? paths[list.selectedRow] : paths.first else { return NSSound.beep() }
        let text = FolderPath.short(path)
        field.stringValue = FolderPath.isFolder(path) && !text.hasSuffix("/") ? text + "/" : text
        field.currentEditor()?.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)
        isTouched = true
        refresh()
    }

    /// Return: the folder chosen in the list, or what the text names when the list is still behind it.
    func accept() {
        let isCurrent = listedText == field.stringValue && paths.indices.contains(list.selectedRow)
        guard let path = isCurrent ? paths[list.selectedRow] : FolderPath.existing(field.stringValue, in: folder ?? NSHomeDirectory()) else {
            return NSSound.beep()
        }
        leave(for: path)
    }

    private func leave(for path: String) {
        close()
        if path != folder { go(path) }
    }
}

/// Lets a search know that its text has changed.
private final class Search {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

/// A row of the list. The field keeps the focus, and the chosen row has the color of a focused one.
private final class GoToRow: NSTableRowView, HoverMarking {
    private var chosenArea: NSRect { bounds.insetBy(dx: 6, dy: 0) }

    override var isEmphasized: Bool {
        get { true }
        set {}
    }

    override var isSelected: Bool {
        didSet { subviews.forEach { $0.needsDisplay = true } }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: chosenArea, xRadius: 6, yRadius: 6).fill()
    }

    func hoverMark(at point: NSPoint) -> HoverMark? {
        isSelected ? nil : HoverMark(view: self, area: chosenArea, strength: HoverMark.raised)
    }
}

/// A path as its folders one after the other, the last one in bold. When they don't all fit, the
/// longest of the others are cut first.
final class CrumbsView: NSView {
    let names: [String]
    private static let margin: CGFloat = 14
    private static let gap: CGFloat = 14
    private static let least: CGFloat = 26

    init(path: String) {
        let parts = (path as NSString).pathComponents.dropFirst().map { FileNameRules.onScreen($0) }
        names = parts.isEmpty ? [ROOT_NAME] : Array(parts)
        super.init(frame: .zero)
        toolTip = path
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(path)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ dirtyRect: NSRect) {
        let isChosen = (superview as? NSTableRowView)?.isSelected == true
        let color: NSColor = isChosen ? .alternateSelectedControlTextColor : .labelColor
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        func text(_ name: String, isLast: Bool) -> NSAttributedString {
            NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: isLast ? .semibold : .regular),
                                                          .foregroundColor: color, .paragraphStyle: style])
        }
        let room = bounds.width - 2 * Self.margin
        // Too many folders for the room: the first ones give way to three dots
        var shown = names
        while shown.count > 2, room - CGFloat(shown.count - 1) * (Self.gap + Self.least) < 120 { shown = ["…"] + shown.dropFirst(shown[0] == "…" ? 2 : 1) }
        let texts = shown.enumerated().map { text($1, isLast: $0 == shown.count - 1) }
        let widths = Self.widths(texts.map { ceil($0.size().width) + 1 }, in: room - CGFloat(shown.count - 1) * Self.gap)

        let mark = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 8, weight: .semibold))?.tinted(color.withAlphaComponent(isChosen ? 0.8 : 0.45))
        var x = Self.margin
        for (index, text) in texts.enumerated() {
            let height = ceil(text.size().height)
            let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
            text.draw(with: NSRect(x: x, y: (bounds.midY - height / 2).rounded(), width: widths[index], height: height), options: options)
            // A name that is cut takes less than its room: the next one follows it at the same distance
            x += ceil(text.boundingRect(with: NSSize(width: widths[index], height: height), options: options).width)
            if index < texts.count - 1, let mark = mark {
                mark.draw(in: NSRect(x: x + (Self.gap - mark.size.width) / 2, y: bounds.midY - mark.size.height / 2, width: mark.size.width, height: mark.size.height))
                x += Self.gap
            }
        }
    }

    /// The last one has what it needs; the others share the rest, and the narrow ones leave to the
    /// wide ones what they don't use.
    static func widths(_ natural: [CGFloat], in room: CGFloat) -> [CGFloat] {
        guard natural.reduce(0, +) > room, let last = natural.last else { return natural }
        var result = natural
        let others = natural.indices.dropLast()
        result[natural.count - 1] = min(last, room - CGFloat(others.count) * least)
        var left = room - result[natural.count - 1]
        for (place, index) in others.sorted(by: { natural[$0] < natural[$1] }).enumerated() {
            result[index] = min(natural[index], left / CGFloat(others.count - place))
            left -= result[index]
        }
        return result
    }
}

extension NSImage {
    /// A symbol in one color, to draw it by hand.
    func tinted(_ color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
