import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NamiConvertCore

// MARK: - Parameters of the conversion

/// The parameters of the conversion: destination, names, format. Under them the two buttons that
/// open the actions and the resize.
struct ParametersPanel: View {
    @ObservedObject var model: ConversionModel

    var o: Binding<OutputSettings> { $model.recipe.output }

    var body: some View {
        VStack(spacing: 10) {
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
                    PatternEditor(pattern: o.filenamePattern)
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
            }
            .modifier(GroupedForm())
            HStack(spacing: 14) {
                SwitchButton(title: L10n.t("panel.actions"), name: L10n.t("panel.actionsTitle"), help: L10n.t("panel.actionsToggle"),
                             isOn: $model.recipe.actionsEnabled) { model.panel = .actions }
                SwitchButton(title: L10n.t("panel.resize"), name: L10n.t("panel.resizeTitle"), help: L10n.t("panel.resizeToggle"),
                             isOn: $model.recipe.resize.isEnabled) { model.panel = .resize }
            }
            .padding(.bottom, 8)
        }
        .disabled(model.isRunning)
    }
}

/// A button that opens the settings of a function, with the checkbox of the function attached:
/// the settings stay saved while the function is not applied.
struct SwitchButton: View {
    let title: String
    /// Name of the function, for the checkbox.
    let name: String
    /// What the checkbox does.
    let help: String
    @Binding var isOn: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                Text(title)
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .frame(minWidth: 104, minHeight: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(Color.accentColor.opacity(isOn ? 1 : 0.55))
            Toggle(name, isOn: $isOn)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .padding(.horizontal, 8)
                .frame(minHeight: 28)
                .background(Color.accentColor.opacity(0.3))
                .help(help)
        }
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

/// The top of a panel that took the place of the parameters: the way back, the name, the switch.
struct PanelHeader: View {
    let title: String
    @Binding var isOn: Bool
    let back: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: back) { Image(systemName: "chevron.left").frame(width: 14, height: 16) }
                .help(L10n.t("panel.back"))
                .accessibilityLabel(L10n.t("panel.back"))
            Text(title).font(.title3.weight(.semibold))
            Spacer()
            Toggle(L10n.t("actions.enabled"), isOn: $isOn).toggleStyle(.switch).controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }
}

// MARK: - Actions

/// The chain of actions, in the place of the parameters: the list, and under it the values of the
/// selected action.
struct ActionsPanel: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L10n.t("panel.actionsTitle"), isOn: $model.recipe.actionsEnabled) { model.panel = .parameters }
            List(selection: $model.selectedStep) {
                ForEach(model.recipe.actions) { step in
                    HStack(spacing: 8) {
                        Toggle(L10n.t("actions.enabled"),
                               isOn: Binding(get: { step.isEnabled }, set: { _ in model.toggleAction(step.id) }))
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                            .accessibilityLabel(L10n.action(step.kind))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L10n.action(step.kind)).lineLimit(1)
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
            .frame(minHeight: 96, idealHeight: 150, maxHeight: 210)
            HStack(spacing: 6) {
                Menu {
                    ForEach(ActionCategory.allCases, id: \.self) { cat in
                        Menu(L10n.category(cat)) {
                            // The resize is a parameter of the conversion, with a panel of its own.
                            ForEach(ActionKind.allCases.filter { $0.category == cat && $0 != .resize }, id: \.self) { kind in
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
            Divider()
            if let id = model.selectedStep, let binding = model.stepBinding(id) {
                StepEditor(step: binding, reset: model.resetSelectedAction, chooseFile: model.chooseFile)
                    // An editor of its own for each action: a text being typed never moves to another one.
                    .id(id)
            } else {
                Text(L10n.t("actions.selectHint")).foregroundColor(.secondary).multilineTextAlignment(.center)
                    .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .disabled(model.isRunning)
    }

    /// A button with an icon only: the name is its tooltip and what VoiceOver reads. The icons share
    /// one frame, so that the three buttons have the same size whatever the shape of the symbol.
    func iconButton(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 16, height: 16) }
            .help(L10n.t(key))
            .accessibilityLabel(L10n.t(key))
    }
}

/// The values of an action.
struct StepEditor: View {
    @Binding var step: ActionStep
    var reset: () -> Void
    var chooseFile: (@escaping (URL) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.action(step.kind)).font(.headline).lineLimit(2)
                HStack {
                    Text(L10n.category(step.kind.category)).font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Toggle(L10n.t("actions.enabled"), isOn: $step.isEnabled)
                    // Nothing to bring back where there is nothing to set.
                    if !step.kind.paramSpecs.isEmpty {
                        Button(L10n.t("actions.reset"), action: reset)
                    }
                }
            }
            .padding([.horizontal, .top], 12)
            Form {
                if step.kind.paramSpecs.isEmpty {
                    Text(L10n.t("actions.noParams")).foregroundColor(.secondary)
                }
                ParamRows(step: $step, chooseFile: chooseFile)
            }
            .modifier(GroupedForm())
        }
    }
}

/// The rows of the values of an action, for a form.
struct ParamRows: View {
    @Binding var step: ActionStep
    var chooseFile: (@escaping (URL) -> Void) -> Void

    var body: some View {
        ForEach(visibleSpecs, id: \.key) { spec in
            ParamRow(spec: spec, label: label(spec), supportsOpacity: !Self.opaque.contains(step.kind), value: binding(spec), chooseFile: chooseFile)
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

// MARK: - Resize

/// The resize of the conversion, in the place of the parameters.
struct ResizePanel: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: L10n.t("panel.resizeTitle"), isOn: $model.recipe.resize.isEnabled) { model.panel = .parameters }
            Form {
                ParamRows(step: $model.recipe.resize, chooseFile: model.chooseFile)
                Toggle(L10n.t("resize.afterActions"), isOn: $model.recipe.resizeAfterActions)
                    .help(L10n.t("resize.afterActionsHelp"))
            }
            .modifier(GroupedForm())
            HStack {
                Spacer()
                Button(L10n.t("actions.reset")) {
                    model.recipe.resize.params = ActionKind.resize.defaultParams
                    model.recipe.resizeAfterActions = false
                }
            }
            .padding(8)
        }
        .disabled(model.isRunning)
    }
}

/// The families of fonts of this Mac, read once.
enum FontFamilies {
    static let all: [String] = NSFontManager.shared.availableFontFamilies
        .filter { !$0.hasPrefix(".") }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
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
        case .font:
            Picker(label, selection: Binding(get: { value.text ?? "" }, set: { value = .text($0) })) {
                Text(L10n.t("font.default")).tag("")
                Divider()
                // A recipe can name a font this Mac does not have: it stays in the menu.
                if let named = value.text, !named.isEmpty, !FontFamilies.all.contains(named) { Text(named).tag(named) }
                ForEach(FontFamilies.all, id: \.self) { Text($0).tag($0) }
            }
        case .file:
            HStack {
                TextField(label, text: Binding(get: { value.text ?? "" }, set: { value = .text($0) }))
                Button(L10n.t("actions.choose")) {
                    chooseFile { value = .text(Recipe.portable($0.path)) }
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
            // In a narrow column a long name goes on two lines, and the controls keep their place.
            Text(label).fixedSize(horizontal: false, vertical: true).layoutPriority(1)
            Spacer(minLength: 12)
            if range.upperBound - range.lowerBound <= 1_000 {
                Slider(value: Binding(get: { min(max(value, range.lowerBound), range.upperBound) },
                                      set: { value = integer ? $0.rounded() : ($0 / step).rounded() * step }), in: range)
                    .frame(minWidth: 70, maxWidth: 180)
                    .accessibilityLabel(label)
            }
            NumberField(range: range, integer: integer, value: $value)
                .frame(width: range.upperBound > 99_999 ? 110 : 72)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(label)
        }
    }
}

/// A number written by hand. The value follows every key, so that Convert, a profile or another action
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
        // The value changed from elsewhere (the slider, the default values, a profile): what was typed no longer holds.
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

// MARK: - Format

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
