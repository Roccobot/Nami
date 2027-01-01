import Foundation
import CoreGraphics
import CoreText

/// Draws the marks. The screen and the file use this same code.
final class Painter {
    let photo: Photo
    let pictures: Pictures
    /// The blurred areas keep more than 8 bits.
    let isDeep: Bool
    /// The marks that change from a drawing to the next: what does not is kept as images under the blurred areas.
    var active = Set<UUID>()

    init(photo: Photo, pictures: Pictures, isDeep: Bool = false) {
        self.photo = photo; self.pictures = pictures; self.isDeep = isDeep
    }

    private var frame: CGRect { CGRect(origin: .zero, size: photo.frame) }

    /// Draws the marks with the place `range` in the list, from the lowest. `hiding` is the one whose words
    /// are being typed, which are then seen in the field and not here. Without `hasGlass` the blurred areas
    /// are left out, and only what they have on them is drawn.
    func draw(_ marks: [Mark], _ range: Range<Int>? = nil, on canvas: Canvas, hiding: UUID? = nil, hasGlass: Bool = true) {
        let range = range ?? marks.indices, seen = range.filter { isSeen(marks[$0], in: canvas.region) }
        // The blurred areas are made first: on a file they look at the pixels that are about to be drawn on.
        var patches: [Int: Patch] = [:]
        for i in seen where hasGlass && marks[i].kind.isGlass { patches[i] = patch(i, of: marks, target: canvas.scale) }
        let c = canvas.context
        c.saveGState()
        c.clip(to: frame)
        for i in seen {
            c.saveGState()
            draw(marks[i], patch: patches[i], on: c, scale: canvas.scale, hiding: hiding)
            c.restoreGState()
        }
        c.restoreGState()
    }

    private func isSeen(_ m: Mark, in region: CGRect) -> Bool { !m.isHidden && m.paintExtent.intersects(region) }

    func drawPhoto(on canvas: Canvas) {
        canvas.context.put(photo.pyramid.level(side: canvas.scale), in: frame)
    }

    // MARK: Blurred areas

    struct Patch {
        let image: CGImage
        let region: CGRect
    }

    private struct PatchKey: Hashable { let id: UUID; let scale: CGFloat }
    private struct Kept { let mark: Mark; let under: [Mark]; let patch: Patch }
    private var kept: [PatchKey: Kept] = [:]

    /// What a blurred area looks at.
    private func reach(_ m: Mark) -> CGRect { m.extent.insetBy(dx: -3 * m.sigma, dy: -3 * m.sigma).intersection(frame) }

    /// The marks that can change what is seen through the mark at `index`.
    func under(_ index: Int, of marks: [Mark]) -> [Mark] {
        var areas = [reach(marks[index])], list: [Mark] = []
        for m in marks[..<index].reversed() where !m.isHidden {
            let e = m.paintExtent
            guard areas.contains(where: { $0.intersects(e) }) else { continue }
            list.append(m)
            if m.kind.isGlass { areas.append(reach(m)) }
        }
        return list.reversed()
    }

    private func patch(_ index: Int, of marks: [Mark], target: CGFloat) -> Patch? {
        let m = marks[index], region = reach(m)
        guard !region.isEmpty, region.width > 0, region.height > 0 else { return nil }
        let scale = Blur.scale(sigma: m.sigma, target: target), key = PatchKey(id: m.id, scale: scale), under = self.under(index, of: marks)
        if let k = kept[key], k.mark.hasSameGlass(as: m), k.under == under { return k.patch }
        let image = Blur.image(region: region, scale: scale, sigma: m.sigma, space: photo.space, deep: isDeep) { canvas in
            drawUnder(under, key, on: canvas)
        }
        guard let image = image else { return nil }
        let patch = Patch(image: image, region: region)
        if kept.count > 80 { kept.removeAll() }
        kept[key] = Kept(mark: m, under: under, patch: patch)
        return patch
    }

    /// A blurred area as an image of its own, for whoever can enlarge it better than this.
    func glass(_ index: Int, of marks: [Mark], target: CGFloat) -> Scene.Sheet? {
        patch(index, of: marks, target: target).map { Scene.Sheet(image: $0.image, rect: $0.region, outline: outline(marks[index])) }
    }

    private func outline(_ m: Mark) -> CGPath { rounded(m.size, m.cornerRadius).placed(as: m) }

    private struct RunKey: Hashable { let patch: PatchKey; let place: Int }
    private struct Run { let region: CGRect; let marks: [Mark]; let image: CGImage }
    private var runs: [RunKey: Run] = [:]

    /// What a blurred area looks at, before the blur.
    private func drawUnder(_ marks: [Mark], _ key: PatchKey, on canvas: Canvas) {
        guard marks.contains(where: { active.contains($0.id) }) else {
            drawPhoto(on: canvas)
            return draw(marks, on: canvas)
        }
        var from = 0, place = 0
        func still(_ to: Int) {
            defer { place += 1 }
            guard from < to || place == 0 else { return }
            let list = Array(marks[from..<to]), key = RunKey(patch: key, place: place)
            if let run = runs[key], run.region == canvas.region, run.marks == list { return copy(run.image, on: canvas) }
            let c = canvas.context
            guard let own = Canvas(region: canvas.region, width: c.width, height: c.height, space: photo.space) else { return draw(list, on: canvas) }
            if place == 0 { drawPhoto(on: own) }
            draw(list, on: own)
            guard let image = own.context.makeImage() else { return }
            if runs.count > 80 { runs.removeAll() }
            runs[key] = Run(region: canvas.region, marks: list, image: image)
            copy(image, on: canvas)
        }
        for (i, m) in marks.enumerated() where active.contains(m.id) || m.kind.isGlass {
            still(i)
            draw(marks, i..<i + 1, on: canvas)
            from = i + 1
        }
        still(marks.count)
    }

    /// Lays an image with the same pixels as the canvas.
    private func copy(_ image: CGImage, on canvas: Canvas) {
        canvas.context.saveGState()
        canvas.context.interpolationQuality = .none
        canvas.context.put(image, in: canvas.region)
        canvas.context.restoreGState()
    }

    private func glass(_ m: Mark, _ patch: Patch?, on c: CGContext) {
        guard let patch = patch else { return }
        c.saveGState()
        c.addPath(outline(m))
        c.clip()
        // Under a picture with holes the blur takes the place of what is there, holes included.
        if photo.hasAlpha { c.setBlendMode(.copy) }
        // Nothing in a blurred image is finer than some of its pixels: a plain enlargement is enough.
        c.interpolationQuality = .low
        c.put(patch.image, in: patch.region)
        c.restoreGState()
    }

    // MARK: Marks

    private func rounded(_ size: CGSize, _ radius: CGFloat) -> CGPath {
        let w = max(size.width, 0), h = max(size.height, 0), r = max(0, min(radius, w / 2, h / 2))
        return CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }

    private func line(_ look: Look, on c: CGContext, phase: CGFloat? = 0) {
        c.setStrokeColor(look.line.color(alpha: look.alpha))
        c.setLineWidth(look.width)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        if look.isDashed, let phase = phase { c.setLineDash(phase: phase, lengths: dashes(look.width)) } else { c.setLineDash(phase: 0, lengths: []) }
    }

    private func draw(_ m: Mark, patch: Patch?, on c: CGContext, scale: CGFloat, hiding: UUID?) {
        let look = m.look
        switch m.kind {
        case .freehand:
            guard let first = m.points.first else { return }
            guard m.points.contains(where: { $0 != first }) else {
                c.setFillColor(look.line.color(alpha: look.alpha))
                return c.fillEllipse(in: CGRect(around: [first], spread: look.width / 2))
            }
            line(look, on: c)
            c.addPath(Self.smooth(m.points))
            c.strokePath()
        case .line:
            line(look, on: c)
            c.addLines(between: m.shaft)
            c.strokePath()
        case .arrow:
            let shaft = m.shaft
            guard shaft.count > 1, shaft.first != shaft.last else { return }
            let head = Head(shaft: shaft, width: look.width), cut = look.isDashed ? Shaft.cut(shaft, at: head.solid) : (shaft, nil, .zero)
            // The head and the solid part are one line, and the dashes start after a space: where the
            // strokes meet the color is not laid twice.
            line(look, on: c, phase: nil)
            c.addLines(between: cut.near)
            c.addLines(between: head.points)
            c.strokePath()
            if let far = cut.far {
                line(look, on: c, phase: dashes(look.width)[0])
                c.addLines(between: far)
                c.strokePath()
            }
        case .panel, .pill:
            glass(m, patch, on: c)
            c.place(as: m)
            m.kind == .pill ? pill(m, on: c) : panel(m, on: c)
            if hiding != m.id { words(m, on: c) }
        case .rectangle, .ellipse:
            c.place(as: m)
            let box = CGRect(x: -m.size.width / 2, y: -m.size.height / 2, width: m.size.width, height: m.size.height)
            let shape = m.kind == .ellipse ? CGPath(ellipseIn: box, transform: nil) : rounded(m.size, m.cornerRadius)
            if let fill = look.fill {
                c.setFillColor(fill.lit(look.fillLight).color(alpha: look.fillAlpha))
                c.addPath(shape)
                c.fillPath()
            }
            line(look, on: c)
            c.addPath(shape)
            c.strokePath()
            if hiding != m.id { words(m, on: c) }
        case .text:
            guard !m.words.isEmpty, let l = m.lettering else { return }
            c.place(as: m)
            if look.hasGround {
                c.saveGState()
                // Shadows are measured in the pixels of the context, whose y goes up.
                let s = look.size * scale
                c.setShadow(offset: CGSize(width: 0, height: -0.06 * s), blur: 0.24 * s, color: Ink.black.color(alpha: 0.25))
                c.setFillColor(look.ground.color())
                c.addPath(Strips.path(l, alignment: look.alignment, block: m.block))
                c.fillPath()
                c.restoreGState()
            }
            if hiding != m.id { letters(l, look, ink: look.lettering ?? .white, block: m.block, on: c) }
        case .image:
            c.place(as: m)
            picture(m, on: c, scale: scale)
        }
    }

    /// A line through the points of the pointer, without their corners.
    private static func smooth(_ p: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.move(to: p[0])
        for i in 1..<max(p.count - 1, 1) where p.count > 2 { path.addQuadCurve(to: p[i].middle(p[i + 1]), control: p[i]) }
        path.addLine(to: p[p.count - 1])
        return path
    }

    private func panel(_ m: Mark, on c: CGContext) {
        guard let tint = m.look.tint else { return }
        c.setFillColor(tint.color(alpha: 0.2))
        c.addPath(rounded(m.size, m.cornerRadius))
        c.fillPath()
    }

    private func pill(_ m: Mark, on c: CGContext) {
        let t = 0.005 * max(m.size.width, m.size.height), r = m.cornerRadius, w = m.size.width, h = m.size.height
        c.setFillColor((m.look.tint ?? Palette.pills[0]).color(alpha: 0.8))
        c.addPath(rounded(m.size, r))
        c.fillPath()
        c.setLineWidth(t)
        c.setStrokeColor(Ink(0xFFFEFA).color(alpha: 0.9))
        c.addPath(rounded(CGSize(width: w - 3 * t, height: h - 3 * t), r - 1.5 * t))
        c.strokePath()
        c.setStrokeColor(Ink(0x373737).color(alpha: 0.9))
        c.addPath(rounded(CGSize(width: w - t, height: h - t), r - t / 2))
        c.strokePath()
    }

    // MARK: Words

    /// What is behind the words of a shape.
    func ground(_ m: Mark) -> Ink {
        let under = photo.tones.average(in: m.extent)
        switch m.kind {
        case .pill: return (m.look.tint ?? Palette.pills[0]).over(under, alpha: 0.8)
        case .panel: return m.look.tint?.over(under, alpha: 0.2) ?? under
        case .rectangle, .ellipse: return m.look.fill.map { $0.lit(m.look.fillLight).over(under, alpha: m.look.fillAlpha) } ?? under
        default: return under
        }
    }

    /// The color of the words: the one chosen or, in a shape, that of its line, lighter or darker as it takes.
    func wordsInk(_ m: Mark) -> Ink { m.look.lettering ?? m.look.line.readable(on: ground(m)) }

    private func words(_ m: Mark, on c: CGContext) {
        guard let l = m.lettering else { return }
        letters(l, m.look, ink: wordsInk(m), block: max(m.wordsRoom.width, 0), on: c)
    }

    private func letters(_ l: Lettering, _ look: Look, ink: Ink, block: CGFloat, on c: CGContext) {
        // Where the letters are drawn in two goes, their opacity is that of the whole.
        let isGroup = look.lettersAlpha < 1 && (l.needsBold || look.isStruck)
        c.saveGState()
        defer { c.restoreGState() }
        if isGroup {
            c.setAlpha(look.lettersAlpha)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        let color = ink.color(alpha: isGroup ? 1 : look.lettersAlpha), k = 1 / Lettering.board
        c.setFillColor(color)
        c.setStrokeColor(color)
        c.setLineDash(phase: 0, lengths: [])
        c.setLineJoin(.round)
        c.setTextDrawingMode(l.needsBold ? .fillStroke : .fill)
        for (i, line) in l.lines.enumerated() where line.width > 0 {
            c.saveGState()
            c.translateBy(x: l.start(i, look.alignment, block: block), y: l.baseline(i))
            c.scaleBy(x: k, y: -k)
            c.setLineWidth(0.035 * l.size / k)
            c.textMatrix = .identity
            c.textPosition = .zero
            CTLineDraw(line.line, c)
            if look.isStruck {
                let thick = max(CTFontGetUnderlineThickness(l.font), 0.06 * l.size / k)
                c.fill(CGRect(x: 0, y: l.core / 2 / k - thick / 2, width: line.width / k, height: thick))
            }
            c.restoreGState()
        }
        if isGroup { c.endTransparencyLayer() }
    }

    // MARK: Images

    private func picture(_ m: Mark, on c: CGContext, scale: CGFloat) {
        guard let id = m.picture, let pyramid = pictures[id], m.crop.width > 0, m.crop.height > 0 else { return }
        let look = m.look, box = CGRect(x: -m.size.width / 2, y: -m.size.height / 2, width: m.size.width, height: m.size.height)
        let whole = CGSize(width: box.width / m.crop.width, height: box.height / m.crop.height)
        let place = CGRect(x: box.minX - m.crop.minX * whole.width, y: box.minY - m.crop.minY * whole.height, width: whole.width, height: whole.height)
        let image = pyramid.level(side: max(whole.width, whole.height) * scale), w = look.width
        let all = box.insetBy(dx: -2 * m.stroke, dy: -2 * m.stroke)
        c.setAlpha(look.alpha)
        c.beginTransparencyLayer(in: all, auxiliaryInfo: nil)
        if look.hasEdge {
            c.setStrokeColor(look.line.color())
            // The ends of the dashes are square, like the corners: with the same rhythm as the other lines.
            if look.isDashed { c.setLineDash(phase: 0, lengths: [3 * w, 2.2 * w]) }
            if let outline = pictures.outline(id, crop: m.crop) {
                var t = CGAffineTransform(translationX: box.minX, y: box.minY).scaledBy(x: box.width, y: box.height)
                let path = outline.copy(using: &t) ?? outline
                c.setLineJoin(.round)
                c.setLineWidth(2 * w)
                c.addPath(path)
                c.strokePath()
                // Only the half outside stays. A hair of it goes under the edge of the image, so that
                // nothing is seen between them.
                c.setBlendMode(.clear)
                c.addPath(path)
                c.fillPath()
                c.setBlendMode(.normal)
                c.setLineWidth(min(1.5 / scale, 2 * w))
                c.addPath(path)
                c.strokePath()
            } else {
                c.setLineWidth(w)
                c.stroke(box.insetBy(dx: -w / 2, dy: -w / 2))
            }
        }
        c.saveGState()
        c.clip(to: box)
        if let tint = look.tint {
            c.beginTransparencyLayer(in: box, auxiliaryInfo: nil)
            c.put(image, in: place)
            c.setBlendMode(.sourceAtop)
            c.setFillColor(tint.color(alpha: look.tintAlpha))
            c.fill(box)
            c.endTransparencyLayer()
        } else {
            c.put(image, in: place)
        }
        c.restoreGState()
        c.endTransparencyLayer()
    }
}

extension CGContext {
    /// Brings the origin to the center of a box, with its sides along the axes.
    func place(as m: Mark) {
        translateBy(x: m.center.x, y: m.center.y)
        rotate(by: m.angle * .pi / 180)
    }
}

extension CGPath {
    func placed(as m: Mark) -> CGPath {
        var t = CGAffineTransform(translationX: m.center.x, y: m.center.y).rotated(by: m.angle * .pi / 180)
        return copy(using: &t) ?? self
    }
}

extension Mark {
    /// What is blurred by the two marks is the same, whatever they have on it.
    func hasSameGlass(as m: Mark) -> Bool {
        kind == m.kind && center == m.center && size == m.size && angle == m.angle && (kind != .panel || look.blur == m.look.blur)
    }

    /// How far `m` is, when it is this same mark moved.
    func displacement(to m: Mark) -> CGPoint? {
        var a = self
        let d: CGPoint
        if kind.isBox {
            d = m.center - center
            a.center = m.center
        } else {
            guard let p = points.first, let q = m.points.first, points.count == m.points.count, (bend == nil) == (m.bend == nil) else { return nil }
            d = q - p
            func isSame(_ u: CGPoint, _ v: CGPoint) -> Bool { abs(u.x + d.x - v.x) < 1e-9 && abs(u.y + d.y - v.y) < 1e-9 }
            guard zip(points, m.points).allSatisfy(isSame), bend.map({ isSame($0, m.bend!) }) ?? true else { return nil }
            a.points = m.points
            a.bend = m.bend
        }
        return a == m ? d : nil
    }
}
