//
//  InfoButton.swift
//  Nami
//
//  The ⓘ next to an option of the settings: what the option does, at more length than a label can
//  say. The menus have the options alone. It is the sign of the conversion window (InfoSign.swift of
//  NamiConvert): the text shows while the pointer is on it, and a click keeps it there.
//  Where the text under an option of the xibs is long, it goes here (SettingsLayout.swift): when
//  that text turns red as a warning, the sign is a ⚠️.
//

import Cocoa
import NamiConvertUI

final class InfoButton: InfoSignButton {
    /// The text of a xib that this takes the place of: its controller goes on writing its color.
    private var note: NSTextField?
    private var observation: NSKeyValueObservation?

    /// An option with its ⓘ on the right.
    static func beside(_ option: NSView, _ text: String) -> NSStackView {
        option.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        // The plain views of the xibs don't say how wide they are: as much as what they have in them
        if type(of: option) == NSView.self, let right = option.subviews.map(\.frame.maxX).max() {
            let width = option.widthAnchor.constraint(equalToConstant: right)
            width.priority = .init(400)
            width.isActive = true
        }
        let stack = NSStackView(views: [option, InfoButton(text)])
        stack.spacing = 6
        return stack
    }

    /// The same with a text of a xib, which this button keeps.
    static func beside(_ option: NSView, _ note: NSTextField, text: String) -> NSStackView {
        let stack = beside(option, text)
        guard let button = stack.arrangedSubviews.last as? InfoButton else { return stack }
        button.note = note
        button.observation = note.observe(\.textColor, options: .initial) { [weak button] note, _ in
            let warns = note.textColor == .systemRed
            button?.image = NSImage(systemSymbolName: warns ? "exclamationmark.triangle" : "info.circle", accessibilityDescription: nil)
            button?.contentTintColor = warns ? .systemRed : .secondaryLabelColor
        }
        return stack
    }
}
