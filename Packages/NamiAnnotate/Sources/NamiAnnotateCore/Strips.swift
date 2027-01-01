import Foundation
import CoreGraphics

/// The ground behind the lines of a text: a strip for each, joined in one shape with every corner rounded.
enum Strips {
    /// Radius of the corners, and how far the shape goes beyond the first and the last line, in sizes of the letters.
    private static let radius: CGFloat = 0.3
    private static let over: CGFloat = 0.06
    /// Lines whose ends are this close get the same end.
    private static let close: CGFloat = 0.08

    struct Row: Equatable { var left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat }

    /// The strips of the lines with words, in groups that touch.
    static func rows(_ l: Lettering, alignment: Look.Alignment, block: CGFloat) -> [[Row]] {
        var groups: [[Row]] = [], isOpen = false
        let pad = Lettering.pad * l.size
        for (i, line) in l.lines.enumerated() {
            guard line.width > 0 else { isOpen = false; continue }
            let x = l.start(i, alignment, block: block), y = (CGFloat(i) - CGFloat(l.lines.count) / 2) * l.step
            let row = Row(left: x - pad, right: x + line.width + pad, top: y, bottom: y + l.step)
            if isOpen { groups[groups.count - 1].append(row) } else { groups.append([row]) }
            isOpen = true
        }
        return groups.map { group in
            var g = group
            let near = close * l.size
            for _ in g.indices {
                let was = g
                for i in g.indices.dropLast() {
                    if abs(g[i].left - g[i + 1].left) < near { let v = min(g[i].left, g[i + 1].left); g[i].left = v; g[i + 1].left = v }
                    if abs(g[i].right - g[i + 1].right) < near { let v = max(g[i].right, g[i + 1].right); g[i].right = v; g[i + 1].right = v }
                }
                if g == was { break }
            }
            g[0].top -= over * l.size
            g[g.count - 1].bottom += over * l.size
            return g
        }
    }

    static func path(_ l: Lettering, alignment: Look.Alignment, block: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for g in rows(l, alignment: alignment, block: block) {
            var corners = [CGPoint(x: g[0].left, y: g[0].top), CGPoint(x: g[0].right, y: g[0].top)]
            for (a, b) in zip(g, g.dropFirst()) where a.right != b.right {
                corners += [CGPoint(x: a.right, y: a.bottom), CGPoint(x: b.right, y: a.bottom)]
            }
            corners += [CGPoint(x: g.last!.right, y: g.last!.bottom), CGPoint(x: g.last!.left, y: g.last!.bottom)]
            for (b, a) in zip(g.dropFirst(), g).reversed() where a.left != b.left {
                corners += [CGPoint(x: b.left, y: a.bottom), CGPoint(x: a.left, y: a.bottom)]
            }
            let n = corners.count
            path.move(to: corners[n - 1].middle(corners[0]))
            for i in 0..<n {
                let p = corners[i], before = corners[(i + n - 1) % n], after = corners[(i + 1) % n]
                path.addArc(tangent1End: p, tangent2End: after, radius: min(radius * l.size, p.distance(to: before) / 2, p.distance(to: after) / 2))
            }
            path.closeSubpath()
        }
        return path
    }
}
