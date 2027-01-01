import Foundation
import CoreGraphics

/// A line on the screen that shows what a mark has caught.
public struct Guide: Equatable, Sendable {
    public enum Axis: Sendable { case vertical, horizontal }
    public let axis: Axis
    /// The x of a vertical line, the y of a horizontal one.
    public let position: CGFloat
}

/// Where a mark being moved or drawn comes to rest: on the edges and the middle of the picture and of
/// the other marks.
struct Snapper {
    /// How close is close enough, in points of the screen.
    static let reach: CGFloat = 8
    /// A line this close to horizontal or vertical is, in degrees.
    static let axisDegrees: CGFloat = 5

    /// Size of the picture, as shares of its longest side.
    let frame: CGSize
    /// The rectangles of the other marks that are seen.
    let others: [CGRect]
    /// `reach` on the picture.
    let distance: CGFloat
    private(set) var guides: [Guide] = []

    init(frame: CGSize, others: [CGRect], scale: CGFloat) {
        self.frame = frame; self.others = others
        distance = Self.reach / max(scale, 1e-9)
    }

    private struct Hit { var delta: CGFloat; var at: CGFloat }

    /// The closest of the lines to one of the values. The lines of the picture come first, and another one
    /// wins only when it is closer.
    private func closest(_ pairs: [(value: CGFloat, lines: [CGFloat])]) -> Hit? {
        var hit: Hit?
        for (value, lines) in pairs {
            for line in lines {
                let d = line - value
                guard abs(d) <= distance else { continue }
                if hit == nil || abs(d) < abs(hit!.delta) - distance * 0.001 { hit = Hit(delta: d, at: line) }
            }
        }
        return hit
    }

    private func edges(_ axis: Guide.Axis) -> (own: [CGFloat], others: [CGFloat]) {
        axis == .vertical ? ([0, frame.width], others.flatMap { [$0.minX, $0.maxX] }) : ([0, frame.height], others.flatMap { [$0.minY, $0.maxY] })
    }

    private func middles(_ axis: Guide.Axis) -> (own: [CGFloat], others: [CGFloat]) {
        axis == .vertical ? ([frame.width / 2], others.map(\.midX)) : ([frame.height / 2], others.map(\.midY))
    }

    /// How much a rectangle that is being moved still has to move.
    mutating func rest(_ box: CGRect) -> CGPoint {
        func along(_ axis: Guide.Axis, _ low: CGFloat, _ high: CGFloat, _ mid: CGFloat) -> CGFloat {
            let e = edges(axis), m = middles(axis)
            guard let hit = closest([(low, e.own), (high, e.own), (mid, m.own), (low, e.others), (high, e.others), (mid, m.others)]) else { return 0 }
            guides.append(Guide(axis: axis, position: hit.at))
            return hit.delta
        }
        return CGPoint(x: along(.vertical, box.minX, box.maxX, box.midX), y: along(.horizontal, box.minY, box.maxY, box.midY))
    }

    /// An edge that is being moved. `sign` is the side of the mark it is on, and `half` half of its line,
    /// which goes beyond the edge.
    mutating func edge(_ axis: Guide.Axis, _ value: CGFloat, sign: CGFloat, half: CGFloat) -> CGFloat {
        let e = edges(axis), outer = value + sign * half
        guard let hit = closest([(outer, e.own), (outer, e.others)]) else { return value }
        guides.append(Guide(axis: axis, position: hit.at))
        return value + hit.delta
    }

    /// The end of a line that starts at `from`.
    mutating func end(_ to: CGPoint, from: CGPoint, half: CGFloat) -> CGPoint {
        var p = to
        let d = to - from, degrees = atan2(d.y, d.x) * 180 / .pi
        let isOnAxis = abs(degrees - (degrees / 90).rounded() * 90) <= Self.axisDegrees && (d.x != 0 || d.y != 0)
        let isFlat = isOnAxis && abs(d.x) > abs(d.y), isUpright = isOnAxis && !isFlat
        if isFlat {
            p.y = from.y
            guides.append(Guide(axis: .horizontal, position: p.y))
        } else {
            p.y = edge(.horizontal, p.y, sign: d.y < 0 ? -1 : 1, half: half)
        }
        if isUpright {
            p.x = from.x
            guides.append(Guide(axis: .vertical, position: p.x))
        } else {
            p.x = edge(.vertical, p.x, sign: d.x < 0 ? -1 : 1, half: half)
        }
        return p
    }

    /// The end of a line kept at a multiple of 45 degrees.
    static func octant(_ to: CGPoint, from: CGPoint) -> CGPoint {
        let d = to - from, r = (atan2(d.y, d.x) / (.pi / 4)).rounded() * .pi / 4, length = hypot(d.x, d.y)
        return CGPoint(x: from.x + length * cos(r), y: from.y + length * sin(r))
    }

    /// An angle while a mark turns: it catches the multiples of 45 degrees.
    static func turn(_ degrees: CGFloat, steps: Bool, isFree: Bool) -> CGFloat {
        let near = (degrees / 45).rounded() * 45
        let result = steps ? (degrees / 15).rounded() * 15 : !isFree && abs(degrees - near) <= 5 ? near : degrees
        return wrappedDegrees(result)
    }
}

/// How the marks chosen line up.
public enum Edge: CaseIterable, Sendable {
    case left, middle, right, top, center, bottom

    var isAcross: Bool { self == .left || self == .middle || self == .right }

    /// How much each rectangle moves: one lines up with the picture, more with each other.
    func moves(_ boxes: [CGRect], frame: CGSize) -> [CGPoint] {
        guard let first = boxes.first else { return [] }
        let area = boxes.count > 1 ? boxes.dropFirst().reduce(first) { $0.union($1) } : CGRect(origin: .zero, size: frame)
        return boxes.map { b in
            switch self {
            case .left: return CGPoint(x: area.minX - b.minX, y: 0)
            case .middle: return CGPoint(x: area.midX - b.midX, y: 0)
            case .right: return CGPoint(x: area.maxX - b.maxX, y: 0)
            case .top: return CGPoint(x: 0, y: area.minY - b.minY)
            case .center: return CGPoint(x: 0, y: area.midY - b.midY)
            case .bottom: return CGPoint(x: 0, y: area.maxY - b.maxY)
            }
        }
    }
}
