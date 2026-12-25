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
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) { content.formStyle(.grouped) } else {
            // The form scrolls on its own only in the grouped style.
            ScrollView { content.padding().frame(maxWidth: .infinity, alignment: .leading) }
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

/// The window with its three parts: input, actions, output.
public struct NamiConvertView: View {
    @ObservedObject var model: ConversionModel

    public init(model: ConversionModel) { self.model = model }

    public var body: some View {
        VStack(spacing: 10) {
            TabView(selection: $model.tab) {
                InputView(model: model)
                    .tabItem { Label(L10n.t("tab.input"), systemImage: "photo.on.rectangle") }
                    .tag(ConversionModel.Tab.input)
                ActionsView(model: model)
                    .tabItem { Label(L10n.t("tab.actions"), systemImage: "slider.horizontal.3") }
                    .tag(ConversionModel.Tab.actions)
                OutputView(model: model)
                    .tabItem { Label(L10n.t("tab.output"), systemImage: "square.and.arrow.down") }
                    .tag(ConversionModel.Tab.output)
            }
            BottomBar(model: model)
        }
        .padding(12)
        .frame(minWidth: 780, minHeight: 540)
    }
}

struct BottomBar: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        HStack(spacing: 12) {
            Menu(L10n.t("bar.preset")) {
                Button(L10n.t("bar.loadPreset")) { model.loadPreset() }
                Button(L10n.t("bar.savePreset")) { model.savePreset() }
            }
            .fixedSize()
            .disabled(model.isRunning)
            Spacer()
            if model.isRunning {
                ProgressView(value: Double(model.completed), total: Double(max(model.total, 1)))
                    .frame(width: 180)
            } else if model.isScanning {
                ProgressView().controlSize(.small)
            }
            Text(model.progressText)
                .font(.callout)
                .foregroundColor(.secondary)
                .accessibilityIdentifier("progress")
            if model.isRunning {
                Button(L10n.t("bar.stop")) { model.stop() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.isStopping)
            } else if model.isScanning {
                Button(L10n.t("bar.stop")) { model.stopScan() }
                    .keyboardShortcut(.cancelAction)
            } else {
                // Return alone would start the batch from any text field.
                Button(L10n.t("bar.convert")) { model.start() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .modifier(ProminentButton())
                    .disabled(!model.canStart)
                    .help(L10n.t("bar.convertHelp"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassPanel(18)
    }
}

// MARK: - Input

struct InputView: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Table(model.inputs, selection: $model.selectedInputs) {
                    TableColumn(L10n.t("input.name")) { item in
                        HStack(spacing: 6) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().frame(width: 16, height: 16)
                            Text(item.url.lastPathComponent).lineLimit(1)
                        }
                    }
                    TableColumn(L10n.t("input.folder")) { item in
                        Text(item.url.deletingLastPathComponent().path).lineLimit(1).truncationMode(.head).foregroundColor(.secondary)
                    }
                    TableColumn(L10n.t("input.status")) { item in
                        Text(item.statusText).lineLimit(1).foregroundColor(color(item.status)).help(item.statusText)
                    }
                }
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
                Button(L10n.t("input.addFiles")) { model.chooseFiles(folders: false) }
                Button(L10n.t("input.addFolder")) { model.chooseFiles(folders: true) }
                Spacer()
                Button(L10n.t("input.remove")) { model.removeSelectedInputs() }.disabled(model.selectedInputs.isEmpty)
                Button(L10n.t("input.removeAll")) { model.removeAllInputs() }.disabled(model.inputs.isEmpty)
            }
            .disabled(model.isRunning || model.isScanning)
        }
        .padding(10)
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

// MARK: - Actions

struct ActionsView: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(selection: $model.selectedStep) {
                    ForEach(model.recipe.actions) { step in
                        HStack(spacing: 8) {
                            Toggle(L10n.t("actions.enabled"),
                                   isOn: Binding(get: { step.isEnabled }, set: { _ in model.toggleAction(step.id) }))
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                                .accessibilityLabel(L10n.action(step.kind))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L10n.action(step.kind))
                                Text(L10n.category(step.kind.category)).font(.caption).foregroundColor(.secondary)
                            }
                        }
                        .tag(step.id)
                        .opacity(step.isEnabled ? 1 : 0.55)
                    }
                    .onMove { from, to in model.recipe.actions.move(fromOffsets: from, toOffset: to) }
                }
                .onDeleteCommand { model.removeSelectedAction() }
                .overlay(Group {
                    if model.recipe.actions.isEmpty {
                        Text(L10n.t("actions.empty")).foregroundColor(.secondary).multilineTextAlignment(.center).padding()
                    }
                })
                HStack(spacing: 6) {
                    Menu {
                        ForEach(ActionCategory.allCases, id: \.self) { cat in
                            Menu(L10n.category(cat)) {
                                ForEach(ActionKind.allCases.filter { $0.category == cat }, id: \.self) { kind in
                                    Button(L10n.action(kind)) { model.addAction(kind) }
                                }
                            }
                        }
                    } label: { Label(L10n.t("actions.add"), systemImage: "plus") }
                    .fixedSize()
                    Spacer()
                    iconButton("chevron.up", "actions.moveUp") { model.moveSelectedAction(by: -1) }
                        .disabled(!model.canMoveSelectedAction(by: -1))
                    iconButton("chevron.down", "actions.moveDown") { model.moveSelectedAction(by: 1) }
                        .disabled(!model.canMoveSelectedAction(by: 1))
                    iconButton("minus", "actions.remove") { model.removeSelectedAction() }
                        .disabled(model.selectedStep == nil)
                }
                .padding(8)
            }
            .frame(minWidth: 320, idealWidth: 330)

            Group {
                if let id = model.selectedStep, let binding = model.stepBinding(id) {
                    StepEditor(step: binding, reset: model.resetSelectedAction, chooseFile: model.chooseFile)
                        // An editor of its own for each action: a text being typed never moves to another one.
                        .id(id)
                } else {
                    Text(L10n.t("actions.selectHint")).foregroundColor(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 380)
        }
        .disabled(model.isRunning)
        .padding(10)
    }

    /// A button with an icon only: the name is its tooltip and what VoiceOver reads.
    func iconButton(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .help(L10n.t(key))
            .accessibilityLabel(L10n.t(key))
    }
}

struct StepEditor: View {
    @Binding var step: ActionStep
    var reset: () -> Void
    var chooseFile: (@escaping (URL) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading) {
                    Text(L10n.action(step.kind)).font(.title3.weight(.semibold))
                    Text(L10n.category(step.kind.category)).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Toggle(L10n.t("actions.enabled"), isOn: $step.isEnabled)
                Button(L10n.t("actions.reset"), action: reset)
            }
            .padding([.horizontal, .top], 14)
            Form {
                if step.kind.paramSpecs.isEmpty {
                    Text(L10n.t("actions.noParams")).foregroundColor(.secondary)
                }
                ForEach(visibleSpecs, id: \.key) { spec in
                    ParamRow(spec: spec, label: label(spec), supportsOpacity: !Self.opaque.contains(step.kind), value: binding(spec), chooseFile: chooseFile)
                }
            }
            .modifier(GroupedForm())
        }
    }

    /// Actions that take a color without its opacity.
    static let opaque: Set<ActionKind> = [.replaceColor, .colorToTransparent, .removeAlpha]

    /// The one value of 'longest side' and 'shortest side' has the name of the side, not 'width'.
    func label(_ spec: ParamSpec) -> String {
        let mode = step.text("mode")
        guard step.kind == .resize, spec.key == "width", mode == "longestSide" || mode == "shortestSide" else { return L10n.param(spec.key) }
        return L10n.choice(mode)
    }

    var visibleSpecs: [ParamSpec] {
        step.kind.paramSpecs.filter { spec in
            guard let cond = spec.visibleWhen else { return true }
            let v = step.params[cond.key]
            let s = v?.text ?? v?.bool.map { $0 ? "true" : "false" } ?? ""
            return cond.values.contains(s)
        }
    }

    func binding(_ spec: ParamSpec) -> Binding<ParamValue> {
        Binding(get: { step.params[spec.key] ?? spec.defaultValue }, set: { step.params[spec.key] = $0 })
    }
}

struct ParamRow: View {
    let spec: ParamSpec
    let label: String
    let supportsOpacity: Bool
    @Binding var value: ParamValue
    var chooseFile: (@escaping (URL) -> Void) -> Void

    var body: some View {
        switch spec.kind {
        case .integer(let range):
            NumberRow(label: label, range: Double(range.lowerBound)...Double(range.upperBound), step: 1, integer: true,
                      value: Binding(get: { value.number ?? 0 }, set: { value = .number($0.rounded()) }))
        case .decimal(let range, let step):
            NumberRow(label: label, range: range, step: step, integer: false,
                      value: Binding(get: { value.number ?? 0 }, set: { value = .number($0) }))
        case .toggle:
            Toggle(label, isOn: Binding(get: { value.bool ?? false }, set: { value = .bool($0) }))
        case .choice(let options):
            Picker(label, selection: Binding(get: { value.text ?? options.first ?? "" }, set: { value = .text($0) })) {
                ForEach(options, id: \.self) { Text(L10n.choice($0)).tag($0) }
            }
        case .color:
            ColorPicker(label, selection: Binding(get: { value.color ?? .black }, set: { value = .color($0) }).cgColor,
                        supportsOpacity: supportsOpacity)
        case .text:
            TextField(label, text: Binding(get: { value.text ?? "" }, set: { value = .text($0) }))
        case .file:
            HStack {
                TextField(label, text: Binding(get: { value.text ?? "" }, set: { value = .text($0) }))
                Button(L10n.t("actions.choose")) {
                    chooseFile { value = .text($0.path) }
                }
            }
        }
    }
}

struct NumberRow: View {
    let label: String
    let range: ClosedRange<Double>
    let step: Double
    let integer: Bool
    @Binding var value: Double

    var body: some View {
        HStack {
            Text(label)
            Spacer(minLength: 12)
            if range.upperBound - range.lowerBound <= 1_000 {
                Slider(value: Binding(get: { min(max(value, range.lowerBound), range.upperBound) },
                                      set: { value = integer ? $0.rounded() : ($0 / step).rounded() * step }), in: range)
                    .frame(maxWidth: 220)
                    .accessibilityLabel(label)
            }
            NumberField(range: range, integer: integer, value: $value)
                .frame(width: range.upperBound > 99_999 ? 110 : 72)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(label)
        }
    }
}

/// A number written by hand. The value follows every key, so that Convert, a preset or another action
/// find it even when the field is still being edited; the text is put in order when the field is left.
struct NumberField: View {
    let range: ClosedRange<Double>
    let integer: Bool
    @Binding var value: Double
    /// What is being typed; nil while the field shows the value.
    @State private var typed: String?
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: Binding(get: { typed ?? Self.text(value, integer: integer) }, set: { text in
            guard text != typed ?? Self.text(value, integer: integer) else { return }
            typed = text
            if let number = Self.number(text, in: range, integer: integer) { value = number }
        }))
        .focused($focused)
        .onSubmit { typed = nil }
        .onChange(of: focused) { if !$0 { typed = nil } }
        // The value changed from elsewhere (the slider, Reset values, a preset): what was typed no longer holds.
        .onChange(of: value) { if let t = typed, Self.number(t, in: range, integer: integer) != $0 { typed = nil } }
    }

    static func text(_ value: Double, integer: Bool, locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.maximumFractionDigits = integer ? 0 : 3
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// The number a text says, inside the range, or nil when it is not a number. A point or a comma is
    /// a decimal separator, except where it can only group thousands in this language (1.920 in Italian).
    static func number(_ text: String, in range: ClosedRange<Double>, integer: Bool, locale: Locale = .current) -> Double? {
        var s = text.filter { !$0.isWhitespace }
        let decimal = locale.decimalSeparator ?? "."
        let group = decimal == "," ? "." : ","
        let pieces = s.components(separatedBy: group)
        let isGrouped = pieces.count > 1 && (1...3).contains(pieces[0].count) && !pieces[0].hasPrefix("0")
            && pieces.dropFirst().allSatisfy { $0.components(separatedBy: decimal)[0].count == 3 }
        if isGrouped { s = pieces.joined() }
        s = s.replacingOccurrences(of: ",", with: ".")
        guard let v = Double(s), v.isFinite else { return nil }
        let clamped = min(max(v, range.lowerBound), range.upperBound)
        return integer ? clamped.rounded() : clamped
    }
}

// MARK: - Output

struct OutputView: View {
    @ObservedObject var model: ConversionModel

    var o: Binding<OutputSettings> { $model.recipe.output }

    var body: some View {
        Form {
            Section(header: Text(L10n.t("output.section.destination"))) {
                Picker(L10n.t("output.destination"), selection: o.destination) {
                    ForEach(Destination.allCases, id: \.self) { Text(L10n.t("destination.\($0.rawValue)")).tag($0) }
                }
                if model.recipe.output.destination == .subfolder {
                    TextField(L10n.t("output.subfolderName"), text: o.subfolderName)
                }
                if model.recipe.output.destination == .folder {
                    HStack {
                        TextField(L10n.t("output.folder"), text: o.folderPath)
                        Button(L10n.t("output.choose")) { model.chooseOutputFolder() }
                    }
                    Toggle(L10n.t("output.keepStructure"), isOn: o.keepFolderStructure)
                }
                Picker(L10n.t("output.conflict"), selection: o.conflictPolicy) {
                    ForEach(ConflictPolicy.allCases, id: \.self) { Text(L10n.t("conflict.\($0.rawValue)")).tag($0) }
                }
                // The other rules never write over a file.
                if [.replace, .ask].contains(model.recipe.output.conflictPolicy) {
                    Toggle(L10n.t("output.allowOriginals"), isOn: o.allowOverwritingOriginals)
                }
            }
            Section(header: Text(L10n.t("output.section.name"))) {
                TextField(L10n.t("output.pattern"), text: o.filenamePattern)
                Text(L10n.t("output.patternHelp")).font(.caption).foregroundColor(.secondary)
                Picker(L10n.t("output.case"), selection: o.letterCase) {
                    ForEach(LetterCase.allCases, id: \.self) { Text(L10n.t("case.\($0.rawValue)")).tag($0) }
                }
                NumberRow(label: L10n.t("output.counterStart"),
                          range: Double(OutputSettings.counterRange.lowerBound)...Double(OutputSettings.counterRange.upperBound),
                          step: 1, integer: true,
                          value: Binding(get: { Double(model.recipe.output.counterStart) },
                                         set: { model.recipe.output.counterStart = Int($0) }))
                Text(L10n.f("output.example", model.exampleName)).font(.callout).foregroundColor(.secondary)
            }
            Section(header: Text(L10n.t("output.section.format"))) {
                Picker(L10n.t("output.format"), selection: o.format) {
                    ForEach(OutputFormat.allCases, id: \.self) { f in
                        Text(L10n.t("format.\(f.rawValue)")).tag(f)
                    }
                }
                if model.recipe.output.format == .sameAsSource {
                    // The settings of the formats in the list are the ones in use.
                    ForEach(model.formatsOfInputs, id: \.self) { f in
                        Text(f.displayName).font(.headline)
                        FormatOptions(format: f, settings: o.formats)
                    }
                } else {
                    FormatOptions(format: model.recipe.output.format, settings: o.formats)
                }
                if !model.recipe.output.format.isWritable {
                    Text(L10n.t("output.unavailable")).foregroundColor(.orange)
                }
            }
            Section(header: Text(L10n.t("output.section.metadata"))) {
                Toggle(L10n.t("output.keepEXIF"), isOn: o.metadata.keepEXIF)
                Toggle(L10n.t("output.keepIPTC"), isOn: o.metadata.keepIPTC)
                Toggle(L10n.t("output.keepXMP"), isOn: o.metadata.keepXMP)
                Toggle(L10n.t("output.removeGPS"), isOn: o.metadata.removeGPS)
                Picker(L10n.t("output.profile"), selection: o.colorProfile) {
                    ForEach(ColorProfilePolicy.allCases, id: \.self) { Text(L10n.t("profile.\($0.rawValue)")).tag($0) }
                }
            }
            Section(header: Text(L10n.t("output.section.options"))) {
                Toggle(L10n.t("output.autoOrient"), isOn: o.autoOrient)
                Toggle(L10n.t("output.keepAnimation"), isOn: o.keepAnimation)
                Toggle(L10n.t("output.keepDates"), isOn: o.keepFileDates)
                ColorPicker(L10n.t("output.flatten"), selection: o.flattenColor.cgColor, supportsOpacity: false)
            }
        }
        .modifier(GroupedForm())
        .disabled(model.isRunning)
    }
}

struct FormatOptions: View {
    let format: OutputFormat
    @Binding var settings: FormatSettings

    var body: some View {
        switch format {
        case .jpeg:
            quality($settings.jpeg.quality)
            Toggle(L10n.t("output.progressive"), isOn: $settings.jpeg.progressive)
        case .jpegli:
            quality($settings.jpegli.quality)
            choice("output.chroma", "chroma", $settings.jpegli.chroma)
            Toggle(L10n.t("output.progressive"), isOn: $settings.jpegli.progressive)
            // A progressive JPEG always has optimized tables.
            if !settings.jpegli.progressive {
                Toggle(L10n.t("output.optimizeHuffman"), isOn: $settings.jpegli.optimizeHuffman)
            }
            Toggle(L10n.t("output.adaptiveQuantization"), isOn: $settings.jpegli.adaptiveQuantization)
            intRow("output.smoothing", $settings.jpegli.smoothing, 0...100)
        case .png:
            Toggle(L10n.t("output.interlaced"), isOn: $settings.png.interlaced)
        case .libpng:
            intRow("output.pngLevel", $settings.libpng.level, 0...9)
            choice("output.filter", "pngFilter", $settings.libpng.filter)
            Toggle(L10n.t("output.interlaced"), isOn: $settings.libpng.interlaced)
        case .webp:
            Toggle(L10n.t("output.lossless"), isOn: $settings.webp.lossless)
            if !settings.webp.lossless { quality($settings.webp.quality) }
            intRow("output.method", $settings.webp.method, 0...6)
            if !settings.webp.lossless {
                choice("output.webpPreset", "webpPreset",
                       Binding(get: { settings.webp.preset }, set: { settings.webp.choose($0) }))
                intRow("output.filterStrength", $settings.webp.filterStrength, 0...100)
                intRow("output.filterSharpness", $settings.webp.filterSharpness, 0...7)
                Toggle(L10n.t("output.sharpYUV"), isOn: $settings.webp.sharpYUV)
                intRow("output.targetSize", $settings.webp.targetSize, WebPSettings.targetSizeRange)
            }
        case .avif:
            quality($settings.avif.quality)
        case .libavif:
            Toggle(L10n.t("output.lossless"), isOn: $settings.libavif.lossless)
            if !settings.libavif.lossless {
                quality($settings.libavif.quality)
                choice("output.chroma", "chroma", $settings.libavif.chroma)
                choice("output.depth", "depth", $settings.libavif.depth)
            }
            intRow("output.speed", $settings.libavif.speed, 0...10)
        case .heic:
            quality($settings.heic.quality)
        case .libheif:
            Toggle(L10n.t("output.lossless"), isOn: $settings.libheif.lossless)
            if !settings.libheif.lossless {
                quality($settings.libheif.quality)
                choice("output.chroma", "chroma", $settings.libheif.chroma)
                choice("output.depth", "depth", $settings.libheif.depth)
            }
            choice("output.x265Preset", "x265Preset", $settings.libheif.preset)
            if !settings.libheif.lossless { choice("output.x265Tune", "x265Tune", $settings.libheif.tune) }
        case .jpegXL:
            Toggle(L10n.t("output.lossless"), isOn: $settings.jpegXL.lossless)
            if !settings.jpegXL.lossless { quality($settings.jpegXL.quality) }
            intRow("output.effort", $settings.jpegXL.effort, 1...10)
        case .tiff:
            choice("output.compression", "tiff", $settings.tiff.compression)
        case .gif:
            intRow("output.loop", $settings.gif.loopCount, GIFSettings.loopRange)
        case .sameAsSource:
            EmptyView()
        }
    }

    func quality(_ v: Binding<Int>) -> some View { intRow("output.quality", v, 0...100) }

    /// A menu with every value of the type; the texts are under `prefix`.
    func choice<T: RawRepresentable & CaseIterable & Hashable>(_ key: String, _ prefix: String, _ v: Binding<T>) -> some View
    where T.RawValue == String, T.AllCases: RandomAccessCollection {
        Picker(L10n.t(key), selection: v) {
            ForEach(T.allCases, id: \.self) { Text(L10n.t("\(prefix).\($0.rawValue)")).tag($0) }
        }
    }

    func intRow(_ key: String, _ v: Binding<Int>, _ r: ClosedRange<Int>) -> some View {
        NumberRow(label: L10n.t(key), range: Double(r.lowerBound)...Double(r.upperBound), step: 1, integer: true,
                  value: Binding(get: { Double(v.wrappedValue) }, set: { v.wrappedValue = Int($0) }))
    }
}
