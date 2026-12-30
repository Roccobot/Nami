//
//  NameMangler.swift
//  Nami
//
//  Batch renaming through another app: Name Mangler (Many Tricks), or the app chosen in its
//  place. With the Actions setting on and more than one item selected, Rename (Enter, R, F2 or
//  the context menu) hands the items to that app instead of opening Nami's own dialog; a single
//  item keeps Nami's dialog.
//

import Cocoa
import UniformTypeIdentifiers

enum NameMangler {
    static let name = "Name Mangler"
    static let bundleIdentifier = "com.manytricks.NameMangler"
    static let defaultsKey = "useNameManglerToRename"
    static let chosenPathKey = "renameAppPath"
    /// The service's menu item as Name Mangler declares it in its NSServices (NSMenuItem default).
    static let serviceName = "Rename via Name Mangler..."

    private static let legacyFilenamesType = NSPasteboard.PasteboardType("NSFilenamesPboardType")
    private static let pasteboardName = NSPasteboard.Name("com.roccobot.nami.NameMangler")

    // MARK: The app

    /// Where Nami looks for Name Mangler: /Applications and ~/Applications.
    static let folders = [URL(fileURLWithPath: "/Applications"),
                          FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]

    /// Name Mangler in one of `folders`, also renamed or inside a subfolder.
    static func detect(in folders: [URL] = folders) -> URL? {
        let usual = folders.map { $0.appendingPathComponent(name + ".app") }
        if let url = usual.first(where: isNameMangler) { return url }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleIdentifier).first { url in
            folders.contains { url.path.hasPrefix($0.path + "/") }
        }
    }

    /// The app chosen in the settings, also when it is no longer there; nil when Nami looks for
    /// Name Mangler by itself.
    static var chosenURL: URL? {
        get { UserDefaults.standard.string(forKey: chosenPathKey).map { URL(fileURLWithPath: $0) } }
        set { UserDefaults.standard.set(newValue?.path, forKey: chosenPathKey) }
    }

    /// The app that renames: the chosen one, otherwise Name Mangler. nil when it isn't there.
    static var appURL: URL? {
        guard let chosen = chosenURL else { return detect() }
        return FileManager.default.fileExists(atPath: chosen.path) ? chosen : nil
    }

    /// The name of the app that renames, for the texts of the interface.
    static var appName: String {
        chosenURL.map { $0.deletingPathExtension().lastPathComponent } ?? name
    }

    private static func isNameMangler(_ url: URL) -> Bool {
        let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))
        return info?["CFBundleIdentifier"] as? String == bundleIdentifier
    }

    // MARK: Renaming

    /// The stored choice; it only takes effect while the app is there.
    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: defaultsKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    /// Hands `urls` to the app when the setting is on, the app is there and more than one file is
    /// selected. Returns false when Nami's own rename should run instead.
    static func renameIfEnabled(_ urls: [URL]) -> Bool {
        let fileURLs = urls.filter { $0.isFileURL }
        guard fileURLs.count > 1, isEnabled, let appURL = appURL else { return false }

        if isNameMangler(appURL) {
            if performService(with: fileURLs) {
                log("Sent \(fileURLs.count) items to the Name Mangler service")
                return true
            }
            // The service can be missing (disabled in System Settings, not registered yet) or time
            // out: Name Mangler also opens any file it is given, as a document of its own.
            log("Name Mangler service failed, opening the items with the app", level: .warn)
        }

        let name = appName
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(fileURLs, withApplicationAt: appURL, configuration: configuration) { _, error in
            guard let error = error else { return }
            log("\(name) did not open the items: \(error)", level: .error)
            DispatchQueue.main.async {
                Toast.shared.show(String(format: NSLocalizedString("%@ isn't responding", comment: "Notice: the app that renames did not take the selected items; %@ is its name"), name),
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

// MARK: - Settings

extension ActionsSettingsViewController {
    /// Adds the setting as a grid row right below the Enter key choice. Built in code so the
    /// pane's xib stays as in FlowVision.
    func addNameManglerOption() {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView else { return }
        grid.insertRow(at: 1, with: [NSGridCell.emptyContentView, RenameAppSettings()])
    }
}

/// The checkbox, its note, and a box that says which app renames and where it is, with the
/// buttons to choose another one and to go back to Name Mangler.
final class RenameAppSettings: NSStackView {
    private static let width: CGFloat = 300

    private let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let note = NSTextField(wrappingLabelWithString: "")
    private let icon = NSImageView()
    private let status = NSTextField(labelWithString: "")
    private let place = NSTextField(labelWithString: "")
    private let detectButton = NSButton(title: "", target: nil, action: nil)

    init() {
        super.init(frame: .zero)
        checkbox.target = self
        checkbox.action = #selector(toggled(_:))
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        note.preferredMaxLayoutWidth = Self.width

        let chooseButton = NSButton(title: NSLocalizedString("Choose an app…", comment: "Features settings: button; chooses the app that Rename opens with more than one item selected"),
                                    target: self, action: #selector(choose(_:)))
        detectButton.title = NSLocalizedString("Detect Name Mangler", comment: "Features settings: button; forgets the chosen app and goes back to Name Mangler, found automatically")
        detectButton.target = self
        detectButton.action = #selector(detect(_:))
        for button in [chooseButton, detectButton] {
            button.bezelStyle = .rounded
            button.controlSize = .small
            button.font = .systemFont(ofSize: NSFont.systemFontSize(for: .small))
        }

        place.font = .systemFont(ofSize: 11)
        place.textColor = .secondaryLabelColor
        for label in [status, place] {
            label.lineBreakMode = .byTruncatingMiddle
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        icon.widthAnchor.constraint(equalToConstant: 32).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 32).isActive = true

        let texts = NSStackView(views: [status, place])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 1
        let app = NSStackView(views: [icon, texts])
        app.spacing = 8
        let buttons = NSStackView(views: [chooseButton, detectButton])
        buttons.spacing = 8
        let content = NSStackView(views: [app, buttons])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 8
        content.translatesAutoresizingMaskIntoConstraints = false

        let box = NSBox()
        box.titlePosition = .noTitle
        box.addSubview(content)
        NSLayoutConstraint.activate([
            box.widthAnchor.constraint(equalToConstant: Self.width),
            content.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
            content.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 10),
            content.trailingAnchor.constraint(lessThanOrEqualTo: box.trailingAnchor, constant: -10),
        ])

        orientation = .vertical
        alignment = .leading
        spacing = 4
        translatesAutoresizingMaskIntoConstraints = false
        for view in [checkbox, note, box] { addArrangedSubview(view) }
        setCustomSpacing(8, after: note)
        refresh()
        // The app can be installed or removed while the settings are open
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: NSApplication.didBecomeActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow != nil { refresh() }
    }

    @objc func refresh() {
        let app = NameMangler.appURL
        let name = NameMangler.appName
        checkbox.title = String(format: NSLocalizedString("Use %@ to rename", comment: "Features settings: checkbox; with more than one item selected, Rename hands the items to the app named %@, such as Name Mangler"), name)
        checkbox.state = app != nil && NameMangler.isEnabled ? .on : .off
        checkbox.isEnabled = app != nil
        note.stringValue = String(format: NSLocalizedString("With more than one item selected, 'Rename' opens them in %@.", comment: "Features settings: note under the checkbox; %@ is the name of the app, such as Name Mangler"), name)

        if let chosen = NameMangler.chosenURL {
            status.stringValue = app != nil
                ? String(format: NSLocalizedString("App chosen: %@", comment: "Features settings: the app that renames in place of Name Mangler, above its path"), name)
                : String(format: NSLocalizedString("%@ is no longer there", comment: "Features settings: the app chosen to rename was moved or deleted; its old path follows"), name)
            place.stringValue = (chosen.path as NSString).abbreviatingWithTildeInPath
        } else if let app = app {
            status.stringValue = NSLocalizedString("Name Mangler found", comment: "Features settings: Name Mangler is on this Mac; its path follows")
            place.stringValue = (app.path as NSString).abbreviatingWithTildeInPath
        } else {
            status.stringValue = NSLocalizedString("Name Mangler not found", comment: "Features settings: Name Mangler is not on this Mac; where Nami looked follows")
            place.stringValue = NSLocalizedString("It isn't in /Applications or ~/Applications.", comment: "Features settings: under Name Mangler not found")
        }
        place.toolTip = place.stringValue
        icon.image = app.map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "questionmark.app.dashed", accessibilityDescription: nil)
        icon.contentTintColor = .secondaryLabelColor
        detectButton.isHidden = NameMangler.chosenURL == nil
    }

    @objc private func toggled(_ sender: NSButton) {
        NameMangler.isEnabled = sender.state == .on
    }

    @objc private func choose(_ sender: NSButton) {
        guard let window = window else { return }
        let panel = NSOpenPanel()
        panel.message = NSLocalizedString("Choose the app that renames the selected items.", comment: "Features settings: message of the panel that chooses the app for Rename")
        panel.allowedContentTypes = [.application]
        panel.directoryURL = (NameMangler.appURL ?? NameMangler.folders[0].appendingPathComponent("x")).deletingLastPathComponent()
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            guard Bundle(url: url)?.bundleIdentifier != Bundle.main.bundleIdentifier else {
                NSSound.beep()
                return
            }
            NameMangler.chosenURL = url
            self?.refresh()
        }
    }

    @objc private func detect(_ sender: NSButton) {
        NameMangler.chosenURL = nil
        refresh()
    }
}
