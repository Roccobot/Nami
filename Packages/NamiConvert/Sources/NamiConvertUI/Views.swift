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

// MARK: - Window

/// The window. On the left the actions, the resize and the watermark, over the picture of the selected file; on the
/// right the options of the conversion or the list of the files; at the bottom the profiles and the
/// Convert button.
public struct NamiConvertView: View {
    @ObservedObject var model: ConversionModel
    @ObservedObject var store: ConverterStore

    public init(model: ConversionModel) {
        self.model = model
        store = model.store
    }

    public var body: some View {
        VStack(spacing: 10) {
            Split(axis: .horizontal, fraction: $store.layout.columns, minFirst: 380, minSecond: 630) {
                LeftColumn(model: model, store: store)
            } second: {
                RightColumn(model: model, store: store)
            }
            BottomBar(model: model, store: store)
        }
        .padding([.horizontal, .bottom], 12)
        .padding(.top, 4)
        .frame(minWidth: 1_060, minHeight: 580)
        // On glass a text without a color of its own does not follow the appearance.
        .foregroundColor(.primary)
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

// MARK: - Left part

/// The actions, the resize or the watermark, always on screen, over the picture. Without the picture
/// they go down to the bottom of the window.
struct LeftColumn: View {
    @ObservedObject var model: ConversionModel
    @ObservedObject var store: ConverterStore

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { row in
                HStack(spacing: 12) {
                    eye
                    tabs(isNarrow: row.size.width < 480)
                    Spacer(minLength: 0)
                }
            }
            .frame(height: Look.controlHeight)
            if store.layout.showsPreview {
                Split(axis: .vertical, fraction: $store.layout.panel, minFirst: 270, minSecond: 170, gap: 10) {
                    panel
                } second: {
                    PreviewPane(model: model)
                }
            } else {
                panel
            }
        }
    }

    /// The tabs follow the order of the work: the resize comes after the actions or before them, the
    /// watermark is always the last.
    func tabs(isNarrow: Bool) -> some View {
        HStack(spacing: 0) {
            if model.recipe.resizeFirst { resizeTab(isNarrow) }
            SwitchTab(title: L10n.t("panel.actionsTitle"), help: L10n.t("panel.actionsToggle"), isSelected: model.panel == .actions,
                      isNarrow: isNarrow, isOn: $model.recipe.actionsEnabled) { model.panel = .actions }
            if !model.recipe.resizeFirst { resizeTab(isNarrow) }
            SwitchTab(title: L10n.t("panel.watermarkTitle"), help: L10n.t("panel.watermarkToggle"), isSelected: model.panel == .watermark,
                      isNarrow: isNarrow, isOn: $model.recipe.watermark.isEnabled) { model.panel = .watermark }
        }
        .stripGround()
        .fixedSize()
        .disabled(model.isRunning)
    }

    func resizeTab(_ isNarrow: Bool) -> some View {
        SwitchTab(title: L10n.t("panel.resizeTitle"), help: L10n.t("panel.resizeToggle"), isSelected: model.panel == .resize,
                  isNarrow: isNarrow, isOn: $model.recipe.resize.isEnabled) { model.panel = .resize }
    }

    var eye: some View {
        let help = L10n.t(store.layout.showsPreview ? "preview.hide" : "preview.show")
        return Button { store.layout.showsPreview.toggle() } label: {
            Image(systemName: store.layout.showsPreview ? "eye" : "eye.slash").frame(width: 20)
        }
        .buttonStyle(HoverButtonStyle())
        .fixedSize()
        .help(help)
        .accessibilityLabel(help)
    }

    var panel: some View {
        Group {
            switch model.panel {
            case .actions: ActionsPanel(model: model)
            case .resize: ResizePanel(model: model)
            case .watermark: WatermarkPanel(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card()
    }
}

// MARK: - Picture

/// The picture of the selected file: what the conversion makes of it, or the original.
struct PreviewPane: View {
    @ObservedObject var model: ConversionModel
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { space in
            let bar: CGFloat = 34
            let area = CGSize(width: space.size.width, height: max(space.size.height - bar, 0))
            VStack(spacing: 0) {
                picture(area).frame(width: area.width, height: area.height)
                HStack(spacing: 4) {
                    Text(caption)
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(model.preview.isOriginal ? caption : L10n.t("preview.resultHelp"))
                    Spacer(minLength: 8)
                    if model.preview.image != nil { ZoomControls(zoom: model.pictureZoom, geometry: geometry(area)) }
                }
                .padding(.horizontal, 10)
                .frame(height: bar)
            }
        }
        .card()
    }

    func geometry(_ area: CGSize) -> PictureGeometry {
        PictureGeometry(picture: model.preview.pixelSize ?? .zero, area: area, backing: displayScale)
    }

    func picture(_ area: CGSize) -> some View {
        ZStack {
            if let image = model.preview.image, let size = model.preview.pixelSize {
                ZoomedPicture(zoom: model.pictureZoom, image: image, source: model.preview.url, pixelSize: size, isTransparent: model.preview.isTransparent,
                              label: caption, geometry: geometry(area), tell: model.shows(side:))
            } else if let message = model.preview.message {
                Text(message).foregroundColor(.secondary).multilineTextAlignment(.center).padding()
            }
            if model.preview.isLoading {
                ProgressView().controlSize(.small)
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }

    /// What the picture is: original or result, the name of the file, its size in pixels.
    var caption: String {
        guard let url = model.preview.url else { return "" }
        let original = model.preview.isOriginal
        var parts = [L10n.t(original ? "preview.original" : "preview.result")]
        let item = model.inputs.first { $0.url == url }
        parts.append(item.map { model.row($0, original: original).name }.flatMap { $0.isEmpty ? nil : $0 } ?? url.lastPathComponent)
        if let size = model.preview.pixelSize {
            parts.append("\(Int(size.width)) × \(Int(size.height)) px")
        }
        return parts.joined(separator: " · ")
    }
}

/// The picture at its zoom. It follows the zoom on its own, without the rest of the window.
private struct ZoomedPicture: View {
    @ObservedObject var zoom: ConversionModel.PictureZoom
    let image: CGImage
    let source: URL?
    let pixelSize: CGSize
    let isTransparent: Bool
    let label: String
    let geometry: PictureGeometry
    /// Tells the model how large the picture is on the screen.
    let tell: (Int) -> Void

    private struct Shown: Equatable {
        let side: Int
        let url: URL?
        let pixels: Int
    }

    var body: some View {
        let shown = Shown(side: Int((max(pixelSize.width, pixelSize.height) * (zoom.value.map(geometry.clamped) ?? geometry.fit)).rounded()),
                          url: source, pixels: max(image.width, image.height))
        PictureView(image: image, source: source, pixelSize: pixelSize, isTransparent: isTransparent, zoom: $zoom.value, label: label)
            .onAppear { tell(shown.side) }
            .onChange(of: shown) { tell($0.side) }
    }
}

/// The zoom of the picture, with its menu and its two buttons.
private struct ZoomControls: View {
    @ObservedObject var zoom: ConversionModel.PictureZoom
    let geometry: PictureGeometry

    var body: some View {
        let g = geometry, now = zoom.value.map(g.clamped) ?? g.fit
        HStack(spacing: 2) {
            button("minus", "zoom.out") { zoom.value = g.step(from: now, up: false) }.disabled(now <= g.minZoom * 1.001)
            PopMenu(label: L10n.t("zoom.label"), value: Self.percent(now)) {
                [.item(L10n.t("zoom.fit"), isOn: zoom.value == nil) { zoom.value = nil }, .divider]
                    + PictureGeometry.steps.filter { $0 >= g.minZoom }.map { step in .item(Self.percent(step), isOn: zoom.value == step) { zoom.value = step } }
            } face: {
                Text(Self.percent(now)).font(.callout.monospacedDigit()).frame(minWidth: 38, alignment: .trailing)
            }
            .help(L10n.t("zoom.label"))
            button("plus", "zoom.in") { zoom.value = g.step(from: now, up: true) }.disabled(now >= PictureGeometry.maxZoom * 0.999)
        }
    }

    private func button(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 14, height: 14) }
            .buttonStyle(HoverIconStyle())
            .help(L10n.t(key))
            .accessibilityLabel(L10n.t(key))
    }

    private static func percent(_ zoom: CGFloat) -> String { "\(Int((zoom * 100).rounded()))%" }
}

// MARK: - Right part

/// The options of the conversion or the files, as they are or as the conversion writes them. Files
/// can be dropped on all of it.
struct RightColumn: View {
    @ObservedObject var model: ConversionModel
    @ObservedObject var store: ConverterStore

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Button(L10n.t("input.add")) { model.chooseFiles() }
                    Button(L10n.t("input.remove")) { model.removeSelectedInputs() }
                        .disabled(model.tab == .options || model.selectedInputs.isEmpty)
                }
                .buttonStyle(HoverButtonStyle())
                .fixedSize()
                .disabled(model.isRunning || model.isScanning)
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 18) {
                    TabStrip(label: L10n.t("tab.options"), tabs: [(ConversionModel.Tab.options, L10n.t("tab.options"))], selection: $model.tab)
                    TabStrip(label: L10n.t("tab.label"), tabs: [(.origin, L10n.t("tab.origin")), (.destination, L10n.t("tab.destination"))],
                             selection: $model.tab)
                }
                Button(L10n.t("input.removeAll")) { model.removeAllInputs() }
                    .buttonStyle(HoverButtonStyle())
                    .fixedSize()
                    .disabled(model.tab == .options || model.inputs.isEmpty || model.isRunning || model.isScanning)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            ZStack {
                if model.tab == .options {
                    OptionsPanel(model: model, store: store)
                } else {
                    FileTable(model: model)
                    if model.inputs.isEmpty {
                        Text(L10n.t("input.empty")).foregroundColor(.secondary).multilineTextAlignment(.center).padding().allowsHitTesting(false)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .card()
            HStack(spacing: 8) {
                if model.ignoredCount > 0 {
                    Label(L10n.n("input.ignored", model.ignoredCount), systemImage: "info.circle").lineLimit(1)
                }
                Spacer(minLength: 8)
                if model.isScanning { ProgressView().controlSize(.small) }
                Text(model.progressText).lineLimit(1).layoutPriority(1).accessibilityIdentifier("progress")
            }
            .font(.callout)
            .foregroundColor(.secondary)
            .frame(height: 16)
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
            group.notify(queue: .main) { model.addShowing(box.all) }
            return true
        }
    }
}

// MARK: - Bottom bar

/// The bar at the bottom: the profiles on the left, the settings in the middle, the files to take
/// and Convert on the right.
struct BottomBar: View {
    @ObservedObject var model: ConversionModel
    @ObservedObject var store: ConverterStore

    /// How much of the bar is written out, from the widest window to the narrowest.
    enum Room { case full, close, compact, tight }

    /// Width of the menu of the profiles: the one of the longest name.
    static let profileWidth: CGFloat = {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let sample = String(repeating: "n", count: ProfileStore.maxNameLength) as NSString
        return ceil(sample.size(withAttributes: [.font: font]).width) + 44
    }()

    var body: some View {
        Group {
            if #available(macOS 13.0, *) {
                ViewThatFits(in: .horizontal) {
                    bar(.full)
                    bar(.close)
                    bar(.compact)
                    bar(.tight)
                }
            } else {
                bar(.tight)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassPanel(18)
    }

    func bar(_ room: Room) -> some View {
        HStack(spacing: 8) {
            Group {
                Text(L10n.t("profiles.label")).fixedSize()
                profileMenu(width: room == .full || room == .compact ? Self.profileWidth : 200)
                // Its place is kept: the buttons after it do not move when the profile changes.
                Text(L10n.t("profiles.edited")).font(.callout).foregroundColor(.secondary).fixedSize()
                    .opacity(model.isProfileModified ? 1 : 0)
                    .accessibilityHidden(!model.isProfileModified)
                if room == .full || room == .close { profileButtons } else { manageMenu }
            }
            .disabled(model.isRunning)
            Spacer(minLength: 8)
            Button { model.openSettings() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "gearshape")
                    if room != .tight { Text(L10n.t("bar.settings")) }
                }
            }
            .buttonStyle(HoverButtonStyle())
            .help(L10n.t("bar.settingsHelp"))
            .accessibilityLabel(L10n.t("bar.settings"))
            .fixedSize()
            Spacer(minLength: 8)
            // The progress takes the place of the choice, which keeps its width: nothing moves.
            TabStrip(label: L10n.t("scope.label"), tabs: [(ConversionModel.Scope.all, L10n.t("scope.all")), (.selection, L10n.t("scope.selection"))],
                     selection: $model.scope, minWidth: 64)
                .help(L10n.t("scope.label"))
                .opacity(model.isRunning ? 0 : 1)
                .disabled(model.isRunning)
                .accessibilityHidden(model.isRunning)
                .overlay {
                    if model.isRunning {
                        ProgressView(value: Double(model.completed), total: Double(max(model.total, 1)))
                            .accessibilityLabel(model.progressText)
                    }
                }
            convertButton
        }
        // The bar stays as tall as Convert while Stop takes its place: nothing above it moves.
        .frame(minHeight: Look.prominentHeight)
    }

    var selected: ConversionProfile { store.selectedProfile }

    /// The profiles: choosing one gives its parameters to the window, also when it is the one in use.
    func profileMenu(width: CGFloat) -> some View {
        PopMenu(label: L10n.t("profiles.label"), value: selected.name, identifier: "profile", isChoice: true, fills: true) {
            store.profiles.filter(\.isBuiltIn).map(item) + (store.userProfiles.isEmpty ? [] : [.divider]) + store.userProfiles.map(item)
        } face: {
            Text(selected.name).truncationMode(.tail)
        }
        .frame(width: width)
        .help([selected.name, store.origin(of: selected)].filter { !$0.isEmpty }.joined(separator: " · "))
    }

    func item(_ profile: ConversionProfile) -> MenuEntry {
        .item(profile.name, isOn: profile.id == store.selectedProfileID) { model.selectProfile(profile.id) }
    }

    @ViewBuilder var profileButtons: some View {
        Group {
            Button(L10n.t("profiles.import")) { model.profilePanels.importProfiles() }
            PopMenu(label: L10n.t("profiles.export"), entries: exportItems) { Text(L10n.t("profiles.export")) }
            Button(L10n.t("profiles.saveAs")) { model.saveProfileAs() }
            Button(L10n.t("profiles.update")) { model.updateProfile() }
                .disabled(selected.isBuiltIn || !model.isProfileModified)
                .help(L10n.t("profiles.updateHelp"))
            Button(L10n.t("profiles.rename")) { model.renameProfile() }.disabled(selected.isBuiltIn)
            Button(L10n.t("profiles.delete")) { model.deleteProfile() }.disabled(selected.isBuiltIn)
        }
        .buttonStyle(HoverButtonStyle())
        .fixedSize()
    }

    func exportItems() -> [MenuEntry] {
        [.item(L10n.t("profiles.exportOne")) { model.profilePanels.export(selected) },
         .item(L10n.t("profiles.exportAll"), isEnabled: !store.userProfiles.isEmpty) { model.profilePanels.exportAll() }]
    }

    /// The commands of the profiles in one menu, for a window too narrow for their buttons.
    var manageMenu: some View {
        PopMenu(label: L10n.t("profiles.manage")) {
            [.item(L10n.t("profiles.import")) { model.profilePanels.importProfiles() },
             .submenu(L10n.t("profiles.export"), exportItems()),
             .divider,
             .item(L10n.t("profiles.saveAs")) { model.saveProfileAs() },
             .item(L10n.t("profiles.update"), isEnabled: !selected.isBuiltIn && model.isProfileModified) { model.updateProfile() },
             .item(L10n.t("profiles.rename"), isEnabled: !selected.isBuiltIn) { model.renameProfile() },
             .item(L10n.t("profiles.delete"), isEnabled: !selected.isBuiltIn) { model.deleteProfile() }]
        } face: {
            Text(L10n.t("profiles.manage"))
        }
    }

    @ViewBuilder var convertButton: some View {
        if model.isRunning {
            Button { model.stop() } label: { Text(L10n.t("bar.stop")).frame(minWidth: 110) }
                .buttonStyle(HoverButtonStyle())
                .keyboardShortcut(.cancelAction)
                .disabled(model.isStopping)
        } else if model.isScanning {
            Button { model.stopScan() } label: { Text(L10n.t("bar.stop")).frame(minWidth: 110) }
                .buttonStyle(HoverButtonStyle())
                .keyboardShortcut(.cancelAction)
        } else {
            // Return alone would start the batch from any text field.
            Button { model.start() } label: { Text(L10n.t("bar.convert")).fontWeight(.semibold).frame(minWidth: 100) }
                .buttonStyle(ProminentStyle())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!model.canStart)
                .help(L10n.t("bar.convertHelp"))
        }
    }
}
