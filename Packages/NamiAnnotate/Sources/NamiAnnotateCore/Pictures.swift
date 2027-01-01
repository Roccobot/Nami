import Foundation
import CoreGraphics

/// The images laid over the picture, shared by the marks that show them.
public final class Pictures {
    private var known: [UUID: Pyramid] = [:]
    private struct OutlineKey: Hashable { let id: UUID; let x: CGFloat; let y: CGFloat; let w: CGFloat; let h: CGFloat }
    private var outlines: [OutlineKey: CGPath] = [:]
    private let lock = NSLock()

    public init() {}

    public func add(_ image: CGImage, id: UUID = UUID()) -> UUID {
        let pyramid = Pyramid(image)
        lock.lock(); defer { lock.unlock() }
        known[id] = pyramid
        return id
    }

    public subscript(id: UUID?) -> Pyramid? {
        guard let id = id else { return nil }
        lock.lock(); defer { lock.unlock() }
        return known[id]
    }

    /// The outline of what is seen of an image, in shares of the part of it that is not cropped. Nil when it
    /// is the rectangle itself.
    func outline(_ id: UUID, crop: CGRect) -> CGPath? {
        guard let pyramid = self[id], pyramid.hasAlpha else { return nil }
        let key = OutlineKey(id: id, x: crop.minX, y: crop.minY, w: crop.width, h: crop.height)
        lock.lock()
        let found = outlines[key]
        lock.unlock()
        if let found = found { return found }
        let path = Outline.path(pyramid.image, crop: crop)
        lock.lock(); defer { lock.unlock() }
        if outlines.count > 60 { outlines.removeAll() }
        outlines[key] = path
        return path
    }
}

/// The line around the pixels of an image that are seen, from its transparency.
enum Outline {
    private static let side = 1000

    static func path(_ image: CGImage, crop: CGRect) -> CGPath {
        let seen = CGSize(width: crop.width * CGFloat(image.width), height: crop.height * CGFloat(image.height))
        let k = min(1, CGFloat(side) / max(seen.width, seen.height, 1))
        let w = max(1, Int((seen.width * k).rounded())), h = max(1, Int((seen.height * k).rounded()))
        // A border of empty pixels closes every line.
        let wide = w + 2, tall = h + 2
        var alpha = [UInt8](repeating: 0, count: wide * tall)
        alpha.withUnsafeMutableBytes { p in
            guard let c = CGContext(data: p.baseAddress, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return }
            c.clip(to: CGRect(x: 1, y: 1, width: w, height: h))
            c.interpolationQuality = .medium
            let whole = CGSize(width: CGFloat(w) / crop.width, height: CGFloat(h) / crop.height)
            c.draw(image, in: CGRect(x: 1 - crop.minX * whole.width, y: 1 - (1 - crop.maxY) * whole.height, width: whole.width, height: whole.height))
        }
        return path(alpha, wide: wide, tall: tall, sides: CGSize(width: w, height: h))
    }

    /// Marching squares at half transparency. The corners of the squares are the centers of the pixels.
    private static func path(_ a: [UInt8], wide: Int, tall: Int, sides: CGSize) -> CGPath {
        let level = 127.5
        // Each crossing is on a side between two pixels: across (even numbers) or down (odd ones).
        var next: [Int: Int] = [:]
        func at(_ x: Int, _ y: Int) -> Double { Double(a[y * wide + x]) }
        func across(_ x: Int, _ y: Int) -> Int { (y * wide + x) * 2 }
        func down(_ x: Int, _ y: Int) -> Int { (y * wide + x) * 2 + 1 }
        for y in 0..<tall - 1 {
            for x in 0..<wide - 1 {
                let tl = at(x, y) > level, tr = at(x + 1, y) > level, br = at(x + 1, y + 1) > level, bl = at(x, y + 1) > level
                if tl == tr, tr == br, br == bl { continue }
                let top = across(x, y), right = down(x + 1, y), bottom = across(x, y + 1), left = down(x, y)
                // What is seen stays on the right of the line.
                switch (tl, tr, br, bl) {
                case (true, false, false, false): next[top] = left
                case (false, true, false, false): next[right] = top
                case (false, false, true, false): next[bottom] = right
                case (false, false, false, true): next[left] = bottom
                case (true, true, false, false): next[right] = left
                case (false, true, true, false): next[bottom] = top
                case (false, false, true, true): next[left] = right
                case (true, false, false, true): next[top] = bottom
                case (false, true, true, true): next[left] = top
                case (true, false, true, true): next[top] = right
                case (true, true, false, true): next[right] = bottom
                case (true, true, true, false): next[bottom] = left
                case (true, false, true, false): next[top] = left; next[bottom] = right
                default: next[right] = top; next[left] = bottom
                }
            }
        }
        func place(_ e: Int) -> CGPoint {
            let i = e / 2, x = i % wide, y = i / wide, isDown = e % 2 == 1
            let p = at(x, y), q = isDown ? at(x, y + 1) : at(x + 1, y), t = CGFloat((level - p) / (q - p))
            return CGPoint(x: CGFloat(x) - 0.5 + (isDown ? 0 : t), y: CGFloat(y) - 0.5 + (isDown ? t : 0))
        }
        let path = CGMutablePath()
        for start in next.keys.sorted() where next[start] != nil {
            var points: [CGPoint] = [], e = start
            while let n = next.removeValue(forKey: e) {
                points.append(place(e))
                e = n
            }
            let box = CGRect(around: points)
            // Specks, and the grain of a soft edge, have no line.
            guard points.count > 3, box.width * box.height > 12 else { continue }
            path.addLines(between: thinned(points).map { CGPoint(x: $0.x / sides.width, y: $0.y / sides.height) })
            path.closeSubpath()
        }
        return path
    }

    /// The same line with fewer points: those less than a fifth of a pixel away from it are left out.
    private static func thinned(_ p: [CGPoint]) -> [CGPoint] {
        var keep = [Bool](repeating: false, count: p.count), stack = [(0, p.count / 2), (p.count / 2, p.count - 1)]
        keep[0] = true; keep[p.count / 2] = true; keep[p.count - 1] = true
        while let (a, b) = stack.popLast() {
            guard b > a + 1 else { continue }
            var far: CGFloat = 0.2, at = -1
            for i in a + 1..<b {
                let d = p[i].distance(toSegment: p[a], p[b])
                if d > far { far = d; at = i }
            }
            if at > 0 { keep[at] = true; stack.append((a, at)); stack.append((at, b)) }
        }
        return zip(p, keep).filter(\.1).map(\.0)
    }
}
