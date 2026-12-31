//
//  FolderPathChecks.swift
//  The checks of Tests/run_folder_path_checks.py: what a text typed in the field of Go to Folder...
//  stands for, and the folders that go on from it.
//

import Foundation

let tree = CommandLine.arguments[1]
let files = FileManager.default
var failures = 0

func check(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    print(condition ? "ok     \(name)" : "FAILED \(name)  \(detail())")
    if !condition { failures += 1 }
}

func folder(_ path: String) { try! files.createDirectory(atPath: tree + "/" + path, withIntermediateDirectories: true) }
func names(_ paths: [String]) -> [String] { paths.map { $0.hasPrefix(tree + "/") ? String($0.dropFirst(tree.count + 1)) : $0 } }

for path in ["Developer/_TestFiles/Nami/Prove", "Developer/Nami/docs", "Desktop", "Documenti/My Folder", "Perché", ".hidden/inside",
             "Library", "Foto 2", "Foto 10", "Tool.app/Contents", "dev", "Quotes'"] { folder(path) }
files.createFile(atPath: tree + "/photo.jpg", contents: Data())
files.createFile(atPath: tree + "/Developer/devnotes.txt", contents: Data())
try! files.createSymbolicLink(atPath: tree + "/Link", withDestinationPath: tree + "/Developer")
try! files.createSymbolicLink(atPath: tree + "/Link to photo", withDestinationPath: tree + "/photo.jpg")
var hidden = URLResourceValues()
hidden.isHidden = true
var library = URL(fileURLWithPath: tree + "/Library")
try! library.setResourceValues(hidden)

// What a text stands for
let home = NSHomeDirectory()
check(FolderPath.clean("  'a b/c'\n/next/line") == "a b/c", "a text in quotes, on several lines")
check(FolderPath.clean("\"/x\"") == "/x", "double quotes")
check(FolderPath.clean("file:///tmp/a%20b/") == "/tmp/a b/", "a file URL", FolderPath.clean("file:///tmp/a%20b/"))
check(FolderPath.clean("100%25") == "100%25", "a percent sign in a plain path stays")
check(FolderPath.absolute("~/Pictures", in: tree) == home + "/Pictures", "the home folder")
check(FolderPath.absolute("~", in: tree) == home, "the home folder alone")
check(FolderPath.absolute("//a//b/./c/../d/", in: tree) == "/a/b/d", "slashes, dots and a slash at the end", FolderPath.absolute("//a//b/./c/../d/", in: tree) ?? "")
check(FolderPath.absolute("../x", in: "/a/b") == "/a/x" && FolderPath.absolute("../../..", in: "/a") == "/", "up from the folder on show, never above the root")
check(FolderPath.absolute("Developer", in: tree) == tree + "/Developer", "a name alone is in the folder on show")
check(FolderPath.existing("Documenti/My\\ Folder", in: tree) == tree + "/Documenti/My Folder", "a path of the Terminal, with backslashes")
check(FolderPath.existing(tree + "/nothing", in: tree) == nil, "nothing there")
check(FolderPath.existing("photo.jpg", in: tree) == tree + "/photo.jpg", "a file")
check(FolderPath.short(home + "/Pictures") == "~/Pictures" && FolderPath.short(home) == "~" && FolderPath.short("/tmp") == "/tmp"
      && FolderPath.short(home + "x") == home + "x", "the home folder, written short")

// What goes on from it
func suggest(_ text: String, others: [String] = [], showsHidden: Bool = false) -> [String] {
    names(FolderPath.suggestions(for: text, in: tree, others: others, showsHidden: showsHidden))
}
func same(_ text: String, _ wanted: [String], _ name: String, others: [String] = [], showsHidden: Bool = false) {
    let found = suggest(text, others: others, showsHidden: showsHidden)
    check(found == wanted, name, "\(found)")
}
same("de", ["Desktop", "dev", "Developer"], "folders that begin with the text, in the order of the Finder, without the files")
same("dev", ["dev", "Developer"], "the same name comes first")
same("DEV", ["dev", "Developer"], "whatever the case")
same("perche", ["Perché"], "whatever the accents")
same("eloper", ["Developer"], "a text in the middle of a name")
same("Foto", ["Foto 2", "Foto 10"], "numbers in their order")
same("Developer/", ["Developer", "Developer/_TestFiles", "Developer/Nami"], "a slash at the end: the folder, then those inside")
same(tree + "/dev/te/na", [], "nothing in the folder that has that very name")
same(tree + "/devel/te/na", ["Developer/_TestFiles/Nami"], "names cut short at every level")
same("devel/na/do", ["Developer/Nami/docs"], "names cut short from the folder on show")
same("DEVELOPER/na", ["Developer/Nami"], "a name in the middle is written as it is on the disk")
same("Too", [], "an app is not a folder to go to")
same("photo.jpg", ["photo.jpg"], "a file that is there can be opened")
same("pho", [], "a file is not proposed")
same("lib", ["Library"], "a folder that macOS hides comes when its name is typed")
check(!suggest(tree + "/").contains("Library") && suggest(tree + "/", showsHidden: true).contains("Library"), "and stays out of a whole list, unless hidden files are on show")
check(!suggest(tree + "/").contains(".hidden") && suggest(tree + "/", showsHidden: true).contains(".hidden"), "folders with a dot follow the hidden files")
same(".hid", [".hidden"], "or a dot typed first")
same("lin", ["Link"], "a link to a folder, and none to a file")
same("Link/", ["Link", "Link/_TestFiles", "Link/Nami"], "inside a link")
same("Quotes'", ["Quotes'"], "a quote that belongs to the name")
same("prov", [home + "/Prove"], "folders known from elsewhere, by name", others: [home + "/Prove", home + "/Other"])
same("de/prov", [], "a text with a slash is a path, and looks only there", others: [home + "/Prove"])
same("", [], "no text, nothing to propose")
check(FolderPath.suggestions(for: tree + "/", in: tree, limit: 3).count == 3, "no more than asked")
check(FolderPath.suggestions(for: "de", in: tree, isStale: { true }).isEmpty, "nothing for a text that has changed in the meantime")
check(FolderPath.suggestions(for: "/", in: tree).contains("/Applications"), "the folders of the disk")

// Many files next to one folder
let crowd = tree + "/crowd"
try! files.createDirectory(atPath: crowd + "/only", withIntermediateDirectories: true)
for number in 0..<20_000 { files.createFile(atPath: "\(crowd)/\(number).jpg", contents: nil) }
let start = Date()
let found = names(FolderPath.suggestions(for: crowd + "/", in: tree))
check(found == ["crowd", "crowd/only"] && Date().timeIntervalSince(start) < 0.5, "a folder with 20,000 files", "\(found) in \(Date().timeIntervalSince(start)) s")

print(failures == 0 ? "\nAll folder path checks passed" : "\n\(failures) checks FAILED")
exit(failures == 0 ? 0 : 1)
