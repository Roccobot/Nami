// Compiled with FlowVision/Sources/Common/SettingsFile.swift by run_settings_file_checks.py.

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

func failure(_ data: Data, home: String = "/Users/ada") -> SettingsFile.Failure? {
    do {
        _ = try SettingsFile.contents(of: data, home: home)
        return nil
    } catch {
        return error as? SettingsFile.Failure
    }
}

func json(_ object: Any) -> Data {
    (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

let profile = Data(#"{"dict":{"isShowThumbnailTag":"true"},"layoutType":1,"thumbSize":512}"#.utf8)
let preferences: [String: Any] = [
    "loopBrowsing": true,
    "memUseLimit": 6000,
    "scrollSensitivity": 6.5,
    "appearance": "darkAqua",
    "homeFolder": "file:///Users/ada/Pictures/Viaggi%202026/",
    "renameAppPath": "/Users/ada/Applications/Name Mangler.app",
    "thumbnailExcludeList": ["/Users/ada/Movies", "/Volumes/Archivio/Video"],
    "globalVar.myFavoritesArray": ["/", "/Users/ada", "/Users/adam/Pictures"],
    "customLabels": [["name": "Rosso", "colorIndex": 6], ["name": "Da stampare"]],
    "CustomStyle_v2_current": profile,
    "CustomStyle_v2_Stampa": profile,
    // Not settings
    "lastFolder": "file:///Users/ada/Desktop/",
    "windowFrame": "{{0, 0}, {800, 600}}",
    "NamiConvert.lastRecipe": Data([1, 2, 3]),
    "videoPosition_file:///Users/ada/a.mp4": 12.5,
    "NSWindow Frame NamiConvertWindow": "0 0 10 10",
    "SUFeedURL": "https://example.com/appcast.xml",
    "hasNormalExit": true,
]

section("Paths") {
    let home = "/Users/ada"
    equal(SettingsFile.portable("/Users/ada/Pictures", home: home), "~/Pictures", "a path in the home folder")
    equal(SettingsFile.portable("/Users/ada", home: home), "~", "the home folder itself")
    equal(SettingsFile.portable("/Users/adam/Pictures", home: home), "/Users/adam/Pictures", "the folder of somebody else stays")
    equal(SettingsFile.portable("/Volumes/Archivio", home: home), "/Volumes/Archivio", "another disk stays")
    equal(SettingsFile.portable("file:///Users/ada/Pictures/A%20B/", home: home), "file://~/Pictures/A%20B/", "a file URL in the home folder")
    equal(SettingsFile.portable("file:///", home: home), "file:///", "the root as a URL stays")
    equal(SettingsFile.portable("darkAqua", home: home), "darkAqua", "a text that is not a path stays")
    equal(SettingsFile.local("~/Pictures", home: "/Users/grace"), "/Users/grace/Pictures", "back, in another home folder")
    equal(SettingsFile.local("~", home: "/Users/grace"), "/Users/grace", "back, the home folder itself")
    equal(SettingsFile.local("file://~/Pictures/A%20B/", home: "/Users/grace"), "file:///Users/grace/Pictures/A%20B/", "back, a file URL")
    equal(SettingsFile.local("~ish", home: "/Users/grace"), "~ish", "a text that only begins like one stays")
    equal(SettingsFile.local(SettingsFile.portable("file:///Users/Ada%20L/Foto/", home: "/Users/Ada L"), home: "/Users/Grace H"),
          "file:///Users/Grace%20H/Foto/", "a home folder with a space in its name")
}

section("What goes in the file") {
    let settings = SettingsFile.settings(in: preferences, home: "/Users/ada")
    equal(settings.keys.sorted(), ["CustomStyle_v2_Stampa", "CustomStyle_v2_current", "appearance", "customLabels", "globalVar.myFavoritesArray",
                                   "homeFolder", "loopBrowsing", "memUseLimit", "renameAppPath", "scrollSensitivity", "thumbnailExcludeList"],
          "the settings, and nothing else")
    equal(settings["homeFolder"] as? String, "file://~/Pictures/Viaggi%202026/", "the home folder of the app, portable")
    equal(settings["thumbnailExcludeList"] as? [String] ?? [], ["~/Movies", "/Volumes/Archivio/Video"], "a list of paths")
    equal(settings["globalVar.myFavoritesArray"] as? [String] ?? [], ["/", "~", "/Users/adam/Pictures"], "the favorites")
    check((settings["CustomStyle_v2_current"] as? [String: Any])?["thumbSize"] as? Int == 512, "a layout profile is plain JSON in the file")
    // A value of another kind than its setting's is not a setting
    let odd = SettingsFile.settings(in: ["loopBrowsing": "yes", "memUseLimit": true, "appearance": 3, "CustomStyle_v2_current": Data([0xff])], home: "/Users/ada")
    check(odd.isEmpty, "values of the wrong kind are left out", "\(odd)")

    let data = try SettingsFile.data(settings: settings, converter: ["profiles": [["name": "Web"]]], app: "Nami 1.6.0 (25)")
    let file = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    equal(file.keys.sorted(), ["app", "converter", "format", "settings", "version"], "the parts of the file")
    equal(file["format"] as? String, SettingsFile.format, "the format")
    equal(file["version"] as? Int, SettingsFile.version, "the version")
    let text = String(decoding: data, as: UTF8.self)
    check(!text.contains("/Users/ada/") && !text.contains("lastFolder") && !text.contains("SUFeedURL") && !text.contains("NamiConvert.lastRecipe"),
          "no path of this home folder and nothing that is not a setting")
    check(text.contains("file://~/Pictures/Viaggi%202026/"), "slashes are written as they are")
    let plain = try SettingsFile.data(settings: settings, converter: nil, app: "Nami")
    check(!String(decoding: plain, as: UTF8.self).contains("converter"), "without a converter part there is none in the file")
}

section("Round trip to another Mac") {
    let data = try SettingsFile.data(settings: SettingsFile.settings(in: preferences, home: "/Users/ada"), converter: ["n": 1], app: "Nami")
    let contents = try SettingsFile.contents(of: data, home: "/Users/grace")
    equal(contents.settings["homeFolder"] as? String, "file:///Users/grace/Pictures/Viaggi%202026/", "the home folder of the app, on the other Mac")
    equal(contents.settings["renameAppPath"] as? String, "/Users/grace/Applications/Name Mangler.app", "a path, on the other Mac")
    equal(contents.settings["thumbnailExcludeList"] as? [String] ?? [], ["/Users/grace/Movies", "/Volumes/Archivio/Video"], "a list of paths, on the other Mac")
    equal(contents.settings["loopBrowsing"] as? Bool, true, "a switch")
    equal(contents.settings["memUseLimit"] as? Int, 6000, "a whole number")
    equal(contents.settings["scrollSensitivity"] as? Double, 6.5, "a decimal number")
    check(SettingsFile.same(contents.settings["CustomStyle_v2_current"], profile), "a layout profile is data again, with the same JSON")
    check(SettingsFile.same(contents.settings["customLabels"], preferences["customLabels"]), "the labels")
    equal(contents.converter?["n"] as? Int, 1, "the converter part comes back as it was")
    check(contents.ignored.isEmpty, "nothing ignored")

    // On the same Mac, the settings are exactly those of the preferences
    let same = try SettingsFile.contents(of: data, home: "/Users/ada")
    for (key, value) in same.settings {
        check(SettingsFile.same(value, preferences[key]), "\(key) comes back as it was")
    }
    equal(same.settings.count, 11, "all of them")
}

section("The name proposed for the file") {
    let rome = TimeZone(identifier: "Europe/Rome")!, date = ISO8601DateFormatter()
    let evening = date.date(from: "2026-12-31T22:30:00Z")!, afterMidnight = date.date(from: "2026-12-31T23:30:00Z")!
    func name(_ person: String, _ day: Date = evening) -> String { SettingsFile.proposedName(for: person, on: day, timeZone: rome) }
    equal(name("Ada"), "Ada_20261231.nami", "the name and the day")
    equal(name("Ada", afterMidnight), "Ada_20270101.nami", "the day is the one of this Mac")
    equal(name(""), "Nami_20261231.nami", "without a name")
    equal(name("  "), "Nami_20261231.nami", "with spaces alone")
    equal(name(" Ada Lovelace "), "Ada Lovelace_20261231.nami", "the spaces inside stay, the ones around go")
    equal(name("Ada/Grace: \"A\\B\""), "Ada-Grace- -A-B-_20261231.nami", "what a file name can't have becomes a hyphen")
    equal(name("Ada\nGrace"), "Ada-Grace_20261231.nami", "and so does a new line")
    equal(name(".ada"), "ada_20261231.nami", "no full stop in front")
    equal(name(" . . "), "Nami_20261231.nami", "a name of full stops is no name")
    equal(name("Zoë 👩‍🚀"), "Zoë 👩‍🚀_20261231.nami", "accents and emoji stay")
    let long = name(String(repeating: "è", count: 400))
    check(long.utf8.count <= 255 && long.hasSuffix("è_20261231.nami"), "a very long name is cut to what the disk takes", "\(long.utf8.count) bytes")
}

section("Numbers in single precision") {
    // What the preferences give back after a launch for a volume of 0.8 set as a Float
    let kept = NSNumber(value: Double(Float(0.8)))
    let settings = SettingsFile.settings(in: ["videoVolume": kept, "videoPlaybackRate": NSNumber(value: Float(1.5)), "scrollSensitivity": 6.5], home: "/Users/ada")
    equal(settings["videoVolume"] as? Double, 0.8, "the file has 0.8")
    equal(settings["videoPlaybackRate"] as? Double, 1.5, "and 1.5")
    let data = try SettingsFile.data(settings: settings, converter: nil, app: "Nami")
    check(String(decoding: data, as: UTF8.self).contains("\"videoVolume\" : 0.8"), "written short", String(decoding: data, as: UTF8.self))
    let back = try SettingsFile.contents(of: data, home: "/Users/ada").settings
    equal(back["videoVolume"] as? Float, Float(0.8), "Nami reads it back as it reads its own")
    check(SettingsFile.same(back["videoVolume"], kept), "and it is the same setting")
    check(!SettingsFile.same(NSNumber(value: 0.8), NSNumber(value: 0.9)) && !SettingsFile.same(NSNumber(value: 4000), NSNumber(value: 4001)), "other numbers differ")
}

section("Files that are refused") {
    equal(failure(Data("not json".utf8)), .notSettings, "not JSON")
    equal(failure(json(["loopBrowsing": true])), .notSettings, "JSON of something else")
    equal(failure(json(["format": "other", "version": 1, "settings": [:] as [String: Any]])), .notSettings, "another format")
    equal(failure(json(["format": SettingsFile.format, "version": "1", "settings": [:] as [String: Any]])), .notSettings, "a version that is not a number")
    equal(failure(json(["format": SettingsFile.format, "version": true, "settings": [:] as [String: Any]])), .notSettings, "a version that is a switch")
    equal(failure(json(["format": SettingsFile.format, "version": 1])), .notSettings, "no settings")
    equal(failure(json(["format": SettingsFile.format, "version": SettingsFile.version + 1, "settings": [:] as [String: Any]])),
          .newer(version: SettingsFile.version + 1), "a newer layout")
    func with(_ key: String, _ value: Any) -> SettingsFile.Failure? {
        failure(json(["format": SettingsFile.format, "version": 1, "settings": [key: value]]))
    }
    equal(with("loopBrowsing", "true"), .wrongValue(key: "loopBrowsing"), "a text where a switch goes")
    equal(with("loopBrowsing", 1), .wrongValue(key: "loopBrowsing"), "a number where a switch goes")
    equal(with("memUseLimit", true), .wrongValue(key: "memUseLimit"), "a switch where a number goes")
    equal(with("appearance", ["a"]), .wrongValue(key: "appearance"), "a list where a text goes")
    equal(with("thumbnailExcludeList", ["a", 2] as [Any]), .wrongValue(key: "thumbnailExcludeList"), "a list that is not of texts")
    equal(with("customLabels", [["name": ["nested"]]]), .wrongValue(key: "customLabels"), "a label with a list inside")
    equal(with("CustomStyle_v2_current", "text"), .wrongValue(key: "CustomStyle_v2_current"), "a profile that is not an object")
    equal(with("loopBrowsing", true), nil, "a good one passes")
}

section("What a file can change") {
    let crafted = json(["format": SettingsFile.format, "version": 1, "settings": [
        "loopBrowsing": false, "SUFeedURL": "https://example.com/feed.xml", "lastFolder": "file:///tmp/",
        "NSQuitAlwaysKeepsWindows": true, "CustomStyle_v2_": ["a": 1], "videoPosition_x": 3, "NamiConvert.lastRecipe": "x",
    ] as [String: Any]])
    let contents = try SettingsFile.contents(of: crafted, home: "/Users/ada")
    equal(contents.settings.keys.sorted(), ["loopBrowsing"], "only settings are read")
    equal(contents.ignored, ["CustomStyle_v2_", "NSQuitAlwaysKeepsWindows", "NamiConvert.lastRecipe", "SUFeedURL", "lastFolder", "videoPosition_x"], "the rest is ignored")

    var store = preferences
    let changed = SettingsFile.apply(contents.settings, current: store, set: { store[$0] = $1 }, remove: { store[$0] = nil })
    equal(store["loopBrowsing"] as? Bool, false, "a setting of the file is set")
    check(store["memUseLimit"] == nil && store["CustomStyle_v2_Stampa"] == nil && store["customLabels"] == nil, "a setting the file does not have goes back to its default")
    check(store["lastFolder"] as? String == "file:///Users/ada/Desktop/" && store["SUFeedURL"] as? String == "https://example.com/appcast.xml"
          && store["windowFrame"] != nil && store["NamiConvert.lastRecipe"] != nil && store["hasNormalExit"] as? Bool == true
          && store["videoPosition_file:///Users/ada/a.mp4"] != nil && store["NSWindow Frame NamiConvertWindow"] != nil,
          "what is not a setting stays as it is")
    equal(changed.count, 11, "every setting changed")

    // The same file again changes nothing
    let again = SettingsFile.apply(contents.settings, current: store, set: { store[$0] = $1 }, remove: { store[$0] = nil })
    check(again.isEmpty, "the same file again changes nothing", "\(again)")
    // A setting with no value of its own that already works as the file says is left alone
    var bare: [String: Any] = ["lastFolder": "file:///tmp/"]
    let filled = SettingsFile.apply(["loopBrowsing": false, "memUseLimit": 4000, "thumbThreadNum": 2], current: bare,
                                    inUse: ["loopBrowsing": false, "memUseLimit": 4000, "thumbThreadNum": 8],
                                    set: { bare[$0] = $1 }, remove: { bare[$0] = nil })
    equal(filled, ["thumbThreadNum"], "only what differs from the value in use is written")
    equal(bare.keys.sorted(), ["lastFolder", "thumbThreadNum"], "the others get no value of their own")

    // A profile written in another way is the same profile
    let spaced = Data(#"{ "thumbSize" : 512, "layoutType" : 1, "dict" : { "isShowThumbnailTag" : "true" } }"#.utf8)
    check(SettingsFile.same(spaced, profile), "the same JSON written in another way is the same setting")
    check(!SettingsFile.same(Data(#"{"thumbSize":256}"#.utf8), profile), "another JSON is another setting")
}

section("The lists") {
    for key in SettingsFile.kinds.keys {
        check(SettingsFile.notSettings[key] == nil, "\(key) is in one list only")
        check(!SettingsFile.notSettingsPrefixes.keys.contains { key.hasPrefix($0) }, "\(key) does not begin like something that is not a setting")
    }
    check(SettingsFile.kind(of: "CustomStyle_v2_current") != nil && SettingsFile.kind(of: "CustomStyle_v2_") == nil, "a profile needs a name")
    check(SettingsFile.kind(of: "SUFeedURL") == nil && SettingsFile.kind(of: "NSWindow Frame x") == nil, "what macOS and Sparkle write is not a setting")
}

print("\(checks) checks, \(failed) failed")
exit(failed == 0 ? 0 : 1)
