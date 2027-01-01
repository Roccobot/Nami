//
//  ThumbStoreOptions.swift
//  Nami
//
//  The thumbnails kept on the disk (Common/ThumbStore.swift): where they are for the app, and their
//  options in the Advanced pane of the settings: whether to keep them, how much room they can take,
//  for how long, and a button that throws them away.
//

import Cocoa

extension ThumbStore {
    static let shared: ThumbStore = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let place = caches.appendingPathComponent(Bundle.main.bundleIdentifier ?? "Nami", isDirectory: true)
        return ThumbStore(root: place.appendingPathComponent("Thumbnails", isDirectory: true), limits: { ThumbStoreOptions.limits })
    }()
}

enum ThumbStoreOptions {
    static let isOnKey = "keepsThumbnails"
    /// In millions of bytes.
    static let sizeKey = "keptThumbnailsSize"
    static let daysKey = "keptThumbnailsDays"

    static let sizes = [500, 1000, 2000, 5000, 10_000]
    static let days = [3, 7, 14, 30]

    static var limits: ThumbStore.Limits {
        let defaults = UserDefaults.standard
        var limits = ThumbStore.Limits()
        limits.isOn = defaults.object(forKey: isOnKey) as? Bool ?? limits.isOn
        if let size = defaults.object(forKey: sizeKey) as? Int, size > 0 { limits.size = size * 1_000_000 }
        if let days = defaults.object(forKey: daysKey) as? Int, days > 0 { limits.days = days }
        return limits
    }

    /// A choice among these, the nearest one when the preferences have another.
    private static func place(of value: Int, in choices: [Int]) -> Int {
        choices.indices.min { abs(choices[$0] - value) < abs(choices[$1] - value) } ?? 0
    }

    private static func set(_ value: Any, for key: String) {
        UserDefaults.standard.set(value, forKey: key)
        NotificationCenter.default.post(name: ViewerOptions.changed, object: nil)
        ThumbStore.shared.tidy()
    }

    /// The rows of the Advanced pane.
    static func rows() -> [PaneRow] {
        let isOn = OptionCheckbox(NSLocalizedString("Keep thumbnails on the disk", comment: "Advanced settings: checkbox after 'Saved thumbnails:'; the thumbnails of the folders already seen are saved, and are there at once the next time"),
                                  value: { limits.isOn }, change: { set($0, for: isOnKey) })
        let option = InfoButton.beside(isOn, NSLocalizedString("Folders you have already seen open at once, even after a restart. When the space runs out, Nami deletes the thumbnails of the folders you haven't opened for the longest time; the days count from the last time you opened a folder. Thumbnails stay on this Mac. Those of files on a disk image are never saved.", comment: "Advanced settings: text of the ⓘ next to the checkbox 'Keep thumbnails on the disk'"))
        let size = ThumbStoreMenu(sizes.map { String(format: NSLocalizedString("Up to %@", comment: "Advanced settings: item of the menu with the most room the saved thumbnails can take; %@ is a size, as in Up to 1 GB"), $0 < 1000 ? "\($0) MB" : "\($0 / 1000) GB") },
                                  value: { place(of: limits.size / 1_000_000, in: sizes) }, change: { set(sizes[$0], for: sizeKey) })
        let time = ThumbStoreMenu(days.map { String(format: NSLocalizedString("Delete after %lld days", comment: "Advanced settings: item of the menu with the days after which the thumbnails of a folder not opened are deleted; %lld is 3 or more"), $0) },
                                  value: { place(of: limits.days, in: days) }, change: { set(days[$0], for: daysKey) })
        let menus = NSStackView(views: [size, time])
        menus.spacing = 8
        return [PaneRow(label: SettingsLayout.caption(NSLocalizedString("Saved thumbnails:", comment: "Advanced settings: label of the options on the thumbnails kept on the disk")), content: option),
                PaneRow(content: menus), PaneRow(content: ThumbStoreRoom())]
    }
}

/// A menu that only counts while the thumbnails are kept.
private final class ThumbStoreMenu: OptionMenu {
    override func refresh() {
        super.refresh()
        isEnabled = ThumbStoreOptions.limits.isOn
    }
}

/// The button that deletes the saved thumbnails, and how much they take.
final class ThumbStoreRoom: NSStackView {
    let button = NSButton(title: NSLocalizedString("Delete saved thumbnails", comment: "Advanced settings: button that deletes all the saved thumbnails"), target: nil, action: #selector(empty(_:)))
    let note = NSTextField(labelWithString: "")

    convenience init() {
        self.init(frame: .zero)
        note.textColor = .secondaryLabelColor
        button.target = self
        setViews([button, note], in: .leading)
        spacing = 8
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: ViewerOptions.changed, object: nil)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { refresh() }
    }

    @objc func refresh() {
        ThumbStore.shared.measure { [weak self] bytes in
            guard let self else { return }
            button.isEnabled = bytes > 0
            note.stringValue = bytes == 0 ? NSLocalizedString("No saved thumbnails", comment: "Advanced settings: next to the button 'Delete saved thumbnails'")
                : String(format: NSLocalizedString("%@ used", comment: "Advanced settings: next to the button 'Delete saved thumbnails'; %@ is the room the saved thumbnails take, as in 312 MB used"), ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
        }
    }

    @objc private func empty(_ sender: Any?) {
        ThumbStore.shared.empty { [weak self] in self?.refresh() }
    }
}
