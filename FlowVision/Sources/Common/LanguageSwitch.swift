//
//  LanguageSwitch.swift
//  Nami
//
//  The language of Nami follows macOS: Italian when macOS prefers Italian, English otherwise
//  (the app ships only these two). View > English or macOS Language (⌃⌘L) swaps English and the
//  language of macOS at once, with no restart, and confirms it with a toast as in Difform.
//  ⇧⌘L belongs to the hidden Show Log Window item.
//
//  English is forced when the app's own domain holds AppleLanguages = ["en"]. Writing the key
//  also makes the next launch start in English, AppKit's own texts (system panels, the Services
//  menu) included; removing it hands the choice back to macOS.
//
//  Switching on the fly: the main bundle answers string lookups from the .lproj folder of the new
//  language (LanguageRoutedBundle), so menus, windows and nibs built afterwards come out in it;
//  InterfaceTranslator rewrites the texts already on screen; AppDelegate rebuilds the parts the
//  code builds once (browser toolbars and titles, settings window); .namiLanguageDidChange tells
//  the rest.
//

import Cocoa
import Settings

extension Notification.Name {
    /// Posted on the main thread after Nami has switched language. Parts built in code that keep
    /// texts on screen rebuild them here.
    static let namiLanguageDidChange = Notification.Name("NamiLanguageDidChange")
}

@MainActor
final class LanguageSwitch: NSObject {
    static let shared = LanguageSwitch()

    private static let languagesKey = "AppleLanguages"
    /// Set once the AppleLanguages left by the old Language menu of the settings is cleared.
    private static let migratedKey = "languageFollowsMacOSMigrated"

    /// The languages the app ships, development language first, e.g. ["en", "it"].
    let available: [String]
    let development: String
    /// The language AppKit loaded at launch: the bundle's own lookups answer in it.
    let launchLanguage: String
    /// The language on screen now.
    private(set) var current: String

    private var english: String { available.first { $0 == "en" } ?? development }

    private override init() {
        let bundle = Bundle.main
        let development = bundle.developmentLocalization ?? "en"
        let shipped = bundle.localizations.filter { $0 != "Base" && $0 != development }
        self.development = development
        available = [development] + shipped
        let launched = bundle.preferredLocalizations.first ?? development
        launchLanguage = available.contains(launched) ? launched : development
        current = launchLanguage
        super.init()
    }

    // MARK: State

    /// AppleLanguages in the app's own domain only (the old settings menu or System Settings >
    /// Language & Region > Applications write it there), not the merged value of macOS.
    private var ownLanguages: [String]? {
        guard let identifier = Bundle.main.bundleIdentifier else { return nil }
        return UserDefaults.standard.persistentDomain(forName: identifier)?[Self.languagesKey] as? [String]
    }

    var isEnglishForced: Bool {
        guard let first = ownLanguages?.first else { return false }
        return first == "en" || first.hasPrefix("en-")
    }

    /// The language Nami shows when it follows macOS: the first language of macOS (or the one
    /// chosen for Nami in System Settings) that the app ships, otherwise the development one.
    var macOSLanguage: String {
        let preferences: [String]
        if let own = ownLanguages, !isEnglishForced {
            preferences = own
        } else {
            preferences = CFPreferencesCopyValue(Self.languagesKey as CFString, kCFPreferencesAnyApplication,
                                                 kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
        }
        for preference in preferences {
            if available.contains(preference) { return preference }
            let code = String(preference.split(separator: "-").first ?? Substring(preference))
            if available.contains(code) { return code }
        }
        return development
    }

    // MARK: Launch and switch

    /// Called once the main menu exists, before the first browser window opens.
    func prepareAtLaunch() {
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: Self.migratedKey) {
            // The old menu of the settings could leave Italian (or another language) here, which
            // would beat macOS forever: only forced English stays.
            if ownLanguages != nil && !isEnglishForced {
                defaults.removeObject(forKey: Self.languagesKey)
            }
            defaults.set(true, forKey: Self.migratedKey)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeKey(_:)),
                                               name: NSWindow.didBecomeKeyNotification, object: nil)
        // Right after the migration AppKit may have loaded another language: correct it quietly.
        apply(isEnglishForced ? english : macOSLanguage)
    }

    /// ⌃⌘L: English and the language of macOS in turn.
    @objc func toggleLanguage(_ sender: Any?) {
        let text: String
        if isEnglishForced {
            UserDefaults.standard.removeObject(forKey: Self.languagesKey)
            let language = macOSLanguage
            apply(language)
            let name = Locale(identifier: language).localizedString(forLanguageCode: language) ?? language
            text = String(format: NSLocalizedString("macOS language (%@)", comment: "Notice: Nami follows the language of macOS again; %@ is the name of that language, written in that language"), name)
        } else {
            UserDefaults.standard.set([english], forKey: Self.languagesKey)
            apply(english)
            text = NSLocalizedString("Language: English", comment: "Notice: Nami is in English now")
        }
        // After the windows have rebuilt their texts in the new language.
        DispatchQueue.main.async { Toast.shared.show(text, symbol: "character.bubble") }
    }

    private func apply(_ language: String) {
        guard language != current else { return }
        current = language
        LanguageRoutedBundle.route(to: language == launchLanguage ? nil : language)
        InterfaceTranslator.shared.translateAll(to: language)
        (NSApp.delegate as? AppDelegate)?.rebuildForLanguageChange()
        NotificationCenter.default.post(name: .namiLanguageDidChange, object: self)
    }

    /// A window that appears after a switch gets one pass too, in case some text of its nib
    /// reached it in the language of the launch.
    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard current != launchLanguage, let window = notification.object as? NSWindow,
              !(window.windowController is WindowController) else { return }
        InterfaceTranslator.shared.translateOnce(window, to: current)
    }
}

// MARK: - String lookups in the chosen language

/// The class the main bundle (and the Settings package's bundle) takes once Nami switches
/// language: its lookups read the .lproj folder of that language, which stays outside the swap,
/// so there is no recursion. With no route the bundle behaves as AppKit loaded it.
final class LanguageRoutedBundle: Bundle, @unchecked Sendable {
    private static let lock = NSLock()
    private static var routes: [ObjectIdentifier: Bundle] = [:]

    /// Routes the lookups of the app's bundles to `language`, or back to the launch language.
    static func route(to language: String?) {
        var bundles = [Bundle.main]
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Settings_Settings.bundle"),
           let settings = Bundle(url: url) {
            bundles.append(settings)
        }
        for bundle in bundles {
            // Only a plain NSBundle takes the swap: a subclass would lose its own behaviour.
            if type(of: bundle) == Bundle.self {
                object_setClass(bundle, LanguageRoutedBundle.self)
            }
            guard type(of: bundle) == LanguageRoutedBundle.self else { continue }
            var target: Bundle?
            if let language, let folder = bundle.resourceURL?.appendingPathComponent("\(language).lproj"),
               FileManager.default.fileExists(atPath: folder.path) {
                target = Bundle(url: folder)
            }
            lock.lock()
            routes[ObjectIdentifier(bundle)] = target
            lock.unlock()
        }
    }

    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        Self.lock.lock()
        let target = Self.routes[ObjectIdentifier(self)]
        Self.lock.unlock()
        if let target {
            return target.localizedString(forKey: key, value: value, table: tableName)
        }
        return super.localizedString(forKey: key, value: value, table: tableName)
    }
}

// MARK: - Menu item and the parts the code builds once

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

    /// Browser windows: title, statistics and toolbar again, tooltips of the visible thumbnails.
    /// Settings: a new window on the pane it showed, since the panes keep their titles.
    func rebuildForLanguageChange() {
        for case let windowController as WindowController in windowControllers {
            for pane in windowController.paneViewControllers {
                pane.setWindowTitle()
                (pane.collectionView?.visibleItems() as? [CustomCollectionViewItem])?.forEach { $0.setTooltip() }
            }
            windowController.updateToolbar()
        }
        rebuildSettingsWindow()
    }

    private func rebuildSettingsWindow() {
        // No settings window yet: it is built in the new language when it opens. Once one exists,
        // the lazy controller is already made and reading it creates nothing.
        guard NSApp.windows.contains(where: { $0.windowController is SettingsWindowController }) else { return }
        let old = settingsWindowController
        guard let window = old.window else { return }
        let panes = (window.contentViewController?.children ?? []).compactMap { $0 as? SettingsPane }
        // Every pane is built with init(), as in AppDelegate.
        let fresh = panes.compactMap { (pane: SettingsPane) -> SettingsPane? in
            let controller: NSViewController = pane
            return type(of: controller).init(nibName: nil, bundle: nil) as? SettingsPane
        }
        guard !fresh.isEmpty, fresh.count == panes.count else { return }

        let wasVisible = window.isVisible
        let previousKey = window.isKeyWindow ? nil : NSApp.keyWindow
        let activePane = window.toolbar?.selectedItemIdentifier.map { Settings.PaneIdentifier(fromToolbarItemIdentifier: $0) }
        // Hand the saved position to the new window: two windows cannot share an autosave name.
        let autosaveName = window.frameAutosaveName
        if !autosaveName.isEmpty {
            window.saveFrame(usingName: autosaveName)
            window.setFrameAutosaveName("")
        }
        window.orderOut(nil)
        settingsWindowController = SettingsWindowController(panes: fresh, animated: old.isAnimated,
                                                            hidesToolbarForSingleItem: old.hidesToolbarForSingleItem)
        guard wasVisible else { return }
        settingsWindowController.show(pane: activePane)
        if let previousKey, previousKey.isVisible {
            previousKey.makeKeyAndOrderFront(nil)
        }
    }
}
