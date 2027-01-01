//
//  FolderPath.swift
//  Nami
//
//  What a path typed or pasted in the field of Go to Folder... stands for, and the folders that go
//  on from it (GoToFolder.swift); and a path as the bottom of the window writes it, folder by folder
//  (PathTrail, at the end). It needs only Foundation, so Tests/run_folder_path_checks.py compiles it
//  alone.
//
//  A text can be a plain path, a path in quotes, a file URL, a path of the Terminal with its
//  backslashes. It begins at the root, in the home folder (~) or in the folder on show. Each name can
//  be cut short: ~/dev/te/na goes on to ~/Developer/_TestFiles/Nami.
//

import Foundation

enum FolderPath {

    /// The text of the first line, without quotes; a file URL becomes its path.
    static func clean(_ text: String) -> String {
        var text = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        for quote in ["'", "\""] where text.count > 1 && text.hasPrefix(quote) && text.hasSuffix(quote) {
            text = String(text.dropFirst().dropLast())
        }
        if text.lowercased().hasPrefix("file:"), let url = URL(string: text), url.isFileURL, !url.path.isEmpty {
            text = url.path + (text.hasSuffix("/") && url.path != "/" ? "/" : "")
        }
        return text
    }

    /// The path that a text stands for, whether or not something is there.
    static func absolute(_ text: String, in folder: String) -> String? {
        let (start, names) = split(clean(text), in: folder)
        guard let start = start else { return nil }
        return names.reduce(start, step)
    }

    /// The file or folder that a text names, if it exists.
    static func existing(_ text: String, in folder: String) -> String? {
        let text = clean(text)
        guard !text.isEmpty else { return nil }
        if let path = absolute(text, in: folder), exists(path) { return asOnDisk(path) }
        // As the Terminal writes it: My\ Folder
        let plain = unescaped(text)
        guard plain != text, let path = absolute(plain, in: folder), exists(path) else { return nil }
        return asOnDisk(path)
    }

    /// The same path with the names as they are on the disk, which finds them whatever their case.
    private static func asOnDisk(_ path: String) -> String {
        (path as NSString).pathComponents.dropFirst().reduce("/", stepOnDisk)
    }

    private static func stepOnDisk(_ parent: String, _ name: String) -> String {
        let real = try? URL(fileURLWithPath: step(parent, name)).resourceValues(forKeys: [.nameKey]).name
        return step(parent, real ?? name)
    }

    /// The folders that go on from a text, best first. `others` are folders known from elsewhere, such
    /// as the last ones gone to: a text without a slash looks for its name among them too.
    static func suggestions(for text: String, in folder: String, others: [String] = [], showsHidden: Bool = false,
                            limit: Int = 40, isStale: () -> Bool = { false }) -> [String] {
        var text = clean(text)
        guard !text.isEmpty else { return [] }
        // What is there as it is written comes first, whatever it is: a file can be opened too
        let exact = existing(text, in: folder)
        var found = exact.map { [$0] } ?? []
        if exact != nil, let path = absolute(text, in: folder), !exists(path) { text = unescaped(text) }

        let hasSlash = text.contains("/")
        if text != "~" {
            // `~/` and `Pictures/` end with an empty name, which stands for every folder inside
            let (start, names) = split(text, in: folder)
            let last = text.hasSuffix("/") ? "" : names.last ?? ""
            var parents = start.map { [$0] } ?? []
            for name in text.hasSuffix("/") ? names[...] : names.dropLast() {
                if isStale() { return [] }
                parents = Array(parents.flatMap { next(name, in: $0) }.prefix(12))
            }
            if last != "." && last != ".." {
                for parent in parents where !isStale() {
                    found += matches(last, in: folders(in: parent)).map { step(parent, $0) }
                }
            }
        }
        if !hasSlash {
            found += others.filter { !matches(text, in: [($0 as NSString).lastPathComponent]).isEmpty }
        }

        var seen = Set<String>(), result: [String] = []
        let wantsHidden = showsHidden || (text as NSString).lastPathComponent.hasPrefix(".")
        let isTyped = !text.hasSuffix("/")
        for path in found where result.count < limit && !isStale() {
            guard seen.insert(path).inserted, path == exact || isOffered(path, wantsHidden: wantsHidden, isTyped: isTyped) else { continue }
            result.append(path)
        }
        return result
    }

    /// A path as it is typed: with ~ for the home folder.
    static func short(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path == home { return "~" }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    // MARK: Reading

    /// The names of the folders in a folder, and of the links to one. The kind of an entry comes with
    /// its name, so a folder full of files takes no longer.
    static func folders(in path: String) -> [String] {
        guard let directory = opendir(path) else { return [] }
        defer { closedir(directory) }
        var names: [String] = []
        while let entry = readdir(directory) {
            let kind = Int32(entry.pointee.d_type)
            guard kind == DT_DIR || kind == DT_LNK || kind == DT_UNKNOWN else { continue }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(cString: $0) }
            }
            if name == "." || name == ".." || (kind != DT_DIR && !isFolder(step(path, name))) { continue }
            names.append(name)
        }
        return names
    }

    static func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

    static func isFolder(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }

    // MARK: Matching

    /// The names that go on from `text`: the same name, then those that begin with it, then those that
    /// have it anywhere, each group in the order of the Finder. Case and accents make no difference.
    static func matches(_ text: String, in names: [String]) -> [String] {
        func order(_ names: [String]) -> [String] { names.sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
        if text.isEmpty { return order(names) }
        let ways: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var same: [String] = [], first: [String] = [], anywhere: [String] = []
        for name in names {
            guard let range = name.range(of: text, options: ways) else { continue }
            if range == name.startIndex..<name.endIndex { same.append(name) }
            else if range.lowerBound == name.startIndex { first.append(name) }
            else { anywhere.append(name) }
        }
        return same.filter { $0 == text } + order(same.filter { $0 != text }) + order(first) + order(anywhere)
    }

    /// The folders that a name in the middle of a path can stand for.
    private static func next(_ name: String, in parent: String) -> [String] {
        if name == "." || name == ".." { return [step(parent, name)] }
        if isFolder(step(parent, name)) { return [stepOnDisk(parent, name)] }
        let names = folders(in: parent)
        let found = matches(name, in: names)
        // A name cut short stands for those that begin with it, or for those that have it when none does
        let first = found.filter { $0.range(of: name, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil }
        return (first.isEmpty ? found : first).map { step(parent, $0) }
    }

    /// An app and any other package is a file for who looks for a folder. A folder that macOS hides,
    /// such as Library, comes only when its name is typed.
    private static func isOffered(_ path: String, wantsHidden: Bool, isTyped: Bool) -> Bool {
        let name = (path as NSString).lastPathComponent
        if name.hasPrefix(".") && !wantsHidden { return false }
        let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isPackageKey, .isHiddenKey, .isDirectoryKey])
        if values?.isPackage == true { return false }
        return values?.isHidden != true || wantsHidden || isTyped
    }

    // MARK: Pieces of a path

    /// Where a text begins, and the names after that. Nil for the home folder of a user who isn't there.
    private static func split(_ text: String, in folder: String) -> (start: String?, names: [String]) {
        var names = text.components(separatedBy: "/").filter { !$0.isEmpty }
        if text.hasPrefix("/") { return ("/", names) }
        guard text.hasPrefix("~"), let user = names.first else { return (folder, names) }
        names.removeFirst()
        let home = (user as NSString).expandingTildeInPath
        if home == user { return exists(step(folder, user)) ? (step(folder, user), names) : (nil, names) }
        return (home, names)
    }

    private static func step(_ path: String, _ name: String) -> String {
        if name == "." { return path }
        if name == ".." { return path == "/" ? "/" : (path as NSString).deletingLastPathComponent }
        return path.hasSuffix("/") ? path + name : path + "/" + name
    }

    private static func unescaped(_ text: String) -> String {
        text.replacingOccurrences(of: #"\\(.)"#, with: "$1", options: .regularExpression)
    }
}

// MARK: - A path, folder by folder

/// A path as short as it can be written, each of its folders with the place where it leads: / for the
/// root, ~/ for the home folder, and the name alone for the folders that everybody knows by name, as
/// Desktop and Pictures. With less room it begins with three dots, and at last it is the name of the
/// folder.
struct PathTrail: Equatable {
    struct Step: Equatable {
        let name: String
        let path: String
    }

    /// A part of the line: a folder, a slash, or the dots in place of the folders left out.
    struct Piece: Equatable {
        enum Kind: Equatable { case folder(path: String), slash, dots([Step]) }
        let text: String
        let kind: Kind
    }

    /// The root, the home folder or a place known by name, then the folders after it.
    let steps: [Step]

    /// `places` are the folders known by their name; `onScreen` turns a name of the disk into the one
    /// that people read.
    init(_ path: String, home: String = NSHomeDirectory(), places: [Step] = PathTrail.places, onScreen: (String) -> String = { $0 }) {
        let path = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        func isIn(_ folder: String) -> Bool { path == folder || path.hasPrefix(folder == "/" ? "/" : folder + "/") }
        let names = (path as NSString).pathComponents
        var first = Step(name: "/", path: "/")
        if let place = places.filter({ isIn($0.path) }).max(by: { $0.path.count < $1.path.count }) {
            first = place
        } else if isIn(home) {
            first = Step(name: "~", path: home)
        } else if names.count > 2, names[1] == "Volumes" {
            first = Step(name: onScreen(names[2]), path: "/Volumes/" + names[2])
        }
        let start = (first.path as NSString).pathComponents.count
        var steps = [first], now = first.path
        for name in names.dropFirst(start) {
            now = now == "/" ? "/" + name : now + "/" + name
            steps.append(Step(name: onScreen(name), path: now))
        }
        self.steps = steps
    }

    /// The folder itself.
    var last: Step { steps[steps.count - 1] }
    /// The whole line.
    var text: String { whole.map(\.text).joined() }

    private static let slash = Piece(text: "/", kind: .slash)
    private static func folder(_ step: Step) -> Piece { Piece(text: step.name, kind: .folder(path: step.path)) }

    private var whole: [Piece] {
        var pieces = [Self.folder(steps[0])]
        for (index, step) in steps.enumerated().dropFirst() {
            if index > 1 || steps[0].name != "/" { pieces.append(Self.slash) }
            pieces.append(Self.folder(step))
        }
        // ~/ also when nothing follows
        if steps.count == 1, steps[0].name == "~" { pieces.append(Self.slash) }
        return pieces
    }

    /// The ways to write it, from the longest to the name alone.
    var forms: [[Piece]] {
        var forms = [whole]
        // The dots take the place of a name, not of / or ~, which are as short
        let most = steps.count - (["/", "~"].contains(steps[0].name) ? 2 : 1)
        for count in stride(from: most, to: 0, by: -1) {
            let hidden = Array(steps.dropLast(count))
            forms.append([Piece(text: "…", kind: .dots(hidden))] + steps.suffix(count).flatMap { [Self.slash, Self.folder($0)] })
        }
        if steps.count > 1 { forms.append([Self.folder(last)]) }
        return forms
    }

    /// The longest way that fits in a width, or the name alone, which can be longer than that.
    func pieces(in room: Double, width: ([Piece]) -> Double) -> [Piece] {
        let forms = self.forms
        return forms.first { width($0) <= room } ?? forms[forms.count - 1]
    }

    /// The folders of the user and of the Mac that go by their name, in the language of macOS.
    static let places: [Step] = {
        let files = FileManager.default, home = NSHomeDirectory()
        let known: [FileManager.SearchPathDirectory] = [.desktopDirectory, .documentDirectory, .downloadsDirectory, .picturesDirectory, .moviesDirectory, .musicDirectory, .sharedPublicDirectory]
        var paths = known.compactMap { files.urls(for: $0, in: .userDomainMask).first?.path }
        paths += ["/Applications", home + "/.Trash"]
        let places = paths.map { path -> Step in
            let name = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.localizedNameKey]).localizedName
            return Step(name: name ?? (path as NSString).lastPathComponent, path: path)
        }
        return places + [Step(name: "iCloud Drive", path: home + "/Library/Mobile Documents/com~apple~CloudDocs")]
    }()
}
