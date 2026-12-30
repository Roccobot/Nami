//
//  WindowOptions.swift
//  Nami
//
//  The window settings of the Browsing pane: new tabs for files opened from outside, what
//  happens with several files opened together, and the size of a window opened with New Window.
//  Built in code as grid rows under the open behavior, so the pane's xib stays as in FlowVision.
//  Also sizes the pairs of radio buttons to their titles: the xibs give them the fixed widths of
//  the English titles, which cut longer ones.
//

import Cocoa

/// Two buttons side by side in the same container of a xib, each as wide as its title, as far
/// apart as in the xib.
func fitToTitles(_ first: NSButton?, _ second: NSButton?) {
    guard let first = first, let second = second, let container = first.superview else { return }
    first.sizeToFit()
    second.sizeToFit()
    second.setFrameOrigin(NSPoint(x: first.frame.maxX + 20, y: second.frame.minY))
    // Clicks reach a button only inside its container
    container.widthAnchor.constraint(greaterThanOrEqualToConstant: second.frame.maxX).isActive = true
}

extension GeneralSettingsViewController {

    func addWindowOptions() {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView else { return }
        // Right after the Select Folder button, the last row of the open behavior
        var index = 6
        for row in 0..<grid.numberOfRows where grid.cell(atColumnIndex: 1, rowIndex: row).contentView === buttonSelectHomeFolder {
            index = row + 1
        }
        index = min(index, grid.numberOfRows)

        let separator = NSBox()
        separator.boxType = .separator
        grid.insertRow(at: index, with: [separator, NSGridCell.emptyContentView])
        grid.row(at: index).height = 20
        grid.mergeCells(inHorizontalRange: NSRange(location: 0, length: 2), verticalRange: NSRange(location: index, length: 1))
        grid.cell(atColumnIndex: 0, rowIndex: index).xPlacement = .fill

        let label = NSTextField(labelWithString: NSLocalizedString("Windows:", comment: "Browsing settings: label of the window settings"))
        label.alignment = .right
        let tabsCheckbox = NSButton(checkboxWithTitle: NSLocalizedString("Create tabs on the fly", comment: "Browsing settings: checkbox; a file opened from the Finder, the Dock or Open... goes to a new tab of the window used last"),
                                    target: self, action: #selector(createTabsOnTheFlyToggled(_:)))
        tabsCheckbox.state = WindowOpeningSettings.createsTabsOnTheFly ? .on : .off
        grid.insertRow(at: index + 1, with: [label, tabsCheckbox])
        grid.row(at: index + 1).rowAlignment = .firstBaseline

        let note = NSTextField(wrappingLabelWithString: NSLocalizedString("Each file you open from the Finder, the Dock or with 'Open…' goes to a new tab. When this is off, the file replaces the one in the active tab.", comment: "Browsing settings: note under the checkbox Create tabs on the fly"))
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        // As the notes of the xib: it wraps in the width of its column, which follows the window
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        grid.insertRow(at: index + 2, with: [NSGridCell.emptyContentView, note])

        let multipleFiles = popUp(
            items: [(NSLocalizedString("Folder", comment: "文件夹"), WindowOpeningSettings.MultipleFiles.folder.rawValue),
                    (NSLocalizedString("Selection", comment: "Browsing settings, When opening multiple files: the first file opens, and the arrows browse only the files opened together"), WindowOpeningSettings.MultipleFiles.selection.rawValue),
                    (NSLocalizedString("Multiple tabs", comment: "Browsing settings, When opening multiple files: each file opens in a tab of its own, in the window used last"), WindowOpeningSettings.MultipleFiles.tabs.rawValue)],
            selected: WindowOpeningSettings.multipleFiles.rawValue,
            action: #selector(multipleFilesChanged(_:)))
        grid.insertRow(at: index + 3, with: [NSGridCell.emptyContentView,
                                             labeled(NSLocalizedString("When opening multiple files:", comment: "Browsing settings: pop-up menu; what happens when several files are opened together"), multipleFiles)])

        let newWindowSize = popUp(
            // A format, so the catalog reads the percent sign as text
            items: [(String(format: NSLocalizedString("%d%% of the screen, centered", comment: "Browsing settings, New window: the window takes this share (70) of the width and height of the screen, in the middle"), 70), WindowOpeningSettings.NewWindowSize.screen70.rawValue),
                    (NSLocalizedString("Maximized", comment: "Browsing settings, New window: the window fills the screen without going full screen"), WindowOpeningSettings.NewWindowSize.maximized.rawValue)],
            selected: WindowOpeningSettings.newWindowSize.rawValue,
            action: #selector(newWindowSizeChanged(_:)))
        grid.insertRow(at: index + 4, with: [NSGridCell.emptyContentView,
                                             labeled(NSLocalizedString("New window:", comment: "Browsing settings: pop-up menu; the size of a window opened with New Window"), newWindowSize)])
    }

    private func popUp(items: [(title: String, value: String)], selected: String, action: Selector) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        for item in items {
            button.addItem(withTitle: item.title)
            button.lastItem?.representedObject = item.value
        }
        if let index = items.firstIndex(where: { $0.value == selected }) {
            button.selectItem(at: index)
        }
        button.target = self
        button.action = action
        return button
    }

    private func labeled(_ text: String, _ control: NSView) -> NSStackView {
        let stack = NSStackView(views: [NSTextField(labelWithString: text), control])
        stack.orientation = .horizontal
        stack.alignment = .firstBaseline
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    @objc func createTabsOnTheFlyToggled(_ sender: NSButton) {
        WindowOpeningSettings.createsTabsOnTheFly = sender.state == .on
    }

    @objc func multipleFilesChanged(_ sender: NSPopUpButton) {
        guard let value = (sender.selectedItem?.representedObject as? String).flatMap(WindowOpeningSettings.MultipleFiles.init(rawValue:)) else { return }
        WindowOpeningSettings.multipleFiles = value
    }

    @objc func newWindowSizeChanged(_ sender: NSPopUpButton) {
        guard let value = (sender.selectedItem?.representedObject as? String).flatMap(WindowOpeningSettings.NewWindowSize.init(rawValue:)) else { return }
        WindowOpeningSettings.newWindowSize = value
    }
}
