//
//  UserName.swift
//  Nami
//
//  The name of the person who uses Nami, the last setting of the General pane. The conversion
//  profiles the person saves carry it (Packages/NamiConvert reads the same key), and the file of
//  the exported settings begins with it (SettingsTransfer.swift).
//

import Cocoa

enum UserName {
    static let key = "userName"

    /// As typed, kept at every key.
    static var typed: String {
        get { UserDefaults.standard.string(forKey: key) ?? "" }
        set {
            if newValue.isEmpty {
                UserDefaults.standard.removeObject(forKey: key)
            } else {
                UserDefaults.standard.set(newValue, forKey: key)
            }
        }
    }

    /// Without the spaces around it; empty when there is no name.
    static var current: String { typed.trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension GeneralSettingsViewController: NSTextFieldDelegate {

    /// The last rows of the pane: the field and its note.
    func addUserName() {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView else { return }
        var row = grid.numberOfRows

        let separator = NSBox()
        separator.boxType = .separator
        grid.insertRow(at: row, with: [separator, NSGridCell.emptyContentView])
        grid.row(at: row).height = 20
        grid.mergeCells(inHorizontalRange: NSRange(location: 0, length: 2), verticalRange: NSRange(location: row, length: 1))
        grid.cell(atColumnIndex: 0, rowIndex: row).xPlacement = .fill
        row += 1

        let label = NSTextField(labelWithString: NSLocalizedString("Your Name:", comment: "General settings: label of the field with the name of the person who uses Nami"))
        label.alignment = .right
        let field = NSTextField(string: UserName.typed)
        field.delegate = self
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilityLabel(label.stringValue)
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true
        grid.insertRow(at: row, with: [label, field])
        grid.row(at: row).rowAlignment = .firstBaseline
        userNameField = field
        row += 1

        let note = NSTextField(wrappingLabelWithString: NSLocalizedString("Enter your name or nickname: it will be included in the conversion profiles you save.", comment: "General settings: note under the field Your Name"))
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        // As the notes of the xib: it wraps in the width of its column, which follows the window
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        grid.insertRow(at: row, with: [NSGridCell.emptyContentView, note])
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field === userNameField else { return }
        UserName.typed = field.stringValue
    }
}
