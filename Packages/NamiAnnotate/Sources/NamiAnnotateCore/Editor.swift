import Foundation
import CoreGraphics
import NamiConvertCore

public enum Tool: String, CaseIterable, Sendable {
    case select, freehand, line, arrow, rectangle, ellipse, text, panel, pill, image, adjust

    /// What the tool draws.
    public var kind: Mark.Kind? { Mark.Kind(rawValue: rawValue) }
}

/// What Undo brings back.
public struct Drawing: Equatable {
    public var marks: [Mark] = []
    public var adjustments = Adjustments()
    public init() {}
}

/// The marks of a picture, the ones chosen and the steps that made them.
public final class Editor: ObservableObject {
    /// Sides of the picture, as shares of the longest.
    public let frame: CGSize
    public let pictures: Pictures
    /// Points of the screen for a unit, and the part of the picture that is seen.
    public var scale: CGFloat = 1000
    public var visible: CGRect
    /// Something to draw again on the picture. The columns follow `objectWillChange`.
    public var onDraw: (() -> Void)?
    /// The modules changed.
    public var onAdjust: (() -> Void)?
    /// The color of the picture under a mark.
    public var tone: (Mark) -> Ink = { _ in .white }

    public private(set) var drawing = Drawing()
    public private(set) var selection: [UUID] = []
    public private(set) var tool = Tool.arrow
    /// The values the next mark of each family starts from.
    public private(set) var looks = Dictionary(uniqueKeysWithValues: Look.Family.allCases.map { ($0, Look.standard($0)) })
    public private(set) var copiedStyle: (look: Look, family: Look.Family)?
    /// The mark whose words are being typed.
    public private(set) var typing: UUID?
    /// A pill placed with a click, which is as large as its words while they are typed.
    var growing: UUID?
    /// The image that is being cropped.
    public private(set) var cropping: UUID?
    public var guides: [Guide] = []
    public var marquee: CGRect?
    var gesture: Gesture?

    private var past: [Drawing] = []
    private var future: [Drawing] = []
    private var pending: Drawing?
    private var saved = Drawing()

    public init(frame: CGSize, pictures: Pictures = Pictures()) {
        self.frame = frame; self.pictures = pictures
        visible = CGRect(origin: .zero, size: frame)
    }

    public var marks: [Mark] { drawing.marks }

    /// Tells the columns and the picture that something changed.
    func refresh(columns: Bool = true) {
        if columns { objectWillChange.send() }
        onDraw?()
    }

    // MARK: Steps

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }
    /// There is work that is not in the last copy.
    public var isDirty: Bool { drawing != saved }

    public func markSaved(_ drawing: Drawing) { saved = drawing; objectWillChange.send() }

    /// A step is being made: something is being dragged, or typed.
    public var isChanging: Bool { pending != nil }

    /// Starts a step: everything up to `commit` is undone together.
    public func begin() { if pending == nil { pending = drawing } }

    /// Closes the step. True when something changed in it.
    @discardableResult
    public func commit() -> Bool {
        guard let before = pending else { return false }
        pending = nil
        let isChanged = before != drawing
        if isChanged { past.append(before); future = [] }
        refresh()
        return isChanged
    }

    /// Opens the last step again: what changes now is undone together with it.
    public func reopen() {
        guard pending == nil, let before = past.popLast() else { return }
        pending = before
    }

    /// Gives up the step that is being made.
    public func cancel() {
        guard let before = pending else { return }
        pending = nil
        restore(before)
    }

    public func step(_ change: () -> Void) { begin(); change(); commit() }

    public func undo() { settle(); travel(&past, &future) }
    public func redo() { settle(); travel(&future, &past) }

    /// Closes the step the color window has left open.
    public func settle() { if gesture == nil, typing == nil { commit() } }

    private func travel(_ from: inout [Drawing], _ to: inout [Drawing]) {
        guard pending == nil, let next = from.popLast() else { return }
        to.append(drawing)
        restore(next)
    }

    private func restore(_ next: Drawing) {
        let wasAdjusted = drawing.adjustments
        drawing = next
        selection = selection.filter { id in next.marks.contains { $0.id == id } }
        typing = nil; growing = nil; cropping = nil; guides = []; marquee = nil
        if wasAdjusted != next.adjustments { onAdjust?() }
        refresh()
    }

    // MARK: Choosing

    public func index(_ id: UUID?) -> Int? { id.flatMap { id in marks.firstIndex { $0.id == id } } }
    public func mark(_ id: UUID?) -> Mark? { index(id).map { marks[$0] } }
    public var chosen: [Mark] { selection.compactMap(mark) }
    /// The marks chosen that can be changed.
    var free: [Int] { marks.indices.filter { selection.contains(marks[$0].id) && marks[$0].isFree } }
    public var canChange: Bool { !free.isEmpty }

    public func choose(_ ids: [UUID]) {
        guard ids != selection else { return }
        selection = ids
        cropping = nil
        refresh()
    }

    public func toggle(_ id: UUID) { choose(selection.contains(id) ? selection.filter { $0 != id } : selection + [id]) }
    public func chooseAll() { choose(marks.filter(\.isFree).map(\.id)) }

    public func pick(_ tool: Tool) {
        endTyping()
        self.tool = tool
        selection = []; cropping = nil
        refresh()
    }

    // MARK: Changing

    /// Changes marks in the step that is open.
    func edit(_ i: Int, _ change: (inout Mark) -> Void) { change(&drawing.marks[i]) }
    func insert(_ m: Mark, above id: UUID? = nil) {
        drawing.marks.insert(m, at: index(id).map { $0 + 1 } ?? marks.count)
    }
    func drop(_ id: UUID) {
        drawing.marks.removeAll { $0.id == id }
        selection.removeAll { $0 == id }
    }

    /// The family whose values the column shows: of the first mark chosen, or of the tool.
    public var family: Look.Family? { chosen.first?.kind.family ?? (selection.isEmpty ? tool.kind?.family : nil) }
    /// The values the column shows.
    public var look: Look? { chosen.first?.look ?? family.flatMap { looks[$0] } }

    /// Changes the look of the marks chosen and of the next one. To be called between `begin` and `commit`.
    /// `refits` is for what changes the shape of the letters: a text then keeps its box.
    public func setLook(refits: Bool = false, _ change: (inout Look) -> Void) {
        let family = self.family
        for i in free {
            edit(i) { m in
                let old = m.look
                change(&m.look)
                guard m.look != old, m.kind.takesWords else { return }
                if m.look.size != old.size { m.hold = nil }
                if refits { m.refit() } else { m.settle() }
            }
        }
        if let family = family, selection.isEmpty || canChange { change(&looks[family]!) }
        refresh()
    }

    /// Puts the strip behind the words of a text, which change color if they could not be read on it.
    public func setGround(_ isOn: Bool) {
        setLook { look in
            look.hasGround = isOn
            guard isOn, let words = look.lettering, words.onStrip(look.ground) != words else { return }
            look.letters = words.onStrip(look.ground)
            look.lettersLight = 0
        }
    }

    public func apply(_ style: Look) {
        guard let family = family else { return }
        step { setLook { $0 = $0.styled(by: style, family) } }
    }

    public func copyStyle() { if let m = chosen.first { copiedStyle = (m.look, m.kind.family) } }

    public func pasteStyle() {
        guard let (look, from) = copiedStyle, canChange else { return }
        step { for i in free { edit(i) { m in m.look = m.look.taking(look, from: from, to: m.kind.family); m.hold = nil; m.settle() } } }
    }

    public func setAngle(_ degrees: CGFloat) {
        for i in free where marks[i].canTurn { edit(i) { $0.angle = wrappedDegrees(degrees) } }
        refresh()
    }

    public func setAdjustment(_ step: ActionStep) {
        guard drawing.adjustments[step.kind] != step else { return }
        drawing.adjustments[step.kind] = step
        objectWillChange.send()
        onAdjust?()
    }

    // MARK: Order and place

    public func remove() {
        let gone = Set(free.map { marks[$0].id })
        guard !gone.isEmpty else { return }
        step { drawing.marks.removeAll { gone.contains($0.id) }; selection.removeAll { gone.contains($0) } }
    }

    /// How far a twin is from its mark.
    static let twinOffset: CGFloat = 0.03

    public func duplicate() {
        let twins = free.map { i -> Mark in marks[i].twin().moved(by: CGPoint(x: Self.twinOffset, y: Self.twinOffset)) }
        guard !twins.isEmpty else { return }
        step { drawing.marks += twins; selection = twins.map(\.id) }
    }

    public enum Shift { case front, forward, backward, back }

    public func reorder(_ shift: Shift) {
        let ids = Set(free.map { marks[$0].id })
        guard !ids.isEmpty else { return }
        step {
            switch shift {
            case .front: drawing.marks = marks.filter { !ids.contains($0.id) } + marks.filter { ids.contains($0.id) }
            case .back: drawing.marks = marks.filter { ids.contains($0.id) } + marks.filter { !ids.contains($0.id) }
            case .forward:
                for i in marks.indices.dropLast().reversed() where ids.contains(marks[i].id) && !ids.contains(marks[i + 1].id) { drawing.marks.swapAt(i, i + 1) }
            case .backward:
                for i in marks.indices.dropFirst() where ids.contains(marks[i].id) && !ids.contains(marks[i - 1].id) { drawing.marks.swapAt(i, i - 1) }
            }
        }
    }

    /// Moves a mark to a place of the list, counted from the lowest.
    public func move(_ id: UUID, to place: Int) {
        guard let from = index(id) else { return }
        step {
            let m = drawing.marks.remove(at: from)
            drawing.marks.insert(m, at: min(max(place, 0), marks.count))
            selection = [id]
        }
    }

    public func setHidden(_ isHidden: Bool, _ ids: [UUID]) { step { for id in ids { if let i = index(id) { edit(i) { $0.isHidden = isHidden } } } } }
    public func setLocked(_ isLocked: Bool, _ ids: [UUID]) { step { for id in ids { if let i = index(id) { edit(i) { $0.isLocked = isLocked } } } } }

    public func align(_ edge: Edge) {
        let free = self.free
        step { for (i, d) in zip(free, edge.moves(free.map { marks[$0].extent }, frame: frame)) { edit(i) { $0.move(by: d) } } }
    }

    /// Moves the marks chosen by points of the screen.
    public func nudge(_ x: CGFloat, _ y: CGFloat) {
        guard canChange else { return }
        step { for i in free { edit(i) { $0.move(by: CGPoint(x: x / scale, y: y / scale)) } } }
    }

    // MARK: Words

    public func startTyping(_ id: UUID) {
        guard let m = mark(id), m.kind.takesWords, m.isFree else { return }
        begin()
        typing = id; selection = [id]
        refresh()
    }

    public func type(_ words: String) {
        guard let i = index(typing) else { return }
        begin()
        edit(i) { m in
            m.words = words
            m.hold = nil
            if growing == m.id { m.fitPill() } else { m.settle(keepingTop: true) }
        }
        refresh(columns: false)
    }

    /// A text left without words goes away.
    public func endTyping() {
        guard let id = typing else { return }
        typing = nil
        growing = nil
        if let i = index(id) {
            edit(i) { m in
                while m.words.last?.isWhitespace == true { m.words.removeLast() }
                m.settle(keepingTop: true)
            }
            if marks[i].kind == .text, marks[i].words.isEmpty { drop(id) }
        }
        commit()
    }

    // MARK: Cropping

    public func startCropping(_ id: UUID) {
        guard let m = mark(id), m.kind == .image, m.isFree else { return }
        selection = [id]; cropping = id
        refresh()
    }

    public func endCropping() {
        guard cropping != nil else { return }
        cropping = nil
        refresh()
    }
}
