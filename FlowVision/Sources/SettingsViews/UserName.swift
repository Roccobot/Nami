//
//  UserName.swift
//  Nami
//
//  The name of the person who uses Nami, at the top of the Advanced pane. The conversion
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

    /// The last row of the pane: the field with its ⓘ.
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

        let label = NSTextField(labelWithString: NSLocalizedString("Your Name:", comment: "Advanced settings: label of the field with the name of the person who uses Nami"))
        label.alignment = .right
        let field = UserNameField(string: UserName.typed)
        field.delegate = self
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilityLabel(label.stringValue)
        field.widthAnchor.constraint(equalToConstant: 220).isActive = true
        let option = InfoButton.beside(field, NSLocalizedString("Enter your name or nickname: it will be included in the conversion profiles you save.", comment: "Advanced settings: text of the ⓘ next to the field 'Your Name'"))
        grid.insertRow(at: row, with: [label, option])
        grid.row(at: row).rowAlignment = .firstBaseline
        userNameField = field
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field === userNameField else { return }
        UserName.typed = field.stringValue
    }
}

/// A click or the Tab key go to the field. The window alone doesn't, when it opens or changes pane:
/// a field that takes the keys unasked looks chosen, and the first key would replace the name.
final class UserNameField: NSTextField {
    override var canBecomeKeyView: Bool {
        guard super.canBecomeKeyView, let event = NSApp.currentEvent, event.type == .keyDown else { return false }
        return event.charactersIgnoringModifiers == "\t" || event.charactersIgnoringModifiers == "\u{19}"
    }
}
