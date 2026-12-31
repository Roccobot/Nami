import AppKit
import SwiftUI
import NamiConvertCore

/// Shapes and shades the controls of the window share.
enum Look {
    static let controlRadius: CGFloat = 7
    static let cardRadius: CGFloat = 12
    static let controlHeight: CGFloat = 26
    /// Height of the button of the main command.
    static let prominentHeight: CGFloat = 32
    /// Height of a button with its icon over its name.
    static let tileHeight: CGFloat = 42

    /// The ground of a control: a step stronger under the pointer, one more while it is pressed.
    static func ground(hovering: Bool, pressed: Bool = false) -> Color {
        Color.primary.opacity(pressed ? 0.22 : hovering ? 0.15 : 0.08)
    }

    static let outline = Color.primary.opacity(0.09)
}

// MARK: - Buttons

/// The push button of the window: its ground answers to the pointer.
struct HoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Look.controlRadius, style: .continuous)
            configuration.label
                .lineLimit(1)
                .foregroundColor(.primary)
                .padding(.horizontal, 11)
                .frame(minHeight: Look.controlHeight)
                .background(shape.fill(Look.ground(hovering: isHovering && isEnabled, pressed: configuration.isPressed)))
                .overlay(shape.strokeBorder(Look.outline))
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.42)
                .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
        }
    }
}

/// A button with a symbol only, without a ground until the pointer is on it.
struct HoverIconStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Look.controlRadius, style: .continuous)
            configuration.label
                .foregroundColor(.primary)
                .frame(minWidth: Look.controlHeight, minHeight: Look.controlHeight)
                .background(shape.fill(Color.primary.opacity(configuration.isPressed ? 0.2 : isHovering && isEnabled ? 0.12 : 0)))
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.35)
                .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
        }
    }
}

/// The button the window is about, in the accent color.
struct ProminentStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = Capsule(style: .continuous)
            configuration.label
                .lineLimit(1)
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: Look.prominentHeight)
                .background(shape.fill(Color.accentColor))
                .overlay(shape.fill(Color.white.opacity(configuration.isPressed ? 0.24 : isHovering && isEnabled ? 0.13 : 0)))
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.42)
                .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
        }
    }
}

// MARK: - Other controls

/// A veil under the pointer, for a control that keeps the look of the system.
struct HoverVeil: ViewModifier {
    var radius: CGFloat = Look.controlRadius
    var outset: CGFloat = 4
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.primary.opacity(isHovering && isEnabled ? 0.13 : 0))
                .padding(-outset)
                .allowsHitTesting(false))
            .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
    }
}

/// A text field whose outline answers to the pointer.
struct HoverField: ViewModifier {
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.roundedBorder)
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.primary.opacity(isHovering && isEnabled ? 0.32 : 0))
                .allowsHitTesting(false))
            .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
    }
}

extension View {
    func hoverVeil(_ radius: CGFloat = Look.controlRadius, outset: CGFloat = 4) -> some View { modifier(HoverVeil(radius: radius, outset: outset)) }
    func hoverField() -> some View { modifier(HoverField()) }

    /// The rounded ground of a part of the window.
    func card() -> some View {
        let shape = RoundedRectangle(cornerRadius: Look.cardRadius, style: .continuous)
        return background(shape.fill(Color(nsColor: .controlBackgroundColor).opacity(0.55)))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Look.outline).allowsHitTesting(false))
    }
}

// MARK: - Rows

/// Width of the menus, and of the sliders with their numbers, in the rows: the same for all, so that
/// they line up.
private struct MenuWidthKey: EnvironmentKey { static let defaultValue: CGFloat = 190 }
extension EnvironmentValues {
    var menuWidth: CGFloat { get { self[MenuWidthKey.self] } set { self[MenuWidthKey.self] = newValue } }
}

/// A setting on a line: its name on the left, with a sign ⓘ where it has a text of help, and its
/// control on the right.
struct SettingRow<Content: View>: View {
    let label: String
    var help: String?
    @ViewBuilder var control: Content

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Text(label).fixedSize(horizontal: false, vertical: true)
                if let help = help { InfoSign(text: help).fixedSize() }
            }
            Spacer(minLength: 0)
            control
        }
        .rowFrame()
    }
}

extension View {
    /// The space of a row in a group, with the line that parts it from the next one.
    func rowFrame() -> some View {
        frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .overlay(Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1).padding(.leading, 12), alignment: .bottom)
    }
}

/// Rows one under the other on a ground of their own.
struct RowGroup<Content: View>: View {
    @ViewBuilder var rows: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        // The line of the last row falls outside.
        VStack(spacing: 0) { rows }
            .padding(.bottom, -1)
            .background(shape.fill(Color.primary.opacity(0.045)))
            .clipShape(shape)
    }
}

struct ChoiceRow<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Environment(\.menuWidth) private var menuWidth

    var body: some View {
        SettingRow(label: label) { ChoiceMenu(label: label, options: options, selection: $selection, width: menuWidth) }
    }
}

struct SwitchRow: View {
    let label: String
    var help: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(label: label, help: help) { SwitchControl(label: label, isOn: $isOn) }
    }
}

struct SwitchControl: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(label, isOn: $isOn)
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)
            .hoverVeil(12, outset: 3)
    }
}

struct TextRow: View {
    let label: String
    @Binding var text: String

    var body: some View {
        SettingRow(label: label) { TextField(label, text: $text).labelsHidden().hoverField().frame(minWidth: 110, maxWidth: 380) }
    }
}

struct ColorRow: View {
    let label: String
    var supportsOpacity = false
    @Binding var color: RGBAColor

    var body: some View {
        SettingRow(label: label) {
            ColorPicker(label, selection: $color.cgColor, supportsOpacity: supportsOpacity).labelsHidden().hoverVeil(outset: 3)
        }
    }
}

/// A file or a folder: its path, and the button that lets the person choose it.
struct PathRow: View {
    let label: String
    @Binding var path: String
    let button: String
    let choose: () -> Void

    var body: some View {
        SettingRow(label: label) {
            TextField(label, text: $path).labelsHidden().hoverField().frame(minWidth: 110, maxWidth: 380)
            Button(button, action: choose).buttonStyle(HoverButtonStyle()).fixedSize()
        }
    }
}

// MARK: - Tabs

/// Tabs joined in one control: the one in use is in the accent color.
struct TabStrip<Value: Hashable>: View {
    let label: String
    let tabs: [(value: Value, title: String)]
    @Binding var selection: Value
    var minWidth: CGFloat = 92

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.value) { tab in
                TabFace(title: tab.title, isSelected: tab.value == selection, minWidth: minWidth) { selection = tab.value }
            }
        }
        .stripGround()
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

extension View {
    /// The ground tabs joined in one control have in common.
    func stripGround() -> some View {
        let shape = RoundedRectangle(cornerRadius: Look.controlRadius, style: .continuous)
        return background(shape.fill(Look.ground(hovering: false))).clipShape(shape).overlay(shape.strokeBorder(Look.outline).allowsHitTesting(false))
    }
}

/// The face of a tab.
struct TabFace: View {
    let title: String
    let isSelected: Bool
    var minWidth: CGFloat = 92
    var padding: CGFloat = 14
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .lineLimit(1)
                .font(.body.weight(isSelected ? .medium : .regular))
                .foregroundColor(isSelected ? .white : .primary)
                .padding(.horizontal, padding)
                .frame(minWidth: minWidth, minHeight: Look.controlHeight)
                .background(isSelected ? Color.accentColor : Color.clear)
                .overlay((isSelected ? Color.white : Color.primary).opacity(isHovering && isEnabled ? 0.12 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A tab with the switch of its function: a click on the name shows its settings, the checkbox says
/// whether the conversion applies them.
struct SwitchTab: View {
    let title: String
    /// What the checkbox does.
    let help: String
    let isSelected: Bool
    /// Without room to spare around the name.
    var isNarrow = false
    @Binding var isOn: Bool
    let select: () -> Void
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 0) {
            TabFace(title: title, isSelected: isSelected, minWidth: isNarrow ? 0 : 104, padding: isNarrow ? 8 : 14, action: select)
            Button { isOn.toggle() } label: {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isSelected ? .white : isOn ? .accentColor : .secondary)
                    .frame(width: isNarrow ? 26 : 32)
                    .frame(minHeight: Look.controlHeight)
                    // A shade of the same color as the name beside it.
                    .background(isSelected ? Color.accentColor : Color.clear)
                    .overlay(Color.black.opacity(isSelected ? 0.14 : 0.05))
                    .overlay((isSelected ? Color.white : Color.primary).opacity(isHovering && isEnabled ? 0.14 : 0))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
            .help(help)
            .accessibilityLabel(title)
            .accessibilityHint(help)
            .accessibilityValue(isOn ? "1" : "0")
        }
    }
}

// MARK: - Split

/// Two parts of the window with a gap between them that can be dragged. No line is drawn: the
/// handle appears under the pointer.
struct Split<First: View, Second: View>: View {
    let axis: Axis
    /// The share of the first part.
    @Binding var fraction: Double
    let minFirst: CGFloat
    let minSecond: CGFloat
    var gap: CGFloat = 12
    @ViewBuilder var first: First
    @ViewBuilder var second: Second
    @State private var start: CGFloat?

    /// The length of the first part in a space of this length.
    static func length(_ fraction: Double, total: CGFloat, gap: CGFloat, minFirst: CGFloat, minSecond: CGFloat) -> CGFloat {
        let room = max(total - gap, 0)
        guard room > minFirst + minSecond else { return (room * minFirst / max(minFirst + minSecond, 1)).rounded() }
        return min(max(room * CGFloat(fraction), minFirst), room - minSecond).rounded()
    }

    var body: some View {
        GeometryReader { space in
            let total = axis == .horizontal ? space.size.width : space.size.height
            let length = Self.length(fraction, total: total, gap: gap, minFirst: minFirst, minSecond: minSecond)
            let rest = max(total - gap - length, 0)
            if axis == .horizontal {
                HStack(spacing: 0) {
                    first.frame(width: length)
                    handle(length, total)
                    second.frame(width: rest)
                }
            } else {
                VStack(spacing: 0) {
                    first.frame(height: length)
                    handle(length, total)
                    second.frame(height: rest)
                }
            }
        }
    }

    private func handle(_ length: CGFloat, _ total: CGFloat) -> some View {
        SplitHandle(axis: axis)
            .frame(width: axis == .horizontal ? gap : nil, height: axis == .vertical ? gap : nil)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let from = start ?? length
                    if start == nil { start = from }
                    let moved = axis == .horizontal ? drag.translation.width : drag.translation.height
                    guard total > gap else { return }
                    let wanted = min(max(from + moved, minFirst), max(total - gap - minSecond, minFirst))
                    fraction = Double(wanted / (total - gap))
                }
                .onEnded { _ in start = nil })
    }
}

private struct SplitHandle: View {
    let axis: Axis
    @State private var isHovering = false

    var body: some View {
        ZStack {
            CursorArea(cursor: axis == .horizontal ? .resizeLeftRight : .resizeUpDown)
            Capsule().fill(Color.primary.opacity(isHovering ? 0.35 : 0))
                .frame(width: axis == .horizontal ? 4 : 44, height: axis == .horizontal ? 44 : 4)
        }
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }
        .accessibilityHidden(true)
    }
}

/// An area with a cursor of its own. The clicks pass through it.
struct CursorArea: NSViewRepresentable {
    let cursor: NSCursor

    func makeNSView(context: Context) -> Area { Area(cursor) }
    func updateNSView(_ view: Area, context: Context) {}

    final class Area: NSView {
        private let cursor: NSCursor
        init(_ cursor: NSCursor) { self.cursor = cursor; super.init(frame: .zero) }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
        override func resetCursorRects() { addCursorRect(bounds, cursor: cursor) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
