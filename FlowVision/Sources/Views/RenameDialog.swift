//
//  RenameDialog.swift
//  Nami
//
//  The dialog of Rename: a window of its own with a centered title, the fields, OK and Cancel, and
//  no icon. For one file it edits the name without the extension, as in AIV: the extension stands
//  on the right, locked, and the lock next to it makes it a field of its own, reached with Tab. A
//  folder has only its name; a batch keeps one field with the whole name of the first item, because
//  every file keeps its own extension, and a line under the title that says which item it is.
//

import Cocoa

final class RenameDialog {
    enum Subject {
        case file
        case folder
        case batch
    }

    private let original: String
    private let subject: Subject
    private var base: String
    private var ext: String
    private var isExtensionUnlocked = false

    init(original: String, subject: Subject) {
        self.original = original
        self.subject = subject
        // The fields show the name as the Finder writes it; newName gives the one of the disk
        let parts = FileNameRules.split(FileNameRules.onScreen(original), isFolder: subject != .file)
        base = parts.base
        ext = parts.ext
    }

    /// The name to write on disk: for a batch, the text every numbered name comes from.
    var newName: String {
        FileNameRules.renamed(original, isFolder: subject != .file, base: base, ext: isExtensionUnlocked ? ext : nil)
    }

    /// The window with the fields, as `run` shows it.
    func makePanel() -> RenamePanel {
        let fields = RenameFields(base: base, ext: subject == .file ? ext : nil, isUnlocked: isExtensionUnlocked,
                                  originalExt: FileNameRules.split(FileNameRules.onScreen(original), isFolder: subject != .file).ext)
        let detail = subject == .batch ? NSLocalizedString("New name for", comment: "请输入新的名称用于") + " \(FileNameRules.onScreen(original)):" : nil
        return RenamePanel(fields: fields, detail: detail)
    }

    /// Shows the dialog and returns false when it is canceled. It can be shown again after a name
    /// that can't be used: what was typed is still there.
    func run() -> Bool {
        let panel = makePanel()
        let fields = panel.fields
        panel.place(on: NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(fields.nameField)
        if subject == .batch {
            let name = FileNameRules.split(fields.nameField.stringValue, isFolder: false).base
            fields.nameField.currentEditor()?.selectedRange = NSRange(location: 0, length: (name as NSString).length)
        } else {
            fields.nameField.selectText(nil)
        }
        let response = NSApp.runModal(for: panel)
        panel.orderOut(nil)
        base = fields.nameField.stringValue
        ext = fields.extensionField.stringValue
        isExtensionUnlocked = fields.isUnlocked
        return response == .OK
    }
}

/// The window of Rename. It is as tall as its fields: the note of an unlocked extension makes it
/// grow downward, and the title stays where it is.
final class RenamePanel: NSPanel {
    let fields: RenameFields
    let titleLabel = NSTextField(labelWithString: NSLocalizedString("Rename", comment: "重命名"))
    let okButton = NSButton(title: NSLocalizedString("OK", comment: "确定"), target: nil, action: nil)
    let cancelButton = NSButton(title: NSLocalizedString("Cancel", comment: "取消"), target: nil, action: nil)
    private let detailLabel: NSTextField?

    private static let margin: CGFloat = 20
    private static let titleHeight: CGFloat = 22
    private static let detailHeight: CGFloat = 18
    private static let buttonHeight: CGFloat = 32

    init(fields: RenameFields, detail: String?) {
        self.fields = fields
        detailLabel = detail.map { NSTextField(labelWithString: $0) }
        super.init(contentRect: NSRect(x: 0, y: 0, width: fields.frame.width + 2 * Self.margin, height: 160),
                   styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(kind)?.isHidden = true }

        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.alignment = .center
        detailLabel?.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detailLabel?.textColor = .secondaryLabelColor
        detailLabel?.alignment = .center
        detailLabel?.lineBreakMode = .byTruncatingMiddle
        okButton.keyEquivalent = "\r"
        cancelButton.keyEquivalent = "\u{1b}"
        for (button, action) in [(okButton, #selector(accept)), (cancelButton, #selector(cancel))] {
            button.controlSize = .large
            button.target = self
            button.action = action
        }
        let content = NSView(frame: contentLayoutRect)
        for view in [titleLabel, detailLabel, fields, cancelButton, okButton].compactMap({ $0 }) { content.addSubview(view) }
        contentView = content
        initialFirstResponder = fields.nameField
        fields.onLockChange = { [weak self] in self?.layOut(keepingTop: true) }
        layOut(keepingTop: false)
    }

    /// Places every part from the top down and makes the window as tall as they need.
    private func layOut(keepingTop: Bool) {
        let margin = Self.margin, width = fields.frame.width
        let detail = detailLabel == nil ? 0 : Self.detailHeight + 4
        let height = margin + Self.titleHeight + detail + 14 + fields.usedHeight + 18 + Self.buttonHeight + margin
        var frame = frameRect(forContentRect: NSRect(x: 0, y: 0, width: width + 2 * margin, height: height))
        frame.origin = NSPoint(x: self.frame.minX, y: keepingTop ? self.frame.maxY - frame.height : self.frame.minY)
        setFrame(frame, display: true)

        var top = height - margin
        titleLabel.frame = NSRect(x: margin, y: top - Self.titleHeight, width: width, height: Self.titleHeight)
        top -= Self.titleHeight
        if let detailLabel = detailLabel {
            detailLabel.frame = NSRect(x: margin, y: top - 4 - Self.detailHeight, width: width, height: Self.detailHeight)
            top -= detail
        }
        top -= 14
        // The view of the fields keeps room for its note: without the note that room is under the buttons' gap
        fields.setFrameOrigin(NSPoint(x: margin, y: top - fields.frame.height))
        let half = (width - 12) / 2
        cancelButton.frame = NSRect(x: margin, y: margin, width: half, height: Self.buttonHeight)
        okButton.frame = NSRect(x: margin + half + 12, y: margin, width: half, height: Self.buttonHeight)
    }

    /// Where an alert would be on that screen: centered, in its upper part.
    func place(on screen: NSScreen?) {
        guard let area = screen?.visibleFrame else { return center() }
        setFrameOrigin(NSPoint(x: (area.midX - frame.width / 2).rounded(),
                               y: (area.minY + (area.height - frame.height) * 2 / 3).rounded()))
    }

    @objc private func accept() {
        NSApp.stopModal(withCode: .OK)
    }

    @objc private func cancel() {
        NSApp.stopModal(withCode: .cancel)
    }

    override func cancelOperation(_ sender: Any?) {
        cancel()
    }
}

/// The fields of the dialog: the name, and for a file the extension with its lock.
final class RenameFields: NSView, NSTextFieldDelegate {
    let nameField = NSTextField()
    let extensionField = NSTextField()
    private let dot = NSTextField(labelWithString: ".")
    private let lock = NSButton()
    private let note = NSTextField(labelWithString: "")
    private let originalExt: String
    private(set) var isUnlocked: Bool
    private let hasExtension: Bool
    /// Called after the lock opens or closes: the window follows the note.
    var onLockChange: (() -> Void)?
    /// The height the fields take now: the note is counted only while it is shown.
    var usedHeight: CGFloat { hasExtension && isUnlocked ? 46 : 24 }

    private static let width: CGFloat = 320

    /// `ext` is nil when there is no extension to show (folders and batches).
    init(base: String, ext: String?, isUnlocked: Bool, originalExt: String) {
        self.isUnlocked = isUnlocked
        self.originalExt = originalExt
        hasExtension = ext != nil
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: ext == nil ? 24 : 46))

        for field in [nameField, extensionField] {
            field.delegate = self
            field.cell?.usesSingleLineMode = true
            field.cell?.wraps = false
            field.cell?.isScrollable = true
        }
        nameField.stringValue = base
        nameField.setAccessibilityLabel(NSLocalizedString("Name", comment: "名称"))
        addSubview(nameField)
        guard let ext = ext else {
            nameField.frame = bounds
            return
        }

        nameField.frame = NSRect(x: 0, y: 22, width: 212, height: 24)
        dot.frame = NSRect(x: 213, y: 24, width: 9, height: 18)
        dot.alignment = .center
        extensionField.frame = NSRect(x: 223, y: 22, width: 68, height: 24)
        extensionField.stringValue = ext
        extensionField.setAccessibilityLabel(NSLocalizedString("Extension", comment: "Rename dialog: accessibility label of the field with the file extension"))
        lock.frame = NSRect(x: 296, y: 22, width: 24, height: 24)
        lock.isBordered = false
        lock.imagePosition = .imageOnly
        lock.target = self
        lock.action = #selector(toggleLock)
        note.frame = NSRect(x: 0, y: 0, width: Self.width, height: 18)
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.stringValue = NSLocalizedString("Changing the extension doesn't convert the file.", comment: "Rename dialog: note under the fields while the extension is unlocked")
        for view in [dot, extensionField, lock, note] { addSubview(view) }
        // Tab goes from the name to the extension; a locked field is skipped
        nameField.nextKeyView = extensionField
        extensionField.nextKeyView = lock
        showLock()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func showLock() {
        extensionField.isEnabled = isUnlocked
        dot.textColor = isUnlocked ? .labelColor : .disabledControlTextColor
        note.isHidden = !isUnlocked
        let title = isUnlocked
            ? NSLocalizedString("Lock the extension", comment: "Rename dialog: tooltip of the open padlock; the file keeps its own extension again")
            : NSLocalizedString("Unlock the extension", comment: "Rename dialog: tooltip of the padlock next to the extension; the extension becomes a field")
        lock.image = NSImage(systemSymbolName: isUnlocked ? "lock.open" : "lock.fill", accessibilityDescription: title)
        lock.toolTip = title
        lock.setAccessibilityLabel(title)
        extensionField.toolTip = isUnlocked ? nil : title
    }

    /// Unlocked, the extension takes the focus with the cursor after its last letter, as in AIV;
    /// locked again, it goes back to the one of the file.
    @objc func toggleLock() {
        isUnlocked.toggle()
        if !isUnlocked { extensionField.stringValue = originalExt }
        showLock()
        onLockChange?()
        let field = isUnlocked ? extensionField : nameField
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)
    }

    /// Tab and Shift-Tab between the two fields, whatever order the alert gives to its views.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard isUnlocked else { return false }
        if control === nameField && command == #selector(NSResponder.insertTab(_:)) {
            window?.makeFirstResponder(extensionField)
            return true
        }
        if control === extensionField && command == #selector(NSResponder.insertBacktab(_:)) {
            window?.makeFirstResponder(nameField)
            return true
        }
        return false
    }
}
