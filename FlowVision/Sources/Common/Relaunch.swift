//
//  Relaunch.swift
//  Nami
//
//  Quits Nami and opens it again on what it was showing: the tabs of the window used last, each
//  on its folder or on the file it had open. The window comes back where it was, as at every
//  launch (saveLastUsedWindowFrame in ExternalOpen.swift).
//

import Cocoa

@MainActor
enum Relaunch {
    private static let tabsKey = "relaunchTabs"
    private static let shownKey = "relaunchShownTab"

    /// Waits until the process with the identifier $1 has quit, for 30 seconds at most, then opens
    /// the app at $2: two copies at once would read and write the same settings. macOS notes the
    /// end of an app about a tenth of a second after its process is gone, and until then `open`
    /// addresses the copy that has just quit and fails: hence the pause, and the new attempts.
    static let waitAndOpen = """
        n=0
        while kill -0 "$1" 2>/dev/null; do
            n=$((n + 1)); [ "$n" -gt 300 ] && exit 1
            sleep 0.1
        done
        n=0
        until sleep 0.4; /usr/bin/open "$2"; do
            n=$((n + 1)); [ "$n" -gt 20 ] && exit 1
        done
        """

    static func start() {
        // With a batch conversion running Nami asks first, and after a yes finishes the files in
        // progress: the helper starts when they are done, or its wait could end before Nami quits.
        guard BatchConvert.shared.quitsAtOnce(orAfterBatch: { start() }) else { return }
        // The same for the work in the windows of Edit/Annotate
        guard Annotate.shared.canQuit else { return Annotate.shared.review { if $0 { start() } } }
        saveTabs()
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", waitAndOpen, "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        do {
            try helper.run()
        } catch {
            log("Nami can't restart by itself: \(error)", level: .error)
            return
        }
        NSApp.terminate(nil)
        // Only reached when a sheet keeps Nami from quitting: nothing is left for the next launch
        helper.terminate()
        _ = takeTabs()
    }

    private static func saveTabs() {
        guard let window = LastUsedWindow.shared.windowController?.window else { return }
        let windows = window.tabbedWindows ?? [window]
        var paths: [String] = []
        var shown = 0
        for tab in windows {
            guard let pane = tab.windowController?.mainViewController else { continue }
            if tab === window { shown = paths.count }
            pane.fileDB.lock()
            let folder = pane.fileDB.curFolder
            pane.fileDB.unlock()
            paths.append(pane.publicVar.isInLargeView ? pane.largeImageView.file.path : folder)
        }
        UserDefaults.standard.set(paths, forKey: tabsKey)
        UserDefaults.standard.set(shown, forKey: shownKey)
    }

    /// The tabs to open again, once, and the position of the one on show. Files deleted in the
    /// meantime are left out.
    static func takeTabs() -> (items: [OpenedItem], shown: Int)? {
        let defaults = UserDefaults.standard
        guard let paths = defaults.stringArray(forKey: tabsKey) else { return nil }
        let shown = defaults.integer(forKey: shownKey)
        defaults.removeObject(forKey: tabsKey)
        defaults.removeObject(forKey: shownKey)
        var items: [OpenedItem] = []
        var shownItem = 0
        for (index, path) in paths.enumerated() {
            guard let url = URL(string: path) else { continue }
            let isFolder = path.hasSuffix("/")
            guard isFolder || FileManager.default.fileExists(atPath: url.path) else { continue }
            if index == shown { shownItem = items.count }
            items.append(OpenedItem(url: url, isDirectory: isFolder))
        }
        return items.isEmpty ? nil : (items, shownItem)
    }
}

@MainActor
extension AppDelegate {
    /// At launch after a restart asked by Nami, opens the tabs it was showing. Returns false when
    /// there are none, or when a file opened in the meantime already has a window: the tabs are
    /// forgotten all the same, or they would come back at a launch that has nothing to do with them.
    func reopenTabsAfterRelaunch() -> Bool {
        guard let (items, shown) = Relaunch.takeTabs(), windowControllers.isEmpty else { return false }
        if items.count == 1 {
            openInWindowUsedLast(items, asSelection: false)
        } else {
            openInNewTabs(items, asksFirst: false, showing: shown)
        }
        return true
    }
}
