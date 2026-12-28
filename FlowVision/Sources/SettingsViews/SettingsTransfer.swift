//
//  SettingsTransfer.swift
//  Nami
//
//  Settings > Advanced > Export settings and Import settings: the two buttons, their panels and
//  their alerts. The file itself, what goes in it and how it is checked, is SettingsFile.swift.
//
//  Exporting writes every setting with the value at work: the ones changed at least once come
//  from the preferences, the others from what Nami is using. Importing checks the file, asks,
//  writes the preferences and offers to restart, because Nami reads most settings at launch.
//

import Cocoa
import UniformTypeIdentifiers

@MainActor
enum SettingsTransfer {

    // MARK: The conversion window

    /// The part of the file that belongs to the conversion window, its general settings and
    /// the profiles of the person, as a dictionary that JSON can hold. A file without a
    /// `converter` entry leaves them as they are.
    static func converterPayload() -> [String: Any]? {
        BatchConvert.shared.store.exportPayload()
    }

    /// Gives the conversion window its part of an imported file, as `converterPayload` made it.
    static func applyConverterPayload(_ payload: [String: Any]) {
        BatchConvert.shared.store.applyPayload(payload)
    }

    // MARK: The settings

    static var fileType: UTType {
        UTType(exportedAs: SettingsFile.typeIdentifier, conformingTo: .json)
    }

    private static var preferences: [String: Any] {
        Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) } ?? [:]
    }

    /// The value at work of the settings that the preferences may not have: a setting gets its
    /// value there only when somebody changes it. Read from the variables with the name of the
    /// key, where Nami keeps them from launch on.
    static func inUse() -> [String: Any] {
        var values: [String: Any] = [:]
        func collect(_ subject: Any) {
            for child in Mirror(reflecting: subject).children {
                guard let key = child.label, SettingsFile.kinds[key] != nil, values[key] == nil else { continue }
                switch child.value {
                case let value as Bool: values[key] = value
                case let value as Int: values[key] = value
                case let value as Double: values[key] = value
                case let value as Float: values[key] = NSNumber(value: value)
                case let value as String: values[key] = value
                case let value as [String]: values[key] = value
                default: break
                }
            }
        }
        collect(globalVar)
        if let pane = LastUsedWindow.shared.windowController?.mainViewController {
            collect(pane.publicVar as Any)
        }
        // On a macOS without HDR the variable is off whatever the setting says
        values["isEnableHDR"] = nil
        values[WindowOpeningSettings.createsTabsOnTheFlyKey] = WindowOpeningSettings.createsTabsOnTheFly
        values[WindowOpeningSettings.multipleFilesKey] = WindowOpeningSettings.multipleFiles.rawValue
        values[WindowOpeningSettings.newWindowSizeKey] = WindowOpeningSettings.newWindowSize.rawValue
        return values
    }

    /// Every setting as the file has it.
    static func currentSettings() -> [String: Any] {
        SettingsFile.settings(in: preferences.merging(inUse()) { stored, _ in stored }, home: NSHomeDirectory())
    }

    static func export(to url: URL) throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let app = "Nami \(info["CFBundleShortVersionString"] as? String ?? "?") (\(info["CFBundleVersion"] as? String ?? "?"))"
        try SettingsFile.data(settings: currentSettings(), converter: converterPayload(), app: app).write(to: url, options: .atomic)
    }

    /// A file of settings is small: a larger one is something else.
    private static let largestFile = 8 * 1024 * 1024

    static func read(_ url: URL) throws -> SettingsFile.Contents {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= largestFile, let data = try? Data(contentsOf: url) else { throw SettingsFile.Failure.notSettings }
        return try SettingsFile.contents(of: data, home: NSHomeDirectory())
    }

    /// Makes the settings of Nami those of a file that `read` accepted. Returns how many changed.
    @discardableResult
    static func apply(_ contents: SettingsFile.Contents) -> Int {
        let defaults = UserDefaults.standard
        let changed = SettingsFile.apply(contents.settings, current: preferences, inUse: inUse(),
                                         set: { defaults.set($1, forKey: $0) }, remove: { defaults.removeObject(forKey: $0) })
        if let converter = contents.converter { applyConverterPayload(converter) }
        if !contents.ignored.isEmpty {
            log("Settings file: \(contents.ignored.count) entries are not settings of this Nami and were left out: \(contents.ignored.joined(separator: ", "))")
        }
        return changed.count
    }

    static func reason(for failure: Error) -> String {
        switch failure as? SettingsFile.Failure {
        case .newer:
            return NSLocalizedString("A newer version of Nami made it. Update Nami and try again.", comment: "Settings > Advanced > Import settings: why a file can't be imported")
        case .wrongValue(let key):
            return String(format: NSLocalizedString("The value of '%@' isn't valid.", comment: "Settings > Advanced > Import settings: why a file can't be imported; %@ is the name of a setting in the file"), key)
        default:
            return NSLocalizedString("It isn't a Nami settings file.", comment: "Settings > Advanced > Import settings: why a file can't be imported")
        }
    }
}

extension AdvancedSettingsViewController {

    /// The last rows of the pane: the two buttons and their note.
    func addSettingsTransfer() {
        guard let grid = view.subviews.first(where: { $0 is NSGridView }) as? NSGridView else { return }
        var row = grid.numberOfRows

        let separator = NSBox()
        separator.boxType = .separator
        grid.insertRow(at: row, with: [separator, NSGridCell.emptyContentView])
        grid.row(at: row).height = 20
        grid.mergeCells(inHorizontalRange: NSRange(location: 0, length: 2), verticalRange: NSRange(location: row, length: 1))
        grid.cell(atColumnIndex: 0, rowIndex: row).xPlacement = .fill
        row += 1

        let label = NSTextField(labelWithString: NSLocalizedString("Settings file:", comment: "Settings > Advanced: label of the buttons Export settings and Import settings"))
        label.alignment = .right
        let export = NSButton(title: NSLocalizedString("Export settings…", comment: "Settings > Advanced: button; saves every setting of Nami in one file"),
                              target: self, action: #selector(exportSettings(_:)))
        let `import` = NSButton(title: NSLocalizedString("Import settings…", comment: "Settings > Advanced: button; replaces the settings of Nami with those of a file"),
                                target: self, action: #selector(importSettings(_:)))
        let buttons = NSStackView(views: [export, `import`])
        buttons.orientation = .horizontal
        buttons.spacing = 8
        buttons.translatesAutoresizingMaskIntoConstraints = false
        grid.insertRow(at: row, with: [label, buttons])
        grid.row(at: row).rowAlignment = .firstBaseline
        row += 1

        let note = NSTextField(wrappingLabelWithString: NSLocalizedString("The file holds every option of Nami, except what belongs to this Mac, like recent files and window positions. Paths in your home folder adapt to the Mac that imports the file.", comment: "Settings > Advanced: note under the buttons Export settings and Import settings"))
        note.font = .systemFont(ofSize: 11)
        note.textColor = .systemGray
        // As the notes of the xib: it wraps in the width of its column
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        grid.insertRow(at: row, with: [NSGridCell.emptyContentView, note])
    }

    @objc func exportSettings(_ sender: Any?) {
        guard let window = view.window else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [SettingsTransfer.fileType]
        panel.nameFieldStringValue = NSLocalizedString("Nami settings", comment: "Settings > Advanced > Export settings: the name proposed for the file, without extension") + "." + SettingsFile.fileExtension
        panel.beginSheetModal(for: window) { [weak self] answer in
            guard answer == .OK, let url = panel.url else { return }
            do {
                try SettingsTransfer.export(to: url)
            } catch {
                DispatchQueue.main.async {
                    self?.tell(NSLocalizedString("The settings can't be exported", comment: "Settings > Advanced > Export settings: title of the alert when the file can't be written"),
                               error.localizedDescription)
                }
            }
        }
    }

    @objc func importSettings(_ sender: Any?) {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [SettingsTransfer.fileType]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { [weak self] answer in
            guard answer == .OK, let url = panel.url else { return }
            // The panel leaves the window before the next sheet enters it
            DispatchQueue.main.async { self?.importSettings(from: url) }
        }
    }

    private func importSettings(from url: URL) {
        guard let window = view.window else { return }
        let contents: SettingsFile.Contents
        do {
            contents = try SettingsTransfer.read(url)
        } catch {
            tell(NSLocalizedString("This file can't be imported", comment: "Settings > Advanced > Import settings: title of the alert when the file is refused"),
                 SettingsTransfer.reason(for: error))
            return
        }
        let question = NSAlert()
        question.messageText = String(format: NSLocalizedString("Import the settings from '%@'?", comment: "Settings > Advanced > Import settings: question before importing; %@ is the name of the file"), FileNameRules.onScreen(url.lastPathComponent))
        question.informativeText = NSLocalizedString("They replace all the settings of Nami on this Mac. To keep the current ones, export them first.", comment: "Settings > Advanced > Import settings: under the question before importing")
        question.addButton(withTitle: NSLocalizedString("Import", comment: "Settings > Advanced > Import settings: button that confirms"))
        question.addButton(withTitle: NSLocalizedString("Cancel", comment: "取消"))
        question.beginSheetModal(for: window) { [weak self] answer in
            guard answer == .alertFirstButtonReturn else { return }
            let changed = SettingsTransfer.apply(contents)
            DispatchQueue.main.async { self?.settingsImported(changed: changed) }
        }
    }

    private func settingsImported(changed: Int) {
        guard changed > 0 else {
            tell(NSLocalizedString("The settings are already those of the file", comment: "Settings > Advanced > Import settings: alert when the file changes nothing"), "")
            return
        }
        guard let window = view.window else { return }
        let done = NSAlert()
        done.messageText = NSLocalizedString("Settings imported", comment: "Settings > Advanced > Import settings: title of the alert after importing")
        done.informativeText = NSLocalizedString("Restart Nami to use them.", comment: "Settings > Advanced > Import settings: under the title of the alert after importing")
        done.addButton(withTitle: NSLocalizedString("Restart the app", comment: "Button of the alert on the language change: quits Nami and opens it again on the same tabs"))
        done.addButton(withTitle: NSLocalizedString("Not now", comment: "Button of the alert on the language change: the new language waits for the next launch"))
            .keyEquivalent = "\u{1b}"
        done.beginSheetModal(for: window) { answer in
            if answer == .alertFirstButtonReturn { Relaunch.start() }
        }
    }

    private func tell(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        if let window = view.window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
