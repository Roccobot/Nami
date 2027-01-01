import Foundation
import CoreGraphics
import NamiConvertCore

/// The part of the picture that is on the screen.
public struct Viewport: Equatable {
    /// Pixels for a unit, the longest side of the picture.
    public var scale: CGFloat
    /// What is seen, in units.
    public var region: CGRect

    public init(scale: CGFloat, region: CGRect) { self.scale = scale; self.region = region }
}

/// The marks as images to lay over the picture. While some marks move, only they and the blurred areas
/// above them are made again: the others stay in images of their own.
public final class Scene {
    public struct Sheet {
        public let image: CGImage
        /// Its place, in units: whole pixels, except for a blurred area.
        public let rect: CGRect
        /// A blurred area is a small image to enlarge, seen only inside this line, in units. What it has
        /// on it is in the next sheet, which stays as it is while something moves below.
        public var outline: CGPath?
    }

    public struct Result {
        public let sheets: [Sheet]
        /// The first sheet has the picture too, which is not to be shown below it.
        public let hasPhoto: Bool
    }

    private enum Content: Equatable {
        case run([Mark], UUID?)
        case one(Mark, Ink?, Bool)
        case all([Mark], UUID?)
    }

    private struct Kept {
        /// What was drawn, and where: the sheet of a mark that has moved since is this one, in another place.
        let content: Content
        let drawn: Sheet
        let sheet: Sheet
        /// Nothing of the mark is out of the sheet.
        let isWhole: Bool
    }

    private let painter: Painter
    private var viewport = Viewport(scale: 1, region: .zero)
    private var kept: [Kept] = []

    public init(photo: Photo, pictures: Pictures) { painter = Painter(photo: photo, pictures: pictures) }

    /// `active` are the marks that are changing, or may soon; `hiding` the one whose words are being typed.
    /// With `isMoving` a picture with holes stays below the marks, as any other: through the holes something
    /// sharp may be seen under a blurred area, until the marks rest and everything is drawn together.
    public func draw(_ marks: [Mark], active: Set<UUID>, in viewport: Viewport, hiding: UUID? = nil, isMoving: Bool = false) -> Result {
        if viewport != self.viewport {
            self.viewport = viewport
            kept = []
        }
        var now: [Kept] = []
        defer { kept = now }
        painter.active = active
        let hasPhoto = !isMoving && painter.photo.hasAlpha && marks.contains { $0.kind.isGlass && !$0.isHidden }
        if hasPhoto {
            // Through the holes of the picture the sharp one would be seen under the blurred one.
            add(.all(marks, hiding), area: CGRect(origin: .zero, size: painter.photo.frame), to: &now) { [painter] canvas in
                painter.drawPhoto(on: canvas)
                painter.draw(marks, on: canvas, hiding: hiding)
            }
            return Result(sheets: now.map(\.sheet), hasPhoto: true)
        }
        let seen = marks.filter { !$0.isHidden }, lowest = seen.firstIndex { active.contains($0.id) }
        var from = 0, sheets: [Sheet] = [], count = 0
        // What has just been kept, if anything, is the next sheet.
        func take() {
            guard now.count > count else { return }
            count = now.count
            sheets.append(now[count - 1].sheet)
        }
        func close(_ to: Int) {
            defer { take() }
            guard from < to else { return }
            let run = Array(seen[from..<to])
            add(.run(run, run.contains { $0.id == hiding } ? hiding : nil), area: run.reduce(.null) { $0.union($1.paintExtent) }, to: &now) { [painter, from] canvas in
                painter.draw(seen, from..<to, on: canvas, hiding: hiding)
            }
        }
        if let lowest = lowest {
            for i in lowest..<seen.count where active.contains(seen[i].id) || seen[i].kind.isGlass {
                close(i)
                from = i + 1
                let m = seen[i], hides = hiding == m.id, ink = m.words.isEmpty ? nil : painter.wordsInk(m)
                if m.kind.isGlass {
                    if m.paintExtent.intersects(viewport.region), let glass = painter.glass(i, of: seen, target: viewport.scale) { sheets.append(glass) }
                    guard m.kind == .pill || m.look.tint != nil || ink != nil && !hides else { continue }
                }
                add(.one(m, ink, hides), area: m.paintExtent, to: &now) { [painter] canvas in painter.draw(seen, i..<i + 1, on: canvas, hiding: hiding, hasGlass: false) }
                take()
            }
        }
        close(seen.count)
        return Result(sheets: sheets, hasPhoto: false)
    }

    private func add(_ content: Content, area: CGRect, to now: inout [Kept], paint: (Canvas) -> Void) {
        if let same = kept.first(where: { $0.content == content }) {
            return now.append(Kept(content: content, drawn: same.drawn, sheet: same.drawn, isWhole: same.isWhole))
        }
        if case .one(let m, let ink, let hides) = content {
            for k in kept where k.isWhole {
                // The same mark, moved: its image moves with it, by whole pixels.
                guard case .one(let old, ink, hides) = k.content, old.id == m.id, let d = old.displacement(to: m) else { continue }
                let s = viewport.scale
                let rect = k.drawn.rect.offsetBy(dx: (d.x * s).rounded() / s, dy: (d.y * s).rounded() / s)
                let frame = CGRect(origin: .zero, size: painter.photo.frame)
                // Out of the picture a mark is cut, and its image has to be too.
                guard frame.contains(rect), frame.contains(k.drawn.rect) else { break }
                return now.append(Kept(content: k.content, drawn: k.drawn, sheet: Sheet(image: k.drawn.image, rect: rect), isWhole: true))
            }
        }
        let seen = area.intersection(viewport.region)
        guard !seen.isNull, seen.width > 0, seen.height > 0, let canvas = Canvas(around: seen, scale: viewport.scale, space: painter.photo.space) else { return }
        paint(canvas)
        guard let image = canvas.context.makeImage() else { return }
        let sheet = Sheet(image: image, rect: canvas.region)
        now.append(Kept(content: content, drawn: sheet, sheet: sheet, isWhole: viewport.region.contains(area)))
    }

    /// The color of the words of a mark, as it is drawn.
    public func wordsInk(_ m: Mark) -> Ink { m.kind == .text ? m.look.lettering ?? .white : painter.wordsInk(m) }
    /// The color of the picture under a mark.
    public func tone(under m: Mark) -> Ink { painter.photo.tones.average(in: m.extent) }
}

/// The marks on the pixels of a copy.
public enum Finish {
    /// What draws the marks on the finished pixels of `EditSource`. `tones` are those of the picture on the
    /// screen. Nil when there is nothing to draw.
    public static func overlay(_ marks: [Mark], pictures: Pictures, tones: Tones) -> EditSource.Overlay? {
        let seen = marks.filter { !$0.isHidden }
        guard !seen.isEmpty else { return nil }
        return { context, size, image in
            let photo = Photo(file: image, tones: tones, halves: seen.contains { $0.kind.isGlass })
            let painter = Painter(photo: photo, pictures: pictures, isDeep: image.bitsPerComponent > 8)
            painter.draw(seen, on: Canvas(context: context, region: CGRect(origin: .zero, size: photo.frame), width: size.width, height: size.height))
        }
    }
}
