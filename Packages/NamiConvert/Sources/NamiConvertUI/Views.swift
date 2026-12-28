import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NamiConvertCore

// MARK: - Glass (Liquid Glass from macOS 26, classic translucency before)

struct GlassPanel: ViewModifier {
    var radius: CGFloat = 14
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            content.background(VisualEffect(material: .hudWindow).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)))
        }
    }
}

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material; v.blendingMode = .behindWindow; v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

struct ProminentButton: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) { content.buttonStyle(.glassProminent) } else { content.buttonStyle(.borderedProminent) }
    }
}

struct GroupedForm: ViewModifier {
    /// False where the form is part of a page that scrolls already: the form is then as tall
    /// as its rows and has the background of the page.
    var scrolls = true

    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) {
            if scrolls { content.formStyle(.grouped) } else {
                content.formStyle(.grouped).scrollDisabled(true).scrollContentBackground(.hidden)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if scrolls {
            // The form scrolls on its own only in the grouped style.
            ScrollView { content.padding().frame(maxWidth: .infinity, alignment: .leading) }
        } else {
            content.padding().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension View {
    func glassPanel(_ r: CGFloat = 14) -> some View { modifier(GlassPanel(radius: r)) }
}

extension Binding where Value == RGBAColor {
    /// The same color as a CGColor in sRGB, for the color picker of the system.
    var cgColor: Binding<CGColor> {
        Binding<CGColor>(get: {
            let c = wrappedValue
            return CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha)
        }, set: { picked in
            let c = picked.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil) ?? picked
            let comps = c.components ?? [0, 0, 0, 1]
            let rgb = comps.count >= 3 ? comps : [comps[0], comps[0], comps[0], comps.last ?? 1]
            wrappedValue = RGBAColor(red: Double(rgb[0]), green: Double(rgb[1]), blue: Double(rgb[2]), alpha: Double(c.alpha))
        })
    }
}

/// Collects the files of a drop: they arrive one at a time, in any order and on any thread.
final class DropBox {
    private let lock = NSLock()
    private var urls: [URL?]

    init(count: Int) { urls = Array(repeating: nil, count: count) }

    func set(_ url: URL?, at index: Int) {
        lock.lock(); urls[index] = url; lock.unlock()
    }

    var all: [URL] {
        lock.lock(); defer { lock.unlock() }
        return urls.compactMap { $0 }
    }
}

/// Icons of the files of the list, one for each extension.
enum FileIcons {
    private static var cache: [String: NSImage] = [:]

    /// The icon of the type a file name says. Asked from the main thread.
    static func icon(forName name: String) -> NSImage {
        let ext = (name as NSString).pathExtension.lowercased()
        if let known = cache[ext] { return known }
        let icon = NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
        cache[ext] = icon
        return icon
    }
}

// MARK: - Window

/// The window. On the left the parameters of the conversion, over the picture of the selected file;
/// on the right the list of the files; at the bottom the profiles and the Convert button.
public struct NamiConvertView: View {
    @ObservedObject var model: ConversionModel

    public init(model: ConversionModel) { self.model = model }

    public var body: some View {
        VStack(spacing: 10) {
            HSplitView {
                SideColumn(model: model)
                    .frame(minWidth: 420, idealWidth: 480, maxWidth: 680)
                ListArea(model: model)
                    .frame(minWidth: 440, maxWidth: .infinity)
                    .layoutPriority(1)
            }
            BottomBar(model: model, store: model.store)
        }
        .padding(12)
        .frame(minWidth: 900, minHeight: 580)
        .sheet(isPresented: $model.showsSettings) { SettingsSheet(model: model) }
    }
}

/// The general settings, shown by the window when the app has no place of its own for them.
struct SettingsSheet: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        VStack(spacing: 0) {
            ConverterSettingsView(store: model.store)
            HStack {
                Spacer()
                Button(L10n.t("settings.done")) { model.showsSettings = false }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 560, height: 540)
    }
}

/// The left column: the panel of the settings over the picture.
struct SideColumn: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        VSplitView {
            VStack(spacing: 0) {
                switch model.panel {
                case .parameters: ParametersPanel(model: model)
                case .actions: ActionsPanel(model: model)
                case .resize: ResizePanel(model: model)
                }
            }
            .frame(minHeight: 240, idealHeight: 560, maxHeight: .infinity)
            .layoutPriority(1)
            PreviewPane(model: model)
                .frame(minHeight: 230, idealHeight: 320, maxHeight: .infinity)
        }
    }
}

// MARK: - Picture

/// The squares shown behind the transparent parts of a picture.
struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let side: CGFloat = 8
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.93)))
            var dark = Path()
            for row in 0..<Int((size.height / side).rounded(.up)) {
                for column in 0..<Int((size.width / side).rounded(.up)) where (row + column) % 2 == 1 {
                    dark.addRect(CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side))
                }
            }
            context.fill(dark, with: .color(Color(white: 0.8)))
        }
    }
}

/// The picture of the selected file: the original, or what the conversion makes of it.
struct PreviewPane: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if let image = model.preview.image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .background(Checkerboard())
                        .accessibilityLabel(caption)
                } else if let message = model.preview.message {
                    Text(message).foregroundColor(.secondary).multilineTextAlignment(.center).padding()
                } else if !model.preview.isLoading {
                    Text(L10n.t("preview.empty")).foregroundColor(.secondary)
                }
                if model.preview.isLoading {
                    ProgressView().controlSize(.small)
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.preview.url != nil {
                Text(caption)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(model.tab == .destination ? L10n.t("preview.resultHelp") : caption)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.16)))
        .padding(.top, 8)
    }

    /// What the picture is: original or result, the name of the file, its size in pixels.
    var caption: String {
        guard let url = model.preview.url else { return "" }
        var parts = [L10n.t(model.tab == .destination ? "preview.result" : "preview.original")]
        let item = model.inputs.first { $0.url == url }
        parts.append(item.map { model.row($0).name }.flatMap { $0.isEmpty ? nil : $0 } ?? url.lastPathComponent)
        if let size = model.preview.pixelSize {
            parts.append("\(Int(size.width)) × \(Int(size.height)) px")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - List

/// The right part of the window: the files, as they are or as the conversion writes them.
struct ListArea: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        VStack(spacing: 8) {
            Picker(L10n.t("tab.label"), selection: $model.tab) {
                Text(L10n.t("tab.origin")).tag(ConversionModel.Tab.origin)
                Text(L10n.t("tab.destination")).tag(ConversionModel.Tab.destination)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            ZStack {
                Table(model.inputs, selection: $model.selectedInputs) {
                    TableColumn(L10n.t("input.name")) { item in
                        let name = model.row(item).name
                        HStack(spacing: 6) {
                            Image(nsImage: FileIcons.icon(forName: name.isEmpty ? item.url.lastPathComponent : name))
                                .resizable().frame(width: 16, height: 16)
                            Text(name).lineLimit(1)
                        }
                    }
                    .width(model.widths.name)
                    TableColumn(L10n.t("input.folder")) { item in
                        Text(model.row(item).folder).lineLimit(1).truncationMode(.head).foregroundColor(.secondary)
                    }
                    .width(model.widths.folder)
                    TableColumn(L10n.t("input.status")) { item in
                        if item.status == .working {
                            ProgressView(value: item.progress)
                                .progressViewStyle(.linear)
                                .frame(width: ConversionModel.progressWidth)
                                .accessibilityLabel(item.statusText)
                        } else {
                            Text(item.statusText).lineLimit(1).foregroundColor(color(item.status)).help(item.statusText)
                        }
                    }
                    .width(model.widths.status)
                }
                // A table keeps the widths it was made with: new widths make a new table.
                .id(model.widths)
                .onDeleteCommand { model.removeSelectedInputs() }
                if model.inputs.isEmpty {
                    Text(L10n.t("input.empty")).foregroundColor(.secondary).multilineTextAlignment(.center).padding()
                }
            }
            .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
                guard !model.isRunning else { return false }
                let box = DropBox(count: providers.count)
                let group = DispatchGroup()
                for (i, p) in providers.enumerated() {
                    group.enter()
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        box.set(url, at: i)
                        group.leave()
                    }
                }
                group.notify(queue: .main) { model.add(box.all) }
                return true
            }
            if model.ignoredCount > 0 {
                Label(L10n.n("input.ignored", model.ignoredCount), systemImage: "info.circle")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Group {
                    Button(L10n.t("input.addFiles")) { model.chooseFiles(folders: false) }
                    Button(L10n.t("input.addFolder")) { model.chooseFiles(folders: true) }
                    Button(L10n.t("input.remove")) { model.removeSelectedInputs() }.disabled(model.selectedInputs.isEmpty)
                    Button(L10n.t("input.removeAll")) { model.removeAllInputs() }.disabled(model.inputs.isEmpty)
                }
                .disabled(model.isRunning || model.isScanning)
                Spacer(minLength: 8)
                if model.isScanning { ProgressView().controlSize(.small) }
                Text(model.progressText)
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .accessibilityIdentifier("progress")
            }
        }
        .padding(.leading, 10)
    }

    func color(_ s: InputItem.Status) -> Color {
        switch s {
        case .done: return .green
        case .failed: return .red
        case .skipped: return .orange
        default: return .secondary
        }
    }
}

// MARK: - Bottom bar

/// The bar at the bottom: the profiles on the left, the settings in the middle, Convert on the right.
struct BottomBar: View {
    @ObservedObject var model: ConversionModel
    @ObservedObject var store: ConverterStore

    var body: some View {
        Group {
            if #available(macOS 13.0, *) {
                ViewThatFits(in: .horizontal) {
                    bar(compact: false)
                    bar(compact: true)
                }
            } else {
                bar(compact: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassPanel(18)
    }

    func bar(compact: Bool) -> some View {
        HStack(spacing: 10) {
            Group {
                profileMenu
                if model.isProfileModified {
                    Text(L10n.t("profiles.edited")).font(.callout).foregroundColor(.secondary).fixedSize()
                }
                if compact { manageMenu } else { profileButtons }
            }
            .disabled(model.isRunning)
            Spacer(minLength: 8)
            Button { model.openSettings() } label: { Label(L10n.t("bar.settings"), systemImage: "gearshape") }
                .help(L10n.t("bar.settingsHelp"))
                .fixedSize()
            Spacer(minLength: 8)
            if model.isRunning {
                ProgressView(value: Double(model.completed), total: Double(max(model.total, 1)))
                    .frame(width: 180)
                    .accessibilityLabel(model.progressText)
            }
            convertButton
        }
    }

    var selected: ConversionProfile { store.selectedProfile }

    /// The profiles: choosing one gives its parameters to the window, also when it is the one in use.
    var profileMenu: some View {
        Menu {
            ForEach(store.profiles.filter(\.isBuiltIn)) { item($0) }
            if !store.userProfiles.isEmpty { Divider() }
            ForEach(store.userProfiles) { item($0) }
        } label: {
            Text(L10n.f("bar.profile", selected.name))
        }
        .fixedSize()
        .accessibilityIdentifier("profile")
    }

    func item(_ profile: ConversionProfile) -> some View {
        Button { model.selectProfile(profile.id) } label: {
            if profile.id == store.selectedProfileID {
                Label(profile.name, systemImage: "checkmark")
            } else {
                Text(profile.name)
            }
        }
    }

    @ViewBuilder var profileButtons: some View {
        Button(L10n.t("profiles.import")) { model.profilePanels.importProfiles() }
        Menu(L10n.t("profiles.export")) { exportItems }.fixedSize()
        Button(L10n.t("profiles.saveAs")) { model.saveProfileAs() }
        Button(L10n.t("profiles.update")) { model.updateProfile() }
            .disabled(selected.isBuiltIn || !model.isProfileModified)
            .help(L10n.t("profiles.updateHelp"))
        Button(L10n.t("profiles.rename")) { model.renameProfile() }.disabled(selected.isBuiltIn)
        Button(L10n.t("profiles.delete")) { model.deleteProfile() }.disabled(selected.isBuiltIn)
    }

    @ViewBuilder var exportItems: some View {
        Button(L10n.t("profiles.exportOne")) { model.profilePanels.export(selected) }
        Button(L10n.t("profiles.exportAll")) { model.profilePanels.exportAll() }.disabled(store.userProfiles.isEmpty)
    }

    /// The commands of the profiles in one menu, for a window too narrow for their buttons.
    var manageMenu: some View {
        Menu {
            Button(L10n.t("profiles.import")) { model.profilePanels.importProfiles() }
            Menu(L10n.t("profiles.export")) { exportItems }
            Divider()
            Button(L10n.t("profiles.saveAs")) { model.saveProfileAs() }
            Button(L10n.t("profiles.update")) { model.updateProfile() }.disabled(selected.isBuiltIn || !model.isProfileModified)
            Button(L10n.t("profiles.rename")) { model.renameProfile() }.disabled(selected.isBuiltIn)
            Button(L10n.t("profiles.delete")) { model.deleteProfile() }.disabled(selected.isBuiltIn)
        } label: {
            Label(L10n.t("profiles.manage"), systemImage: "ellipsis.circle")
        }
        .fixedSize()
    }

    @ViewBuilder var convertButton: some View {
        if model.isRunning {
            Button { model.stop() } label: { Text(L10n.t("bar.stop")).frame(minWidth: 120) }
                .controlSize(.large)
                .keyboardShortcut(.cancelAction)
                .disabled(model.isStopping)
        } else if model.isScanning {
            Button { model.stopScan() } label: { Text(L10n.t("bar.stop")).frame(minWidth: 120) }
                .controlSize(.large)
                .keyboardShortcut(.cancelAction)
        } else {
            // Return alone would start the batch from any text field.
            Button { model.start() } label: { Text(L10n.t("bar.convert")).fontWeight(.semibold).frame(minWidth: 120) }
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .modifier(ProminentButton())
                .disabled(!model.canStart)
                .help(L10n.t("bar.convertHelp"))
        }
    }
}
