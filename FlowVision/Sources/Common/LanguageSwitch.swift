//
//  LanguageSwitch.swift
//  Nami
//
//  The language of Nami follows macOS: Italian when macOS prefers Italian, English otherwise
//  (the app ships only these two). View > English or macOS Language (⌃⌘L) chooses between
//  English and the language of macOS, for the next launch: nothing on screen changes until
//  then, and an alert offers to restart. Pressing it again before restarting goes back to the
//  language on screen, with no alert.
//
//  English is forced when the app's own domain holds AppleLanguages = ["en"]: AppKit reads it at
//  launch, so its own texts (system panels, the items it adds to the menus) follow too. Removing
//  the key hands the choice back to macOS. ⇧⌘L belongs to the hidden Show Log Window item.
//

import Cocoa

@MainActor
final class LanguageSwitch: NSObject {
    static let shared = LanguageSwitch()

    private static let languagesKey = "AppleLanguages"
    /// The languages chosen for Nami in System Settings, kept while English replaces them.
    private static let replacedKey = "languagesBeforeEnglish"
    /// Set once the AppleLanguages left by the old Language menu of the settings is cleared.
    private static let migratedKey = "languageFollowsMacOSMigrated"

    /// The languages the app ships, development language first, e.g. ["en", "it"].
    let available: [String]
    let development: String
    /// The language Nami runs in, from launch to quit.
    let running: String

    /// What a press of the shortcut leads to.
    enum Outcome: Equatable {
        /// The next launch is in another language
        case needsRestart
        /// The language on screen is the chosen one again
        case undone
        /// English and the language of macOS are the same: nothing to restart for
        case sameLanguage
    }

    private var english: String { available.first { $0 == "en" } ?? development }
    private var isAsking = false

    private override init() {
        let bundle = Bundle.main
        let development = bundle.developmentLocalization ?? "en"
        self.development = development
        available = [development] + bundle.localizations.filter { $0 != "Base" && $0 != development }
        let launched = bundle.preferredLocalizations.first ?? development
        running = available.contains(launched) ? launched : development
        super.init()
    }

    // MARK: State

    /// AppleLanguages in the app's own domain only (this command, or System Settings > Language &
    /// Region > Applications, write it there), not the merged value of macOS.
    private var ownLanguages: [String]? {
        guard let identifier = Bundle.main.bundleIdentifier else { return nil }
        return UserDefaults.standard.persistentDomain(forName: identifier)?[Self.languagesKey] as? [String]
    }

    var isEnglishForced: Bool {
        guard let first = ownLanguages?.first else { return false }
        return first == "en" || first.hasPrefix("en-")
    }

    /// The language of the next launch: the first one of the app's own list, or of macOS without
    /// one, that Nami ships, otherwise the development one.
    var nextLanguage: String {
        let preferences = ownLanguages
            ?? CFPreferencesCopyValue(Self.languagesKey as CFString, kCFPreferencesAnyApplication,
                                      kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
        for preference in preferences {
            if available.contains(preference) { return preference }
            let code = String(preference.split(separator: "-").first ?? Substring(preference))
            if available.contains(code) { return code }
        }
        return development
    }

    // MARK: Launch and switch

    /// Called once, at launch.
    func prepareAtLaunch() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.migratedKey) else { return }
        // The old menu of the settings could leave Italian (or another language) here, which
        // would beat macOS forever: only forced English stays.
        if ownLanguages != nil && !isEnglishForced {
            defaults.removeObject(forKey: Self.languagesKey)
        }
        defaults.set(true, forKey: Self.migratedKey)
    }

    /// ⌃⌘L: English and the language of macOS in turn.
    @objc func toggleLanguage(_ sender: Any?) {
        guard !isAsking else { return }
        switch choose() {
        case .needsRestart:
            askToRestart()
        case .undone:
            break
        case .sameLanguage:
            let name = Locale(identifier: running).localizedString(forLanguageCode: running) ?? running
            Toast.shared.show(isEnglishForced
                ? NSLocalizedString("Language: English", comment: "Notice: Nami is in English now")
                : String(format: NSLocalizedString("macOS language (%@)", comment: "Notice: Nami follows the language of macOS again; %@ is the name of that language, written in that language"), name),
                              symbol: "character.bubble")
        }
    }

    /// Stores the other choice for the next launch, and says what it leads to.
    func choose() -> Outcome {
        let defaults = UserDefaults.standard
        let previous = nextLanguage
        if isEnglishForced {
            if let replaced = defaults.stringArray(forKey: Self.replacedKey) {
                defaults.set(replaced, forKey: Self.languagesKey)
                defaults.removeObject(forKey: Self.replacedKey)
            } else {
                defaults.removeObject(forKey: Self.languagesKey)
            }
        } else {
            if let own = ownLanguages { defaults.set(own, forKey: Self.replacedKey) }
            defaults.set([english], forKey: Self.languagesKey)
        }
        if nextLanguage != running { return .needsRestart }
        return previous == running ? .sameLanguage : .undone
    }

    private func askToRestart() {
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Quit Nami completely and reopen it to apply the language change.", comment: "Alert after View > English or macOS Language")
        alert.addButton(withTitle: NSLocalizedString("Restart the app", comment: "Button of the alert on the language change: quits Nami and opens it again on the same tabs"))
        alert.addButton(withTitle: NSLocalizedString("Not now", comment: "Button of the alert on the language change: the new language waits for the next launch"))
            .keyEquivalent = "\u{1b}"
        isAsking = true
        let answer = alert.runModal()
        isAsking = false
        if answer == .alertFirstButtonReturn { Relaunch.start() }
    }
}

// MARK: - Menu item

@MainActor
extension AppDelegate {
    /// View > English or macOS Language (⌃⌘L), right after Change Theme. The item targets
    /// LanguageSwitch, which leaves it always enabled: AppDelegate disables its own items when no
    /// browser window is main, for example with Settings in front.
    func installLanguageMenuItem() {
        LanguageSwitch.shared.prepareAtLaunch()
        let item = NSMenuItem(title: NSLocalizedString("English or macOS Language", comment: "View menu: switches between English and the language of macOS"),
                              action: #selector(LanguageSwitch.toggleLanguage(_:)), keyEquivalent: "l")
        item.keyEquivalentModifierMask = [.control, .command]
        item.target = LanguageSwitch.shared
        let after = viewMenu.items.firstIndex { $0.action == #selector(toggleOppositeTheme(_:)) }
            ?? viewMenu.items.firstIndex(of: darkModeMenuItem)
        viewMenu.insertItem(item, at: after.map { $0 + 1 } ?? viewMenu.numberOfItems)
    }
}
