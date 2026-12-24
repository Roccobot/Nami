//
//  RenameDialog.swift
//  Nami
//
//  The dialog of Rename. For one file it edits the name without the extension, as in AIV: the
//  extension stands on the right, locked, and the lock next to it makes it a field of its own,
//  reached with Tab. A folder has only its name; a batch keeps one field with the whole name of
//  the first item, because every file keeps its own extension.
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
        let parts = FileNameRules.split(original, isFolder: subject != .file)
        base = parts.base
        ext = parts.ext
    }

    /// The name to write on disk: for a batch, the text every numbered name comes from.
    var newName: String {
        FileNameRules.renamed(original, isFolder: subject != .file, base: base, ext: isExtensionUnlocked ? ext : nil)
    }

    /// Shows the dialog and returns false when it is canceled. It can be shown again after a name
    /// that can't be used: what was typed is still there.
    func run() -> Bool {
        let fields = RenameFields(base: base, ext: subject == .file ? ext : nil, isUnlocked: isExtensionUnlocked,
                                  originalExt: FileNameRules.split(original, isFolder: subject != .file).ext)
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Rename", comment: "重命名")
        alert.informativeText = NSLocalizedString("New name for", comment: "请输入新的名称用于") + " \(original):"
        alert.alertStyle = .informational
        alert.addButton(withTitle: NSLocalizedString("OK", comment: "确定"))
        alert.addButton(withTitle: NSLocalizedString("Cancel", comment: "取消"))
        // 设置系统通知图标
        // Set system notification icon
        alert.icon = NSImage(named: NSImage.infoName)
        alert.accessoryView = fields

        DispatchQueue.main.async { [subject] in
            alert.window.makeFirstResponder(fields.nameField)
            if subject == .batch {
                let name = FileNameRules.split(fields.nameField.stringValue, isFolder: false).base
                fields.nameField.currentEditor()?.selectedRange = NSRange(location: 0, length: (name as NSString).length)
            } else {
                fields.nameField.selectText(nil)
            }
        }
        let response = alert.runModal()
        base = fields.nameField.stringValue
        ext = fields.extensionField.stringValue
        isExtensionUnlocked = fields.isUnlocked
        return response == .alertFirstButtonReturn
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

    private static let width: CGFloat = 320

    /// `ext` is nil when there is no extension to show (folders and batches).
    init(base: String, ext: String?, isUnlocked: Bool, originalExt: String) {
        self.isUnlocked = isUnlocked
        self.originalExt = originalExt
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
