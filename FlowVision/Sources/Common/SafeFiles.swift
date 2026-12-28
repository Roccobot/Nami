//
//  SafeFiles.swift
//  Nami
//
//  The file operations that must never leave a file half done, with no interface in them: the
//  rules for the name a person types, renaming (one item or a batch) that goes back to the
//  original names when anything stops it, and copying or moving over an existing item, which is
//  deleted only once the new one is in its place. FileOperation.swift adds dialogs, notices and
//  the tag index; Tests/run_safe_files_regression.py compiles this file on its own.
//

import Foundation

// MARK: - Names

enum FileNameRules {
    enum Problem {
        case empty
        /// '.' and '..' are the folder itself and its parent.
        case reserved
        case tooLong
    }

    /// No volume of macOS takes longer names, counted in UTF-16 units. APFS counts accented
    /// letters twice, so a name within the limit can still be refused by the disk.
    static let maxLength = 255

    /// A file name without its extension, and the extension without its dot. A folder has no
    /// extension, and neither do names like '.hidden', 'name.' or 'Mr. Smith'.
    static func split(_ name: String, isFolder: Bool) -> (base: String, ext: String) {
        let whole = name as NSString
        let ext = whole.pathExtension
        guard !isFolder, !ext.isEmpty else { return (name, "") }
        return (whole.substring(to: whole.length - (ext as NSString).length - 1), ext)
    }

    /// What goes on disk for a typed name: as in the Finder, '/' is written as ':', which macOS
    /// shows as '/'. A '/' left in a path would point to another folder.
    static func onDisk(_ typed: String) -> String {
        typed.replacingOccurrences(of: "/", with: ":").replacingOccurrences(of: "\0", with: "")
    }

    /// A name on disk as it is written on screen: as in the Finder, ':' is shown as '/'. Only for
    /// what a person reads: a path keeps the name of the disk.
    static func onScreen(_ name: String) -> String {
        name.replacingOccurrences(of: ":", with: "/")
    }

    /// The last part of a path of the file list as it is written on screen. The virtual folders
    /// of the Finder tags are named after their tag, which is not a file name and stays as it is.
    static func onScreen(lastOf path: String) -> String {
        let name = ((path.removingPercentEncoding ?? path) as NSString).lastPathComponent
        return path.hasPrefix("file:///VirtualFinderTagsFolder") || path.hasPrefix("/VirtualFinderTagsFolder") ? name : onScreen(name)
    }

    static func problem(in name: String) -> Problem? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .empty }
        if name == "." || name == ".." { return .reserved }
        if name.precomposedStringWithCanonicalMapping.utf16.count > maxLength { return .tooLong }
        return nil
    }

    /// The new name on disk of `original` from the two fields of the rename dialog. `ext` is nil
    /// while the extension is locked: the file keeps its own, and typing it after the name (as a
    /// pasted full name does) doesn't double it. An empty base gives an empty name.
    static func renamed(_ original: String, isFolder: Bool, base: String, ext: String?) -> String {
        let old = split(original, isFolder: isFolder)
        var base = base
        let newExt: String
        if let ext = ext {
            newExt = String(ext.trimmingCharacters(in: .whitespacesAndNewlines).drop { $0 == "." })
        } else {
            newExt = old.ext
            let suffix = "." + old.ext
            if !old.ext.isEmpty, base.lowercased().hasSuffix(suffix.lowercased()),
               !old.base.lowercased().hasSuffix(suffix.lowercased()) {
                base = String(base.dropLast(suffix.count))
            }
        }
        if base.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "" }
        return onDisk(newExt.isEmpty ? base : base + "." + newExt)
    }

    /// The part of a name typed for a batch that comes before the number: what follows the last
    /// dot goes away only when it is the extension of one of the files, so 'Mare.2027' is kept.
    static func batchBase(_ typed: String, extensions: [String]) -> String {
        let (base, ext) = split(typed, isFolder: false)
        return !ext.isEmpty && extensions.contains { $0.lowercased() == ext.lowercased() } ? base : typed
    }

    /// Two names with the same key can't live in one folder on the usual disks of macOS.
    static func sameNameKey(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.folding(options: .caseInsensitive, locale: nil)
    }
}

// MARK: - Failures

/// An item of a file operation that did not succeed, for the single notice at the end.
struct FileFailure {
    let name: String
    let reason: String

    init(_ url: URL, _ error: Error) {
        name = FileNameRules.onScreen(url.lastPathComponent)
        reason = Self.reason(for: error, at: url)
    }

    /// The common reasons in the language of the app; the others as macOS words them.
    static func reason(for error: Error, at url: URL) -> String {
        if let own = error as? SafeFiles.Refusal { return own.reason }
        let error = error as NSError
        let posix = (error.userInfo[NSUnderlyingErrorKey] as? NSError).flatMap { $0.domain == NSPOSIXErrorDomain ? $0.code : nil }
            ?? (error.domain == NSPOSIXErrorDomain ? error.code : 0)
        let cocoa = error.domain == NSCocoaErrorDomain ? CocoaError.Code(rawValue: error.code) : nil
        // -5000 is what writing the Finder tags answers without permission
        let denied = [Int(EPERM), Int(EACCES)].contains(posix) || cocoa == .fileWriteNoPermission || cocoa == .fileReadNoPermission
            || (error.domain == NSOSStatusErrorDomain && error.code == -5000)
        if denied && SafeFiles.isLocked(url) {
            return NSLocalizedString("It's locked in the Finder.", comment: "File operation notice: why the item was not changed (Locked is checked in the Finder's Get Info window)")
        }
        if denied {
            return NSLocalizedString("You don't have permission for this item or its folder.", comment: "File operation notice: why the item was not changed")
        }
        if posix == Int(ENOSPC) || posix == Int(EDQUOT) || cocoa == .fileWriteOutOfSpace {
            return NSLocalizedString("There isn't enough space on the disk.", comment: "File operation notice: why the item was not copied or moved")
        }
        if posix == Int(EEXIST) || cocoa == .fileWriteFileExists {
            return NSLocalizedString("An item with the same name already exists.", comment: "File operation notice: why the item was not copied, moved or renamed")
        }
        if posix == Int(ENOENT) || cocoa == .fileNoSuchFile || cocoa == .fileReadNoSuchFile {
            return NSLocalizedString("It no longer exists.", comment: "File operation notice: why the item was not changed")
        }
        if posix == Int(ENAMETOOLONG) || posix == Int(EILSEQ) || cocoa == .fileWriteInvalidFileName {
            return NSLocalizedString("The disk doesn't accept this name.", comment: "File operation notice: why the item was not renamed")
        }
        return error.localizedFailureReason ?? error.localizedDescription
    }
}

// MARK: - Operations

enum SafeFiles {
    /// Reasons that are Nami's own and not macOS's.
    enum Refusal: Error {
        case lockedTarget
        case volume
        case containsSource
        case message(String)

        var reason: String {
            switch self {
            case .lockedTarget:
                return NSLocalizedString("The item to replace is locked or contains locked items.", comment: "File operation notice: why the item was not copied or moved over an existing one")
            case .volume:
                return NSLocalizedString("It's a disk.", comment: "File operation notice: why the item was not moved or renamed (the top folder of a mounted disk)")
            case .containsSource:
                return NSLocalizedString("cannot-replace-source", comment: "不能替换源项目或包含它的文件夹。")
            case .message(let text):
                return text
            }
        }
    }

    enum MoveResult {
        case moved
        /// On another volume: the copy is complete, but the source could not be deleted.
        case sourceLeft(Error)
    }

    struct ReplaceResult {
        var move = MoveResult.moved
        /// The new item is in place, but the old one could be neither deleted nor put in the
        /// Trash: what is left of it, under a visible name, and what stopped it.
        var oldLeft: (url: URL, error: Error)?
    }

    private static let fm = FileManager.default

    // MARK: Questions

    /// Whether something has this path, a broken symbolic link included.
    static func exists(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0
    }

    static func isLocked(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE) != 0
    }

    /// The path as the disk spells it, without following a final symbolic link.
    static func canonicalPath(_ url: URL) -> String {
        // A new URL: resource values stay cached in the one that asked for them
        let fresh = URL(fileURLWithPath: url.path)
        return (try? fresh.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath ?? url.path
    }

    /// The URL of a renamed item as a listing of its folder spells it: typed letters and the ones
    /// on disk can have different Unicode forms.
    static func asListed(_ url: URL) -> URL {
        var parts = URLComponents()
        parts.scheme = "file"
        parts.host = ""
        parts.path = url.deletingLastPathComponent().path + "/" + (canonicalPath(url) as NSString).lastPathComponent
            + (url.hasDirectoryPath ? "/" : "")
        // The only character that listings escape and URLComponents doesn't
        parts.percentEncodedPath = parts.percentEncodedPath.replacingOccurrences(of: ";", with: "%3B")
        return parts.url ?? url
    }

    private static func device(_ url: URL) -> dev_t? {
        var info = stat()
        return lstat(url.path, &info) == 0 ? info.st_dev : nil
    }

    private static func isMountPoint(_ url: URL) -> Bool {
        guard let own = device(url), let parent = device(url.deletingLastPathComponent().resolvingSymlinksInPath()) else { return false }
        return own != parent
    }

    /// Asks everything that can be known before touching an item that has to be deleted: a folder
    /// is emptied one file at a time, and stopping halfway would lose the files already gone.
    private static func checkDeletable(_ url: URL) throws {
        if isLocked(url) { throw Refusal.lockedTarget }
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else { return }
        let items: [URL]
        do {
            items = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        } catch {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path])
        }
        if !items.isEmpty && access(url.path, W_OK | X_OK) != 0 {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path])
        }
        for item in items { try checkDeletable(item) }
    }

    /// A hidden name in the folder of `url`, so that a rename is enough to swap the two.
    private static func sibling(of url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(".nami-\(UUID().uuidString)")
    }

    // MARK: Copy, move, replace

    /// Copies `source` to `dest`, which must be free. A copy that stops halfway is deleted.
    static func copy(_ source: URL, to dest: URL) throws {
        if exists(dest) { throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: dest.path]) }
        do {
            try fm.copyItem(at: source, to: dest)
        } catch {
            // Someone else's item took the name in the meantime: it isn't ours to delete. The same
            // error with another path is about two items inside the copy (names that differ only
            // in case, coming from a disk that tells them apart)
            let taken = error as? CocoaError
            if taken?.code != .fileWriteFileExists || !isAbout(dest, taken) { discard(dest) }
            throw error
        }
    }

    private static func isAbout(_ dest: URL, _ error: CocoaError?) -> Bool {
        let paths = [NSFilePathErrorKey, "NSDestinationFilePath"].compactMap { error?.userInfo[$0] as? String }
        return paths.contains(dest.path)
    }

    /// Moves `source` to `dest`, which must be free.
    static func move(_ source: URL, to dest: URL) throws -> MoveResult {
        if isMountPoint(source) { throw Refusal.volume }
        let folder = dest.deletingLastPathComponent().resolvingSymlinksInPath()
        if device(source) == device(folder) {
            try fm.moveItem(at: source, to: dest)
            return .moved
        }
        try copy(source, to: dest)
        do {
            try fm.removeItem(at: source)
        } catch {
            return .sourceLeft(error)
        }
        return .moved
    }

    /// Puts `source`, copied or moved, in the place of `target`. The new item arrives first under
    /// a temporary name in the same folder; then the old one is set aside, the new one takes the
    /// name, and only at the end the old one is deleted. Whatever stops it before the swap,
    /// `target` and `source` are back as they were. After the swap there is no way back, as the
    /// old folder may be half empty: the new item stays, and what is left of the old one goes to
    /// the Trash or, where there is none, keeps a visible name.
    /// FileManager.replaceItemAt is not enough here: it refuses symbolic links, keeps the old
    /// spelling of the name, and with a locked file inside a folder it answers an error after
    /// having swapped the two.
    static func replace(_ target: URL, with source: URL, moving: Bool,
                        trash: (URL) throws -> Void = { try fm.trashItem(at: $0, resultingItemURL: nil) }) throws -> ReplaceResult {
        if moving && isMountPoint(source) { throw Refusal.volume }
        try checkDeletable(target)

        let incoming = sibling(of: target), aside = sibling(of: target)
        let renames = moving && device(source) == device(target.deletingLastPathComponent().resolvingSymlinksInPath())
        if renames {
            try fm.moveItem(at: source, to: incoming)
        } else {
            try copy(source, to: incoming)
        }
        // A copy of a locked file is locked, and a locked file can't be renamed
        let locked = isLocked(incoming)
        if locked { setLocked(false, incoming) }

        do {
            try fm.moveItem(at: target, to: aside)
            do {
                try fm.moveItem(at: incoming, to: target)
            } catch {
                try? fm.moveItem(at: aside, to: target)
                throw error
            }
        } catch {
            if renames {
                try? fm.moveItem(at: incoming, to: source)
            } else {
                discard(incoming)
            }
            throw error
        }
        if locked { setLocked(true, target) }

        var result = ReplaceResult()
        do {
            try fm.removeItem(at: aside)
        } catch {
            let left = visibleName(for: target)
            let now = (try? fm.moveItem(at: aside, to: left)) != nil ? left : aside
            if (try? trash(now)) == nil { result.oldLeft = (now, error) }
        }
        if moving && !renames {
            do {
                try fm.removeItem(at: source)
            } catch {
                result.move = .sourceLeft(error)
            }
        }
        return result
    }

    /// 'Album_old', 'foto_old.jpg', then 'Album_old_2'.
    private static func visibleName(for url: URL) -> URL {
        let (base, ext) = FileNameRules.split(url.lastPathComponent, isFolder: url.hasDirectoryPath)
        var number = 1
        while true {
            let name = base + "_old" + (number > 1 ? "_\(number)" : "") + (ext.isEmpty ? "" : "." + ext)
            let free = url.deletingLastPathComponent().appendingPathComponent(name)
            if !exists(free) { return free }
            number += 1
        }
    }

    private static func setLocked(_ locked: Bool, _ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return }
        let flag = UInt32(UF_IMMUTABLE)
        _ = lchflags(url.path, locked ? info.st_flags | flag : info.st_flags & ~flag)
    }

    /// Deletes an incomplete copy made here, locked files included.
    private static func discard(_ url: URL) {
        guard exists(url) else { return }
        if (try? fm.removeItem(at: url)) != nil { return }
        setLocked(false, url)
        if let all = fm.enumerator(at: url, includingPropertiesForKeys: nil) {
            for case let item as URL in all { setLocked(false, item) }
        }
        try? fm.removeItem(at: url)
    }

    // MARK: Rename

    struct RenameStep {
        let from: URL
        let to: URL
    }

    struct RenameReport {
        /// Nil when every item has its new name; otherwise what stopped the operation, and where.
        var error: Error?
        var failed: URL?
        /// Items that could not go back to their original name (a disk unplugged halfway).
        var stranded: [(original: URL, now: URL)] = []
    }

    /// Renames an item in its folder, and never copies it.
    static func renameItem(_ source: URL, to dest: URL) throws {
        if isMountPoint(source) { throw Refusal.volume }
        try fm.moveItem(at: source, to: dest)
    }

    /// Renames all the items or none. Items go through a temporary name only when a new name is
    /// taken now by one of them (a change of case, two names swapped); otherwise directly.
    /// `rename` does each step, so that the caller can record it.
    static func rename(_ steps: [RenameStep], rename: (URL, URL) throws -> Void = { try renameItem($0, to: $1) }) -> RenameReport {
        let steps = steps.filter { $0.from.path != $0.to.path }
        var now = steps.map(\.from)
        var journal: [(index: Int, before: URL)] = []
        var report = RenameReport()

        func go(_ index: Int, to dest: URL) -> Bool {
            do {
                try rename(now[index], dest)
            } catch {
                report.error = error
                report.failed = steps[index].from
                return false
            }
            journal.append((index, now[index]))
            now[index] = dest
            return true
        }

        var done = true
        if steps.contains(where: { exists($0.to) }) {
            done = steps.indices.allSatisfy { go($0, to: temporaryName(for: steps[$0].from)) }
        }
        done = done && steps.indices.allSatisfy { go($0, to: steps[$0].to) }
        if done { return report }

        // Undone from the last step to the first, every name is free when an item needs it
        for step in journal.reversed() where (try? rename(now[step.index], step.before)) != nil {
            now[step.index] = step.before
        }
        report.stranded = steps.indices.filter { now[$0] != steps[$0].from }.map { (steps[$0].from, now[$0]) }
        return report
    }

    /// Keeps the original name readable, extension included, in case the app stops halfway.
    private static func temporaryName(for url: URL) -> URL {
        let id = "temp_rename_" + UUID().uuidString.prefix(8)
        let name = url.lastPathComponent
        let ext = url.pathExtension
        let long = id.utf8.count + 1 + name.decomposedStringWithCanonicalMapping.utf8.count > FileNameRules.maxLength
        let temporary = !long ? id + "_" + name : ext.isEmpty ? id : id + "." + ext
        return url.deletingLastPathComponent().appendingPathComponent(temporary, isDirectory: url.hasDirectoryPath)
    }
}
