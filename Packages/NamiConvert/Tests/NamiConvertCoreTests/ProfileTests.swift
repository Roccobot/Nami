import XCTest
@testable import NamiConvertCore

/// The resize of the conversion, the general settings and the profiles.
final class ProfileTests: XCTestCase {
    private func json(_ text: String) throws -> Recipe { try Recipe(jsonData: Data(text.utf8)) }

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: Resize of the conversion

    func testTheResizeAndTheChainAreAppliedWhenTheyAreOn() {
        var r = Recipe(actions: [ActionStep(.invert), ActionStep(.mirror)])
        XCTAssertFalse(r.resize.isEnabled)
        XCTAssertEqual(r.steps.map(\.kind), [.invert, .mirror])
        r.resize.isEnabled = true
        XCTAssertEqual(r.steps.map(\.kind), [.resize, .invert, .mirror])
        r.resizeAfterActions = true
        XCTAssertEqual(r.steps.map(\.kind), [.invert, .mirror, .resize])
        r.actionsEnabled = false
        XCTAssertEqual(r.steps.map(\.kind), [.resize])
        // What is off stays in the recipe.
        XCTAssertEqual(r.actions.count, 2)
        r.resize.isEnabled = false
        XCTAssertEqual(r.steps.count, 0)
        // Only a resize can be the resize of the conversion.
        XCTAssertEqual(Recipe(resize: ActionStep(.invert)).resize.kind, .resize)
    }

    func testTheOrderOfTheResizeChangesTheResult() async {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, width: 400, height: 200)
        // A border of 10 pixels: added after the resize it stays 10, added before it is halved.
        var r = recipe([ActionStep(.addBorder, params: ["width": .number(10)])],
                       folder: dir.appendingPathComponent("first"))
        r.resize = ActionStep(.resize, params: ["mode": .text("width"), "width": .number(200)])
        let first = await convert([input], r)
        r.output.folderPath = dir.appendingPathComponent("last").path
        r.resizeAfterActions = true
        let last = await convert([input], r)
        guard let a = first.results.first?.outputs.first, let b = last.results.first?.outputs.first else {
            return XCTFail("\(String(describing: first.results.first?.status)) \(String(describing: last.results.first?.status))")
        }
        XCTAssertEqual(Fixture.pixels(b).width, 200)
        XCTAssertGreaterThan(Fixture.pixels(a).width, 200)
    }

    func testARecipeOfTheFirstVersionKeepsItsResize() throws {
        // One resize at the start of the chain becomes the resize of the conversion, before the actions.
        let first = try json(#"{"version":1,"actions":[{"kind":"resize","params":{"mode":"width","width":640}},{"kind":"invert"}]}"#)
        XCTAssertEqual(first.version, Recipe.currentVersion)
        XCTAssertEqual(first.actions.map(\.kind), [.invert])
        XCTAssertTrue(first.resize.isEnabled)
        XCTAssertEqual(first.resize.number("width"), 640)
        XCTAssertFalse(first.resizeAfterActions)
        XCTAssertEqual(first.steps.map(\.kind), [.resize, .invert])
        // At the end of the chain it comes after the actions.
        let last = try json(#"{"version":1,"actions":[{"kind":"invert"},{"kind":"resize","enabled":false}]}"#)
        XCTAssertEqual(last.actions.map(\.kind), [.invert])
        XCTAssertTrue(last.resizeAfterActions)
        XCTAssertFalse(last.resize.isEnabled)
        // In the middle of the chain, or more than once, it stays where it is: the work does not change.
        let middle = try json(#"{"version":1,"actions":[{"kind":"invert"},{"kind":"resize"},{"kind":"mirror"}]}"#)
        XCTAssertEqual(middle.actions.map(\.kind), [.invert, .resize, .mirror])
        XCTAssertFalse(middle.resize.isEnabled)
        let twice = try json(#"{"version":1,"actions":[{"kind":"resize"},{"kind":"resize"}]}"#)
        XCTAssertEqual(twice.actions.count, 2)
        XCTAssertEqual(twice.steps.map(\.kind), [.resize, .resize])
        // A recipe of today is read as it is written.
        let now = try json(#"{"version":2,"actions":[{"kind":"resize"},{"kind":"invert"}],"actionsEnabled":false,"resizeAfterActions":true}"#)
        XCTAssertEqual(now.actions.map(\.kind), [.resize, .invert])
        XCTAssertFalse(now.actionsEnabled)
        XCTAssertTrue(now.resizeAfterActions)
        // A recipe without a version is one of today.
        XCTAssertEqual(try json(#"{"actions":[{"kind":"resize"}]}"#).actions.count, 1)
        XCTAssertThrowsError(try json(#"{"version":99}"#))
        // What is written is read back the same.
        var r = Recipe(name: "x", actions: [ActionStep(.invert)], resize: ActionStep(.resize, params: ["width": .number(300)]),
                       resizeAfterActions: true, actionsEnabled: false)
        r.output.format = .webp
        XCTAssertEqual(try Recipe(jsonData: r.jsonData()), r)
    }

    // MARK: General settings

    func testTheGeneralSettingsGoIntoEveryRecipe() throws {
        var general = GeneralSettings()
        general.autoOrient = false
        general.keepFileDates = true
        general.keepAnimation = false
        // A color is kept with 8 bits per channel: these values are whole steps.
        general.flattenColor = RGBAColor(red: 0.2, green: 0.4, blue: 0.6)
        var r = Recipe()
        r.output.format = .webp
        r.output.filenamePattern = "{name}_x"
        let applied = r.applying(general)
        XCTAssertEqual(GeneralSettings(of: applied.output), general)
        // The parameters of the conversion stay.
        XCTAssertEqual(applied.output.format, .webp)
        XCTAssertEqual(applied.output.filenamePattern, "{name}_x")
        // As a JSON object, for the settings file of the app, and back.
        XCTAssertEqual(GeneralSettings(jsonObject: general.jsonObject()), general)
        // A key that is missing or wrong takes its default value.
        XCTAssertEqual(GeneralSettings(jsonObject: [:]), GeneralSettings())
        XCTAssertEqual(GeneralSettings(jsonObject: ["autoOrient": "no", "keepFileDates": true]).keepFileDates, true)
        XCTAssertEqual(GeneralSettings(jsonObject: ["autoOrient": "no"]).autoOrient, true)
        // Every general setting is a key of the output settings.
        let output = try XCTUnwrap(object(Recipe().jsonData())["output"] as? [String: Any])
        for key in GeneralSettings.outputKeys { XCTAssertNotNil(output[key], key) }
        XCTAssertEqual(Set(general.jsonObject().keys), Set(GeneralSettings.outputKeys))
    }

    func testAProfileKeepsTheParametersAndNotTheGeneralSettings() throws {
        var r = Recipe(name: "old", actions: [ActionStep(.watermark, params: ["path": .text(NSHomeDirectory() + "/Pictures/logo.svg")])])
        r.output.format = .jpeg
        r.output.folderPath = NSHomeDirectory() + "/Pictures/Web"
        r.output.conflictPolicy = .replace
        r.output.allowOverwritingOriginals = true
        r.output.keepFileDates = true
        r.resize.isEnabled = true
        let profile = r.asProfile(named: "Web")
        XCTAssertEqual(profile.name, "Web")
        XCTAssertEqual(profile.output.format, .jpeg)
        XCTAssertTrue(profile.resize.isEnabled)
        // The paths work on another Mac.
        XCTAssertEqual(profile.output.folderPath, "~/Pictures/Web")
        XCTAssertEqual(profile.actions.first?.text("path"), "~/Pictures/logo.svg")
        XCTAssertEqual(Recipe.portable("/Volumes/Disk/x"), "/Volumes/Disk/x")
        XCTAssertEqual(Recipe.portable(""), "")
        // The two choices that can make files disappear are never kept.
        XCTAssertEqual(profile.output.conflictPolicy, OutputSettings().conflictPolicy)
        XCTAssertFalse(profile.output.allowOverwritingOriginals)
        XCTAssertEqual(GeneralSettings(of: profile.output), GeneralSettings())
        // The file of a profile has no key of the general settings, and is read back as the profile.
        let data = try r.profileData(named: "Web")
        let output = try XCTUnwrap(object(data)["output"] as? [String: Any])
        for key in GeneralSettings.outputKeys { XCTAssertNil(output[key], key) }
        XCTAssertEqual(try Recipe(jsonData: data), profile)
    }

    func testTwoRecipesAreTheSameProfile() {
        var a = Recipe(name: "a", actions: [ActionStep(.invert)])
        var b = Recipe(name: "b", actions: [ActionStep(.invert)])
        // The name, the identifiers and the general settings are not compared.
        b.output.keepFileDates = true
        XCTAssertTrue(a.isSameProfile(as: b))
        XCTAssertTrue(Recipe().isSameProfile(as: Recipe()))
        b.output.format = .webp
        XCTAssertFalse(a.isSameProfile(as: b))
        b.output.format = a.output.format
        a.resize.isEnabled = true
        XCTAssertFalse(a.isSameProfile(as: b))
        b.resize.isEnabled = true
        b.actionsEnabled = false
        XCTAssertFalse(a.isSameProfile(as: b))
        b.actionsEnabled = true
        b.actions[0].params["x"] = .number(1)
        XCTAssertFalse(a.isSameProfile(as: b))
        // The same folder written in the two ways.
        var c = Recipe(), d = Recipe()
        c.output.folderPath = NSHomeDirectory() + "/Out"
        d.output.folderPath = "~/Out"
        XCTAssertTrue(c.isSameProfile(as: d))
    }

    // MARK: Folder of the profiles

    private func store(_ dir: URL) -> ProfileStore {
        ProfileStore(directory: dir.appendingPathComponent("Profiles", isDirectory: true),
                     builtIns: [.builtIn("default", name: "Default", recipe: Recipe())])
    }

    func testProfilesAreKeptChangedRenamedAndDeleted() throws {
        let dir = Fixture.tempDir()
        let profiles = store(dir)
        XCTAssertEqual(profiles.all.map(\.name), ["Default"])
        var r = Recipe()
        r.output.format = .webp
        let added = try profiles.add(r, named: "  Web  ")
        XCTAssertEqual(added.name, "Web")
        XCTAssertEqual(added.id, "Web.ncp")
        XCTAssertFalse(added.isBuiltIn)
        XCTAssertEqual(profiles.all.map(\.name), ["Default", "Web"])
        // Another store on the same folder finds it.
        XCTAssertEqual(store(dir).userProfiles.first?.recipe.output.format, .webp)
        // A name is taken whatever its case, and the ones of the module are taken too.
        XCTAssertThrowsError(try profiles.add(r, named: "web")) { XCTAssertEqual($0 as? ProfileError, .nameTaken("web")) }
        XCTAssertThrowsError(try profiles.add(r, named: "DEFAULT")) { XCTAssertEqual($0 as? ProfileError, .nameTaken("DEFAULT")) }
        XCTAssertThrowsError(try profiles.add(r, named: "   ")) { XCTAssertEqual($0 as? ProfileError, .emptyName) }
        XCTAssertEqual(profiles.freeName("Web"), "Web 2")
        XCTAssertEqual(profiles.freeName("Print"), "Print")
        XCTAssertTrue(profiles.isNameFree("WEB", except: added.id))
        // Another recipe for the same profile.
        r.output.format = .tiff
        XCTAssertEqual(try profiles.update(added.id, with: r).recipe.output.format, .tiff)
        XCTAssertEqual(profiles.profile(added.id)?.name, "Web")
        // Another name: the file follows it.
        let renamed = try profiles.rename(added.id, to: "Print")
        XCTAssertEqual(renamed.id, "Print.ncp")
        XCTAssertEqual(renamed.recipe.output.format, .tiff)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: profiles.directory.path), ["Print.ncp"])
        // Only the case changes: the same profile under the new name.
        XCTAssertEqual(try profiles.rename(renamed.id, to: "print").name, "print")
        XCTAssertEqual(profiles.userProfiles.count, 1)
        // A name that is not a file name still gives a file.
        let odd = try profiles.add(r, named: "a/b:c")
        XCTAssertEqual(odd.name, "a/b:c")
        XCTAssertFalse(odd.id.contains("/"))
        // The profiles of the module can't be changed.
        for id in ["builtin:default"] {
            XCTAssertThrowsError(try profiles.update(id, with: r)) { XCTAssertEqual($0 as? ProfileError, .builtIn) }
            XCTAssertThrowsError(try profiles.rename(id, to: "Mine")) { XCTAssertEqual($0 as? ProfileError, .builtIn) }
            XCTAssertThrowsError(try profiles.delete(id)) { XCTAssertEqual($0 as? ProfileError, .builtIn) }
        }
        XCTAssertThrowsError(try profiles.delete("nope.ncp")) { XCTAssertEqual($0 as? ProfileError, .notFound) }
        try profiles.delete(odd.id)
        try profiles.delete(profiles.userProfiles[0].id)
        XCTAssertEqual(profiles.all.map(\.name), ["Default"])
    }

    func testProfilesAreExportedAndImported() throws {
        let dir = Fixture.tempDir()
        let profiles = store(dir)
        var web = Recipe()
        web.output.format = .jpeg
        web.resize = ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(1_600)])
        var print = Recipe(actions: [ActionStep(.invert)])
        print.output.format = .tiff
        let a = try profiles.add(web, named: "Web"), b = try profiles.add(print, named: "Print")
        let one = dir.appendingPathComponent("one.\(ProfileStore.profileExtension)")
        let list = dir.appendingPathComponent("all.\(ProfileStore.listExtension)")
        try profiles.export(a, to: one)
        try profiles.export([a, b], toList: list)
        XCTAssertEqual(try ProfileStore.recipes(in: one).map(\.name), ["Web"])
        XCTAssertEqual(Set(try ProfileStore.recipes(in: list).map(\.name)), ["Web", "Print"])
        // On another Mac: the names that are taken get a number.
        let other = store(Fixture.tempDir())
        let notes = dir.appendingPathComponent("notes.txt")
        try Data("not a profile".utf8).write(to: notes)
        let object = dir.appendingPathComponent("object.json")
        try Data(#"{"hello":1}"#.utf8).write(to: object)
        let result = other.importFiles([one, list, notes, object, dir.appendingPathComponent("missing.ncp")])
        XCTAssertEqual(result.added.map(\.name), ["Web", "Web 2", "Print"])
        XCTAssertEqual(result.unreadable.map(\.lastPathComponent), ["notes.txt", "object.json", "missing.ncp"])
        XCTAssertTrue(other.profile("Web.ncp")?.recipe.isSameProfile(as: web) ?? false)
        XCTAssertTrue(other.userProfiles.first { $0.name == "Print" }?.recipe.isSameProfile(as: print) ?? false)
        // A recipe saved by an older version of the module is a profile too, named after its file.
        let old = dir.appendingPathComponent("Old one.json")
        try Data(#"{"version":1,"actions":[{"kind":"resize"}],"output":{"format":"png"}}"#.utf8).write(to: old)
        let imported = other.importFiles([old])
        XCTAssertEqual(imported.added.map(\.name), ["Old one"])
        XCTAssertTrue(imported.added.first?.recipe.resize.isEnabled ?? false)
    }

    func testTheProfilesOfASettingsFileTakeTheirPlace() throws {
        let dir = Fixture.tempDir()
        let source = store(dir)
        var web = Recipe()
        web.output.format = .jpeg
        try source.add(web, named: "Web")
        try source.add(Recipe(actions: [ActionStep(.invert)]), named: "Negative")
        var objects = ProfileStore.objects(of: source.userProfiles)
        XCTAssertEqual(objects.count, 2)
        XCTAssertTrue(JSONSerialization.isValidJSONObject(objects))
        // A profile named as one of the module, and something that is not a profile.
        objects.append(["name": "Default", "output": ["format": "gif"]])
        objects.append(["name": "Broken", "version": 99])
        let target = store(Fixture.tempDir())
        var mine = Recipe()
        mine.output.format = .png
        try target.add(mine, named: "web")
        XCTAssertEqual(target.restore(fromObjects: objects), 2)
        // The one with the same name is replaced, the other is added, the module keeps its own.
        XCTAssertEqual(target.userProfiles.map(\.name).sorted(), ["Negative", "web"])
        XCTAssertEqual(target.userProfiles.first { $0.name == "web" }?.recipe.output.format, .jpeg)
        XCTAssertEqual(target.builtIns.first?.recipe.output.format, Recipe().output.format)
        // Twice gives the same profiles.
        XCTAssertEqual(target.restore(fromObjects: objects), 2)
        XCTAssertEqual(target.userProfiles.count, 2)
    }

    /// A file of settings has `removeGPS`, the opposite of what the settings show.
    func testTheGPSChoiceKeepsItsPlaceInTheFiles() throws {
        let decoder = JSONDecoder(), encoder = JSONEncoder()
        XCTAssertTrue(MetadataPolicy().keepGPS)
        XCTAssertTrue(try decoder.decode(MetadataPolicy.self, from: Data("{}".utf8)).keepGPS)
        XCTAssertFalse(try decoder.decode(MetadataPolicy.self, from: Data(#"{"removeGPS": true}"#.utf8)).keepGPS)
        for keeps in [true, false] {
            let policy = MetadataPolicy(keepXMP: false, keepGPS: keeps), data = try encoder.encode(policy)
            let written = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Bool])
            XCTAssertEqual(written, ["keepEXIF": true, "keepIPTC": true, "keepXMP": false, "removeGPS": !keeps])
            XCTAssertEqual(try decoder.decode(MetadataPolicy.self, from: data), policy)
        }
    }
}
