import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NamiConvertCore

// MARK: - Options of the conversion

/// The options of the conversion: where the files go, how they are called, their format.
struct OptionsPanel: View {
    @ObservedObject var model: ConversionModel
    @ObservedObject var store: ConverterStore

    var o: Binding<OutputSettings> { $model.recipe.output }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                OptionSection(title: L10n.t("output.section.destination"), symbol: "folder") { destination }
                OptionSection(title: L10n.t("output.section.name"), symbol: "character.cursor.ibeam") { names }
                OptionSection(title: L10n.t("output.section.format"), symbol: "photo") { format }
                RowGroup { SwitchRow(label: L10n.t("output.showDestination"), isOn: $store.showsDestination) }
            }
            .frame(maxWidth: 820)
            .padding(20)
            .frame(maxWidth: .infinity)
            .environment(\.menuWidth, 260)
        }
        .disabled(model.isRunning)
    }

    @ViewBuilder var destination: some View {
        ChoiceRow(label: L10n.t("output.destination"),
                  options: Destination.allCases.map { ($0, L10n.t("destination.\($0.rawValue)")) }, selection: o.destination)
        if model.recipe.output.destination == .subfolder {
            TextRow(label: L10n.t("output.subfolderName"), text: o.subfolderName)
        }
        if model.recipe.output.destination == .folder {
            PathRow(label: L10n.t("output.folder"), path: o.folderPath, button: L10n.t("output.choose"), choose: model.chooseOutputFolder)
            SwitchRow(label: L10n.t("output.keepStructure"), isOn: o.keepFolderStructure)
        }
        ChoiceRow(label: L10n.t("output.conflict"),
                  options: ConflictPolicy.allCases.map { ($0, L10n.t("conflict.\($0.rawValue)")) }, selection: o.conflictPolicy)
    }

    @ViewBuilder var names: some View {
        PatternEditor(pattern: o.filenamePattern).padding(.vertical, 6).rowFrame()
        ChoiceRow(label: L10n.t("output.case"),
                  options: LetterCase.allCases.map { ($0, L10n.t("case.\($0.rawValue)")) }, selection: o.letterCase)
        NumberRow(label: L10n.t("output.counterStart"),
                  range: Double(OutputSettings.counterRange.lowerBound)...Double(OutputSettings.counterRange.upperBound),
                  step: 1, integer: true,
                  value: Binding(get: { Double(model.recipe.output.counterStart) },
                                 set: { model.recipe.output.counterStart = Int($0) }))
        Text(L10n.f("output.example", model.exampleName)).foregroundColor(.secondary).rowFrame()
    }

    @ViewBuilder var format: some View {
        ChoiceRow(label: L10n.t("output.format"),
                  options: OutputFormat.allCases.map { ($0, L10n.t("format.\($0.rawValue)")) }, selection: o.format)
        if !model.recipe.output.format.isWritable {
            Text(L10n.t("output.unavailable")).foregroundColor(.orange).rowFrame()
        }
        if model.recipe.output.format == .sameAsSource {
            // The settings of the formats in the list are the ones in use.
            ForEach(model.formatsOfInputs, id: \.self) { f in
                Text(f.displayName).font(.headline).rowFrame()
                FormatOptions(format: f, settings: o.formats)
            }
        } else {
            FormatOptions(format: model.recipe.output.format, settings: o.formats)
        }
    }
}

/// A part of the options, under a title that stands out.
struct OptionSection<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var rows: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: symbol).foregroundColor(.accentColor).frame(width: 24)
                Text(title)
            }
            .font(.system(size: 18, weight: .bold))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            RowGroup { rows }
        }
    }
}

// MARK: - Actions

/// The chain of actions, and the values of the one selected: side by side where there is room, one
/// under the other in a narrow column.
struct ActionsPanel: View {
    @ObservedObject var model: ConversionModel
    /// The share of the list beside the values, and over them.
    @State private var beside = 0.43
    @State private var over = 0.5

    private static let gap: CGFloat = 9
    /// The buttons under the list and the line of text beside them have the same height and the same place.
    private static let inset: CGFloat = 5
    private static let tileGap: CGFloat = 4

    /// The word on the button of a group.
    static func shortName(_ group: ActionGroup) -> String { group == .metadata ? L10n.t("group.metadataShort") : L10n.group(group) }

    /// The size at which the longest of those words fits its button, with room at its sides: the same for the four.
    static func tileFontSize(column: CGFloat, names: [String] = ActionGroup.allCases.map(shortName)) -> CGFloat {
        let count = CGFloat(names.count)
        let room = (column - 2 * inset - (count - 1) * tileGap) / count - 8
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        let longest = names.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 1
        return min(11, max(8, (11 * room / longest * 4).rounded(.down) / 4))
    }

    /// The commands on the actions selected, over the list: the icon and the name of each.
    private static let commands = [("chevron.up", "actions.moveUp"), ("chevron.down", "actions.moveDown"), ("minus", "actions.remove")]
    private static let commandFont: CGFloat = 11
    private static let commandIcon: CGFloat = 14
    private static let commandPadding: CGFloat = 6

    /// The space between the commands with their names, in a column of this width: more where there is room.
    /// Nil where the names do not fit.
    static func commandGap(column: CGFloat, names: [String] = commands.map { L10n.t($0.1) }) -> CGFloat? {
        let font = NSFont.systemFont(ofSize: commandFont)
        let taken = names.map { ($0 as NSString).size(withAttributes: [.font: font]).width.rounded(.up) }
            .reduce(0) { $0 + $1 + commandIcon + 4 + 2 * commandPadding }
        let gap = (column - 2 * inset - taken) / CGFloat(names.count - 1)
        return gap < 0 ? nil : min(gap, 12)
    }

    var body: some View {
        GeometryReader { space in
            let isWide = space.size.width >= 540
            Split(axis: isWide ? .horizontal : .vertical, fraction: isWide ? $beside : $over, minFirst: isWide ? 260 : 164, minSecond: isWide ? 271 : 100,
                  gap: Self.gap) {
                GeometryReader { column in chain(width: column.size.width) }
            } second: {
                editor(isBeside: isWide)
            }
            .environment(\.menuWidth, isWide && space.size.width < 640 ? 140 : 170)
        }
        .padding(8)
        .opacity(model.recipe.actionsEnabled ? 1 : 0.6)
        .disabled(model.isRunning)
    }

    func chain(width: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let gap = Self.commandGap(column: width)
        return VStack(spacing: 0) {
            HStack(spacing: gap ?? 14) {
                command(0, isNamed: gap != nil) { model.moveSelectedAction(by: -1) }.disabled(!model.canMoveSelectedAction(by: -1))
                command(1, isNamed: gap != nil) { model.moveSelectedAction(by: 1) }.disabled(!model.canMoveSelectedAction(by: 1))
                command(2, isNamed: gap != nil) { model.removeSelectedActions() }.disabled(model.selectedSteps.isEmpty)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            list
            HStack(spacing: Self.tileGap) {
                ForEach(ActionGroup.allCases, id: \.self) { group in addButton(group, fontSize: Self.tileFontSize(column: width)) }
            }
            .padding(Self.inset)
        }
        .background(shape.fill(Color.primary.opacity(0.045)))
        .clipShape(shape)
    }

    var list: some View {
        List(selection: Binding(get: { model.selectedSteps }, set: { model.selectSteps($0) })) {
            ForEach(model.recipe.actions) { step in
                HStack(spacing: 8) {
                    Toggle(L10n.t("actions.enabled"),
                           isOn: Binding(get: { step.isEnabled }, set: { _ in model.toggleAction(step.id) }))
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .hoverVeil(5, outset: 3)
                        .accessibilityLabel(L10n.action(step.kind))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L10n.action(step.kind)).lineLimit(1)
                        Text(L10n.group(step.kind.group)).font(.caption).foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(step.isEnabled ? 1 : 0.55)
                .overlay(line(under: step), alignment: .bottom)
                .tag(step.id)
            }
            .onMove { from, to in model.recipe.actions.move(fromOffsets: from, toOffset: to) }
        }
        .modifier(PlainListGround())
        .onDeleteCommand { model.removeSelectedActions() }
        .overlay(Group {
            if model.recipe.actions.isEmpty {
                Text(L10n.t("actions.empty")).foregroundColor(.secondary).multilineTextAlignment(.center).frame(maxWidth: 190).padding(.horizontal, 12)
            }
        })
    }

    /// The line between an action and the next one, from where the names begin. The ground of a selected
    /// action needs none.
    func line(under step: ActionStep) -> some View {
        let actions = model.recipe.actions
        let next = actions.firstIndex { $0.id == step.id }.map { $0 + 1 }.flatMap { actions.indices.contains($0) ? actions[$0].id : nil }
        let isSeen = next.map { !model.selectedSteps.contains($0) && !model.selectedSteps.contains(step.id) } ?? false
        return Rectangle().fill(Color.primary.opacity(isSeen ? 0.12 : 0)).frame(height: 1).padding(.leading, 24).offset(y: 3)
    }

    /// A button that opens the actions of a group.
    func addButton(_ group: ActionGroup, fontSize: CGFloat) -> some View {
        PopMenu(label: L10n.f("actions.add", L10n.group(group)), fills: true, isTile: true) {
            group.actions(name: L10n.action).map { kind in .item(L10n.action(kind)) { model.addAction(kind) } }
        } face: {
            VStack(spacing: 4) {
                Image(systemName: "plus").font(.system(size: 13, weight: .regular))
                Text(Self.shortName(group)).font(.system(size: fontSize, weight: .medium)).fixedSize()
            }
        }
        .help(L10n.f("actions.add", L10n.group(group)))
    }

    @ViewBuilder func editor(isBeside: Bool) -> some View {
        if let id = model.selectedStep, let binding = model.stepBinding(id) {
            StepEditor(step: binding, reset: model.resetSelectedAction, chooseFile: model.chooseFile)
                // An editor of its own for each action: a text being typed never moves to another one.
                .id(id)
        } else if model.selectedSteps.count > 1 {
            Text(L10n.f("actions.several", model.selectedSteps.count))
                .foregroundColor(.secondary).multilineTextAlignment(.center)
                .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isBeside {
            guide(isBeside: true).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // In the middle of the space there is, or scrolled where it is not enough.
            GeometryReader { space in
                ScrollView { guide(isBeside: false).padding(.vertical, 2).frame(maxWidth: .infinity, minHeight: space.size.height) }
            }
        }
    }

    /// What the actions do, and where their values will be. Beside the list, a line ties the second
    /// text to the buttons that add an action; under it, the texts are wider and take fewer lines.
    func guide(isBeside: Bool) -> some View {
        let hint = L10n.t("actions.selectHint").components(separatedBy: "\n")
        return VStack(spacing: isBeside ? 0 : 8) {
            Text(Self.emphasized(L10n.t("actions.intro")))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: isBeside ? 240 : 320)
                .padding(.horizontal, 12)
                .frame(maxHeight: isBeside ? .infinity : nil)
            if isBeside {
                VStack(spacing: 2) {
                    HStack(spacing: 8) {
                        rule.padding(.leading, -(Self.gap + Self.inset)).opacity(0.4)
                        Text(Self.emphasized(hint[0])).fixedSize()
                        rule.opacity(0)
                    }
                    Text(Self.emphasized(hint.dropFirst().joined(separator: " "))).fixedSize()
                }
                .frame(height: Look.tileHeight)
                .padding(.bottom, Self.inset)
            } else {
                Text(Self.emphasized(hint.joined(separator: " "))).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout)
        .foregroundColor(.secondary)
        .multilineTextAlignment(.center)
    }

    private var rule: some View { Rectangle().fill(Color.secondary).frame(maxWidth: .infinity).frame(height: 1).allowsHitTesting(false) }

    /// A text with its bold parts.
    static func emphasized(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }

    /// A command on the actions selected: an icon and its name, or the icon alone with the name as its tooltip.
    func command(_ index: Int, isNamed: Bool, action: @escaping () -> Void) -> some View {
        let name = L10n.t(Self.commands[index].1)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: Self.commands[index].0).frame(width: Self.commandIcon, height: Self.commandIcon)
                if isNamed { Text(name).font(.system(size: Self.commandFont)).fixedSize() }
            }
            .padding(.horizontal, isNamed ? Self.commandPadding : 0)
        }
        .buttonStyle(HoverIconStyle())
        .help(isNamed ? "" : name)
        .accessibilityLabel(name)
    }
}

/// A list on the ground of the view that holds it.
struct PlainListGround: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) { content.listStyle(.inset).scrollContentBackground(.hidden) } else { content.listStyle(.inset) }
    }
}

/// The values of an action.
struct StepEditor: View {
    @Binding var step: ActionStep
    var reset: () -> Void
    var chooseFile: (@escaping (URL) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(L10n.action(step.kind)).font(.headline).lineLimit(2)
                Spacer(minLength: 0)
                // Nothing to bring back where there is nothing to set.
                if !step.kind.paramSpecs.isEmpty {
                    Button(L10n.t("actions.reset"), action: reset).buttonStyle(HoverButtonStyle()).fixedSize()
                        .disabled(step.params == step.kind.defaultParams)
                }
            }
            .padding(.horizontal, 4)
            .frame(minHeight: Look.controlHeight)
            if step.kind.paramSpecs.isEmpty {
                Text(L10n.t("actions.noParams")).foregroundColor(.secondary).padding(.horizontal, 4)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    RowGroup { ParamRows(step: $step, chooseFile: chooseFile) }
                }
            }
        }
    }
}

/// The rows of the values of an action.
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
        step.kind.paramSpecs.filter { $0.isShown(in: step) }
    }

    func binding(_ spec: ParamSpec) -> Binding<ParamValue> {
        Binding(get: { step.params[spec.key] ?? spec.defaultValue }, set: { step.params[spec.key] = $0 })
    }
}

// MARK: - Resize

/// The resize of the conversion.
struct ResizePanel: View {
    @ObservedObject var model: ConversionModel

    private var isUsual: Bool { model.recipe.resize.params == ActionKind.resize.defaultParams && !model.recipe.resizeFirst }

    var body: some View {
        ScrollView {
            VStack(alignment: .trailing, spacing: 10) {
                RowGroup {
                    ParamRows(step: model.resizeStep, chooseFile: model.chooseFile)
                    SwitchRow(label: L10n.t("resize.first"), help: L10n.t("resize.firstHelp"), isOn: $model.recipe.resizeFirst)
                }
                .opacity(model.recipe.resize.isEnabled ? 1 : 0.6)
                Button(L10n.t("actions.reset")) {
                    model.recipe.resize.params = ActionKind.resize.defaultParams
                    model.recipe.resizeFirst = false
                }
                .buttonStyle(HoverButtonStyle())
                .disabled(isUsual)
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .padding(8)
        }
        .disabled(model.isRunning)
    }
}

// MARK: - Watermark

/// The watermark of the conversion.
struct WatermarkPanel: View {
    @ObservedObject var model: ConversionModel

    var body: some View {
        ScrollView {
            VStack(alignment: .trailing, spacing: 10) {
                if let problem = model.watermarkProblem {
                    Label { Text(problem) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange) }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.orange.opacity(0.12)))
                }
                RowGroup { ParamRows(step: model.watermarkStep, chooseFile: model.chooseFile) }
                    .opacity(model.recipe.watermark.isEnabled ? 1 : 0.6)
                Button(L10n.t("actions.reset")) { model.recipe.watermark.params = ActionKind.watermark.defaultParams }
                    .buttonStyle(HoverButtonStyle())
                    .disabled(model.recipe.watermark.params == ActionKind.watermark.defaultParams)
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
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
    @Environment(\.menuWidth) private var menuWidth

    private var text: Binding<String> { Binding(get: { value.text ?? "" }, set: { value = .text($0) }) }

    var body: some View {
        switch spec.kind {
        case .integer(let range):
            NumberRow(label: label, range: Double(range.lowerBound)...Double(range.upperBound), step: 1, integer: true,
                      value: Binding(get: { value.number ?? 0 }, set: { value = .number($0.rounded()) }))
        case .decimal(let range, let step):
            NumberRow(label: label, range: range, step: step, integer: false,
                      value: Binding(get: { value.number ?? 0 }, set: { value = .number($0) }))
        case .toggle:
            SwitchRow(label: label, isOn: Binding(get: { value.bool ?? false }, set: { value = .bool($0) }))
        case .anchor:
            SettingRow(label: label) { AnchorPicker(label: label, anchor: text).padding(.vertical, 5) }
        case .choice(let options):
            ChoiceRow(label: label, options: options.map { ($0, L10n.choice($0)) },
                      selection: Binding(get: { value.text ?? options.first ?? "" }, set: { value = .text($0) }))
        case .color:
            ColorRow(label: label, supportsOpacity: supportsOpacity,
                     color: Binding(get: { value.color ?? .black }, set: { value = .color($0) }))
        case .text:
            TextRow(label: label, text: text)
        case .font:
            SettingRow(label: label) { FontMenu(label: label, family: text, width: menuWidth) }
        case .file:
            PathRow(label: label, path: text, button: L10n.t("actions.choose")) {
                chooseFile { value = .text(Recipe.portable($0.path)) }
            }
        }
    }
}

/// The families of fonts, with the one of the system first.
struct FontMenu: View {
    let label: String
    @Binding var family: String
    let width: CGFloat

    var body: some View {
        let title = family.isEmpty ? L10n.t("font.default") : family
        PopMenu(label: label, value: title, isChoice: true, fills: true, entries: entries) { Text(title).truncationMode(.tail) }
            .frame(width: width)
    }

    func entries() -> [MenuEntry] {
        func item(_ name: String) -> MenuEntry { .item(name, isOn: family == name) { family = name } }
        // A recipe can name a font this Mac does not have: it stays in the menu.
        let missing = family.isEmpty || FontFamilies.all.contains(family) ? [] : [item(family)]
        return [.item(L10n.t("font.default"), isOn: family.isEmpty) { family = "" }, .divider] + missing + FontFamilies.all.map(item)
    }
}

// MARK: - Position

/// A small picture with a mark in each of the nine places something can go.
struct AnchorPicker: View {
    let label: String
    @Binding var anchor: String

    static let size = CGSize(width: 132, height: 88)

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { column in
                        Place(row: row, column: column, isSelected: anchor == anchorKeys[row * 3 + column]) { anchor = anchorKeys[row * 3 + column] }
                            .help(L10n.choice(anchorKeys[row * 3 + column]))
                            .accessibilityLabel(L10n.choice(anchorKeys[row * 3 + column]))
                    }
                }
            }
        }
        .padding(5)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Look.ground(hovering: false)))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Look.outline).allowsHitTesting(false))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    /// One of the nine places: a corner has the two sides of its corner, the middle of a side a line
    /// along it, the center a dot.
    private struct Place: View {
        let row: Int
        let column: Int
        let isSelected: Bool
        let action: () -> Void
        @State private var isHovering = false

        var body: some View {
            Button(action: action) {
                Mark(row: row, column: column)
                    .stroke(isSelected ? Color.accentColor : Color.primary.opacity(isHovering ? 0.75 : 0.34),
                            style: StrokeStyle(lineWidth: isSelected ? 4 : 3, lineCap: .round, lineJoin: .round))
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(isHovering ? 0.1 : 0)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private struct Mark: Shape {
        let row: Int
        let column: Int

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let arm = min(rect.width, rect.height) * 0.62
            let x = column == 0 ? rect.minX : column == 2 ? rect.maxX : rect.midX
            let y = row == 0 ? rect.minY : row == 2 ? rect.maxY : rect.midY
            switch (row == 1, column == 1) {
            case (true, true):
                path.addEllipse(in: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
            case (true, false):
                path.move(to: CGPoint(x: x, y: y - arm / 2))
                path.addLine(to: CGPoint(x: x, y: y + arm / 2))
            case (false, true):
                path.move(to: CGPoint(x: x - arm / 2, y: y))
                path.addLine(to: CGPoint(x: x + arm / 2, y: y))
            case (false, false):
                path.move(to: CGPoint(x: x, y: y + (row == 0 ? arm : -arm)))
                path.addLine(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x + (column == 0 ? arm : -arm), y: y))
            }
            return path
        }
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
            SwitchRow(label: L10n.t("output.progressive"), isOn: $settings.jpeg.progressive)
        case .jpegli:
            quality($settings.jpegli.quality)
            choice("output.chroma", "chroma", $settings.jpegli.chroma)
            SwitchRow(label: L10n.t("output.progressive"), isOn: $settings.jpegli.progressive)
            // A progressive JPEG always has optimized tables.
            if !settings.jpegli.progressive {
                SwitchRow(label: L10n.t("output.optimizeHuffman"), isOn: $settings.jpegli.optimizeHuffman)
            }
            SwitchRow(label: L10n.t("output.adaptiveQuantization"), isOn: $settings.jpegli.adaptiveQuantization)
            intRow("output.smoothing", $settings.jpegli.smoothing, 0...100)
        case .png:
            SwitchRow(label: L10n.t("output.interlaced"), isOn: $settings.png.interlaced)
        case .libpng:
            intRow("output.pngLevel", $settings.libpng.level, 0...9)
            choice("output.filter", "pngFilter", $settings.libpng.filter)
            SwitchRow(label: L10n.t("output.interlaced"), isOn: $settings.libpng.interlaced)
        case .webp:
            SwitchRow(label: L10n.t("output.lossless"), isOn: $settings.webp.lossless)
            if !settings.webp.lossless { quality($settings.webp.quality) }
            intRow("output.method", $settings.webp.method, 0...6)
            if !settings.webp.lossless {
                choice("output.webpPreset", "webpPreset",
                       Binding(get: { settings.webp.preset }, set: { settings.webp.choose($0) }))
                intRow("output.filterStrength", $settings.webp.filterStrength, 0...100)
                intRow("output.filterSharpness", $settings.webp.filterSharpness, 0...7)
                SwitchRow(label: L10n.t("output.sharpYUV"), isOn: $settings.webp.sharpYUV)
                intRow("output.targetSize", $settings.webp.targetSize, WebPSettings.targetSizeRange)
            }
        case .avif:
            quality($settings.avif.quality)
        case .libavif:
            SwitchRow(label: L10n.t("output.lossless"), isOn: $settings.libavif.lossless)
            if !settings.libavif.lossless {
                quality($settings.libavif.quality)
                choice("output.chroma", "chroma", $settings.libavif.chroma)
                choice("output.depth", "depth", $settings.libavif.depth)
            }
            intRow("output.speed", $settings.libavif.speed, 0...10)
        case .heic:
            quality($settings.heic.quality)
        case .libheif:
            SwitchRow(label: L10n.t("output.lossless"), isOn: $settings.libheif.lossless)
            if !settings.libheif.lossless {
                quality($settings.libheif.quality)
                choice("output.chroma", "chroma", $settings.libheif.chroma)
                choice("output.depth", "depth", $settings.libheif.depth)
            }
            choice("output.x265Preset", "x265Preset", $settings.libheif.preset)
            if !settings.libheif.lossless { choice("output.x265Tune", "x265Tune", $settings.libheif.tune) }
        case .jpegXL:
            SwitchRow(label: L10n.t("output.lossless"), isOn: $settings.jpegXL.lossless)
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
        ChoiceRow(label: L10n.t(key), options: T.allCases.map { ($0, L10n.t("\(prefix).\($0.rawValue)")) }, selection: v)
    }

    func intRow(_ key: String, _ v: Binding<Int>, _ r: ClosedRange<Int>) -> some View {
        NumberRow(label: L10n.t(key), range: Double(r.lowerBound)...Double(r.upperBound), step: 1, integer: true,
                  value: Binding(get: { Double(v.wrappedValue) }, set: { v.wrappedValue = Int($0) }))
    }
}
