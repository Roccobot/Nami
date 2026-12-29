import AppKit
import SwiftUI
import NamiConvertCore

/// A placeholder of the pattern of the name, as the field holds it: a pill.
final class PatternToken: NSObject {
    /// The text of the pattern it stands for: `{name}`, `{date:yyyy}`, `###`.
    let raw: String
    /// What the pill says.
    let label: String

    init(raw: String, label: String) {
        self.raw = raw
        self.label = label
    }

    /// The pill of a placeholder between braces. A format after the colon is shown next to the name.
    static func placeholder(key: String, body: String) -> PatternToken {
        let parts = body.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let format = parts.count > 1 && !parts[1].isEmpty ? ": " + parts[1] : ""
        return PatternToken(raw: "{\(body)}", label: L10n.t("token.\(key)") + format)
    }

    /// The pill of a counter: its digits are the number signs of the pattern.
    static func counter(_ signs: String) -> PatternToken {
        PatternToken(raw: signs, label: L10n.t("token.counter") + " " + String(repeating: "0", count: max(signs.count - 1, 0)) + "1")
    }

    /// The pills the person can add, in the order they are shown.
    static var palette: [PatternToken] {
        FileNamer.tokens.map { placeholder(key: $0, body: $0) } + [counter("###")]
    }

    /// The pattern as the field holds it: pills for the placeholders and the counters, strings for the text between them.
    static func objects(for pattern: String) -> [Any] {
        var out: [Any] = []
        for piece in FileNamer.pieces(of: pattern) {
            switch piece {
            case .token(let key, let body): out.append(placeholder(key: key, body: body))
            case .text(let text): out += split(text)
            }
        }
        return out
    }

    /// Takes the counters out of a text. A number sign after a backslash is plain text.
    private static func split(_ text: String) -> [Any] {
        var out: [Any] = []
        var plain = ""
        var chars = Array(text)[...]
        while let c = chars.first {
            chars = chars.dropFirst()
            if c == "\\", let n = chars.first, n == "#" || n == "\\" || n == "{" {
                plain.append(c); plain.append(n); chars = chars.dropFirst(); continue
            }
            if c == "#" {
                var signs = "#"
                while chars.first == "#" { signs.append("#"); chars = chars.dropFirst() }
                if !plain.isEmpty { out.append(plain); plain = "" }
                out.append(counter(signs))
                continue
            }
            plain.append(c)
        }
        if !plain.isEmpty { out.append(plain) }
        return out
    }

    /// The pattern the content of a field stands for.
    static func pattern(of objects: Any?) -> String {
        if let text = objects as? String { return text }
        return (objects as? [Any] ?? []).map { ($0 as? PatternToken)?.raw ?? ($0 as? String) ?? "" }.joined()
    }

    /// The pills of a content, in order, as the texts of the pattern they stand for.
    static func pills(of objects: [Any]) -> [String] { objects.compactMap { ($0 as? PatternToken)?.raw } }
}

/// The field of the pattern. A pill dropped on it while it is not being edited starts the editing,
/// so that the pill lands where the pointer is.
final class PatternTokenField: NSTokenField {
    /// A text dropped on the field while it was not being edited.
    var onDrop: ((String) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        registerForDraggedTypes([.string])
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingPasteboard.string(forType: .string) != nil else { return [] }
        if currentEditor() == nil { window?.makeFirstResponder(self) }
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let text = sender.draggingPasteboard.string(forType: .string) else { return false }
        onDrop?(text)
        return true
    }
}

/// Lets the pills under the field add themselves to it.
final class PatternFieldLink: ObservableObject {
    var insert: ((String) -> Void)?
}

/// The pattern of the name as a field of pills and text.
struct PatternField: NSViewRepresentable {
    @Binding var pattern: String
    let link: PatternFieldLink

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> PatternTokenField {
        let field = PatternTokenField()
        field.delegate = context.coordinator
        // Nothing typed turns into a pill on its own: a comma is a comma.
        field.tokenizingCharacterSet = CharacterSet()
        field.completionDelay = 3_600
        field.bezelStyle = .roundedBezel
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityLabel(L10n.t("output.pattern"))
        field.objectValue = PatternToken.objects(for: pattern)
        let coordinator = context.coordinator
        field.onDrop = { [weak coordinator, weak field] text in
            guard let field = field else { return }
            coordinator?.insert(text, into: field)
        }
        link.insert = { [weak coordinator, weak field] text in
            guard let field = field else { return }
            coordinator?.insert(text, into: field)
        }
        return field
    }

    func updateNSView(_ field: PatternTokenField, context: Context) {
        context.coordinator.parent = self
        // The field is left alone while it says what the pattern says: the caret stays where it is.
        if PatternToken.pattern(of: field.objectValue) != pattern {
            field.objectValue = PatternToken.objects(for: pattern)
        }
    }

    final class Coordinator: NSObject, NSTokenFieldDelegate {
        var parent: PatternField
        private var isRewriting = false

        init(_ parent: PatternField) { self.parent = parent }

        func tokenField(_ tokenField: NSTokenField, styleForRepresentedObject representedObject: Any) -> NSTokenField.TokenStyle {
            representedObject is PatternToken ? .rounded : .none
        }

        func tokenField(_ tokenField: NSTokenField, displayStringForRepresentedObject representedObject: Any) -> String? {
            (representedObject as? PatternToken)?.label ?? representedObject as? String
        }

        func tokenField(_ tokenField: NSTokenField, editingStringForRepresentedObject representedObject: Any) -> String? {
            representedObject is PatternToken ? nil : representedObject as? String
        }

        func tokenField(_ tokenField: NSTokenField, representedObjectForEditing editingString: String) -> Any? { editingString }

        func tokenField(_ tokenField: NSTokenField, hasMenuForRepresentedObject representedObject: Any) -> Bool { false }

        /// The pills leave the field as the text of the pattern, and come back from it.
        func tokenField(_ tokenField: NSTokenField, writeRepresentedObjects objects: [Any], to pboard: NSPasteboard) -> Bool {
            pboard.declareTypes([.string], owner: nil)
            return pboard.setString(PatternToken.pattern(of: objects), forType: .string)
        }

        func tokenField(_ tokenField: NSTokenField, readFrom pboard: NSPasteboard) -> [Any]? {
            guard let text = pboard.string(forType: .string) else { return nil }
            return PatternToken.objects(for: text.components(separatedBy: .newlines).joined(separator: " "))
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTokenField else { return }
            sync(field, tidy: false)
        }

        func controlTextDidEndEditing(_ note: Notification) {
            guard let field = note.object as? NSTokenField else { return }
            sync(field, tidy: true)
        }

        /// Gives the pattern of the field to the model. A placeholder typed, pasted or dropped as
        /// text becomes a pill at once, and the caret goes after it; `tidy` also joins the pieces of
        /// text that follow one another.
        private func sync(_ field: NSTokenField, tidy: Bool) {
            guard !isRewriting else { return }
            let current = field.objectValue as? [Any] ?? []
            let raw = PatternToken.pattern(of: field.objectValue)
            let wanted = PatternToken.objects(for: raw)
            let known = PatternToken.pills(of: current)
            if PatternToken.pills(of: wanted) != known || (tidy && wanted.count != current.count) {
                isRewriting = true
                field.objectValue = wanted
                if !tidy, let editor = field.currentEditor() {
                    editor.selectedRange = NSRange(location: Self.caret(after: known, in: wanted), length: 0)
                }
                isRewriting = false
            }
            if parent.pattern != raw { parent.pattern = raw }
        }

        /// The place in the text of the field after the last pill that was not there before.
        /// In that text a pill is one character.
        static func caret(after known: [String], in wanted: [Any]) -> Int {
            var seen = known[...]
            var length = 0, caret = 0
            for object in wanted {
                if let pill = object as? PatternToken {
                    length += 1
                    if seen.first == pill.raw { seen = seen.dropFirst() } else { caret = length }
                } else if let text = object as? String {
                    length += text.utf16.count
                }
            }
            return caret == 0 ? length : caret
        }

        /// Adds a piece of pattern: at the caret while the field is being edited, at the end otherwise.
        func insert(_ text: String, into field: NSTokenField) {
            let piece = text.components(separatedBy: .newlines).joined(separator: " ")
            if let editor = field.currentEditor() as? NSTextView {
                editor.insertText(piece, replacementRange: editor.selectedRange())
            } else {
                parent.pattern += piece
            }
        }
    }
}

/// Lays its views out in rows, each as wide as its content, and starts a new row when one is full.
@available(macOS 13.0, *)
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = self.rows(subviews, width: width)
        let height = rows.map(\.height).reduce(0, +) + CGFloat(max(rows.count - 1, 0)) * spacing
        return CGSize(width: width.isFinite ? width : (rows.map(\.width).max() ?? 0), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.items.isEmpty ? size.width : row.width + spacing + size.width
            if !row.items.isEmpty, needed > width {
                rows.append(row)
                row = Row(items: [index], width: size.width, height: size.height)
            } else {
                row.items.append(index)
                row.width = needed
                row.height = max(row.height, size.height)
            }
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}

/// The pattern of the name: the field, and under it the pills to drag into it.
struct PatternEditor: View {
    @Binding var pattern: String
    @StateObject private var link = PatternFieldLink()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(L10n.t("output.pattern"))
                PatternField(pattern: $pattern, link: link)
                    .frame(minWidth: 150, maxWidth: .infinity, minHeight: 22)
            }
            if #available(macOS 13.0, *) {
                FlowLayout(spacing: 6) { pills(filling: false) }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 6)], alignment: .leading, spacing: 6) { pills(filling: true) }
            }
            Text(L10n.t("output.patternHelp")).font(.callout).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The pills to add. `filling`: each as wide as its cell, for a grid.
    func pills(filling: Bool) -> some View {
        ForEach(PatternToken.palette, id: \.raw) { pill in
            PaletteToken(token: pill, fills: filling) { link.insert?(pill.raw) }
        }
    }
}

/// A pill to drag into the field, or to click.
private struct PaletteToken: View {
    let token: PatternToken
    let fills: Bool
    let add: () -> Void
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Text(token.label)
            .font(.system(size: 12))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(maxWidth: fills ? .infinity : nil)
            .background(Capsule().fill(Color.accentColor.opacity(isHovering && isEnabled ? 0.42 : 0.22)))
            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(isHovering && isEnabled ? 1 : 0.6)))
            .contentShape(Capsule())
            .onDrag { NSItemProvider(object: token.raw as NSString) }
            .onTapGesture(perform: add)
            .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
            .help(token.raw)
            .accessibilityAddTraits(.isButton)
    }
}
