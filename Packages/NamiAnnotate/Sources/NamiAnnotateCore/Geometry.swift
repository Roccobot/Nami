import Foundation
import CoreGraphics

// MARK: - Points

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }
    func distance(to p: CGPoint) -> CGFloat { hypot(p.x - x, p.y - y) }
    func middle(_ p: CGPoint) -> CGPoint { CGPoint(x: (x + p.x) / 2, y: (y + p.y) / 2) }

    /// Turned around the origin, clockwise on the screen.
    func turned(_ degrees: CGFloat) -> CGPoint {
        guard degrees != 0 else { return self }
        let r = degrees * .pi / 180, c = cos(r), s = sin(r)
        return CGPoint(x: x * c - y * s, y: x * s + y * c)
    }

    /// How far it is from a segment.
    func distance(toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let d = b - a, n = d.x * d.x + d.y * d.y
        guard n > 0 else { return distance(to: a) }
        let t = min(max(((x - a.x) * d.x + (y - a.y) * d.y) / n, 0), 1)
        return distance(to: a + d * t)
    }
}

extension CGRect {
    public init(around points: [CGPoint], spread: CGFloat = 0) {
        guard let first = points.first else { self = .null; return }
        var l = first.x, r = first.x, t = first.y, b = first.y
        for p in points.dropFirst() {
            l = min(l, p.x); r = max(r, p.x); t = min(t, p.y); b = max(b, p.y)
        }
        self.init(x: l - spread, y: t - spread, width: r - l + 2 * spread, height: b - t + 2 * spread)
    }

    var middle: CGPoint { CGPoint(x: midX, y: midY) }
}

/// An angle brought between -180 (excluded) and 180.
func wrappedDegrees(_ a: CGFloat) -> CGFloat {
    let r = a.truncatingRemainder(dividingBy: 360)
    return r > 180 ? r - 360 : r <= -180 ? r + 360 : r
}

// MARK: - Arrows and lines

enum Shaft {
    /// Points a bent arrow is drawn with.
    static let steps = 40

    /// The line from an end to the other: straight, or a curve through `bend`.
    static func points(_ a: CGPoint, _ b: CGPoint, bend: CGPoint?) -> [CGPoint] {
        guard let m = bend else { return [a, b] }
        let c = m * 2 - a.middle(b)
        return (0...steps).map { i in
            let t = CGFloat(i) / CGFloat(steps), u = 1 - t
            return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
        }
    }

    /// Splits a line at a distance from its end: the part near the end and the rest, both starting from
    /// the end. Without a rest when the line is shorter.
    static func cut(_ points: [CGPoint], at length: CGFloat) -> (near: [CGPoint], far: [CGPoint]?, at: CGPoint) {
        let p = Array(points.reversed())
        guard var last = p.first else { return ([], nil, .zero) }
        var near = [last], left = length
        for i in 1..<max(p.count, 1) {
            let d = last.distance(to: p[i])
            if d >= left {
                let q = d > 0 ? last + (p[i] - last) * (left / d) : last
                return (near + [q], [q] + Array(p[i...]), q)
            }
            left -= d
            last = p[i]
            near.append(last)
        }
        return (near, nil, last)
    }
}

/// The two strokes of the head of an arrow.
struct Head {
    static let angle = CGFloat.pi / 7

    /// The ends of the strokes, with the tip in the middle.
    let points: [CGPoint]
    /// How much of the shaft, from the tip, is never dashed.
    let solid: CGFloat

    init(shaft: [CGPoint], width: CGFloat) {
        let size = max(5 * width, 0.012), tip = shaft.last ?? .zero
        // The head points where the shaft goes at the height of its ends: a bent arrow looks along its curve.
        let back = Shaft.cut(shaft, at: size * cos(Self.angle)).at
        let d = atan2(tip.y - back.y, tip.x - back.x)
        func end(_ side: CGFloat) -> CGPoint {
            CGPoint(x: tip.x - size * cos(d + side * Self.angle), y: tip.y - size * sin(d + side * Self.angle))
        }
        points = [end(1), tip, end(-1)]
        solid = size * cos(Self.angle) + width
    }
}

/// The dashes of a line this thick: the dash and the space after it.
func dashes(_ width: CGFloat) -> [CGFloat] { [2 * width, 3.2 * width] }

// MARK: - The place of a mark

extension Mark {
    /// The shaft of a line or an arrow.
    var shaft: [CGPoint] {
        guard points.count >= 2 else { return points }
        return Shaft.points(points[0], points[1], bend: bend)
    }

    /// A point of the box, from its center, on the picture.
    public func outside(_ p: CGPoint) -> CGPoint { center + p.turned(angle) }
    /// A point of the picture, from the center of the box and along its sides.
    func inside(_ p: CGPoint) -> CGPoint { (p - center).turned(-angle) }

    public var corners: [CGPoint] {
        let w = size.width / 2, h = size.height / 2
        return [CGPoint(x: -w, y: -h), CGPoint(x: w, y: -h), CGPoint(x: w, y: h), CGPoint(x: -w, y: h)].map(outside)
    }

    /// The smallest upright rectangle around the mark, with its line and the head of an arrow.
    public var extent: CGRect {
        switch kind {
        case .freehand: return CGRect(around: points, spread: look.width / 2)
        case .line: return CGRect(around: shaft, spread: look.width / 2)
        case .arrow:
            let shaft = self.shaft
            return CGRect(around: shaft + Head(shaft: shaft, width: look.width).points, spread: look.width / 2)
        case .ellipse:
            let r = angle * .pi / 180, a = size.width / 2, b = size.height / 2, s = look.width / 2
            let w = hypot(a * cos(r), b * sin(r)) + s, h = hypot(a * sin(r), b * cos(r)) + s
            return CGRect(x: center.x - w, y: center.y - h, width: 2 * w, height: 2 * h)
        case .rectangle: return CGRect(around: corners, spread: look.width / 2)
        // The line of an image is outside it.
        case .image: return CGRect(around: corners, spread: stroke)
        default: return CGRect(around: corners)
        }
    }

    /// What can have paint on it: the extent, and the shadow of the strips of a text.
    var paintExtent: CGRect {
        let e = extent
        switch kind {
        case .text: return e.insetBy(dx: -look.size * 0.5, dy: -look.size * 0.5)
        default: return e
        }
    }

    public mutating func move(by d: CGPoint) {
        if kind.isBox { center = center + d } else {
            points = points.map { $0 + d }
            bend = bend.map { $0 + d }
        }
    }

    public func moved(by d: CGPoint) -> Mark {
        var m = self
        m.move(by: d)
        return m
    }

    /// The corners of a rectangle: three times its line, no more than half a side.
    var cornerRadius: CGFloat {
        switch kind {
        case .rectangle: return min(3 * look.width, size.width / 2, size.height / 2)
        case .panel: return min(0.04 * max(size.width, size.height), min(size.width, size.height) / 2)
        case .pill: return 0.25 * min(size.width, size.height)
        default: return 0
        }
    }

    /// Radius of the blur under a panel or a pill, as the deviation of a Gaussian.
    var sigma: CGFloat {
        switch kind {
        case .panel: return look.blur * max(size.width, size.height) / 2
        case .pill: return 0.011 * max(size.width, size.height)
        default: return 0
        }
    }

    /// The room for the words of a shape.
    var wordsRoom: CGSize {
        let s = min(size.width, size.height)
        switch kind {
        case .ellipse: return CGSize(width: size.width * 0.707 - s * 0.05, height: size.height * 0.707 - s * 0.05)
        case .pill: return CGSize(width: size.width - s * 0.35, height: size.height - s * 0.35)
        case .panel: return CGSize(width: size.width - s * 0.15, height: size.height - s * 0.15)
        default: return CGSize(width: size.width - s * 0.15 - look.width, height: size.height - s * 0.15 - look.width)
        }
    }

    /// The point is on the mark. `reach` is how far from a line it still counts.
    public func isHit(_ p: CGPoint, reach: CGFloat) -> Bool {
        let near = max(look.width, reach) / 2
        switch kind {
        case .freehand, .line, .arrow:
            let line = kind == .freehand ? points : shaft
            guard line.count > 1 else { return line.first.map { $0.distance(to: p) <= near } ?? false }
            if zip(line, line.dropFirst()).contains(where: { p.distance(toSegment: $0, $1) <= near }) { return true }
            guard kind == .arrow else { return false }
            let head = Head(shaft: line, width: look.width).points
            return zip(head, head.dropFirst()).contains { p.distance(toSegment: $0, $1) <= near }
        case .rectangle, .ellipse:
            let q = inside(p), w = size.width / 2, h = size.height / 2
            let isFull = look.fill != nil || !words.isEmpty
            if kind == .ellipse {
                func within(_ grow: CGFloat) -> Bool {
                    let a = w + grow, b = h + grow
                    return a > 0 && b > 0 && (q.x * q.x) / (a * a) + (q.y * q.y) / (b * b) <= 1
                }
                return within(near) && (isFull || !within(-near))
            }
            guard abs(q.x) <= w + near, abs(q.y) <= h + near else { return false }
            return isFull || abs(q.x) >= w - near || abs(q.y) >= h - near
        default:
            let q = inside(p), spare = kind == .text ? reach / 4 : 0
            return abs(q.x) <= size.width / 2 + spare && abs(q.y) <= size.height / 2 + spare
        }
    }
}

// MARK: - Handles

/// A handle of a mark: one of the eight around a box, an end of a line, or the point halfway.
public enum Handle: Hashable, Sendable {
    /// The place on the box, from -1 to 1 on each axis.
    case box(x: Int, y: Int)
    case start
    case end
    case bend

    var signs: (x: CGFloat, y: CGFloat) {
        guard case .box(let x, let y) = self else { return (0, 0) }
        return (CGFloat(x), CGFloat(y))
    }

    public var isCorner: Bool {
        guard case .box(let x, let y) = self else { return false }
        return x != 0 && y != 0
    }
}

extension Mark {
    static let cornerHandles: [Handle] = [.box(x: -1, y: -1), .box(x: 1, y: -1), .box(x: 1, y: 1), .box(x: -1, y: 1)]
    static let sideHandles: [Handle] = [.box(x: 0, y: -1), .box(x: 1, y: 0), .box(x: 0, y: 1), .box(x: -1, y: 0)]
    /// An arrow shorter than this on the screen has no handle halfway, in points.
    public static let leastBend: CGFloat = 60

    /// The handles of the mark with their places. `scale` is how many points of the screen a unit takes.
    public func handles(scale: CGFloat) -> [(Handle, CGPoint)] {
        switch kind {
        case .line, .arrow:
            guard points.count == 2 else { return [] }
            var list: [(Handle, CGPoint)] = [(.start, points[0]), (.end, points[1])]
            if kind == .arrow, points[0].distance(to: points[1]) * scale > Self.leastBend {
                list.append((.bend, bend ?? points[0].middle(points[1])))
            }
            return list
        case .freehand:
            let e = CGRect(around: points)
            return (Self.cornerHandles + Self.sideHandles).map { h in
                (h, CGPoint(x: e.midX + h.signs.x * e.width / 2, y: e.midY + h.signs.y * e.height / 2))
            }
        default:
            return (kind == .image ? Self.cornerHandles : Self.cornerHandles + Self.sideHandles).map { h in
                (h, outside(CGPoint(x: h.signs.x * size.width / 2, y: h.signs.y * size.height / 2)))
            }
        }
    }

    /// A mark that can turn around its center.
    public var canTurn: Bool { kind.isBox }

    /// The smallest side a box can have.
    static let leastSide: CGFloat = 0.004

    /// The box with a handle moved to a point; the handle on the other side stays where it is.
    /// `keepsShape` keeps the proportions, from a corner.
    func stretched(_ handle: Handle, to p: CGPoint, keepsShape: Bool) -> Mark {
        var m = self
        let s = handle.signs, q = inside(p)
        var l = -size.width / 2, r = size.width / 2, t = -size.height / 2, b = size.height / 2
        if keepsShape, s.x != 0, s.y != 0 {
            let w = size.width, h = size.height
            let least = Self.leastSide / max(min(w, h), 1e-9)
            let f = max(least, ((q.x * s.x + w / 2) * w + (q.y * s.y + h / 2) * h) / (w * w + h * h))
            if s.x > 0 { r = l + w * f } else { l = r - w * f }
            if s.y > 0 { b = t + h * f } else { t = b - h * f }
        } else {
            if s.x > 0 { r = q.x } else if s.x < 0 { l = q.x }
            if s.y > 0 { b = q.y } else if s.y < 0 { t = q.y }
        }
        m.center = center + CGPoint(x: (l + r) / 2, y: (t + b) / 2).turned(angle)
        m.size = CGSize(width: max(Self.leastSide, abs(r - l)), height: max(Self.leastSide, abs(b - t)))
        return m
    }

    /// A freehand line stretched from a handle of its rectangle.
    func freehandStretched(_ handle: Handle, to p: CGPoint, keepsShape: Bool) -> Mark {
        let e = CGRect(around: points), s = handle.signs
        let fixed = CGPoint(x: e.midX - s.x * e.width / 2, y: e.midY - s.y * e.height / 2)
        var kx: CGFloat = 1, ky: CGFloat = 1
        if s.x != 0, e.width > 0 { kx = (p.x - fixed.x) / (s.x * e.width) }
        if s.y != 0, e.height > 0 { ky = (p.y - fixed.y) / (s.y * e.height) }
        if keepsShape, s.x != 0, s.y != 0 {
            let k = max(abs(kx), abs(ky))
            kx = kx < 0 ? -k : k
            ky = ky < 0 ? -k : k
        }
        var m = self
        m.points = points.map { CGPoint(x: fixed.x + ($0.x - fixed.x) * kx, y: fixed.y + ($0.y - fixed.y) * ky) }
        return m
    }

    /// An arrow closer than this to a straight line, as a share of its length, is straight.
    static let straight: CGFloat = 0.04

    func bent(to p: CGPoint) -> Mark {
        var m = self
        let length = points[0].distance(to: points[1])
        m.bend = p.distance(toSegment: points[0], points[1]) < Self.straight * length ? nil : p
        return m
    }

    /// A line with an end moved: its curve turns and grows with it.
    func withEnd(_ handle: Handle, at q: CGPoint) -> Mark {
        var m = self
        let moved = handle == .start ? 0 : 1, fixed = points[1 - moved], was = points[moved]
        if let bend = bend {
            let u = was - fixed, v = q - fixed, n = max(u.x * u.x + u.y * u.y, 1e-18)
            let c = (u.x * v.x + u.y * v.y) / n, s = (u.x * v.y - u.y * v.x) / n, d = bend - fixed
            m.bend = fixed + CGPoint(x: d.x * c - d.y * s, y: d.x * s + d.y * c)
        }
        m.points[moved] = q
        return m
    }
}
