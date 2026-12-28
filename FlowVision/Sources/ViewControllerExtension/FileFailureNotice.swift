//
//  FileFailureNotice.swift
//  Nami
//
//  What a file operation tells at its end: one notice for all the items that did not succeed,
//  with the reason of the first, and the line in the log of the operations for the ones that did.
//

import Cocoa

enum FileOperationKind {
    case copy, move, delete, rename, create, tag

    /// The title of the notice; `name` is used when a single item did not succeed.
    func title(count: Int, name: String) -> String {
        if count == 1 {
            let format: String
            switch self {
            case .copy: format = NSLocalizedString("'%@' wasn't copied.", comment: "File operation notice, title: one item; %@ is its name")
            case .move: format = NSLocalizedString("'%@' wasn't moved.", comment: "File operation notice, title: one item; %@ is its name")
            case .delete: format = NSLocalizedString("'%@' wasn't deleted.", comment: "File operation notice, title: one item; %@ is its name")
            case .rename: format = NSLocalizedString("'%@' wasn't renamed.", comment: "File operation notice, title: one item; %@ is its name")
            case .create: format = NSLocalizedString("'%@' wasn't created.", comment: "File operation notice, title: new folder or text file; %@ is its name")
            case .tag: format = NSLocalizedString("The tags of '%@' weren't changed.", comment: "File operation notice, title: one item; %@ is its name")
            }
            return String(format: format, name)
        }
        let format: String
        switch self {
        case .copy: format = NSLocalizedString("%d items weren't copied.", comment: "File operation notice, title: more than one item")
        case .move: format = NSLocalizedString("%d items weren't moved.", comment: "File operation notice, title: more than one item")
        case .delete: format = NSLocalizedString("%d items weren't deleted.", comment: "File operation notice, title: more than one item")
        case .rename, .create: format = NSLocalizedString("The %d items weren't renamed and keep their names.", comment: "File operation notice, title: renaming more than one item is all or nothing")
        case .tag: format = NSLocalizedString("The tags of %d items weren't changed.", comment: "File operation notice, title: more than one item")
        }
        return String(format: format, count)
    }
}

extension ViewController {

    /// One notice for the whole operation. `count` is the number of items when it is not the
    /// number of `failures` (a batch rename stops for one item and leaves all of them as they were).
    func showFailures(_ failures: [FileFailure], of kind: FileOperationKind, count: Int? = nil) {
        guard let first = failures.first else { return }
        let count = count ?? failures.count
        let alert = NSAlert()
        alert.messageText = kind.title(count: count, name: first.name)
        alert.informativeText = count == 1 ? first.reason
            : String(format: NSLocalizedString("The first problem is with '%1$@'. %2$@", comment: "File operation notice, text: %1$@ is the name of an item, %2$@ a sentence with the reason"),
                     first.name, first.reason)
        alert.alertStyle = .warning
        alert.icon = NSImage(named: NSImage.cautionName)
        alert.addButton(withTitle: NSLocalizedString("OK", comment: "确定"))
        alert.runModal()
    }

    /// After a rename that could not be undone (a disk unplugged halfway): where the items are.
    func showStranded(_ items: [(original: URL, now: URL)], reason: String) {
        let list = items.prefix(10).map { "'\(FileNameRules.onScreen($0.original.lastPathComponent))': '\(FileNameRules.onScreen($0.now.lastPathComponent))'" }.joined(separator: "\n")
        showInformationLong(title: NSLocalizedString("Some items have a temporary name", comment: "Notice, title: a rename stopped and some items could not get their original name back"),
                            message: reason + "\n\n" + NSLocalizedString("Their original names couldn't be restored. Each original name is followed by the current one:", comment: "Notice, text: followed by a list of pairs of names")
                                + "\n\n" + list + (items.count > 10 ? "\n..." : ""))
    }

    /// Ratings are given in a row from the keyboard: a short notice, with nothing to close.
    func showRatingFailures(_ urls: [URL]) {
        guard let first = urls.first else { return }
        let reason: String
        if globalVar.HandledRawExtensions.contains(first.pathExtension.lowercased()) {
            reason = NSLocalizedString("RAW files aren't supported", comment: "Notice about ratings: second part of 'Rating not saved: ...'")
        } else if !SafeFiles.exists(first) {
            reason = NSLocalizedString("the file no longer exists", comment: "Notice about ratings: second part of 'Rating not saved: ...'")
        } else if SafeFiles.isLocked(first) {
            reason = NSLocalizedString("the file is locked in the Finder", comment: "Notice about ratings: second part of 'Rating not saved: ...'")
        } else if !FileManager.default.isWritableFile(atPath: first.deletingLastPathComponent().path) {
            reason = NSLocalizedString("you don't have permission for the folder", comment: "Notice about ratings: second part of 'Rating not saved: ...'")
        } else {
            reason = NSLocalizedString("this kind of item isn't supported", comment: "Notice about ratings: second part of 'Rating not saved: ...'")
        }
        let text = urls.count == 1
            ? String(format: NSLocalizedString("Rating not saved: %@", comment: "Notice: a file did not take its rating; %@ is the reason"), reason)
            : String(format: NSLocalizedString("%1$d ratings not saved: %2$@", comment: "Notice: more than one file did not take its rating; %2$@ is the reason of the first"), urls.count, reason)
        Toast.shared.show(text, symbol: "exclamationmark.triangle", seconds: 3.5)
    }

    /// Adds a line to the log of the operations with the first of `items` (URL strings), or
    /// nothing when no item succeeded.
    func recordOperation(_ name: String, _ items: [String], to destination: URL? = nil) {
        guard !items.isEmpty else { return }
        let names = items.prefix(3).map { URL(string: $0)?.lastPathComponent ?? $0 }
        var line = "[\(name)] " + names.joined(separator: ", ") + (items.count > 3 ? "..." : "")
        if let destination = destination { line += " -> \(destination.lastPathComponent)" }
        globalVar.operationLogs.append(line)
    }
}
