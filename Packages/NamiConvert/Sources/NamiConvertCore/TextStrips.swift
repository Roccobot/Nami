import CoreGraphics

/// The ground behind the lines of a text: a strip for each line, all joined in one shape with every
/// corner rounded. The measures are in the units of the text, with the origin at the top left.
public enum TextStrips {
    /// A strip.
    public struct Row: Equatable, Sendable {
        public var left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat
        public init(left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) {
            self.left = left; self.right = right; self.top = top; self.bottom = bottom
        }
    }

    /// In sizes of the letters: the space at the sides of a line, the one over the first and below the
    /// last, and the radius of the corners.
    public static let pad: CGFloat = 0.35, over: CGFloat = 0.06, radius: CGFloat = 0.3
    /// Lines whose ends are this close get the same end: a step smaller than its corners looks like a mistake.
    private static let close: CGFloat = 0.08

    /// Strips that touch, one below the other, with the ends that are close made even.
    public static func even(_ group: [Row], size: CGFloat) -> [Row] {
        guard !group.isEmpty else { return group }
        var g = group
        let near = close * size
        for _ in g.indices {
            let was = g
            for i in g.indices.dropLast() {
                if abs(g[i].left - g[i + 1].left) < near { let v = min(g[i].left, g[i + 1].left); g[i].left = v; g[i + 1].left = v }
                if abs(g[i].right - g[i + 1].right) < near { let v = max(g[i].right, g[i + 1].right); g[i].right = v; g[i + 1].right = v }
            }
            if g == was { break }
        }
        g[0].top -= over * size
        g[g.count - 1].bottom += over * size
        return g
    }

    /// The outline of groups of strips that touch.
    public static func path(_ groups: [[Row]], size: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for g in groups {
            guard let first = g.first, let last = g.last else { continue }
            var corners = [CGPoint(x: first.left, y: first.top), CGPoint(x: first.right, y: first.top)]
            for (a, b) in zip(g, g.dropFirst()) where a.right != b.right {
                corners += [CGPoint(x: a.right, y: a.bottom), CGPoint(x: b.right, y: a.bottom)]
            }
            corners += [CGPoint(x: last.right, y: last.bottom), CGPoint(x: last.left, y: last.bottom)]
            for (b, a) in zip(g.dropFirst(), g).reversed() where a.left != b.left {
                corners += [CGPoint(x: b.left, y: a.bottom), CGPoint(x: a.left, y: a.bottom)]
            }
            let n = corners.count
            func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
            path.move(to: CGPoint(x: (corners[n - 1].x + corners[0].x) / 2, y: (corners[n - 1].y + corners[0].y) / 2))
            for i in 0..<n {
                let p = corners[i], before = corners[(i + n - 1) % n], after = corners[(i + 1) % n]
                path.addArc(tangent1End: p, tangent2End: after, radius: min(radius * size, distance(p, before) / 2, distance(p, after) / 2))
            }
            path.closeSubpath()
        }
        return path
    }
}
