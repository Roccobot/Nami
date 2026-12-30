//
//  InfoButton.swift
//  Nami
//
//  The ⓘ next to an option of the settings: what the option does, at more length than a label can
//  say. The menus have the options alone. The text is in the tooltip, and a click shows it at once.
//

import Cocoa

final class InfoButton: NSButton {
    static let textWidth: CGFloat = 320
    private let text: String

    init(_ text: String) {
        self.text = text
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)
        imagePosition = .imageOnly
        isBordered = false
        setButtonType(.momentaryChange)
        contentTintColor = .secondaryLabelColor
        toolTip = text
        setAccessibilityLabel(NSLocalizedString("More information", comment: "Settings: name for VoiceOver of the ⓘ button next to an option"))
        setContentHuggingPriority(.required, for: .horizontal)
        target = self
        action = #selector(showText(_:))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// An option with its ⓘ on the right.
    static func beside(_ option: NSView, _ text: String) -> NSStackView {
        let stack = NSStackView(views: [option, InfoButton(text)])
        stack.spacing = 6
        return stack
    }

    /// What a click shows.
    func makePage() -> NSViewController {
        let label = NSTextField(wrappingLabelWithString: text), page = NSViewController()
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.preferredMaxLayoutWidth = Self.textWidth
        label.translatesAutoresizingMaskIntoConstraints = false
        page.view = NSView()
        page.view.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: page.view.topAnchor, constant: 12),
            label.bottomAnchor.constraint(equalTo: page.view.bottomAnchor, constant: -12),
            label.leadingAnchor.constraint(equalTo: page.view.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: page.view.trailingAnchor, constant: -14),
            label.widthAnchor.constraint(lessThanOrEqualToConstant: Self.textWidth)
        ])
        return page
    }

    @objc private func showText(_ sender: Any?) {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = makePage()
        popover.show(relativeTo: bounds, of: self, preferredEdge: .maxY)
    }
}
