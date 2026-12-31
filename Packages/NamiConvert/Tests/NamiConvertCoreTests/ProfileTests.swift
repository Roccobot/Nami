import XCTest
@testable import NamiConvertCore

/// The general settings and the profiles.
final class ProfileTests: XCTestCase {
    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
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
        let logo = ActionStep(.watermark, params: ["path": .text(NSHomeDirectory() + "/Pictures/logo.svg")])
        var r = Recipe(name: "old", actions: [logo, ActionStep(.rotate)], watermark: logo)
        r.output.format = .jpeg
        r.output.folderPath = NSHomeDirectory() + "/Pictures/Web"
        r.output.conflictPolicy = .replace
        r.output.keepFileDates = true
        r.resize.isEnabled = true
        let profile = r.asProfile(named: "Web")
        XCTAssertEqual(profile.name, "Web")
        XCTAssertEqual(profile.output.format, .jpeg)
        XCTAssertTrue(profile.resize.isEnabled)
        // The paths work on another Mac.
        XCTAssertEqual(profile.output.folderPath, "~/Pictures/Web")
        XCTAssertEqual(profile.actions.first?.text("path"), "~/Pictures/logo.svg")
        XCTAssertEqual(profile.watermark.text("path"), "~/Pictures/logo.svg")
        XCTAssertTrue(profile.watermark.isEnabled)
        XCTAssertEqual(Recipe.portable("/Volumes/Disk/x"), "/Volumes/Disk/x")
        XCTAssertEqual(Recipe.portable(""), "")
        // The choice that can make files disappear is never kept.
        XCTAssertEqual(profile.output.conflictPolicy, OutputSettings().conflictPolicy)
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
        b.resizeFirst = true
        XCTAssertFalse(a.isSameProfile(as: b))
        b.resizeFirst = false
        b.watermark.params["opacity"] = .number(12)
        XCTAssertFalse(a.isSameProfile(as: b))
        b.watermark = Recipe.noWatermark
        XCTAssertTrue(a.isSameProfile(as: b))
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

    func testTheProfilesWithoutAnAuthorAreSigned() throws {
        let dir = Fixture.tempDir()
        let profiles = store(dir)
        XCTAssertEqual(profiles.sign(as: "Ada"), 0)
        var bobs = Recipe(actions: [ActionStep(.rotate)]), nobodys = Recipe()
        bobs.author = "Bob"
        nobodys.author = ""
        try profiles.add(Recipe(actions: [ActionStep(.addBorder)]), named: "Mine")
        try profiles.add(bobs, named: "Bobs")
        // An imported profile that names nobody could come from anyone.
        try profiles.add(nobodys, named: "Unknown")
        func files() throws -> [String: Data] {
            Dictionary(uniqueKeysWithValues: try ["Mine.ncp", "Bobs.ncp", "Unknown.ncp"].map { ($0, try Data(contentsOf: profiles.directory.appendingPathComponent($0))) })
        }
        // A key this version does not know stays in the file.
        let mine = profiles.directory.appendingPathComponent("Mine.ncp")
        var known = try object(Data(contentsOf: mine))
        known["later"] = ["x": 1]
        try JSONSerialization.data(withJSONObject: known).write(to: mine)
        profiles.reload()
        let before = try files()
        XCTAssertEqual(profiles.sign(as: "Ada"), 1)
        XCTAssertEqual(profiles.userProfiles.map { [$0.name, $0.recipe.author ?? "-"] }, [["Bobs", "Bob"], ["Mine", "Ada"], ["Unknown", ""]])
        let after = try files()
        XCTAssertEqual(after["Bobs.ncp"], before["Bobs.ncp"])
        XCTAssertEqual(after["Unknown.ncp"], before["Unknown.ncp"])
        var signed = try object(XCTUnwrap(after["Mine.ncp"]))
        XCTAssertEqual(signed["author"] as? String, "Ada")
        signed["author"] = nil
        XCTAssertEqual(signed as NSDictionary, known as NSDictionary)
        // Signed once, it stays with its author.
        XCTAssertEqual(profiles.sign(as: "Eve"), 0)
        XCTAssertEqual(try files(), after)
        XCTAssertNil(profiles.builtIns[0].recipe.author)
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
