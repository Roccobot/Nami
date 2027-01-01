import Foundation
import CoreGraphics

/// The keys held while the pointer works.
public struct Modifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Angles by 45 degrees, squares and circles, the proportions of a box.
    public static let shift = Modifiers(rawValue: 1)
    /// Draws from the center; a mark that is dragged leaves a twin.
    public static let option = Modifiers(rawValue: 2)
    /// Nothing is caught.
    public static let command = Modifiers(rawValue: 4)
}

/// What is under the pointer.
public enum Spot: Equatable {
    case handle(Handle)
    /// Just out of a corner: the mark turns.
    case turn
    case mark(UUID)
    case empty
}

/// What the pointer is doing, from the press to the release.
struct Gesture {
    enum Mode { case maybe, move, marquee, draw, turn, size(Handle), crop(Handle?) }
    var mode: Mode
    /// Where it started, and where a shape being drawn starts, once it has been caught.
    let at: CGPoint
    var start: CGPoint
    let hit: UUID?
    let clicks: Int
    /// The press only closed the words that were being typed.
    let closedWords: Bool
    var isMoving = false
    var from: [Mark]
}

extension Editor {
    /// Sizes on the screen, in points.
    private enum Reach {
        static let line: CGFloat = 18
        static let handle: CGFloat = 10
        static let turn: CGFloat = 15
        static let turnOffset: CGFloat = 9
        static let move: CGFloat = 3
        static let least: CGFloat = 6
    }

    /// The mark chosen whose handles are seen.
    public var handled: Mark? {
        guard selection.count == 1, typing == nil, let m = mark(selection[0]), m.isFree else { return nil }
        return m
    }

    /// The handles on the picture.
    public var handles: [(Handle, CGPoint)] {
        guard let m = handled else { return [] }
        if cropping == m.id {
            return (Mark.cornerHandles + Mark.sideHandles).map { ($0, m.outside(CGPoint(x: $0.signs.x * m.size.width / 2, y: $0.signs.y * m.size.height / 2))) }
        }
        return m.handles(scale: scale)
    }

    public func topMark(at p: CGPoint) -> Mark? { marks.last { $0.isFree && $0.isHit(p, reach: Reach.line / scale) } }

    public func spot(at p: CGPoint) -> Spot {
        if let near = handles.map({ ($0.0, $0.1.distance(to: p)) }).min(by: { $0.1 < $1.1 }), near.1 * scale <= Reach.handle { return .handle(near.0) }
        if let m = handled, m.canTurn, cropping == nil {
            let q = m.inside(p), out = Reach.turnOffset / scale
            for x in [-1.0, 1.0] as [CGFloat] {
                for y in [-1.0, 1.0] as [CGFloat] where q.distance(to: CGPoint(x: x * (m.size.width / 2 + out), y: y * (m.size.height / 2 + out))) * scale <= Reach.turn {
                    if abs(q.x) > m.size.width / 2 || abs(q.y) > m.size.height / 2 { return .turn }
                }
            }
        }
        return topMark(at: p).map { .mark($0.id) } ?? .empty
    }

    // MARK: Press

    public func press(at p: CGPoint, _ keys: Modifiers = [], clicks: Int = 1) {
        let closedWords = typing != nil
        endTyping()
        let spot = self.spot(at: p)
        if let id = cropping {
            if case .handle(let h) = spot { return start(.crop(h), p, nil, clicks, closedWords) }
            if case .mark(id) = spot, clicks == 1 { return start(.crop(nil), p, id, clicks, closedWords) }
            endCropping()
            if case .mark(id) = spot { return }
        }
        switch spot {
        case .handle(let h): start(.size(h), p, topMark(at: p)?.id, clicks, closedWords)
        case .turn: start(.turn, p, nil, clicks, closedWords)
        case .mark(let id):
            if keys.contains(.shift) { return toggle(id) }
            if selection.contains(id) { return start(.move, p, id, clicks, closedWords) }
            guard tool == .select || tool == .adjust else { return start(.maybe, p, id, clicks, closedWords) }
            choose([id])
            start(.move, p, id, clicks, closedWords)
        case .empty: start(tool == .select || tool == .adjust ? .marquee : .maybe, p, nil, clicks, closedWords)
        }
    }

    private func start(_ mode: Gesture.Mode, _ p: CGPoint, _ hit: UUID?, _ clicks: Int, _ closedWords: Bool) {
        gesture = Gesture(mode: mode, at: p, start: p, hit: hit, clicks: clicks, closedWords: closedWords, from: marks)
    }

    // MARK: Drag

    public func drag(to p: CGPoint, _ keys: Modifiers = []) {
        guard var g = gesture else { return }
        let d = p - g.at
        if !g.isMoving {
            guard hypot(d.x, d.y) * scale >= Reach.move else { return }
            switch g.mode {
            case .maybe:
                guard tool != .text, let kind = tool.kind, kind != .image else { return }
                begin()
                g.mode = .draw
                let look = looks[kind.family]!, half = Mark(kind, look: look).stroke / 2
                if kind != .freehand, !keys.contains(.command) {
                    var s = snapper(except: [])
                    g.start = CGPoint(x: s.edge(.vertical, p.x - d.x, sign: d.x > 0 ? -1 : 1, half: half),
                                      y: s.edge(.horizontal, p.y - d.y, sign: d.y > 0 ? -1 : 1, half: half))
                }
                let m = kind.isBox ? Mark(kind, look: look, center: g.start) : Mark(kind, look: look, points: kind == .freehand ? [g.at] : [g.start, g.start])
                insert(m)
                choose([m.id])
                g.from = marks
            case .marquee: break
            case .move:
                begin()
                if keys.contains(.option) {
                    let twins = chosen.filter(\.isFree).map { $0.twin() }
                    twins.forEach { insert($0) }
                    choose(twins.map(\.id))
                    g.from = marks
                }
            default: begin()
            }
            g.isMoving = true
        }
        gesture = g
        guides = []
        var showsColumns = false
        switch g.mode {
        case .marquee:
            let box = CGRect(around: [g.at, p])
            marquee = box
            choose(marks.filter { $0.isFree && $0.extent.intersects(box) }.map(\.id))
        case .move: moving(g, by: d, keys)
        case .draw: if let i = index(selection.first) { drawing(i, g, to: p, keys) }
        case .turn: turning(g, to: p, keys); showsColumns = true
        case .size(let h): sizing(g, h, to: p, keys); showsColumns = chosen.first?.kind == .text
        case .crop(let h): cropping(g, h, to: p)
        case .maybe: break
        }
        refresh(columns: showsColumns)
    }

    private func snapper(except ids: [UUID]) -> Snapper {
        Snapper(frame: frame, others: marks.filter { !$0.isHidden && !ids.contains($0.id) }.map(\.extent), scale: scale)
    }

    private func moving(_ g: Gesture, by d: CGPoint, _ keys: Modifiers) {
        let free = self.free, d = keys.contains(.shift) ? Snapper.octant(d, from: .zero) : d
        for i in free { edit(i) { $0 = g.from[i].moved(by: d) } }
        guard !keys.contains(.command), !keys.contains(.shift), let first = free.first else { return }
        let box = free.dropFirst().reduce(marks[first].extent) { $0.union(marks[$1].extent) }
        var s = snapper(except: free.map { marks[$0].id })
        let more = s.rest(box)
        guides = s.guides
        for i in free { edit(i) { $0.move(by: more) } }
    }

    private func drawing(_ i: Int, _ g: Gesture, to p: CGPoint, _ keys: Modifiers) {
        let m = marks[i], a = g.start, half = m.stroke / 2
        if m.kind == .freehand {
            if m.points.last != p { edit(i) { $0.points.append(p) } }
            return
        }
        var s = snapper(except: [m.id]), q = p
        if !m.kind.isBox {
            if keys.contains(.shift) { q = Snapper.octant(p, from: a) } else if !keys.contains(.command) { q = s.end(p, from: a, half: half) }
            guides = s.guides
            return edit(i) { $0.points = [a, q] }
        }
        let sx: CGFloat = p.x < a.x ? -1 : 1, sy: CGFloat = p.y < a.y ? -1 : 1
        if keys.contains(.shift) {
            let side = max(abs(p.x - a.x), abs(p.y - a.y))
            q = CGPoint(x: a.x + sx * side, y: a.y + sy * side)
        } else if !keys.contains(.command) {
            q = CGPoint(x: s.edge(.vertical, p.x, sign: sx, half: half), y: s.edge(.horizontal, p.y, sign: sy, half: half))
        }
        guides = s.guides
        let w = abs(q.x - a.x), h = abs(q.y - a.y), isCentered = keys.contains(.option)
        edit(i) { m in
            m.center = isCentered ? a : a.middle(q)
            m.size = CGSize(width: max(isCentered ? 2 * w : w, Mark.leastSide), height: max(isCentered ? 2 * h : h, Mark.leastSide))
        }
    }

    private func turning(_ g: Gesture, to p: CGPoint, _ keys: Modifiers) {
        guard let i = free.first else { return }
        let old = g.from[i], a = p - old.center, b = g.at - old.center
        let turned = old.angle + (atan2(a.y, a.x) - atan2(b.y, b.x)) * 180 / .pi
        edit(i) { $0.angle = Snapper.turn(turned, steps: keys.contains(.shift), isFree: keys.contains(.command)) }
    }

    private func sizing(_ g: Gesture, _ h: Handle, to p: CGPoint, _ keys: Modifiers) {
        guard let i = free.first else { return }
        let old = g.from[i], half = old.stroke / 2
        var q = p, s = snapper(except: [old.id])
        switch old.kind {
        case .freehand: edit(i) { $0 = old.freehandStretched(h, to: p, keepsShape: keys.contains(.shift)) }
        case .line, .arrow:
            if h == .bend { return edit(i) { $0 = old.bent(to: p) } }
            let fixed = old.points[h == .start ? 1 : 0]
            if keys.contains(.shift) { q = Snapper.octant(p, from: fixed) } else if !keys.contains(.command) { q = s.end(p, from: fixed, half: half) }
            guides = s.guides
            edit(i) { $0 = old.withEnd(h, at: q) }
        case .text: edit(i) { $0 = old.textStretched(h, to: p) }
        case .image: edit(i) { $0 = old.stretched(h, to: p, keepsShape: true) }
        default:
            // A box that is turned has no upright edges to catch anything.
            if old.angle == 0, !keys.contains(.command), !keys.contains(.shift) {
                if h.signs.x != 0 { q.x = s.edge(.vertical, p.x, sign: h.signs.x, half: half) }
                if h.signs.y != 0 { q.y = s.edge(.horizontal, p.y, sign: h.signs.y, half: half) }
                guides = s.guides
            }
            edit(i) { m in
                m = old.stretched(h, to: q, keepsShape: keys.contains(.shift))
                m.settle()
            }
        }
    }

    private func cropping(_ g: Gesture, _ h: Handle?, to p: CGPoint) {
        guard let i = index(cropping) else { return }
        edit(i) { $0 = g.from[i].cropped(h, from: g.at, to: p) }
    }

    // MARK: Release

    public func release() {
        guard let g = gesture else { return }
        gesture = nil
        guides = []
        marquee = nil
        switch g.mode {
        case .draw:
            guard let m = chosen.first else { break }
            let e = m.extent
            if m.kind != .freehand, hypot(e.width, e.height) * scale < Reach.least { drop(m.id) } else if m.kind == .pill { return startTyping(m.id) }
        case _ where g.isMoving: break
        case .marquee: choose([])
        case .crop: break
        default: click(g); if typing != nil { return }
        }
        commit()
        refresh()
    }

    private func click(_ g: Gesture) {
        if let id = g.hit, let m = mark(id) {
            choose([id])
            guard g.clicks == 2 else { return }
            return m.kind == .image ? startCropping(id) : startTyping(id)
        }
        if case .size = g.mode { return }
        if case .turn = g.mode { return }
        let wasEmpty = selection.isEmpty
        switch tool {
        case .text where !g.closedWords:
            begin()
            var m = Mark(.text, look: looks[.text]!, center: g.at)
            m.settle()
            insert(m)
            startTyping(m.id)
        case .pill where wasEmpty && !g.closedWords:
            begin()
            var m = Mark(.pill, look: looks[.pill]!, center: g.at)
            m.fitPill()
            insert(m)
            growing = m.id
            startTyping(m.id)
        case .freehand where wasEmpty && !g.closedWords:
            begin()
            let m = Mark(.freehand, look: looks[.shape]!, points: [g.at])
            insert(m)
            choose([m.id])
        default: choose([])
        }
    }

    /// The pointer was taken away: nothing changes.
    public func abandon() {
        guard gesture != nil else { return }
        gesture = nil; guides = []; marquee = nil
        cancel()
        refresh()
    }

    /// Esc: it ends what is being done, then the choice.
    public func escape() {
        if gesture != nil { abandon() } else if typing != nil { endTyping() } else if cropping != nil { endCropping() } else { choose([]) }
    }
}

extension Mark {
    /// A text with a handle moved: its sides change the width it wraps at, the others the size of the letters.
    /// The side in front of the handle stays where it is.
    func textStretched(_ h: Handle, to p: CGPoint) -> Mark {
        var m = self
        let s = h.signs, n = stretched(h, to: p, keepsShape: h.isCorner)
        m.hold = nil
        if s.y == 0 {
            m.wrap = max(n.size.width - (size.width - block), look.size)
        } else {
            let wanted = look.size * (s.x != 0 ? n.size.width / size.width : n.size.height / size.height)
            m.look.size = min(max(wanted, Look.sizes.lowerBound), Look.sizes.upperBound)
            m.wrap = wrap.map { $0 * m.look.size / look.size }
        }
        m.size = m.measured()
        let fixed = outside(CGPoint(x: -s.x * size.width / 2, y: -s.y * size.height / 2))
        m.center = fixed + CGPoint(x: s.x * m.size.width / 2, y: s.y * m.size.height / 2).turned(angle)
        // With a side moved, the first line stays where it was.
        if s.y == 0 { m.center = m.center + CGPoint(x: 0, y: (m.size.height - size.height) / 2).turned(angle) }
        return m
    }

    /// An image whose crop is changed from a handle, or moved under its frame. The image itself stays where it is.
    func cropped(_ h: Handle?, from a: CGPoint, to p: CGPoint) -> Mark {
        var m = self
        let whole = CGSize(width: size.width / crop.width, height: size.height / crop.height)
        guard let h = h else {
            let d = inside(p) - inside(a)
            m.crop.origin.x = min(max(crop.minX - d.x / whole.width, 0), 1 - crop.width)
            m.crop.origin.y = min(max(crop.minY - d.y / whole.height, 0), 1 - crop.height)
            return m
        }
        let q = inside(p), s = h.signs, least: CGFloat = 0.02
        var l = crop.minX, r = crop.maxX, t = crop.minY, b = crop.maxY
        let x = crop.minX + (q.x + size.width / 2) / whole.width, y = crop.minY + (q.y + size.height / 2) / whole.height
        if s.x < 0 { l = min(max(x, 0), r - least) } else if s.x > 0 { r = max(min(x, 1), l + least) }
        if s.y < 0 { t = min(max(y, 0), b - least) } else if s.y > 0 { b = max(min(y, 1), t + least) }
        m.crop = CGRect(x: l, y: t, width: r - l, height: b - t)
        m.size = CGSize(width: m.crop.width * whole.width, height: m.crop.height * whole.height)
        m.center = outside(CGPoint(x: (m.crop.midX - crop.midX) * whole.width, y: (m.crop.midY - crop.midY) * whole.height))
        return m
    }

    /// Letters of a pill placed with a click, and the least width it has.
    private static let pillLetters: CGFloat = 0.036
    private static let pillWidth: CGFloat = 0.16

    /// A pill as large as its words.
    mutating func fitPill() {
        let l = Lettering(words.isEmpty ? " " : words, look: look, size: Self.pillLetters)
        let tall = (CGFloat(l.lines.count - 1) * Lettering.step + Lettering.lone) * Self.pillLetters, h = tall * 1.02 / 0.65
        size = CGSize(width: max(l.width * 1.02 + 0.35 * h, Self.pillWidth), height: h)
    }
}
