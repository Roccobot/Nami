import Foundation

// MARK: - Parameter values

/// RGBA color with components 0...1 (sRGB space).
public struct RGBAColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }

    /// The same color with every component finite and inside 0...1.
    public var clamped: RGBAColor {
        func c(_ v: Double, _ fallback: Double) -> Double { v.isFinite ? min(max(v, 0), 1) : fallback }
        return RGBAColor(red: c(red, 0), green: c(green, 0), blue: c(blue, 0), alpha: c(alpha, 1))
    }

    public static let white = RGBAColor(red: 1, green: 1, blue: 1)
    public static let black = RGBAColor(red: 0, green: 0, blue: 0)
    public static let clear = RGBAColor(red: 0, green: 0, blue: 0, alpha: 0)

    /// Hexadecimal form `#RRGGBBAA`.
    public var hex: String {
        func c(_ v: Double) -> String { String(format: "%02X", Int((v * 255).rounded())) }
        let k = clamped
        return "#" + c(k.red) + c(k.green) + c(k.blue) + c(k.alpha)
    }

    public init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6 || s.count == 8, let v = UInt64(s, radix: 16) else { return nil }
        let full = s.count == 6 ? (v << 8) | 0xFF : v
        red = Double((full >> 24) & 0xFF) / 255
        green = Double((full >> 16) & 0xFF) / 255
        blue = Double((full >> 8) & 0xFF) / 255
        alpha = Double(full & 0xFF) / 255
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let v = RGBAColor(hex: s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Invalid colour \(s)")
        }
        self = v
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(hex)
    }
}

/// Value of a parameter of an action.
public enum ParamValue: Hashable, Sendable {
    case number(Double)
    case bool(Bool)
    case text(String)
    case color(RGBAColor)

    public var number: Double? { if case .number(let v) = self { return v }; return nil }
    public var bool: Bool? { if case .bool(let v) = self { return v }; return nil }
    public var text: String? { if case .text(let v) = self { return v }; return nil }
    public var color: RGBAColor? { if case .color(let v) = self { return v }; return nil }
}

extension ParamValue: Codable {
    private enum Keys: String, CodingKey { case color }

    public init(from decoder: Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: Keys.self), keyed.contains(.color) {
            self = .color(try keyed.decode(RGBAColor.self, forKey: .color))
            return
        }
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let d = try? c.decode(Double.self) { self = .number(d); return }
        self = .text(try c.decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .number(let v): var c = encoder.singleValueContainer(); try c.encode(v)
        case .bool(let v): var c = encoder.singleValueContainer(); try c.encode(v)
        case .text(let v): var c = encoder.singleValueContainer(); try c.encode(v)
        case .color(let v): var c = encoder.container(keyedBy: Keys.self); try c.encode(v, forKey: .color)
        }
    }
}

// MARK: - Step of the chain

/// An action of the chain, with its parameters.
public struct ActionStep: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var kind: ActionKind
    public var isEnabled: Bool
    /// Parameters set. The missing ones take the default value of the action.
    public var params: [String: ParamValue]

    public init(_ kind: ActionKind, params: [String: ParamValue] = [:], isEnabled: Bool = true, id: UUID = UUID()) {
        self.id = id; self.kind = kind; self.isEnabled = isEnabled
        self.params = kind.defaultParams.merging(kind.withUnits(params)) { _, new in new }
    }

    private enum Keys: String, CodingKey { case id, kind, enabled, params }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let kind = try c.decode(ActionKind.self, forKey: .kind)
        self.kind = kind
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        let stored = try c.decodeIfPresent([String: ParamValue].self, forKey: .params) ?? [:]
        params = kind.defaultParams.merging(kind.withUnits(stored)) { _, new in new }
        repair()
    }

    /// Writes every value back the way the actions read it: what an editor shows is what the engine uses.
    private mutating func repair() {
        for spec in kind.paramSpecs {
            switch spec.kind {
            case .integer: params[spec.key] = .number(number(spec.key).rounded())
            case .decimal: params[spec.key] = .number(number(spec.key))
            case .toggle: params[spec.key] = .bool(bool(spec.key))
            case .choice, .anchor, .text, .file, .font: params[spec.key] = .text(text(spec.key))
            case .color: params[spec.key] = .color(color(spec.key))
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(isEnabled, forKey: .enabled)
        try c.encode(params, forKey: .params)
    }

    // Typed access. A value is checked against the description of its parameter (`ActionKind.paramSpecs`):
    // a number outside its range moves to the nearest end (an angle wraps around), a choice that does not
    // exist and a number that is not finite give way to the default value, a color is brought inside 0...1.
    // A preset can hold anything: the actions only ever see values they can work with.
    public func number(_ key: String) -> Double {
        let fallback = kind.defaultParams[key]?.number ?? 0
        guard let raw = params[key]?.number, raw.isFinite else { return fallback }
        switch ActionKind.checks[kind]?[key] {
        case .range(let r)?:
            return min(max(raw, r.lowerBound), r.upperBound)
        case .wrap(let r)?:
            if r.contains(raw) { return raw }
            let span = r.upperBound - r.lowerBound
            var v = (raw - r.lowerBound).truncatingRemainder(dividingBy: span)
            if v < 0 { v += span }
            return r.lowerBound + v
        default:
            return raw
        }
    }
    public func int(_ key: String) -> Int { Int(min(max(number(key).rounded(), -9e15), 9e15)) }
    public func bool(_ key: String) -> Bool { params[key]?.bool ?? kind.defaultParams[key]?.bool ?? false }
    public func text(_ key: String) -> String {
        let fallback = kind.defaultParams[key]?.text ?? ""
        guard let raw = params[key]?.text else { return fallback }
        if case .choices(let allowed)? = ActionKind.checks[kind]?[key], !allowed.contains(raw) { return fallback }
        return raw
    }
    public func color(_ key: String) -> RGBAColor { (params[key]?.color ?? kind.defaultParams[key]?.color ?? .black).clamped }

    /// The action does something to the pixels: the metadata and the resolution written in the file are not pixels.
    fileprivate var changesLook: Bool { kind == .setResolution ? bool("keepPrintSize") : !kind.isMetadataOnly }

    /// A watermark whose size or place is a number of pixels, whatever the size of the picture.
    fileprivate var isMeasuredInPixels: Bool {
        switch text("sizing") {
        case "original", "tile": return true
        case "relative": return text("unit") == "pixels"
        default: return false
        }
    }
}

// MARK: - Recipe

/// Recipe: the ordered actions, the resize and the watermark of the conversion and the output
/// settings. It is saved and loaded as JSON.
public struct Recipe: Codable, Hashable, Sendable {
    public static let currentVersion = 3

    public var version: Int
    public var name: String
    /// Who made the recipe, as a profile states it. Nil: not stated.
    public var author: String?
    /// The chain of actions.
    public var actions: [ActionStep]
    /// The chain is applied. Off, the actions stay in the recipe and are left out of the work.
    public var actionsEnabled: Bool
    /// The resize of the conversion: a setting of its own, outside the chain. It is applied when
    /// its `isEnabled` is true.
    public var resize: ActionStep
    /// The resize comes before the chain, and the actions work on the resized image. Otherwise it
    /// comes after.
    public var resizeFirst: Bool
    /// The watermark of the conversion: the last thing drawn, outside the chain. It is applied when
    /// its `isEnabled` is true.
    public var watermark: ActionStep
    public var output: OutputSettings

    public init(name: String = "", actions: [ActionStep] = [], output: OutputSettings = OutputSettings(),
                resize: ActionStep? = nil, resizeFirst: Bool = false, watermark: ActionStep? = nil, actionsEnabled: Bool = true) {
        self.version = Recipe.currentVersion; self.name = name; self.actions = actions; self.output = output
        self.resize = resize.flatMap { $0.kind == .resize ? $0 : nil } ?? Recipe.noResize
        self.watermark = watermark.flatMap { $0.kind == .watermark ? $0 : nil } ?? Recipe.noWatermark
        self.resizeFirst = resizeFirst; self.actionsEnabled = actionsEnabled
    }

    /// The resize a new recipe has: the default values, not applied.
    public static var noResize: ActionStep { ActionStep(.resize, isEnabled: false) }

    /// The watermark a new recipe has: the default values, not applied.
    public static var noWatermark: ActionStep { ActionStep(.watermark, isEnabled: false) }

    /// Adds an action where it belongs: a text and a watermark at the end, the others before the
    /// texts and the watermarks that close the chain. Returns its position.
    @discardableResult
    public mutating func add(_ step: ActionStep) -> Int {
        var i = actions.count
        if !step.kind.goesLast { while i > 0, actions[i - 1].kind.goesLast { i -= 1 } }
        actions.insert(step, at: i)
        if step.kind == .text || step.kind == .addBorder { colorTextsForTheFrame() }
        return i
    }

    /// A text lands on the frame that comes before it, and its factory white can't be read on a light
    /// one: the texts nobody has colored yet take black or white, whichever stands out, with no shadow.
    private mutating func colorTextsForTheFrame() {
        var frame: RGBAColor?
        for i in actions.indices {
            let step = actions[i]
            if step.kind == .addBorder, step.isEnabled { frame = step.color("color") }
            guard step.kind == .text, let f = frame, step.color("color") == .white, step.bool("shadow") else { continue }
            guard f.red * 0.2126 + f.green * 0.7152 + f.blue * 0.0722 > 0.5 else { continue }
            actions[i].params["color"] = .color(.black)
            actions[i].params["shadow"] = .bool(false)
        }
    }

    /// What the converter runs on every file, in order: the chain, the resize after it or before it,
    /// and the watermark, each when it is on.
    public var steps: [ActionStep] {
        var steps = actionsEnabled ? actions : []
        if resize.isEnabled { steps.insert(resize, at: resizeFirst ? 0 : steps.count) }
        if watermark.isEnabled { steps.append(watermark) }
        return steps
    }

    private enum Keys: String, CodingKey { case version, name, author, actions, actionsEnabled, resize, resizeFirst, watermark, output }
    /// Keys of the versions before the third.
    private enum OldKeys: String, CodingKey { case resizeAfterActions }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? Recipe.currentVersion
        guard version <= Recipe.currentVersion else { throw NamiConvertError.unsupportedPresetVersion(version) }
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        author = (try? c.decodeIfPresent(String.self, forKey: .author)) ?? nil
        actions = try c.decodeIfPresent([ActionStep].self, forKey: .actions) ?? []
        // A preset written by hand can repeat an identifier: an editor finds the actions by it.
        var known = Set<UUID>()
        for i in actions.indices where !known.insert(actions[i].id).inserted {
            actions[i].id = UUID()
            known.insert(actions[i].id)
        }
        output = try c.decodeIfPresent(OutputSettings.self, forKey: .output) ?? OutputSettings()
        actionsEnabled = try c.decodeIfPresent(Bool.self, forKey: .actionsEnabled) ?? true
        resizeFirst = try c.decodeIfPresent(Bool.self, forKey: .resizeFirst) ?? false
        let stored = try c.decodeIfPresent(ActionStep.self, forKey: .resize)
        resize = stored.flatMap { $0.kind == .resize ? $0 : nil } ?? Recipe.noResize
        watermark = try c.decodeIfPresent(ActionStep.self, forKey: .watermark).flatMap { $0.kind == .watermark ? $0 : nil } ?? Recipe.noWatermark
        guard version < 3 else { return }
        var resizeIsLast = try decoder.container(keyedBy: OldKeys.self).decodeIfPresent(Bool.self, forKey: .resizeAfterActions) ?? false
        // A recipe of the first version kept the resize in the chain. One resize at the start or
        // at the end of the chain becomes the resize of the conversion, in the same place.
        if version < 2, stored == nil, actions.filter({ $0.kind == .resize }).count == 1,
           let i = actions.firstIndex(where: { $0.kind == .resize }), i == 0 || i == actions.count - 1 {
            resizeIsLast = i > 0
            resize = actions.remove(at: i)
        }
        // A resize that is on keeps its place; one that is off takes the usual one.
        resizeFirst = resize.isEnabled && !resizeIsLast
        takeWatermark()
        version = Recipe.currentVersion
    }

    /// The versions before the third kept every watermark in the chain. The last one becomes the
    /// watermark of the conversion, when the picture stays what it was: nothing that changes the look,
    /// apart from texts, comes after it, and a resize that follows the chain does not have to scale it.
    /// The others stay in the chain.
    private mutating func takeWatermark() {
        guard let i = actions.lastIndex(where: { $0.kind == .watermark }),
              actions[(i + 1)...].allSatisfy({ !$0.isEnabled || $0.kind == .text || !$0.changesLook }),
              !(resize.isEnabled && !resizeFirst && actions[i].isMeasuredInPixels) else { return }
        watermark = actions.remove(at: i)
        watermark.isEnabled = watermark.isEnabled && actionsEnabled
    }

    /// Readable JSON, with sorted keys.
    public func jsonData() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }

    public init(jsonData: Data) throws {
        self = try JSONDecoder().decode(Recipe.self, from: jsonData)
    }

    public func save(to url: URL) throws { try jsonData().write(to: url, options: .atomic) }

    /// The same recipe with every output setting inside its range. The converter works on this copy.
    public func sanitized() -> Recipe {
        var r = self
        r.output = output.sanitized()
        return r
    }

    public init(contentsOf url: URL) throws { try self.init(jsonData: Data(contentsOf: url)) }
}
