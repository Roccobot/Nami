//
//  NameMangler.swift
//  Nami
//
//  Batch renaming through Name Mangler (Many Tricks). With the Actions setting on and more than
//  one item selected, Rename (Enter, R, F2 or the context menu) hands the items to Name Mangler
//  instead of opening Nami's own dialog; a single item keeps Nami's dialog.
//

import Cocoa

enum NameMangler {
    static let bundleIdentifier = "com.manytricks.NameMangler"
    static let defaultsKey = "useNameManglerToRename"
    /// The service's menu item as Name Mangler declares it in its NSServices (NSMenuItem default).
    static let serviceName = "Rename via Name Mangler..."

    private static let legacyFilenamesType = NSPasteboard.PasteboardType("NSFilenamesPboardType")
    private static let pasteboardName = NSPasteboard.Name("com.roccobot.nami.NameMangler")

    static var appURL: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }

    /// The stored choice; it only takes effect while Name Mangler is installed.
    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: defaultsKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    /// Hands `urls` to Name Mangler when the setting is on, Name Mangler is installed and more
    /// than one file is selected. Returns false when Nami's own rename should run instead.
    static func renameIfEnabled(_ urls: [URL]) -> Bool {
        let fileURLs = urls.filter { $0.isFileURL }
        guard fileURLs.count > 1, isEnabled, let appURL = appURL else { return false }

        if performService(with: fileURLs) {
            log("Sent \(fileURLs.count) items to the Name Mangler service")
            return true
        }

        // The service can be missing (disabled in System Settings, not registered yet) or time
        // out: Name Mangler also opens any file it is given, as a document of its own.
        log("Name Mangler service failed, opening the items with the app", level: .warn)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(fileURLs, withApplicationAt: appURL, configuration: configuration) { _, error in
            guard let error = error else { return }
            log("Name Mangler did not open the items: \(error)", level: .error)
            DispatchQueue.main.async {
                Toast.shared.show(NSLocalizedString("Name Mangler isn't responding", comment: "Notice: Name Mangler did not take the selected items for renaming"),
                                  symbol: "exclamationmark.triangle")
            }
        }
        return true
    }

    /// Runs Name Mangler's 'Rename via Name Mangler...' service on `urls`. The pasteboard holds one
    /// file URL item per file, and the first item also carries the legacy filenames list that the
    /// service declares as its send type.
    private static func performService(with urls: [URL]) -> Bool {
        let pasteboard = NSPasteboard(name: pasteboardName)
        pasteboard.clearContents()
        let items = urls.map { url -> NSPasteboardItem in
            let item = NSPasteboardItem()
            item.setString(url.absoluteString, forType: .fileURL)
            return item
        }
        items[0].setPropertyList(urls.map { $0.path }, forType: legacyFilenamesType)
        guard pasteboard.writeObjects(items) else { return false }
        return NSPerformService(serviceName, pasteboard)
    }
}

extension ActionsSettingsViewController {
    /// Adds the Name Mangler checkbox, with a short note under it, as a grid row right below the
    /// Enter key choice. Built in code so the pane's xib stays as in FlowVision.
    func addNameManglerOption() {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView else { return }
        let installed = NameMangler.appURL != nil

        let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("Use Name Mangler to rename", comment: "Actions settings: checkbox; with more than one item selected, Rename hands the items to Name Mangler"),
                                target: self, action: #selector(nameManglerToggled(_:)))
        checkbox.state = installed && NameMangler.isEnabled ? .on : .off
        checkbox.isEnabled = installed

        let noteText = installed
            ? NSLocalizedString("With more than one item selected, 'Rename' opens them in Name Mangler.", comment: "Actions settings: note under the Name Mangler checkbox")
            : NSLocalizedString("Requires Name Mangler, which isn't installed.", comment: "Actions settings: note under the Name Mangler checkbox when Name Mangler is missing")
        let note = NSTextField(wrappingLabelWithString: noteText)
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        note.preferredMaxLayoutWidth = 300

        let stack = NSStackView(views: [checkbox, note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        grid.insertRow(at: 1, with: [NSGridCell.emptyContentView, stack])
    }

    @objc func nameManglerToggled(_ sender: NSButton) {
        NameMangler.isEnabled = sender.state == .on
    }
}
