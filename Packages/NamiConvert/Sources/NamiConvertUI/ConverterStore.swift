import AppKit
import Combine
import SwiftUI
import NamiConvertCore

/// The general settings of the converter and its profiles, kept between the windows and the runs
/// of the app. Used from the main thread.
public final class ConverterStore: ObservableObject {
    /// The store of the app: its settings are in the defaults of the app, its profiles in its
    /// Application Support folder.
    public static let shared = ConverterStore()

    static let generalKey = "NamiConvert.general"
    static let selectedKey = "NamiConvert.selectedProfile"
    /// Identifier of the profile with the factory values.
    public static let defaultProfileID = "builtin:default"

    /// The settings that hold for every conversion, whatever the profile.
    @Published public var general: GeneralSettings {
        didSet { if general != oldValue { saveGeneral() } }
    }
    /// The profiles in the order of the menu: the ones of the module, then the ones of the person.
    @Published public private(set) var profiles: [ConversionProfile] = []
    /// The profile chosen in the menu.
    @Published public var selectedProfileID: String {
        didSet { if selectedProfileID != oldValue { defaults.set(selectedProfileID, forKey: Self.selectedKey) } }
    }

    private let defaults: UserDefaults
    private let files: ProfileStore

    public init(defaults: UserDefaults = .standard, directory: URL = ProfileStore.defaultDirectory()) {
        self.defaults = defaults
        files = ProfileStore(directory: directory, builtIns: Self.builtIns)
        if let data = defaults.data(forKey: Self.generalKey), let saved = try? JSONDecoder().decode(GeneralSettings.self, from: data) {
            general = saved
        } else {
            general = GeneralSettings()
        }
        let chosen = defaults.string(forKey: Self.selectedKey) ?? Self.defaultProfileID
        selectedProfileID = files.profile(chosen) == nil ? Self.defaultProfileID : chosen
        profiles = files.all
    }

    /// The profiles of the module: the factory values, and a JPEG for the web.
    static var builtIns: [ConversionProfile] {
        var web = Recipe()
        web.output.format = .jpeg
        web.output.formats.jpeg.quality = 80
        web.resize = ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(2048), "scaling": .text("reduceOnly")])
        return [.builtIn("default", name: L10n.t("profiles.default"), recipe: Recipe()),
                .builtIn("web", name: L10n.t("profiles.web"), recipe: web)]
    }

    private func saveGeneral() {
        if let data = try? JSONEncoder().encode(general) { defaults.set(data, forKey: Self.generalKey) }
    }

    /// Takes the general settings of a set of output settings when none were ever saved: the
    /// ones a recipe held before they had a place of their own.
    public func adoptGeneral(of output: OutputSettings) {
        guard defaults.object(forKey: Self.generalKey) == nil else { return }
        general = GeneralSettings(of: output)
        saveGeneral()
    }

    // MARK: Profiles

    public var selectedProfile: ConversionProfile { files.profile(selectedProfileID) ?? files.builtIns[0] }
    public var userProfiles: [ConversionProfile] { files.userProfiles }
    public func profile(_ id: String) -> ConversionProfile? { files.profile(id) }
    public func isNameFree(_ name: String, except id: String? = nil) -> Bool { files.isNameFree(name, except: id) }

    /// Reads the folder of the profiles again.
    public func reload() {
        files.reload()
        profiles = files.all
        if files.profile(selectedProfileID) == nil { selectedProfileID = Self.defaultProfileID }
    }

    /// Keeps a recipe as a new profile and chooses it.
    @discardableResult
    public func add(_ recipe: Recipe, named name: String) throws -> ConversionProfile {
        let added = try files.add(recipe, named: name)
        reload()
        selectedProfileID = added.id
        return added
    }

    /// Gives a profile another recipe.
    public func update(_ id: String, with recipe: Recipe) throws {
        try files.update(id, with: recipe)
        reload()
    }

    /// Gives a profile another name. It stays the chosen one if it was.
    public func rename(_ id: String, to name: String) throws {
        let wasSelected = id == selectedProfileID
        let renamed = try files.rename(id, to: name)
        files.reload()
        profiles = files.all
        if wasSelected { selectedProfileID = renamed.id } else if files.profile(selectedProfileID) == nil { selectedProfileID = Self.defaultProfileID }
    }

    public func delete(_ id: String) throws {
        try files.delete(id)
        reload()
    }

    /// Copies the profiles of these files into the folder of the profiles.
    @discardableResult
    public func importFiles(_ urls: [URL]) -> ProfileStore.ImportResult {
        let result = files.importFiles(urls)
        reload()
        return result
    }

    public func export(_ profile: ConversionProfile, to url: URL) throws { try files.export(profile, to: url) }
    public func export(_ profiles: [ConversionProfile], toList url: URL) throws { try files.export(profiles, toList: url) }

    // MARK: Settings file of the app

    /// What a settings file of the app keeps of the converter: the general settings and the
    /// profiles of the person. The last recipe of the window and the profile chosen stay out.
    public func exportPayload() -> [String: Any] {
        ["general": general.jsonObject(), "profiles": ProfileStore.objects(of: files.userProfiles)]
    }

    /// Takes the settings and the profiles of a settings file. A profile with the name of one of
    /// the person's takes its place; the others are added.
    public func applyPayload(_ payload: [String: Any]) {
        if let object = payload["general"] as? [String: Any] { general = GeneralSettings(jsonObject: object) }
        if let list = payload["profiles"] as? [[String: Any]] { files.restore(fromObjects: list) }
        reload()
    }
}
