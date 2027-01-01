import Foundation

/// The looks a person has saved. They stay when the window is closed.
public final class StyleShelf: ObservableObject {
    private static let key = "Annotate.styles"
    private let defaults: UserDefaults
    @Published private var saved: [String: [Look]]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = (defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: [Look]].self, from: $0) }) ?? [:]
    }

    /// The looks of a family. The first is the standard one, which can't be removed.
    public func styles(_ family: Look.Family) -> [Look] { [.standard(family)] + (saved[family.rawValue] ?? Self.ready(family)) }

    /// Saves a look, unless it is already there.
    public func add(_ look: Look, to family: Look.Family) {
        let list = styles(family)
        guard family.hasStyles, !list.contains(where: { $0.styled(by: look, family) == $0 }) else { return }
        store(Array(list.dropFirst()) + [look], family)
    }

    public func remove(at index: Int, from family: Look.Family) {
        var list = styles(family)
        guard index > 0, index < list.count else { return }
        list.remove(at: index)
        store(Array(list.dropFirst()), family)
    }

    private func store(_ list: [Look], _ family: Look.Family) {
        saved[family.rawValue] = list
        if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: Self.key) }
    }

    /// The looks that are there at first, beyond the standard one.
    private static func ready(_ family: Look.Family) -> [Look] {
        var a = Look.standard(family)
        switch family {
        case .shape:
            a.isDashed = false
            a.fill = nil
            var b = a
            a.ink = .white; a.width = 0.005
            b.ink = Palette.inks[2]; b.width = 0.012; b.alpha = 1
            return [a, b]
        case .text:
            a.face = "Grandstander"; a.isBold = true; a.size = 0.042; a.hasGround = true
        case .pill: a.tint = Palette.pills[5]
        case .panel: a.tint = Palette.pills[6]
        case .image: return []
        }
        return [a]
    }
}

extension Look {
    /// This look with a saved one of the same family. A style of the shapes leaves their words as they are.
    public func styled(by style: Look, _ family: Family) -> Look {
        var look = self
        switch family {
        case .shape:
            look.ink = style.ink; look.light = style.light; look.alpha = style.alpha; look.width = style.width; look.isDashed = style.isDashed
            look.fill = style.fill; look.fillLight = style.fillLight; look.fillAlpha = style.fillAlpha
        case .text, .pill, .panel:
            look.face = style.face; look.isBold = style.isBold; look.isItalic = style.isItalic; look.isStruck = style.isStruck
            look.alignment = style.alignment; look.letters = style.letters; look.lettersLight = style.lettersLight; look.lettersAlpha = style.lettersAlpha
            if family == .text { look.size = style.size; look.hasGround = style.hasGround; look.ground = style.ground } else { look.tint = style.tint }
            if family == .panel { look.blur = style.blur }
        case .image: break
        }
        return look
    }
}
