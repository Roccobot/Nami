import AppKit
import SwiftUI

/// An entry of a menu of the window.
enum MenuEntry {
    case item(String, isOn: Bool = false, isEnabled: Bool = true, () -> Void)
    case submenu(String, [MenuEntry])
    case divider
}

/// A button that opens a menu, with the look of the other buttons of the window. The menus of SwiftUI
/// draw their own button, which does not answer to the pointer.
struct PopMenu<Face: View>: View {
    /// What VoiceOver reads.
    let label: String
    var value: String?
    var identifier: String?
    /// The menu opens with the entry in use over the button, as a pop-up button does; otherwise under
    /// it, or above it where there is no room.
    var isChoice = false
    /// As wide as the space it has.
    var fills = false
    /// A tall button without an arrow, with its face in the middle.
    var isTile = false
    let entries: () -> [MenuEntry]
    @ViewBuilder var face: Face
    @State private var isHovering = false
    @State private var isOpen = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Look.controlRadius, style: .continuous)
        HStack(spacing: 8) {
            face.lineLimit(1)
            if !isTile {
                if fills { Spacer(minLength: 0) }
                Image(systemName: isChoice ? "chevron.up.chevron.down" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.secondary)
            }
        }
        .foregroundColor(.primary)
        .padding(.horizontal, isTile ? 1 : 11)
        .frame(maxWidth: fills ? .infinity : nil, minHeight: isTile ? Look.tileHeight : Look.controlHeight, alignment: isTile ? .center : .leading)
        .background(shape.fill(Look.ground(hovering: isHovering && isEnabled, pressed: isOpen)))
        .overlay(shape.strokeBorder(Look.outline))
        .opacity(isEnabled ? 1 : 0.42)
        .accessibilityHidden(true)
        .overlay(MenuArea(label: label, value: value, identifier: identifier, isChoice: isChoice, entries: entries,
                          onHover: { inside in withAnimation(.easeOut(duration: 0.12)) { isHovering = inside } }, onOpen: { isOpen = $0 }))
        .fixedSize(horizontal: !fills, vertical: true)
    }
}

/// The part of the button that takes the clicks and opens the menu.
private struct MenuArea: NSViewRepresentable {
    let label: String
    let value: String?
    let identifier: String?
    let isChoice: Bool
    let entries: () -> [MenuEntry]
    let onHover: (Bool) -> Void
    let onOpen: (Bool) -> Void

    func makeNSView(context: Context) -> MenuAreaView { MenuAreaView() }

    func updateNSView(_ view: MenuAreaView, context: Context) {
        view.isEnabled = context.environment.isEnabled
        view.isChoice = isChoice
        view.entries = entries
        view.onHover = onHover
        view.onOpen = onOpen
        view.setAccessibilityRole(isChoice ? .popUpButton : .menuButton)
        view.setAccessibilityLabel(label)
        view.setAccessibilityValue(value)
        view.setAccessibilityEnabled(view.isEnabled)
        view.setAccessibilityIdentifier(identifier ?? "")
    }
}

final class MenuAreaView: NSView {
    var entries: () -> [MenuEntry] = { [] }
    var isChoice = false
    var isEnabled = true
    var onHover: ((Bool) -> Void)?
    var onOpen: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Pointer and keyboard

    override var mouseDownCanMoveWindow: Bool { false }
    override var acceptsFirstResponder: Bool { isEnabled && NSApp.isFullKeyboardAccessEnabled }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: Look.controlRadius, yRadius: Look.controlRadius).fill()
    }

    override func mouseDown(with event: NSEvent) { if isEnabled { open() } }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        DispatchQueue.main.async { [weak self] in self?.open() }
        return true
    }
    override func accessibilityPerformShowMenu() -> Bool { accessibilityPerformPress() }

    override func keyDown(with event: NSEvent) {
        // Space, and the arrow a pop-up button opens with.
        if isEnabled, [49, 125].contains(event.keyCode) { open() } else { super.keyDown(with: event) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    // MARK: Menu

    /// The menu with the entries of this moment.
    func makeMenu() -> NSMenu { Self.menu(entries()) }

    static func menu(_ entries: [MenuEntry]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for entry in entries {
            switch entry {
            case .divider:
                menu.addItem(.separator())
            case .submenu(let title, let list):
                let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                item.submenu = Self.menu(list)
                menu.addItem(item)
            case .item(let title, let isOn, let isEnabled, let action):
                let item = ActionItem(title, action)
                item.state = isOn ? .on : .off
                item.isEnabled = isEnabled
                menu.addItem(item)
            }
        }
        return menu
    }

    /// The space between the button and its menu.
    static let gap: CGFloat = 5

    /// The menu does not fit under the button and has more room above it.
    static func opensUp(_ height: CGFloat, button: NSRect, screen: NSRect) -> Bool {
        let below = button.minY - screen.minY, above = screen.maxY - button.maxY
        return below < height + gap && above > below
    }

    private func opensUp(_ height: CGFloat) -> Bool {
        guard let window = window, let screen = window.screen else { return false }
        return Self.opensUp(height, button: window.convertToScreen(convert(bounds, to: nil)), screen: screen.visibleFrame)
    }

    private func open() {
        let menu = makeMenu()
        menu.minimumWidth = bounds.width
        onOpen?(true)
        if isChoice {
            menu.popUp(positioning: menu.items.first { $0.state == .on }, at: NSPoint(x: 0, y: bounds.midY + 11), in: self)
        } else {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: opensUp(menu.size.height) ? bounds.maxY + Self.gap + menu.size.height : -Self.gap), in: self)
        }
        onOpen?(false)
        // The menu took the pointer: whether it is still here is looked up.
        if let window = window { onHover?(bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))) }
    }

    /// An entry that runs its own action.
    private final class ActionItem: NSMenuItem {
        private let run: () -> Void

        init(_ title: String, _ run: @escaping () -> Void) {
            self.run = run
            super.init(title: title, action: #selector(chosen), keyEquivalent: "")
            target = self
        }

        @available(*, unavailable) required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        @objc private func chosen() { run() }
    }
}

/// A menu with one choice: the button says the value in use.
struct ChoiceMenu<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    let width: CGFloat

    var body: some View {
        let title = options.first { $0.value == selection }?.title ?? ""
        PopMenu(label: label, value: title, isChoice: true, fills: true) {
            options.map { option in .item(option.title, isOn: option.value == selection) { selection = option.value } }
        } face: {
            Text(title).truncationMode(.tail)
        }
        .frame(width: width)
    }
}
