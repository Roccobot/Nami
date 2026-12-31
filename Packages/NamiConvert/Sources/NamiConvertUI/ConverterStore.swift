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

    /// How the parts of the window are laid out.
    public struct Layout: Codable, Hashable {
        /// The share of the width of the left part.
        public var columns = 0.4
        /// The share of the height of the actions, over the picture.
        public var panel = 0.5
        public var showsPreview = true

        public init() {}

        private enum Keys: String, CodingKey { case columns, panel, showsPreview }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            func share(_ key: Keys, _ usual: Double) -> Double {
                let value = (try? c.decode(Double.self, forKey: key)) ?? usual
                return value.isFinite ? min(max(value, 0.1), 0.9) : usual
            }
            columns = share(.columns, 0.4)
            panel = share(.panel, 0.5)
            showsPreview = (try? c.decode(Bool.self, forKey: .showsPreview)) ?? true
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(columns, forKey: .columns)
            try c.encode(panel, forKey: .panel)
            try c.encode(showsPreview, forKey: .showsPreview)
        }
    }

    static let generalKey = "NamiConvert.general"
    static let showsDestinationKey = "NamiConvert.showsDestination"
    static let layoutKey = "NamiConvert.layout"
    /// The name the app keeps of its user, in its own settings.
    public static let userNameKey = "userName"
    static let selectedKey = "NamiConvert.selectedProfile"
    /// Identifier of the profile with the factory values.
    public static let defaultProfileID = "builtin:default"

    /// The settings that hold for every conversion, whatever the profile.
    @Published public var general: GeneralSettings {
        didSet { if general != oldValue { saveGeneral() } }
    }
    /// The folder of the results opens when a conversion ends.
    @Published public var showsDestination: Bool {
        didSet { if showsDestination != oldValue { defaults.set(showsDestination, forKey: Self.showsDestinationKey) } }
    }
    @Published public var layout: Layout {
        didSet { if layout != oldValue { save(layout, as: Self.layoutKey) } }
    }
    /// The profiles in the order of the menu: the ones of the module, then the ones of the person.
    @Published public private(set) var profiles: [ConversionProfile] = []
    /// The profile chosen in the menu.
    @Published public var selectedProfileID: String {
        didSet { if selectedProfileID != oldValue { defaults.set(selectedProfileID, forKey: Self.selectedKey) } }
    }

    private let defaults: UserDefaults
    private let files: ProfileStore
    private var nameChanges: AnyCancellable?
    private var signing: DispatchWorkItem?
    /// How long the name of the person has to stay the same before the profiles take it: it changes
    /// at every key while it is being typed.
    var nameRest = 3.0

    public init(defaults: UserDefaults = .standard, directory: URL = ProfileStore.defaultDirectory()) {
        self.defaults = defaults
        files = ProfileStore(directory: directory, builtIns: Self.builtIns)
        if let data = defaults.data(forKey: Self.generalKey), let saved = try? JSONDecoder().decode(GeneralSettings.self, from: data) {
            general = saved
        } else {
            general = GeneralSettings()
        }
        showsDestination = defaults.object(forKey: Self.showsDestinationKey) as? Bool ?? true
        layout = defaults.data(forKey: Self.layoutKey).flatMap { try? JSONDecoder().decode(Layout.self, from: $0) } ?? Layout()
        let chosen = defaults.string(forKey: Self.selectedKey) ?? Self.defaultProfileID
        selectedProfileID = files.profile(chosen) == nil ? Self.defaultProfileID : chosen
        if !userName.isEmpty { files.sign(as: userName) }
        profiles = files.all
        nameChanges = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification, object: defaults)
            .receive(on: DispatchQueue.main)
            .compactMap { [weak self] _ in self?.userName }
            .prepend(userName)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in self?.signLater() }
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

    private func saveGeneral() { save(general, as: Self.generalKey) }

    /// The keys are sorted: equal settings are equal bytes, and whoever compares the preferences sees no change.
    private func save<Value: Encodable>(_ value: Value, as key: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(value) { defaults.set(data, forKey: key) }
    }

    /// Takes the general settings of a set of output settings when none were ever saved: the
    /// ones a recipe held before they had a place of their own.
    public func adoptGeneral(of output: OutputSettings) {
        guard defaults.object(forKey: Self.generalKey) == nil else { return }
        general = GeneralSettings(of: output)
        saveGeneral()
    }

    // MARK: Authors

    /// The name of the person, as written in the settings of the app. Empty when there is none.
    public var userName: String {
        (defaults.string(forKey: Self.userNameKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Who made a profile. A profile that names nobody was made here: it follows the name of the person.
    func author(of profile: ConversionProfile) -> String { profile.recipe.author ?? userName }

    /// Whose profile it is, as the lists say it. Empty when nobody is known.
    public func origin(of profile: ConversionProfile) -> String {
        if profile.isBuiltIn { return L10n.t("profiles.builtIn") }
        let author = self.author(of: profile)
        return author.isEmpty ? "" : L10n.f("profiles.author", author)
    }

    /// The profiles of the person that name nobody get the name of the person in their file, once the
    /// name is written: not while it is still in the hands of a text field.
    private func signLater() {
        signing?.cancel()
        signing = nil
        guard !userName.isEmpty, files.userProfiles.contains(where: { $0.recipe.author == nil }) else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.signing = nil
            if Self.isTyping { self.signLater() } else { self.reload() }
        }
        signing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + nameRest, execute: work)
    }

    /// A text field of the app is being written in.
    private static var isTyping: Bool {
        guard let app = NSApp else { return false }
        return app.windows.contains { $0.isVisible && ($0.firstResponder as? NSTextView)?.isFieldEditor == true }
    }

    private func signed(_ recipe: Recipe, by author: String?) -> Recipe {
        var next = recipe
        next.author = author ?? (userName.isEmpty ? nil : userName)
        return next
    }

    // MARK: Profiles

    public var selectedProfile: ConversionProfile { files.profile(selectedProfileID) ?? files.builtIns[0] }
    public var userProfiles: [ConversionProfile] { files.userProfiles }
    public func profile(_ id: String) -> ConversionProfile? { files.profile(id) }
    public func isNameFree(_ name: String, except id: String? = nil) -> Bool { files.isNameFree(name, except: id) }

    /// Reads the folder of the profiles again. The ones of the person without an author get the name
    /// of the person, unless it is being written now.
    public func reload() {
        files.reload()
        if signing == nil, !userName.isEmpty { files.sign(as: userName) }
        profiles = files.all
        if files.profile(selectedProfileID) == nil { selectedProfileID = Self.defaultProfileID }
    }

    /// Keeps a recipe as a new profile of the person, and chooses it.
    @discardableResult
    public func add(_ recipe: Recipe, named name: String) throws -> ConversionProfile {
        let added = try files.add(signed(recipe, by: nil), named: name)
        reload()
        selectedProfileID = added.id
        return added
    }

    /// Gives a profile another recipe. A profile of someone else keeps its author.
    public func update(_ id: String, with recipe: Recipe) throws {
        try files.update(id, with: signed(recipe, by: files.profile(id)?.recipe.author))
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

    public func export(_ profile: ConversionProfile, to url: URL) throws { try files.export(leaving(profile), to: url) }
    public func export(_ profiles: [ConversionProfile], toList url: URL) throws { try files.export(profiles.map(leaving), toList: url) }

    /// A profile as it goes to someone else: with the name of who made it.
    private func leaving(_ profile: ConversionProfile) -> ConversionProfile {
        guard !profile.isBuiltIn else { return profile }
        var next = profile
        next.recipe = signed(profile.recipe, by: profile.recipe.author)
        return next
    }

    // MARK: Settings file of the app

    /// What a settings file of the app keeps of the converter: the general settings and the profiles
    /// of the person. The last recipe of the window, its layout and the profile chosen stay out.
    public func exportPayload() -> [String: Any] {
        ["general": general.jsonObject(), "showsDestination": showsDestination, "profiles": ProfileStore.objects(of: files.userProfiles)]
    }

    /// Takes the settings and the profiles of a settings file. A profile with the name of one of
    /// the person's takes its place; the others are added.
    public func applyPayload(_ payload: [String: Any]) {
        if let object = payload["general"] as? [String: Any] { general = GeneralSettings(jsonObject: object) }
        if let shows = payload["showsDestination"] as? Bool { showsDestination = shows }
        if let list = payload["profiles"] as? [[String: Any]] { files.restore(fromObjects: list) }
        reload()
    }
}
