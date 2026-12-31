import Foundation

/// The settings that hold for every conversion, whatever the profile in use: what the files keep
/// of their originals and how the pixels are prepared.
public struct GeneralSettings: Codable, Hashable, Sendable {
    public var metadata = MetadataPolicy()
    public var colorProfile: ColorProfilePolicy = .keep
    public var colorProfilePath = ""
    public var renderingIntent: RenderingIntent = .perceptual
    public var autoOrient = true
    public var keepFileDates = false
    public var keepAnimation = true
    public var flattenColor = RGBAColor.white

    public init() {}

    /// The general settings a set of output settings holds.
    public init(of output: OutputSettings) {
        metadata = output.metadata; colorProfile = output.colorProfile; autoOrient = output.autoOrient
        colorProfilePath = output.colorProfilePath; renderingIntent = output.renderingIntent
        keepFileDates = output.keepFileDates; keepAnimation = output.keepAnimation; flattenColor = output.flattenColor
    }

    /// The keys of these settings in the JSON of the output settings.
    static let outputKeys = ["metadata", "colorProfile", "colorProfilePath", "renderingIntent", "autoOrient", "keepFileDates",
                             "keepAnimation", "flattenColor"]

    private enum Keys: String, CodingKey {
        case metadata, colorProfile, colorProfilePath, renderingIntent, autoOrient, keepFileDates, keepAnimation, flattenColor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let d = GeneralSettings()
        metadata = c.value(.metadata, d.metadata)
        colorProfile = c.value(.colorProfile, d.colorProfile)
        colorProfilePath = c.value(.colorProfilePath, d.colorProfilePath)
        renderingIntent = c.value(.renderingIntent, d.renderingIntent)
        autoOrient = c.value(.autoOrient, d.autoOrient)
        keepFileDates = c.value(.keepFileDates, d.keepFileDates)
        keepAnimation = c.value(.keepAnimation, d.keepAnimation)
        flattenColor = c.value(.flattenColor, d.flattenColor).clamped
    }

    /// Writes these settings into a set of output settings.
    public func apply(to output: inout OutputSettings) {
        output.metadata = metadata; output.colorProfile = colorProfile; output.autoOrient = autoOrient
        output.colorProfilePath = colorProfilePath; output.renderingIntent = renderingIntent
        output.keepFileDates = keepFileDates; output.keepAnimation = keepAnimation; output.flattenColor = flattenColor.clamped
    }

    /// The settings as a JSON object, for a file that holds other things too.
    public func jsonObject() -> [String: Any] {
        guard let data = try? JSONEncoder().encode(self),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    /// The settings a JSON object holds; a key that is missing or wrong takes its default value.
    public init(jsonObject: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(jsonObject),
              let data = try? JSONSerialization.data(withJSONObject: jsonObject),
              let decoded = try? JSONDecoder().decode(GeneralSettings.self, from: data) else { self.init(); return }
        self = decoded
    }
}

extension Recipe {
    /// The recipe with these general settings in its output settings.
    public func applying(_ general: GeneralSettings) -> Recipe {
        var r = self
        general.apply(to: &r.output)
        return r
    }

    /// The recipe as a profile keeps it. The general settings take their default values, the choice
    /// that can make files disappear (replacing the files that exist) is left out, and the paths
    /// inside the home folder start with `~`, so that the profile works on another Mac.
    public func asProfile(named name: String? = nil) -> Recipe {
        var r = self
        if let name = name { r.name = name }
        GeneralSettings().apply(to: &r.output)
        if r.output.conflictPolicy == .replace { r.output.conflictPolicy = OutputSettings().conflictPolicy }
        r.output.folderPath = Recipe.portable(r.output.folderPath)
        for i in r.actions.indices { r.actions[i].makePathsPortable() }
        r.watermark.makePathsPortable()
        return r
    }

    /// A path inside the home folder written from `~`. Other paths stay as they are.
    public static func portable(_ path: String) -> String {
        path.isEmpty ? path : (path as NSString).abbreviatingWithTildeInPath
    }

    /// The JSON of a profile: the recipe of `asProfile`, without the keys of the general settings.
    public func profileData(named name: String? = nil) throws -> Data {
        let data = try asProfile(named: name).jsonData()
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return data }
        if var output = object["output"] as? [String: Any] {
            for key in GeneralSettings.outputKeys { output.removeValue(forKey: key) }
            object["output"] = output
        }
        return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    /// The two recipes are the same profile: the name, the author and the general settings are not compared.
    /// The identifiers of the actions are not compared either: they only tell the rows of an editor apart.
    public func isSameProfile(as other: Recipe) -> Bool {
        func plain(_ recipe: Recipe) -> Recipe {
            var r = recipe.asProfile(named: "")
            let none = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
            r.version = Recipe.currentVersion
            r.author = nil
            r.resize.id = none
            r.watermark.id = none
            for i in r.actions.indices { r.actions[i].id = none }
            return r
        }
        return plain(self) == plain(other)
    }
}

extension ActionStep {
    fileprivate mutating func makePathsPortable() {
        for spec in kind.paramSpecs where spec.kind == .file {
            if let path = params[spec.key]?.text { params[spec.key] = .text(Recipe.portable(path)) }
        }
    }
}

/// A named recipe the person chooses from the Profile menu.
public struct ConversionProfile: Identifiable, Hashable, Sendable {
    /// The name of its file in the folder of the profiles, or `builtin:` and a key for the ones of the module.
    public let id: String
    public var name: String
    public var recipe: Recipe
    /// It ships with the module: it can't be changed, renamed or deleted.
    public let isBuiltIn: Bool

    public init(id: String, name: String, recipe: Recipe, isBuiltIn: Bool) {
        self.id = id; self.name = name; self.recipe = recipe.asProfile(named: name); self.isBuiltIn = isBuiltIn
    }

    /// A profile of the module.
    public static func builtIn(_ key: String, name: String, recipe: Recipe) -> ConversionProfile {
        ConversionProfile(id: "builtin:" + key, name: name, recipe: recipe, isBuiltIn: true)
    }
}

public enum ProfileError: Error, Equatable {
    case emptyName
    /// Another profile has this name.
    case nameTaken(String)
    /// A profile of the module can't be changed.
    case builtIn
    case notFound
    /// The file is not a profile or a list of profiles.
    case unreadable(URL)
}

/// The profiles of the person, one file each in a folder, after the ones of the module.
/// Used from one thread at a time.
public final class ProfileStore {
    /// A file with one profile.
    public static let profileExtension = "ncp"
    /// A file with a list of profiles.
    public static let listExtension = "nconvert"
    public static let listVersion = 1

    public let directory: URL
    public let builtIns: [ConversionProfile]
    public private(set) var userProfiles: [ConversionProfile] = []

    /// The profiles in the order of the menu.
    public var all: [ConversionProfile] { builtIns + userProfiles }

    public init(directory: URL, builtIns: [ConversionProfile] = []) {
        self.directory = directory
        self.builtIns = builtIns
        reload()
    }

    /// The folder of the profiles of an app: `Profiles` inside `NamiConvert`, in its Application Support folder.
    public static func defaultDirectory(bundleIdentifier: String? = Bundle.main.bundleIdentifier) -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return support.appendingPathComponent(bundleIdentifier ?? "NamiConvert", isDirectory: true)
            .appendingPathComponent("NamiConvert", isDirectory: true).appendingPathComponent("Profiles", isDirectory: true)
    }

    public func profile(_ id: String) -> ConversionProfile? { all.first { $0.id == id } }

    /// Reads the folder again.
    public func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var found: [ConversionProfile] = []
        for file in files where file.pathExtension.lowercased() == Self.profileExtension {
            guard let recipe = try? Recipe(contentsOf: file) else { continue }
            let name = recipe.name.trimmingCharacters(in: .whitespacesAndNewlines)
            found.append(ConversionProfile(id: file.lastPathComponent, name: name.isEmpty ? file.deletingPathExtension().lastPathComponent : name,
                                           recipe: recipe, isBuiltIn: false))
        }
        userProfiles = found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Names

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping.folding(options: .caseInsensitive, locale: nil)
    }

    /// No profile has this name, apart from the one given.
    public func isNameFree(_ name: String, except id: String? = nil) -> Bool {
        let wanted = Self.key(name)
        return !all.contains { $0.id != id && Self.key($0.name) == wanted }
    }

    /// The name, or the name with the first number that makes it free: `Web 2`, `Web 3`...
    public func freeName(_ name: String) -> String {
        let base = Self.trimmed(name)
        if isNameFree(base) { return base }
        var n = 2
        func numbered() -> String { Self.trimmed(base, to: Self.maxNameLength - " \(n)".count) + " \(n)" }
        while !isNameFree(numbered()) { n += 1 }
        return numbered()
    }

    /// Longest name of a profile, in characters. A menu of a fixed width shows it whole.
    public static let maxNameLength = 40

    /// A name without spaces around it and within the longest length.
    public static func trimmed(_ name: String, to length: Int = maxNameLength) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(length)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func checked(_ name: String, except id: String? = nil) throws -> String {
        let clean = Self.trimmed(name)
        guard !clean.isEmpty else { throw ProfileError.emptyName }
        guard isNameFree(clean, except: id) else { throw ProfileError.nameTaken(clean) }
        return clean
    }

    /// A file name for a profile that no other profile has.
    private func fileName(for name: String, except id: String? = nil) -> String {
        var base = FileNamer.limited(FileNamer.cleaned(name), toBytes: 200)
        if base.isEmpty || base.hasPrefix(".") { base = "Profile" }
        func taken(_ file: String) -> Bool {
            file != id && FileManager.default.fileExists(atPath: directory.appendingPathComponent(file).path)
        }
        var file = "\(base).\(Self.profileExtension)"
        var n = 2
        while taken(file) { file = "\(base) \(n).\(Self.profileExtension)"; n += 1 }
        return file
    }

    private func write(_ recipe: Recipe, named name: String, to file: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try recipe.profileData(named: name).write(to: directory.appendingPathComponent(file), options: .atomic)
    }

    // MARK: Changes

    /// Keeps a recipe as a new profile.
    @discardableResult
    public func add(_ recipe: Recipe, named name: String) throws -> ConversionProfile {
        let clean = try checked(name)
        let file = fileName(for: clean)
        try write(recipe, named: clean, to: file)
        reload()
        return profile(file) ?? ConversionProfile(id: file, name: clean, recipe: recipe, isBuiltIn: false)
    }

    /// Gives a profile another recipe.
    @discardableResult
    public func update(_ id: String, with recipe: Recipe) throws -> ConversionProfile {
        guard let current = profile(id) else { throw ProfileError.notFound }
        guard !current.isBuiltIn else { throw ProfileError.builtIn }
        try write(recipe, named: current.name, to: id)
        reload()
        return profile(id) ?? current
    }

    /// Gives a profile another name. Its file follows the name.
    @discardableResult
    public func rename(_ id: String, to name: String) throws -> ConversionProfile {
        guard let current = profile(id) else { throw ProfileError.notFound }
        guard !current.isBuiltIn else { throw ProfileError.builtIn }
        let clean = try checked(name, except: id)
        let file = fileName(for: clean, except: id)
        try write(current.recipe, named: clean, to: file)
        if file != id { try? FileManager.default.removeItem(at: directory.appendingPathComponent(id)) }
        reload()
        return profile(file) ?? current
    }

    /// Writes the name of its author in the profiles of the person that state none. A profile with an
    /// author stays as it is, and so does an imported one, whose author is stated as unknown.
    /// Returns how many were written.
    @discardableResult
    public func sign(as author: String) -> Int {
        var signed = 0
        for profile in userProfiles where profile.recipe.author == nil {
            let file = directory.appendingPathComponent(profile.id)
            guard let data = try? Data(contentsOf: file),
                  var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            object["author"] = author
            guard let next = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
                  (try? next.write(to: file, options: .atomic)) != nil else { continue }
            signed += 1
        }
        if signed > 0 { reload() }
        return signed
    }

    public func delete(_ id: String) throws {
        guard let current = profile(id) else { throw ProfileError.notFound }
        guard !current.isBuiltIn else { throw ProfileError.builtIn }
        try FileManager.default.removeItem(at: directory.appendingPathComponent(id))
        reload()
    }

    // MARK: Files

    /// The recipes a file holds: one profile (`.ncp`, or the JSON of a recipe) or a list (`.nconvert`).
    public static func recipes(in url: URL) throws -> [Recipe] {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ProfileError.unreadable(url) }
        let fallback = url.deletingPathExtension().lastPathComponent
        if let list = object["profiles"] as? [[String: Any]] {
            let recipes = Self.recipes(fromObjects: list)
            guard !recipes.isEmpty || list.isEmpty else { throw ProfileError.unreadable(url) }
            return recipes
        }
        guard object["output"] != nil || object["actions"] != nil || object["resize"] != nil,
              var recipe = try? Recipe(jsonData: data) else { throw ProfileError.unreadable(url) }
        if recipe.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { recipe.name = fallback }
        return [recipe]
    }

    static func recipes(fromObjects list: [[String: Any]]) -> [Recipe] {
        list.compactMap { item in
            guard JSONSerialization.isValidJSONObject(item), let data = try? JSONSerialization.data(withJSONObject: item) else { return nil }
            return try? Recipe(jsonData: data)
        }
    }

    public struct ImportResult {
        public var added: [ConversionProfile] = []
        /// Files that are not profiles.
        public var unreadable: [URL] = []
    }

    /// Copies the profiles of these files into the folder. A name that is taken gets a number.
    @discardableResult
    public func importFiles(_ urls: [URL]) -> ImportResult {
        var result = ImportResult()
        for url in urls {
            guard let recipes = try? Self.recipes(in: url) else { result.unreadable.append(url); continue }
            for var recipe in recipes {
                let name = recipe.name.trimmingCharacters(in: .whitespacesAndNewlines)
                // A file that names no author could come from anyone: it stays without one.
                if recipe.author == nil { recipe.author = "" }
                if let added = try? add(recipe, named: freeName(name.isEmpty ? url.deletingPathExtension().lastPathComponent : name)) {
                    result.added.append(added)
                }
            }
        }
        return result
    }

    /// Writes one profile to a file.
    public func export(_ profile: ConversionProfile, to url: URL) throws {
        try profile.recipe.profileData(named: profile.name).write(to: url, options: .atomic)
    }

    /// The profiles as JSON objects, for a list.
    public static func objects(of profiles: [ConversionProfile]) -> [[String: Any]] {
        profiles.compactMap { profile in
            guard let data = try? profile.recipe.profileData(named: profile.name) else { return nil }
            return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        }
    }

    /// Writes a list of profiles to a file.
    public func export(_ profiles: [ConversionProfile], toList url: URL) throws {
        let object: [String: Any] = ["version": Self.listVersion, "profiles": Self.objects(of: profiles)]
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            .write(to: url, options: .atomic)
    }

    /// Brings in the profiles of another Mac: a profile with the name of one of the person's takes
    /// its place, one with the name of a profile of the module is left out, the others are added.
    /// Returns how many were written.
    @discardableResult
    public func restore(fromObjects list: [[String: Any]]) -> Int {
        var written = 0
        for recipe in Self.recipes(fromObjects: list) {
            let name = recipe.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let wanted = Self.key(name)
            if builtIns.contains(where: { Self.key($0.name) == wanted }) { continue }
            if let same = userProfiles.first(where: { Self.key($0.name) == wanted }) {
                if (try? update(same.id, with: recipe)) != nil { written += 1 }
            } else if (try? add(recipe, named: name)) != nil {
                written += 1
            }
        }
        return written
    }
}
