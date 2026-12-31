import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NamiConvertCore

/// The general settings of the converter and its profiles: a tab of the settings of the app that
/// hosts the module, or the sheet of the window of the converter.
public struct ConverterSettingsView: View {
    @ObservedObject var store: ConverterStore
    /// Watched, so that the authors in the list follow the name while it is being typed.
    @AppStorage(ConverterStore.userNameKey) private var userName = ""
    let scrolls: Bool

    /// `scrolls` is false where the app that hosts the view scrolls it with the rest of a page:
    /// the view is then as tall as its rows.
    public init(store: ConverterStore = .shared, scrolls: Bool = true) {
        self.store = store
        self.scrolls = scrolls
    }

    var panels: ProfilePanels { .inFrontWindow(store: store) }

    public var body: some View {
        Form {
            Section(header: Text(L10n.t("output.section.metadata"))) {
                Toggle(L10n.t("output.keepEXIF"), isOn: $store.general.metadata.keepEXIF)
                Toggle(L10n.t("output.keepIPTC"), isOn: $store.general.metadata.keepIPTC)
                Toggle(L10n.t("output.keepXMP"), isOn: $store.general.metadata.keepXMP)
                Toggle(L10n.t("output.keepGPS"), isOn: $store.general.metadata.keepGPS)
                Picker(L10n.t("output.profile"), selection: $store.general.colorProfile) {
                    ForEach(ColorProfilePolicy.allCases, id: \.self) { Text(L10n.t("profile.\($0.rawValue)")).tag($0) }
                }
                if store.general.colorProfile == .file {
                    HStack {
                        TextField(L10n.t("output.profileFile"), text: $store.general.colorProfilePath)
                        Button(L10n.t("output.choose")) { chooseColorProfile() }
                    }
                    Picker(L10n.t("param.intent"), selection: $store.general.renderingIntent) {
                        ForEach(RenderingIntent.allCases, id: \.self) { Text(L10n.choice($0.rawValue)).tag($0) }
                    }
                }
            }
            Section(header: Text(L10n.t("output.section.options"))) {
                Toggle(L10n.t("output.autoOrient"), isOn: $store.general.autoOrient)
                Toggle(L10n.t("output.keepAnimation"), isOn: $store.general.keepAnimation)
                Toggle(L10n.t("output.keepDates"), isOn: $store.general.keepFileDates)
                ColorPicker(L10n.t("output.flatten"), selection: $store.general.flattenColor.cgColor, supportsOpacity: false)
            }
            Section(header: Text(L10n.t("profiles.section"))) {
                ForEach(store.profiles) { profile in
                    HStack {
                        // The author keeps its place: a long name is the one to be cut.
                        Text(profile.name).lineLimit(1).truncationMode(.tail).help(profile.name)
                        Text(store.origin(of: profile)).font(.callout).foregroundColor(.secondary).lineLimit(1).layoutPriority(1)
                        Spacer(minLength: 8)
                        Button(L10n.t("profiles.exportItem")) { panels.export(profile) }
                        if !profile.isBuiltIn {
                            Button(L10n.t("profiles.rename")) { panels.rename(profile) }
                            Button(L10n.t("profiles.delete")) { panels.delete(profile) }
                        }
                    }
                    .controlSize(.small)
                }
                HStack {
                    Button(L10n.t("profiles.import")) { panels.importProfiles() }
                    Button(L10n.t("profiles.exportList")) { panels.exportAll() }.disabled(store.userProfiles.isEmpty)
                    Spacer()
                }
            }
        }
        .modifier(GroupedForm(scrolls: scrolls))
    }

    func chooseColorProfile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowedContentTypes = ["icc", "icm"].compactMap { UTType(filenameExtension: $0) }
        panels.presentPanel(panel) { if let url = panel.url { store.general.colorProfilePath = Recipe.portable(url.path) } }
    }
}
