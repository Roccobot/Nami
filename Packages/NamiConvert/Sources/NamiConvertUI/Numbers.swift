import AppKit
import SwiftUI

/// A number changed by dragging left or right over its name or over the number itself.
struct Scrubber: Equatable {
    let range: ClosedRange<Double>
    let step: Double
    let integer: Bool
    /// The value before it is brought to a step: a slow drag adds up.
    private(set) var raw: Double

    init(range: ClosedRange<Double>, step: Double, integer: Bool, value: Double) {
        self.range = range; self.step = step; self.integer = integer
        raw = min(max(value, range.lowerBound), range.upperBound)
    }

    /// How much the value changes for each point of the drag. A short range is crossed in 400
    /// points; in a long one, as a measure in pixels, a point is a step.
    var rate: Double {
        let span = range.upperBound - range.lowerBound
        return span <= 1_000 ? span / 400 : max(step, 1)
    }

    /// Moves the value: `factor` is 10 for a coarse drag, 0.1 for a fine one.
    mutating func move(by points: Double, factor: Double = 1) -> Double {
        raw = min(max(raw + points * rate * factor, range.lowerBound), range.upperBound)
        return Self.rounded(raw, step: step, integer: integer)
    }

    static func factor(_ flags: NSEvent.ModifierFlags) -> Double {
        flags.contains(.shift) ? 10 : flags.contains(.option) ? 0.1 : 1
    }

    /// The step nearest to a value, without the leftovers of a multiplication (0.30000000000000004).
    static func rounded(_ value: Double, step: Double, integer: Bool) -> Double {
        if integer { return value.rounded() }
        guard step > 0, step < 1 else { return step > 0 ? (value / step).rounded() * step : value }
        let parts = (1 / step).rounded()
        return (value * parts).rounded() / parts
    }
}

/// A number with its name, a slider where the range is short, and its field.
struct NumberRow: View {
    let label: String
    let range: ClosedRange<Double>
    let step: Double
    let integer: Bool
    @Binding var value: Double
    @Environment(\.menuWidth) private var menuWidth

    var body: some View {
        let fieldWidth: CGFloat = range.upperBound > 99_999 ? 100 : 62
        HStack(spacing: 10) {
            // In a narrow column a long name goes on two lines, and the controls keep their place.
            Text(Self.wrapped(label))
                .fixedSize(horizontal: false, vertical: true)
                .overlay(ScrubArea(range: range, step: step, integer: integer, value: $value).padding(-3))
            Spacer(minLength: 0)
            if range.upperBound - range.lowerBound <= 1_000 {
                Slider(value: Binding(get: { min(max(value, range.lowerBound), range.upperBound) },
                                      set: { value = Scrubber.rounded($0, step: step, integer: integer) }), in: range)
                    .controlSize(.small)
                    .frame(width: max(menuWidth - fieldWidth - 10, 60))
                    .accessibilityLabel(label)
            }
            NumberField(label: label, range: range, step: step, integer: integer, value: $value)
                .frame(width: fieldWidth, height: 22)
        }
        .rowFrame()
    }

    /// The unit at the end of a name goes on the next line with a word, never alone.
    static func wrapped(_ label: String) -> String {
        guard label.hasSuffix(")"), let unit = label.range(of: " (", options: .backwards), label[unit.upperBound...].count <= 4 else { return label }
        return label.replacingCharacters(in: unit, with: "\u{00A0}(")
    }
}

/// The name of a number, as a handle: dragged left or right, it changes the number.
struct ScrubArea: NSViewRepresentable {
    let range: ClosedRange<Double>
    let step: Double
    let integer: Bool
    @Binding var value: Double

    func makeNSView(context: Context) -> Area {
        let area = Area()
        area.toolTip = L10n.t("number.scrubHelp")
        updateNSView(area, context: context)
        return area
    }

    func updateNSView(_ area: Area, context: Context) {
        area.isEnabled = context.environment.isEnabled
        area.scrubber = { Scrubber(range: range, step: step, integer: integer, value: value) }
        area.onChange = { if $0 != value { value = $0 } }
    }

    final class Area: NSView {
        var scrubber: (() -> Scrubber)?
        var onChange: ((Double) -> Void)?
        var isEnabled = true { didSet { if isEnabled != oldValue { window?.invalidateCursorRects(for: self) } } }

        override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .resizeLeftRight) } }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            guard isEnabled, let scrubber = scrubber?() else { return }
            // What is being typed is taken first: the drag goes on from there.
            window?.makeFirstResponder(nil)
            _ = scrub(in: self, from: event, scrubber: scrubber, threshold: 1) { [weak self] in self?.onChange?($0) }
        }
    }
}

/// Follows the pointer from a press to its release and changes the number with it. False when it
/// has not moved beyond the threshold: it was a click.
func scrub(in view: NSView, from event: NSEvent, scrubber: Scrubber, threshold: CGFloat, change: (Double) -> Void) -> Bool {
    guard let window = view.window else { return false }
    var scrubber = scrubber
    var last = event.locationInWindow.x
    var isMoving = false
    while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
        if next.type == .leftMouseUp { break }
        let x = next.locationInWindow.x
        if !isMoving {
            guard abs(x - last) >= threshold else { continue }
            isMoving = true
            NSCursor.resizeLeftRight.push()
        }
        change(scrubber.move(by: Double(x - last), factor: Scrubber.factor(next.modifierFlags)))
        last = x
    }
    if isMoving { NSCursor.pop() }
    return isMoving
}

/// A number written by hand, or dragged left or right. The value follows every key, so that Convert, a
/// profile or another action find it even when the field is still being edited; the text is put in
/// order when the field is left.
struct NumberField: NSViewRepresentable {
    let label: String
    let range: ClosedRange<Double>
    let step: Double
    let integer: Bool
    @Binding var value: Double

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.alignment = .right
        field.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.toolTip = L10n.t("number.scrubHelp")
        updateNSView(field, context: context)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        field.isEnabled = context.environment.isEnabled
        field.setAccessibilityLabel(label)
        let coordinator = context.coordinator
        field.scrubber = { Scrubber(range: range, step: step, integer: integer, value: value) }
        field.onScrub = { [weak coordinator] number in coordinator?.take(number) }
        // What is being typed stays as it is while it says the value.
        if field.currentEditor() != nil, Self.number(field.stringValue, in: range, integer: integer) == value || coordinator.isTyping { return }
        let text = Self.text(value, integer: integer)
        if field.stringValue != text { field.stringValue = text }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NumberField
        /// The change comes from the keyboard: the text is not written again under the caret.
        private(set) var isTyping = false

        init(_ parent: NumberField) { self.parent = parent }

        func take(_ number: Double) { if parent.value != number { parent.value = number } }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField,
                  let number = NumberField.number(field.stringValue, in: parent.range, integer: parent.integer) else { return }
            isTyping = true
            take(number)
            DispatchQueue.main.async { [weak self] in self?.isTyping = false }
        }

        func controlTextDidEndEditing(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            field.stringValue = NumberField.text(parent.value, integer: parent.integer)
        }
    }

    final class Field: NSTextField {
        var scrubber: (() -> Scrubber)?
        var onScrub: ((Double) -> Void)?
        private var isHovering = false { didSet { if isHovering != oldValue { needsDisplay = true } } }

        override func mouseDown(with event: NSEvent) {
            guard isEnabled, currentEditor() == nil, let scrubber = scrubber?() else { return super.mouseDown(with: event) }
            if scrub(in: self, from: event, scrubber: scrubber, threshold: 3, change: { [weak self] in self?.onScrub?($0) }) { return }
            // A click: the number is ready to be written over.
            window?.makeFirstResponder(self)
            currentEditor()?.selectAll(nil)
        }

        override func resetCursorRects() {
            if isEnabled, currentEditor() == nil { addCursorRect(bounds, cursor: .resizeLeftRight) } else { super.resetCursorRects() }
        }

        override func becomeFirstResponder() -> Bool {
            defer { window?.invalidateCursorRects(for: self) }
            return super.becomeFirstResponder()
        }

        override func textDidEndEditing(_ notification: Notification) {
            super.textDidEndEditing(notification)
            window?.invalidateCursorRects(for: self)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.filter { $0.owner === self && $0.userInfo?["hover"] != nil }.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                           owner: self, userInfo: ["hover": true]))
        }

        override func mouseEntered(with event: NSEvent) { isHovering = true }
        override func mouseExited(with event: NSEvent) { isHovering = false }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            guard isHovering, isEnabled else { return }
            let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
            NSColor.labelColor.withAlphaComponent(0.35).setStroke()
            outline.stroke()
        }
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
