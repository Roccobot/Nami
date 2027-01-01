import AppKit
import SwiftUI

/// The neutral colors of the window. The accent is the one of the system.
enum Skin {
    static let window = color(0xF7F9FA, 0x1D272C)
    static let bar = color(0xE6EBEE, 0x263238)
    static let field = color(0xFFFFFF, 0x121A1E)
    static let line = color(0xC3CDD2, 0x3A4A52)
    static let hover = color(0xD6DFE3, 0x33424A)
    static let ink = color(0x17252C, 0xE4ECEF)
    static let soft = color(0x566770, 0x9AABB3)
    static let stage = pair(0xCFD8DC, 0x0B1114)
    /// The ground of a style: every color of the palette is seen on it.
    static let sample = Color(nsColor: plain(0x6F8D92))
    /// The edge of a sample of color.
    static let rim = Color(nsColor: NSColor(srgbRed: 120 / 255, green: 140 / 255, blue: 150 / 255, alpha: 0.55))
    static let shade = Color.black.opacity(0.3)

    static let bodySize: CGFloat = 12

    static func pair(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? plain(dark) : plain(light) }
    }
    private static func color(_ light: UInt32, _ dark: UInt32) -> Color { Color(nsColor: pair(light, dark)) }
    private static func plain(_ v: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Keys

/// A key with a ground and an edge; `isOn` has the accent, as a key that is held.
struct KeyStyle: ButtonStyle {
    var isOn = false
    var isMain = false
    var padding: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View { Key(configuration: configuration, isOn: isOn || isMain, padding: padding) }

    private struct Key: View {
        let configuration: Configuration
        let isOn: Bool
        let padding: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
            configuration.label
                .font(.system(size: Skin.bodySize, weight: .medium))
                .foregroundColor(isOn ? .white : Skin.ink)
                .lineLimit(1)
                .padding(.horizontal, padding)
                .frame(height: 27)
                .background(shape.fill(isOn ? Color.accentColor : isHovered && isEnabled ? Skin.hover : Skin.field))
                .overlay(shape.fill(Color.black.opacity(configuration.isPressed ? 0.12 : isOn && isHovered && isEnabled ? 0.08 : 0)))
                .overlay(shape.strokeBorder(Skin.line, lineWidth: isOn ? 0 : 1))
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovered = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovered)
        }
    }
}

/// A key of the column of the tools.
struct ToolStyle: ButtonStyle {
    let isOn: Bool
    func makeBody(configuration: Configuration) -> some View { Key(configuration: configuration, isOn: isOn) }

    private struct Key: View {
        let configuration: Configuration
        let isOn: Bool
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            configuration.label
                .foregroundColor(isOn ? .white : Skin.ink)
                .frame(width: 36, height: 36)
                .background(shape.fill(isOn ? Color.accentColor : isHovered ? Skin.hover : .clear))
                .overlay(shape.fill(Color.black.opacity(configuration.isPressed ? 0.12 : 0)))
                .contentShape(shape)
                .onHover { isHovered = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovered)
        }
    }
}

// MARK: - Glyphs

/// A drawing on a square of 24, written as the path of an SVG.
struct Glyph: Shape {
    private let path: Path
    init(_ text: String) { path = Path(Glyph.parse(text)) }

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        return path.applying(CGAffineTransform(translationX: rect.midX - 12 * k, y: rect.midY - 12 * k).scaledBy(x: k, y: k))
    }

    /// The commands this window uses: M L H V C S A Z, absolute and relative. The arcs are of circles.
    static func parse(_ text: String) -> CGPath {
        let out = CGMutablePath(), scanner = Scanner(string: text)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,")
        var at = CGPoint.zero, start = CGPoint.zero, handle: CGPoint?, command: Character = "M"
        let letters = CharacterSet.letters
        func number() -> CGFloat { CGFloat(scanner.scanDouble() ?? 0) }
        while !scanner.isAtEnd {
            if let found = scanner.scanCharacters(from: letters), let last = found.last {
                // Two letters in a row: the first is a Z.
                if found.count > 1 { out.closeSubpath(); at = start }
                command = last
            }
            let isRelative = command.isLowercase, from = isRelative ? at : .zero
            func point() -> CGPoint { let x = number(), y = number(); return CGPoint(x: from.x + x, y: from.y + y) }
            var next: CGPoint?
            switch command.uppercased() {
            case "M":
                at = point(); start = at
                out.move(to: at)
                command = isRelative ? "l" : "L"
            case "L": at = point(); out.addLine(to: at)
            case "H": at.x = from.x + number(); out.addLine(to: at)
            case "V": at.y = from.y + number(); out.addLine(to: at)
            case "C":
                let a = point(), b = point(); at = point()
                out.addCurve(to: at, control1: a, control2: b); next = b
            case "S":
                let a = handle.map { CGPoint(x: 2 * at.x - $0.x, y: 2 * at.y - $0.y) } ?? at, b = point(); at = point()
                out.addCurve(to: at, control1: a, control2: b); next = b
            case "A":
                let r = number(); _ = number(); _ = number()
                let isLarge = number() != 0, isClockwise = number() != 0, to = point()
                arc(out, from: at, to: to, radius: r, isLarge: isLarge, isClockwise: isClockwise)
                at = to
            case "Z": out.closeSubpath(); at = start
            default: return out
            }
            handle = next
        }
        return out
    }

    private static func arc(_ out: CGMutablePath, from a: CGPoint, to b: CGPoint, radius: CGFloat, isLarge: Bool, isClockwise: Bool) {
        let d = CGPoint(x: b.x - a.x, y: b.y - a.y), length = hypot(d.x, d.y)
        guard length > 0 else { return }
        let r = max(radius, length / 2), h = (r * r - length * length / 4).squareRoot() * (isLarge == isClockwise ? -1 : 1)
        let center = CGPoint(x: (a.x + b.x) / 2 - d.y / length * h, y: (a.y + b.y) / 2 + d.x / length * h)
        // The space has y downwards: what is clockwise here is not for Core Graphics.
        out.addArc(center: center, radius: r, startAngle: atan2(a.y - center.y, a.x - center.x),
                   endAngle: atan2(b.y - center.y, b.x - center.x), clockwise: !isClockwise)
    }
}

/// A glyph drawn with a line.
struct GlyphIcon: View {
    let path: String
    var size: CGFloat = 14
    var line: CGFloat = 2
    var isFilled = false

    var body: some View {
        let style = StrokeStyle(lineWidth: line * size / 24, lineCap: .round, lineJoin: .round)
        ZStack {
            if isFilled { Glyph(path).fill() }
            Glyph(path).stroke(style: style)
        }
        .frame(width: size, height: size)
    }
}

enum Icons {
    static func tool(_ name: String) -> String { tools[name] ?? "" }

    private static let tools: [String: String] = [
        "select": "M6 3l12 9-5.5 1L15 19l-2.6 1.2L9.8 14 6 17.5z",
        "freehand": "M3 17c3-9 6-11 7.5-8.5S8 17 11 17s3-8 6-8 1 6 4 5",
        "line": "M5 19L19 5",
        "arrow": "M5 19L18 6M9 5.5h9.5V15",
        "rectangle": "M6 6h12a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z",
        "ellipse": "M12 5.5c5 0 9 2.9 9 6.5s-4 6.5-9 6.5-9-2.9-9-6.5 4-6.5 9-6.5z",
        "text": "M5 7V5h14v2M12 5v14M9 19h6",
        "panel": "M4 6h16v12H4zM8 10h.01M12 10h.01M16 10h.01M8 14h.01M12 14h.01M16 14h.01",
        "pill": "M8 7h8a5 5 0 0 1 0 10H8A5 5 0 0 1 8 7zM8.5 12h7",
        "image": "M4 5h16v14H4zM4 16l5-5 4 4 2.5-2.5L20 17M15.5 9h.01",
        "adjust": "M4 7h7M17 7h3M4 17h3M13 17h7M14 4a3 3 0 0 1 0 6 3 3 0 0 1 0-6zM10 14a3 3 0 0 1 0 6 3 3 0 0 1 0-6z"
    ]

    static let left = "M4 3v18M8 7h12M8 15h7", center = "M12 3v18M6 8h12M8 16h8", right = "M20 3v18M4 7h12M9 15h7"
    static let top = "M3 4h18M7 8v12M15 8v7", middle = "M3 12h18M8 6v12M16 8v8", bottom = "M3 20h18M7 4v12M15 9v7"
    static let linesLeft = "M4 6h16M4 12h9M4 18h13", linesCenter = "M4 6h16M7.5 12h9M5.5 18h13", linesRight = "M4 6h16M11 12h9M7 18h13"
    static let eye = "M2 12s4-6.5 10-6.5S22 12 22 12s-4 6.5-10 6.5S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z"
    static let noEye = eye + "M4 4l16 16"
    static let locked = "M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3", unlocked = "M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v-1"
}
