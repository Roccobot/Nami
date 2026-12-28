// Compiled with FlowVision/Sources/Common/SafeFiles.swift by run_safe_files_regression.py.
// Arguments: an empty working folder, and the folder where a small second volume is mounted.

let fm = FileManager.default
let work = URL(fileURLWithPath: CommandLine.arguments[1])
let otherVolume = URL(fileURLWithPath: CommandLine.arguments[2])
var checks = 0
var failed = 0

func check(_ ok: Bool, _ what: String, _ detail: @autoclosure () -> String = "") {
    checks += 1
    if ok { return }
    failed += 1
    print("  FAILED: \(what) \(detail())")
}

func equal<T: Equatable>(_ found: T, _ expected: T, _ what: String) {
    check(found == expected, what, "found \(found), expected \(expected)")
}

func section(_ title: String, _ body: () throws -> Void) {
    let before = (checks, failed)
    do { try body() } catch { check(false, title, "threw \(error)") }
    print("\(failed == before.1 ? "ok    " : "FAILED") \(title): \(checks - before.0) checks")
}

/// A new empty folder for one case.
func folder(_ name: String, in parent: URL = work) throws -> URL {
    let url = parent.appendingPathComponent(name + "-" + UUID().uuidString.prefix(6), isDirectory: true)
    try fm.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@discardableResult
func file(_ name: String, _ text: String, in folder: URL) throws -> URL {
    let url = folder.appendingPathComponent(name)
    try Data(text.utf8).write(to: url)
    return url
}

func text(_ url: URL) -> String? { (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) } }

func lock(_ url: URL, _ on: Bool) { _ = lchflags(url.path, on ? UInt32(UF_IMMUTABLE) : 0) }

/// Everything under a folder, hidden items included: path, kind, content and lock.
func snapshot(_ folder: URL) -> [String] {
    var lines: [String] = []
    for path in (try? fm.subpathsOfDirectory(atPath: folder.path)) ?? [] {
        let url = folder.appendingPathComponent(path)
        var info = stat()
        guard lstat(url.path, &info) == 0 else { continue }
        let what: String
        switch info.st_mode & S_IFMT {
        case S_IFLNK: what = "link " + ((try? fm.destinationOfSymbolicLink(atPath: url.path)) ?? "?")
        case S_IFDIR: what = "folder"
        default: what = "file " + (text(url) ?? "unreadable")
        }
        lines.append("\(path) | \(what)\(info.st_flags & UInt32(UF_IMMUTABLE) != 0 ? " | locked" : "")")
    }
    return lines.sorted()
}

func names(_ folder: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }

struct Injected: Error {}

// MARK: - Names

section("Extension split") {
    let cases: [(String, Bool, String, String)] = [
        ("foto.jpg", false, "foto", "jpg"), ("archivio.tar.gz", false, "archivio.tar", "gz"),
        ("24.12.2026.jpg", false, "24.12.2026", "jpg"), ("LEGGIMI", false, "LEGGIMI", ""),
        (".hidden", false, ".hidden", ""), (".hidden.jpg", false, ".hidden", "jpg"),
        ("..foo", false, "..foo", ""), ("a.", false, "a.", ""), ("a..jpg", false, "a.", "jpg"),
        ("Sig. Rossi", false, "Sig. Rossi", ""), ("...", false, "...", ""),
        ("Vacanze.2026", true, "Vacanze.2026", ""), ("perché.jpeg", false, "perché", "jpeg"),
        ("😀.png", false, "😀", "png"),
    ]
    for (name, isFolder, base, ext) in cases {
        let found = FileNameRules.split(name, isFolder: isFolder)
        check(found.base == base && found.ext == ext, "split \(name)", "found \(found)")
    }
}

section("New name from the two fields") {
    func renamed(_ original: String, _ base: String, _ ext: String?, folder: Bool = false) -> String {
        FileNameRules.renamed(original, isFolder: folder, base: base, ext: ext)
    }
    equal(renamed("foto.jpg", "mare", nil), "mare.jpg", "locked extension kept")
    equal(renamed("foto.jpg", "mare.jpg", nil), "mare.jpg", "typed extension not doubled")
    equal(renamed("foto.jpg", "mare.JPG", nil), "mare.jpg", "typed extension not doubled, other case")
    equal(renamed("foto.jpg", "mare.png", nil), "mare.png.jpg", "another extension in the name stays part of the name")
    equal(renamed("foto.jpg.jpg", "foto.jpg", nil), "foto.jpg.jpg", "a double extension already there stays")
    equal(renamed("foto.jpg", "24.12", nil), "24.12.jpg", "dots in the name")
    equal(renamed("LEGGIMI", "NOTE", nil), "NOTE", "no extension")
    equal(renamed(".hidden", ".other", nil), ".other", "leading dot")
    equal(renamed("foto.jpg", "foto", "png"), "foto.png", "unlocked extension changed")
    equal(renamed("foto.jpg", "foto", ".png"), "foto.png", "dot typed in the extension")
    equal(renamed("foto.jpg", "foto", ""), "foto", "extension removed")
    equal(renamed("LEGGIMI", "LEGGIMI", "txt"), "LEGGIMI.txt", "extension added")
    equal(renamed("foto.jpg", "", nil), "", "empty name")
    equal(renamed("foto.jpg", "   ", "png"), "", "only spaces")
    equal(renamed("foto.jpg", "24/12", nil), "24:12.jpg", "slash as the Finder writes it")
    equal(renamed("foto.jpg", "../fuori", nil), "..:fuori.jpg", "no way out of the folder")
    equal(renamed("Vacanze.2026", "Mare.2027", nil, folder: true), "Mare.2027", "folder with a dot")
}

section("Names refused before touching a file") {
    equal(FileNameRules.problem(in: ""), .empty, "empty")
    equal(FileNameRules.problem(in: " \n"), .empty, "only spaces")
    equal(FileNameRules.problem(in: "."), .reserved, ".")
    equal(FileNameRules.problem(in: ".."), .reserved, "..")
    equal(FileNameRules.problem(in: String(repeating: "a", count: 256)), .tooLong, "256 letters")
    equal(FileNameRules.problem(in: String(repeating: "a", count: 255)), nil, "255 letters")
    equal(FileNameRules.problem(in: String(repeating: "あ", count: 255)), nil, "255 Japanese letters")
    equal(FileNameRules.problem(in: String(repeating: "😀", count: 128)), .tooLong, "128 emoji")
    equal(FileNameRules.problem(in: "..."), nil, "...")
}

// MARK: - Rename

func steps(_ folder: URL, _ pairs: [(String, String)]) -> [SafeFiles.RenameStep] {
    pairs.map { .init(from: folder.appendingPathComponent($0.0), to: folder.appendingPathComponent($0.1)) }
}

section("Single rename is one direct step") {
    let dir = try folder("single")
    try file("a.jpg", "A", in: dir)
    var calls: [(String, String)] = []
    let report = SafeFiles.rename(steps(dir, [("a.jpg", "b:c.jpg")])) {
        calls.append(($0.lastPathComponent, $1.lastPathComponent))
        try SafeFiles.renameItem($0, to: $1)
    }
    check(report.error == nil, "no error")
    equal(calls.count, 1, "steps")
    check(calls.allSatisfy { !$0.1.hasPrefix("temp_rename_") }, "no temporary name")
    equal(names(dir), ["b:c.jpg"], "listing")
}

section("Change of case and swapped names") {
    let dir = try folder("case")
    try file("foto.jpg", "A", in: dir)
    check(SafeFiles.rename(steps(dir, [("foto.jpg", "FOTO.JPG")])).error == nil, "case only")
    equal(names(dir), ["FOTO.JPG"], "case only, listing")

    let swap = try folder("swap")
    for name in ["1", "2", "3"] { try file(name + ".jpg", name, in: swap) }
    let report = SafeFiles.rename(steps(swap, [("1.jpg", "2.jpg"), ("2.jpg", "3.jpg"), ("3.jpg", "1.jpg")]))
    check(report.error == nil, "names passed around")
    equal(snapshot(swap), ["1.jpg | file 3", "2.jpg | file 1", "3.jpg | file 2"], "names passed around, content")
}

section("Batch stopped at every step goes back") {
    // Free names (one phase, 5 steps) and names taken by the batch itself (two phases, 10 steps)
    let direct = (1...5).map { ("f\($0).jpg", "new\($0).jpg") }
    let shifted = (1...5).map { ("f\($0).jpg", "f\($0 % 5 + 1).jpg") }
    for (label, pairs, total) in [("free names", direct, 5), ("shifted names", shifted, 10)] {
        for stop in 1...total {
            let dir = try folder("batch")
            for (index, pair) in pairs.enumerated() { try file(pair.0, "content \(index)", in: dir) }
            let before = snapshot(dir)
            var call = 0
            let report = SafeFiles.rename(steps(dir, pairs)) {
                call += 1
                if call == stop { throw Injected() }
                try SafeFiles.renameItem($0, to: $1)
            }
            check(report.error is Injected, "\(label), stop at \(stop): error told")
            equal(report.failed?.lastPathComponent, pairs[(stop - 1) % 5].0, "\(label), stop at \(stop): item told")
            check(report.stranded.isEmpty, "\(label), stop at \(stop): nothing stranded")
            equal(snapshot(dir), before, "\(label), stop at \(stop): folder unchanged")
        }
        print("       \(label): stopped at each of the \(total) steps")
    }
}

section("Batch stopped by real errors goes back") {
    let dir = try folder("real")
    for name in ["a", "b", "c", "d"] { try file(name + ".jpg", name, in: dir) }
    lock(dir.appendingPathComponent("c.jpg"), true)
    var before = snapshot(dir)
    var report = SafeFiles.rename(steps(dir, [("a.jpg", "1.jpg"), ("b.jpg", "2.jpg"), ("c.jpg", "3.jpg"), ("d.jpg", "4.jpg")]))
    equal(report.failed?.lastPathComponent, "c.jpg", "locked file in the middle, item")
    equal(report.error.map { FileFailure.reason(for: $0, at: report.failed!) }, "It's locked in the Finder.", "locked file, reason")
    equal(snapshot(dir), before, "locked file in the middle, folder unchanged")
    lock(dir.appendingPathComponent("c.jpg"), false)

    try file("taken.jpg", "other", in: dir)
    before = snapshot(dir)
    report = SafeFiles.rename(steps(dir, [("a.jpg", "1.jpg"), ("b.jpg", "taken.jpg"), ("c.jpg", "3.jpg")]))
    equal(report.error.map { FileFailure.reason(for: $0, at: report.failed!) }, "An item with the same name already exists.", "name already there, reason")
    equal(snapshot(dir), before, "name already there, folder unchanged")

    // Within the limit counted here, refused by APFS, which counts accents twice
    let long = String(repeating: "è", count: 200) + ".jpg"
    equal(FileNameRules.problem(in: long), nil, "200 accented letters pass the first check")
    report = SafeFiles.rename(steps(dir, [("a.jpg", "1.jpg"), ("b.jpg", long), ("c.jpg", "3.jpg")]))
    equal(report.error.map { FileFailure.reason(for: $0, at: report.failed!) }, "The disk doesn't accept this name.", "refused by the disk, reason")
    equal(snapshot(dir), before, "refused by the disk, folder unchanged")

    report = SafeFiles.rename(steps(dir, [("a.jpg", "1.jpg"), ("gone.jpg", "2.jpg")]))
    equal(report.error.map { FileFailure.reason(for: $0, at: report.failed!) }, "It no longer exists.", "missing file, reason")
    equal(snapshot(dir), before, "missing file, folder unchanged")
}

section("Items that can't go back are told") {
    let dir = try folder("stranded")
    for name in ["a", "b", "c"] { try file(name, name, in: dir) }
    var call = 0
    let report = SafeFiles.rename(steps(dir, [("a", "1"), ("b", "2"), ("c", "3")])) {
        call += 1
        if call >= 3 { throw Injected() }
        try SafeFiles.renameItem($0, to: $1)
    }
    equal(report.stranded.map { "\($0.original.lastPathComponent) now \($0.now.lastPathComponent)" }, ["a now 1", "b now 2"], "both names told")
}

section("URL of a renamed item as the folder lists it") {
    let dir = try folder("listed", in: work.appendingPathComponent("cartella con spazi è #1"))
    for name in ["perché no.jpg", "24:12.jpg", "50% di #1.jpg", "(a) [b] & c?.jpg", "😀 ü.png", "a+b;c=d.jpg"] {
        let from = try file("x", "x", in: dir)
        let to = dir.appendingPathComponent(name)
        try SafeFiles.renameItem(from, to: to)
        let listed = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        equal(SafeFiles.asListed(to).absoluteString, listed[0].absoluteString, name)
        try fm.removeItem(at: to)
    }
    let sub = dir.appendingPathComponent("Città", isDirectory: true)
    try fm.createDirectory(at: sub, withIntermediateDirectories: false)
    equal(SafeFiles.asListed(sub).absoluteString, try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)[0].absoluteString, "folder")
}

// MARK: - Replace

func tree(_ name: String, _ files: [String: String], in parent: URL) throws -> URL {
    let url = parent.appendingPathComponent(name, isDirectory: true)
    try fm.createDirectory(at: url, withIntermediateDirectories: true)
    for (name, text) in files { try file(name, text, in: url) }
    return url
}

section("Replace that succeeds") {
    for moving in [false, true] {
        let how = moving ? "move" : "copy"
        for (from, onto) in [("file", "file"), ("folder", "folder"), ("file", "folder"), ("folder", "file"), ("link", "file"), ("file", "link")] {
            let src = try folder("src"), dst = try folder("dst")
            func make(_ kind: String, _ content: String, in parent: URL) throws -> URL {
                switch kind {
                case "folder": return try tree("item", [content + ".txt": content], in: parent)
                case "link":
                    let url = parent.appendingPathComponent("item")
                    try fm.createSymbolicLink(atPath: url.path, withDestinationPath: "nowhere-" + content)
                    return url
                default: return try file("item", content, in: parent)
                }
            }
            let source = try make(from, "new", in: src), target = try make(onto, "old", in: dst)
            let expected = snapshot(src)
            _ = try SafeFiles.replace(target, with: source, moving: moving)
            equal(snapshot(dst), expected, "\(how) \(from) over \(onto): new item in place, no leftovers")
            equal(snapshot(src), moving ? [] : expected, "\(how) \(from) over \(onto): source")
        }
    }
    let src = try folder("src"), dst = try folder("dst")
    let source = try file("Foto.jpg", "new", in: src), old = try file("foto.jpg", "old", in: dst)
    let date = Date(timeIntervalSince1970: 1_000_000_000)
    try fm.setAttributes([.modificationDate: date], ofItemAtPath: source.path)
    try (source as NSURL).setResourceValue(["Rosso"], forKey: .tagNamesKey)
    try (old as NSURL).setResourceValue(["Verde"], forKey: .tagNamesKey)
    let target = dst.appendingPathComponent("Foto.jpg")
    _ = try SafeFiles.replace(target, with: source, moving: false)
    equal(names(dst), ["Foto.jpg"], "the new spelling of the name wins")
    equal(try URL(fileURLWithPath: target.path).resourceValues(forKeys: [.tagNamesKey]).tagNames, ["Rosso"], "tags of the new file")
    equal(try fm.attributesOfItem(atPath: target.path)[.modificationDate] as? Date, date, "date of the new file")

    lock(source, true)
    _ = try SafeFiles.replace(target, with: source, moving: false)
    equal(snapshot(dst), ["Foto.jpg | file new | locked"], "copy of a locked file is locked")
    lock(source, false)
    lock(target, false)
}

section("Replace that fails leaves both as they were") {
    for moving in [false, true] {
        let how = moving ? "move" : "copy"
        func refused(_ what: String, _ reason: String?, _ src: URL, _ dst: URL, _ target: URL, _ source: URL, prepare: () -> Void = {}, restore: () -> Void = {}) {
            let before = (snapshot(src), snapshot(dst))
            prepare()
            var told: String?
            do { _ = try SafeFiles.replace(target, with: source, moving: moving) } catch { told = FileFailure.reason(for: error, at: source) }
            restore()
            check(told != nil, "\(how), \(what): error told")
            if let reason = reason { equal(told, reason, "\(how), \(what): reason") }
            equal(snapshot(src), before.0, "\(how), \(what): source unchanged")
            equal(snapshot(dst), before.1, "\(how), \(what): destination unchanged, no leftovers")
        }
        let lockedReason = "The item to replace is locked or contains locked items."
        let denied = "You don't have permission for this item or its folder."

        var src = try folder("src"), dst = try folder("dst")
        var source = try file("a.jpg", "new", in: src), target = try file("a.jpg", "old", in: dst)
        lock(target, true)
        refused("locked target", lockedReason, src, dst, target, source)
        lock(target, false)

        refused("missing source", "It no longer exists.", src, dst, target, src.appendingPathComponent("gone.jpg"))

        refused("destination folder read only", denied, src, dst, target, source,
                prepare: { chmod(dst.path, 0o555) }, restore: { chmod(dst.path, 0o755) })

        src = try folder("src"); dst = try folder("dst")
        source = try tree("Album", ["1.jpg": "new 1"], in: src)
        target = try tree("Album", ["1.jpg": "old 1", "2.jpg": "old 2"], in: dst)
        lock(target.appendingPathComponent("2.jpg"), true)
        refused("locked file inside the replaced folder", lockedReason, src, dst, target, source)
        lock(target.appendingPathComponent("2.jpg"), false)

        // Enough files that a deletion started and stopped would show
        let inner = try tree("inner", ["3.jpg": "old 3"], in: target)
        for index in 10..<60 { try file("\(index).jpg", "old \(index)", in: target) }
        refused("old folder that can't be deleted", denied, src, dst, target, source,
                prepare: { chmod(inner.path, 0o555) }, restore: {
                    for case let url as URL in fm.enumerator(at: dst, includingPropertiesForKeys: nil)! where url.lastPathComponent == "inner" { chmod(url.path, 0o755) }
                })
        if !moving {
            refused("unreadable file in the source", denied, src, dst, target, source,
                    prepare: { chmod(source.appendingPathComponent("1.jpg").path, 0) },
                    restore: { chmod(source.appendingPathComponent("1.jpg").path, 0o644) })
        }
    }
}

section("Replace whose old folder can't be deleted") {
    for hasTrash in [true, false] {
        let src = try folder("src"), dst = try folder("dst"), bin = try folder("bin")
        let source = try tree("Album", ["1.jpg": "new 1"], in: src)
        let target = try tree("Album", [:], in: dst)
        for index in 10..<60 { try file("\(index).jpg", "old \(index)", in: target) }
        // A rule that access() doesn't know: only the deletion finds it
        let inner = try tree("inner", ["3.jpg": "old 3"], in: target)
        func rule(_ sign: String, _ url: URL) throws {
            let chmod = try Process.run(URL(fileURLWithPath: "/bin/chmod"), arguments: [sign, "everyone deny delete,delete_child", url.path])
            chmod.waitUntilExit()
        }
        try rule("+a", inner)
        try rule("+a", inner.appendingPathComponent("3.jpg"))
        let what = hasTrash ? "with a Trash" : "without a Trash"
        let result = try SafeFiles.replace(target, with: source, moving: false) {
            if !hasTrash { throw CocoaError(.featureUnsupported) }
            try fm.moveItem(at: $0, to: bin.appendingPathComponent($0.lastPathComponent))
        }
        equal(names(target), ["1.jpg"], "\(what): the new folder is in place")
        equal(names(dst), hasTrash ? ["Album"] : ["Album", "Album_old"], "\(what): no hidden leftovers")
        equal(names(bin), hasTrash ? ["Album_old"] : [], "\(what): what is left of the old folder")
        equal(result.oldLeft?.url.lastPathComponent, hasTrash ? nil : "Album_old", "\(what): told")
        let left = (hasTrash ? bin : dst).appendingPathComponent("Album_old/inner")
        check(SafeFiles.exists(left.appendingPathComponent("3.jpg")), "\(what): the protected file is still there")
        try rule("-a", left)
        try rule("-a", left.appendingPathComponent("3.jpg"))
    }
}

section("Names that differ only in case, from a disk that tells them apart") {
    let src = try folder("src", in: otherVolume), dst = try folder("dst")
    let source = try tree("Album", ["foto.jpg": "one", "FOTO.jpg": "two"], in: src)
    equal(names(source).count, 2, "the second volume tells upper from lower case")
    do {
        try SafeFiles.copy(source, to: dst.appendingPathComponent("Album"))
        check(false, "copy refused")
    } catch { check(true, "") }
    equal(names(dst), [], "copy: nothing is left halfway")
    let target = try tree("Album", ["old.jpg": "old"], in: dst)
    let before = snapshot(dst)
    do {
        _ = try SafeFiles.replace(target, with: source, moving: false)
        check(false, "replace refused")
    } catch { check(true, "") }
    equal(snapshot(dst), before, "replace: old folder intact, nothing hidden")
    equal(names(source).count, 2, "source intact")
}

section("Name typed for a batch") {
    let extensions = ["jpg", "PNG", ""]
    for (typed, base) in [("Mare.2027", "Mare.2027"), ("Mare.jpg", "Mare"), ("Mare.JPG", "Mare"), ("Mare.png", "Mare"),
                          ("Mare", "Mare"), ("Sig. Rossi", "Sig. Rossi"), ("Mare.heic", "Mare.heic")] {
        equal(FileNameRules.batchBase(typed, extensions: extensions), base, typed)
    }
    equal(FileNameRules.onScreen("Disc:Cover.jpg"), "Disc/Cover.jpg", "a ':' of the disk is written '/'")
    equal(FileNameRules.onDisk(FileNameRules.onScreen("a:b:c")), "a:b:c", "written and read back, a name is the same")
    equal(FileNameRules.onScreen(lastOf: "file:///Volumes/Disk/Art:Work/Side:B/"), "Side/B", "the last part of a folder path, as written")
    equal(FileNameRules.onScreen(lastOf: "file:///Users/me/100%25%20cotton.jpg"), "100% cotton.jpg", "a path with escapes, as written")
    equal(FileNameRules.onScreen(lastOf: "file:///VirtualFinderTagsFolder/Work:%20urgent/"), "Work: urgent", "a Finder tag keeps its ':'")
    equal(FileNameRules.sameNameKey("IMG_1.JPG"), FileNameRules.sameNameKey("img_1.jpg"), "same name, different case")
    equal(FileNameRules.sameNameKey("Perch\u{E9}"), FileNameRules.sameNameKey("perche\u{301}"), "same name, different Unicode form")
    check(FileNameRules.sameNameKey("a.jpg") != FileNameRules.sameNameKey("b.jpg"), "different names")
}

section("Another volume") {
    let src = try folder("src"), dst = try folder("dst", in: otherVolume)
    var source = try file("a.jpg", "new", in: src)
    let target = try file("a.jpg", "old", in: dst)

    let big = src.appendingPathComponent("big.jpg")
    var noise = Data(count: 1 << 20)
    noise.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
    fm.createFile(atPath: big.path, contents: nil)
    let handle = try FileHandle(forWritingTo: big)
    for _ in 0..<64 { handle.write(noise) }
    try handle.close()
    for moving in [false, true] {
        let before = snapshot(dst)
        var told: String?
        do { _ = try SafeFiles.replace(target, with: big, moving: moving) } catch { told = FileFailure.reason(for: error, at: big) }
        equal(told, "There isn't enough space on the disk.", "disk full (\(moving ? "move" : "copy")): reason")
        equal(snapshot(dst), before, "disk full: old item intact, no leftovers")
        equal((try fm.attributesOfItem(atPath: big.path)[.size] as? Int), 64 << 20, "disk full: source intact")
    }

    _ = try SafeFiles.replace(target, with: source, moving: true)
    equal(snapshot(dst), ["a.jpg | file new"], "move over an item of another volume")
    check(!SafeFiles.exists(source), "move over an item of another volume: source deleted")

    source = try file("b.jpg", "locked source", in: src)
    lock(source, true)
    let result = try SafeFiles.move(source, to: dst.appendingPathComponent("b.jpg"))
    if case .sourceLeft = result { check(true, "") } else { check(false, "locked source left: told") }
    check(SafeFiles.exists(source), "locked source left where it is")
    lock(source, false)
    lock(dst.appendingPathComponent("b.jpg"), false)

    do {
        _ = try SafeFiles.move(otherVolume, to: src.appendingPathComponent("disk"))
        check(false, "a disk can't be moved")
    } catch {
        equal(FileFailure.reason(for: error, at: otherVolume), "It's a disk.", "a disk can't be moved")
    }
}

print("\(checks) checks, \(failed) failed")
exit(failed == 0 ? 0 : 1)
