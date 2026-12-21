//
//  Updater.swift
//  Nami
//
//  Automatic updates with Sparkle 2, from the appcast named by `SUFeedURL` in Info.plist
//  (Nami/appcast.xml of the site's repository, written at each release by scripts/release.sh).
//  Automatic checks are on from the first launch (`SUEnableAutomaticChecks`), once a day; Nami >
//  Check for Updates checks at once. An update is installed only if its zip carries a valid EdDSA
//  signature for `SUPublicEDKey`, besides the Developer ID signature that macOS checks.
//
//  The updater runs only in the release build (bundle identifier com.roccobot.nami): the debug
//  build and the test copies must not talk to the feed or write Sparkle's settings in the
//  owner's defaults.
//  Author: Rocco Casadei, a.k.a. Roccobot
//

import Cocoa
import Sparkle

@MainActor
final class Updater: NSObject, NSMenuItemValidation {
    static let shared = Updater()

    /// The only build that updates itself.
    static let releaseBundleIdentifier = "com.roccobot.nami"
    /// The appcast, served by GitHub Pages; Info.plist's `SUFeedURL` says the same.
    static let feedURL = "https://roccobot.github.io/Nami/appcast.xml"

    private var controller: SPUStandardUpdaterController?

    /// Why the updater did not start, or `nil` once it runs.
    private(set) var reasonNotStarted: String? = "not started yet"

    private override init() {
        super.init()
    }

    /// Why the updater stays off, or `nil` when it may start.
    static func reasonNotToStart(bundleIdentifier: String?, feedURL: String?, publicEDKey: String?) -> String? {
        guard bundleIdentifier == releaseBundleIdentifier else {
            return "not the release build (\(bundleIdentifier ?? "no bundle identifier"))"
        }
        guard let feedURL, let url = URL(string: feedURL), url.scheme == "https", url.host != nil else {
            return "no HTTPS feed URL (SUFeedURL)"
        }
        guard let publicEDKey, isEd25519PublicKey(publicEDKey) else {
            return "no EdDSA public key (SUPublicEDKey)"
        }
        return nil
    }

    /// A Sparkle EdDSA public key: 32 bytes, base64 encoded (`generate_keys` prints it).
    static func isEd25519PublicKey(_ text: String) -> Bool {
        Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines))?.count == 32
    }

    /// Called once, when launching is over.
    func start() {
        guard controller == nil else { return }
        let info = Bundle.main.infoDictionary ?? [:]
        reasonNotStarted = Self.reasonNotToStart(bundleIdentifier: Bundle.main.bundleIdentifier,
                                                 feedURL: info["SUFeedURL"] as? String,
                                                 publicEDKey: info["SUPublicEDKey"] as? String)
        if let reasonNotStarted {
            log("Updater off: \(reasonNotStarted)")
            return
        }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    }

    /// Nami > Check for Updates: Sparkle's own window shows the outcome, even when Nami is up to date.
    @objc func checkForUpdates(_ sender: Any?) {
        controller?.checkForUpdates(sender)
    }

    /// Disabled while a check or an update is under way, and when the updater does not run.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard menuItem.action == #selector(checkForUpdates(_:)) else { return true }
        return controller?.updater.canCheckForUpdates ?? false
    }
}

// MARK: - The Nami menu

@MainActor
extension AppDelegate {
    /// Nami > About Nami opens AppKit's panel in the middle of the screen, as every window of the
    /// app, and Check for Updates follows it. Called before installLanguageMenuItem, whose language
    /// pass translates the new item.
    func installAboutAndUpdateMenuItems() {
        guard let appMenu = NSApp.mainMenu?.items.first?.submenu else { return }
        let aboutIndex = appMenu.items.firstIndex { $0.action == #selector(NSApplication.orderFrontStandardAboutPanel(_:)) }
        if let aboutIndex {
            let about = appMenu.items[aboutIndex]
            about.action = #selector(showAbout(_:))
            about.target = self
        }
        let item = NSMenuItem(title: NSLocalizedString("Check for Updates…", comment: "Nami menu: checks at once whether a newer version of Nami is out"),
                              action: #selector(Updater.checkForUpdates(_:)), keyEquivalent: "")
        item.target = Updater.shared
        appMenu.insertItem(item, at: aboutIndex.map { $0 + 1 } ?? 0)
    }

    /// AppKit's About panel has no controller of ours: it is placed when it appears.
    @objc func showAbout(_ sender: Any?) {
        let shown = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        NSApp.orderFrontStandardAboutPanel(sender)
        guard let panel = NSApp.windows.first(where: { $0.isVisible && !shown.contains(ObjectIdentifier($0)) }),
              let screen = NSApp.keyWindow?.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: (visible.midX - panel.frame.width / 2).rounded(),
                                     y: (visible.midY - panel.frame.height / 2).rounded()))
    }
}
