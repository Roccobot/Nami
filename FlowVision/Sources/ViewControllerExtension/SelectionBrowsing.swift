//
//  SelectionBrowsing.swift
//  Nami
//
//  'When opening multiple files' set to Selection: the pane that shows the files opened together
//  lists only them, through the same filtering step as the name, tag and rating filters, so the
//  arrows browse them in the order of the grid and the position reads (2/3). The selection ends
//  when the pane goes to another folder.
//

import Cocoa

enum SelectionBrowsing {

    private final class Scope {
        let folderKey: String
        let names: Set<String>

        init(folderKey: String, names: Set<String>) {
            self.folderKey = folderKey
            self.names = names
        }
    }

    private static let lock = NSLock()
    private static let scopes = NSMapTable<ViewController, Scope>(keyOptions: .weakMemory, valueOptions: .strongMemory)

    /// Limits `pane` to `files`, which share the folder of the first one.
    static func begin(_ files: [URL], in pane: ViewController) {
        guard let folder = files.first?.deletingLastPathComponent() else { return }
        let scope = Scope(folderKey: key(folder), names: Set(files.map(nameKey)))
        lock.lock()
        scopes.setObject(scope, forKey: pane)
        lock.unlock()
    }

    static func end(for pane: ViewController) {
        lock.lock()
        scopes.removeObject(forKey: pane)
        lock.unlock()
    }

    /// The files Nami renames stay in the selection of `pane` under their new names.
    static func renamed(_ files: [(from: URL, to: URL)], in pane: ViewController) {
        lock.lock()
        defer { lock.unlock() }
        guard let scope = scopes.object(forKey: pane) else { return }
        let own = files.filter { key($0.from.deletingLastPathComponent()) == scope.folderKey && scope.names.contains(nameKey($0.from)) }
        let names = scope.names.subtracting(own.map { nameKey($0.from) }).union(own.map { nameKey($0.to) })
        scopes.setObject(Scope(folderKey: scope.folderKey, names: names), forKey: pane)
    }

    /// Called by switchDirByDirection before it lists a folder: another folder, or a neighbor
    /// folder reached by direction, ends the selection. Refreshing the same folder keeps it.
    static func willSwitch(to folder: String, direction: RightMouseGestureDirection, in pane: ViewController) {
        lock.lock()
        defer { lock.unlock() }
        guard let scope = scopes.object(forKey: pane) else { return }
        if direction != .zero || URL(string: folder).map(key) != scope.folderKey {
            scopes.removeObject(forKey: pane)
        }
    }

    /// Called by treeTraversal on the contents of `folder`: only the files of the selection
    /// remain when `folder` is the folder of the selection of `pane`.
    static func filter(_ contents: [URL], in folder: URL, for pane: ViewController) -> [URL] {
        lock.lock()
        let scope = scopes.object(forKey: pane)
        lock.unlock()
        guard let scope = scope, key(folder) == scope.folderKey else { return contents }
        return contents.filter { scope.names.contains(nameKey($0)) }
    }

    // Paths compared decoded and in one Unicode form, as file names can reach the app in either
    private static func key(_ folder: URL) -> String {
        folder.standardizedFileURL.path.precomposedStringWithCanonicalMapping
    }

    private static func nameKey(_ url: URL) -> String {
        url.lastPathComponent.precomposedStringWithCanonicalMapping
    }
}
