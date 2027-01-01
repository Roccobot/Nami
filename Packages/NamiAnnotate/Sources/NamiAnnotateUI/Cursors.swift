import AppKit
import NamiAnnotateCore

/// The cursors macOS does not offer.
enum Cursors {
    static let turn = symbol("arrow.clockwise", 15) ?? .crosshair
    static let move = symbol("arrow.up.and.down.and.arrow.left.and.right", 15) ?? .openHand
    private static let falling = symbol("arrow.up.left.and.arrow.down.right", 13)
    private static let rising = symbol("arrow.down.left.and.arrow.up.right", 13) ?? symbol("arrow.up.right.and.arrow.down.left", 13)

    /// The cursor of a handle, along the way it moves on a box turned by `angle` degrees.
    static func resize(_ handle: Handle, angle: CGFloat) -> NSCursor {
        guard case .box(let x, let y) = handle else { return .pointingHand }
        let way = atan2(CGFloat(y), CGFloat(x)) * 180 / .pi + angle, eighth = ((Int((way / 45).rounded()) % 4) + 4) % 4
        switch eighth {
        case 0: return .resizeLeftRight
        case 1: return falling ?? .crosshair
        case 2: return .resizeUpDown
        default: return rising ?? .crosshair
        }
    }

    /// A symbol of the system, black with a white edge, as the cursors of macOS.
    private static func symbol(_ name: String, _ size: CGFloat) -> NSCursor? {
        func image(_ weight: NSFont.Weight, _ color: NSColor) -> NSImage? {
            guard let plain = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: size, weight: weight)) else { return nil }
            return NSImage(size: plain.size, flipped: false) { rect in
                plain.draw(in: rect)
                color.set()
                rect.fill(using: .sourceAtop)
                return true
            }
        }
        guard let ink = image(.semibold, .black), let edge = image(.semibold, .white) else { return nil }
        let side = max(ink.size.width, ink.size.height) + 6
        let whole = NSImage(size: CGSize(width: side, height: side), flipped: false) { _ in
            let at = CGPoint(x: (side - ink.size.width) / 2, y: (side - ink.size.height) / 2)
            for i in 0..<12 {
                let a = CGFloat(i) * .pi / 6
                edge.draw(at: CGPoint(x: at.x + 1.4 * cos(a), y: at.y + 1.4 * sin(a)), from: .zero, operation: .sourceOver, fraction: 1)
            }
            ink.draw(at: at, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        return NSCursor(image: whole, hotSpot: CGPoint(x: side / 2, y: side / 2))
    }
}
