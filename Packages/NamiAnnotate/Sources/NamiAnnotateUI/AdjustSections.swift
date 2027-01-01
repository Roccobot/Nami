import SwiftUI
import NamiAnnotateCore
import NamiConvertCore

/// The modules that change the picture under the marks, each with its switch and, when it is on, the
/// values it has in the converter.
struct AdjustSections: View {
    @ObservedObject var session: AnnotateSession
    @ObservedObject var editor: Editor

    var body: some View {
        HStack {
            Text(T.tool(.adjust)).font(.system(size: Skin.bodySize, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Spacer()
            ProgressView().controlSize(.small).scaleEffect(0.8).frame(height: 12).opacity(session.isAdjusting ? 1 : 0)
                .accessibilityHidden(!session.isAdjusting)
        }
        .padding(.bottom, -6)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Adjustments.kinds, id: \.self) { kind in
                ModuleView(step: editor.drawing.adjustments[kind], editor: editor)
                if kind != Adjustments.kinds.last { Rectangle().fill(Skin.line).frame(height: 1) }
            }
        }
    }
}

private struct ModuleView: View {
    let step: ActionStep
    let editor: Editor

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Toggle(isOn: Binding(get: { step.isEnabled }, set: { on in editor.step { set { $0.isEnabled = on } } })) {
                Text(T.module(step.kind)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch).controlSize(.mini)
            if step.isEnabled {
                ForEach(step.kind.paramSpecs.filter { $0.isShown(in: step) }, id: \.key) { spec in row(spec) }
            }
        }
        .padding(.vertical, 9)
    }

    private func set(_ change: (inout ActionStep) -> Void) {
        var s = editor.drawing.adjustments[step.kind]
        change(&s)
        editor.setAdjustment(s)
    }

    private func name(_ spec: ParamSpec) -> String { T.t("module.\(step.kind.rawValue).\(spec.key)") }

    @ViewBuilder private func row(_ spec: ParamSpec) -> some View {
        switch spec.kind {
        case .integer(let r): slider(spec, Double(r.lowerBound)...Double(r.upperBound), 1)
        case .decimal(let r, let size): slider(spec, r, size)
        case .toggle: CheckRow(label: name(spec), isOn: step.bool(spec.key)) { on in editor.step { set { $0.params[spec.key] = .bool(on) } } }
        case .choice(let keys):
            HStack(spacing: 8) {
                Text(name(spec)).frame(width: 74, alignment: .leading)
                Picker(name(spec), selection: Binding(get: { step.text(spec.key) }, set: { new in editor.step { set { $0.params[spec.key] = .text(new) } } })) {
                    ForEach(keys, id: \.self) { Text(T.t("choice.\($0)")).tag($0) }
                }
                .labelsHidden().controlSize(.small)
            }
        case .text:
            PointsField(label: name(spec), text: step.text(spec.key)) { new in editor.step { set { $0.params[spec.key] = .text(new) } } }
        default: EmptyView()
        }
    }

    private func slider(_ spec: ParamSpec, _ range: ClosedRange<Double>, _ size: Double) -> some View {
        let digits = size >= 1 ? 0 : size >= 0.1 ? 1 : 2, isSigned = range.lowerBound < 0
        return SliderRow(label: name(spec), value: step.number(spec.key), range: range, home: spec.defaultValue.number ?? range.lowerBound, step: size,
                         isLogarithmic: range.lowerBound > 0, show: { (isSigned && $0 > 0 ? "+" : "") + T.number($0, digits: digits) }, editor: editor) { v in
            set { $0.params[spec.key] = .number(v) }
        }
    }
}

/// A text that changes the picture when it is finished.
private struct PointsField: View {
    let label: String
    let text: String
    let set: (String) -> Void
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
            TextField(label, text: $draft).textFieldStyle(.roundedBorder).labelsHidden().focused($isFocused)
                .onSubmit { finish(); isFocused = false }
        }
        .onAppear { draft = text }
        .onChange(of: text) { draft = $0 }
        .onChange(of: isFocused) { if !$0 { finish() } }
    }

    private func finish() { if draft != text { set(draft) } }
}
