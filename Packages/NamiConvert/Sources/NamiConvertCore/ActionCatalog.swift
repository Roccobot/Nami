import Foundation

/// Groups of actions.
public enum ActionCategory: String, CaseIterable, Codable, Sendable {
    case geometry, color, adjustments, filters, overlays, metadata
}

/// Kind of a parameter: the interface is built from it and its values are checked against it.
public enum ParamKind: Hashable, Sendable {
    case integer(ClosedRange<Int>)
    case decimal(ClosedRange<Double>, step: Double)
    case toggle
    /// A choice among text keys.
    case choice([String])
    case color
    case text
    /// Path of a file (an image or a profile).
    case file
    /// Name of a font family. Empty: the font of the action.
    case font
}

/// Description of a parameter.
public struct ParamSpec: Hashable, Sendable {
    public let key: String
    public let kind: ParamKind
    public let defaultValue: ParamValue
    /// The parameter only matters when another parameter has one of these values.
    public let visibleWhen: (key: String, values: [String])?

    init(_ key: String, _ kind: ParamKind, _ def: ParamValue, when: (String, [String])? = nil) {
        self.key = key; self.kind = kind; self.defaultValue = def
        self.visibleWhen = when.map { (key: $0.0, values: $0.1) }
    }

    public static func == (a: ParamSpec, b: ParamSpec) -> Bool { a.key == b.key && a.kind == b.kind && a.defaultValue == b.defaultValue }
    public func hash(into h: inout Hasher) { h.combine(key); h.combine(kind); h.combine(defaultValue) }
}

private let anchors = ["topLeft", "top", "topRight", "left", "center", "right", "bottomLeft", "bottom", "bottomRight"]

/// Every available action.
public enum ActionKind: String, Codable, CaseIterable, Sendable {
    // Geometry
    case resize, crop, autoCrop, canvasResize, rotate, mirror, autoOrient, losslessRotate, addBorder, roundCorners
    case aspectPad, deskew, blurredFrame
    // Color
    case grayscale, reduceColors, bitDepth, replaceColor, colorToTransparent, swapChannels, invert, sepia, threshold
    case convertProfile, assignProfile
    case desaturate, extractChannel, removeAlpha, clearTransparent, monoMixer
    // Adjustments
    case brightnessContrast, gamma, exposure, hueSaturationLightness, vibrance, levels, curves, autoLevels
    case autoContrast, equalize, colorBalance, temperatureTint, shadowsHighlights, posterize, solarize
    case normalize, blackWhitePoints, autoWhiteBalance
    // Filters
    case gaussianBlur, boxBlur, motionBlur, sharpen, unsharpMask, median, noiseReduction, addNoise, emboss
    case edgeDetect, erodeDilate, customMatrix
    case soften, enhanceDetails
    // Overlays
    case watermark, text, mask, qrCode
    // Metadata
    case removeMetadata, removeGPS, editIPTC, shiftDate, setResolution

    public var category: ActionCategory {
        switch self {
        case .resize, .crop, .autoCrop, .canvasResize, .rotate, .mirror, .autoOrient, .losslessRotate, .addBorder, .roundCorners,
             .aspectPad, .deskew, .blurredFrame:
            return .geometry
        case .grayscale, .reduceColors, .bitDepth, .replaceColor, .colorToTransparent, .swapChannels, .invert, .sepia,
             .threshold, .convertProfile, .assignProfile, .desaturate, .extractChannel, .removeAlpha, .clearTransparent, .monoMixer:
            return .color
        case .brightnessContrast, .gamma, .exposure, .hueSaturationLightness, .vibrance, .levels, .curves, .autoLevels,
             .autoContrast, .equalize, .colorBalance, .temperatureTint, .shadowsHighlights, .posterize, .solarize,
             .normalize, .blackWhitePoints, .autoWhiteBalance:
            return .adjustments
        case .gaussianBlur, .boxBlur, .motionBlur, .sharpen, .unsharpMask, .median, .noiseReduction, .addNoise, .emboss,
             .edgeDetect, .erodeDilate, .customMatrix, .soften, .enhanceDetails:
            return .filters
        case .watermark, .text, .mask, .qrCode:
            return .overlays
        case .removeMetadata, .removeGPS, .editIPTC, .shiftDate, .setResolution:
            return .metadata
        }
    }

    /// The action only changes the metadata, not the pixels.
    public var isMetadataOnly: Bool { category == .metadata && self != .setResolution }

    public var defaultParams: [String: ParamValue] { ActionKind.defaults[self] ?? [:] }

    /// Default values of every action, built once.
    private static let defaults: [ActionKind: [String: ParamValue]] = Dictionary(uniqueKeysWithValues: allCases.map { kind in
        (kind, Dictionary(uniqueKeysWithValues: kind.paramSpecs.map { ($0.key, $0.defaultValue) }))
    })

    /// How a value is checked when an action reads it.
    enum ParamCheck {
        /// A number moves to the nearest end of the range.
        case range(ClosedRange<Double>)
        /// An angle wraps around the range.
        case wrap(ClosedRange<Double>)
        /// A choice outside the list gives way to the default value.
        case choices(Set<String>)
    }

    /// Angles: a value outside the range is the same direction, not a mistake.
    private static let angles: Set<String> = ["rotate.angle", "motionBlur.angle", "text.angle", "hueSaturationLightness.hue"]

    /// Checks of every parameter, built once from `paramSpecs`.
    static let checks: [ActionKind: [String: ParamCheck]] = Dictionary(uniqueKeysWithValues: allCases.map { kind in
        var table: [String: ParamCheck] = [:]
        for spec in kind.paramSpecs {
            let isAngle = angles.contains(kind.rawValue + "." + spec.key)
            switch spec.kind {
            case .integer(let r):
                let range = Double(r.lowerBound)...Double(r.upperBound)
                table[spec.key] = isAngle ? .wrap(range) : .range(range)
            case .decimal(let r, _):
                table[spec.key] = isAngle ? .wrap(r) : .range(r)
            case .choice(let list):
                table[spec.key] = .choices(Set(list))
            case .toggle, .color, .text, .file, .font:
                break
            }
        }
        return (kind, table)
    })

    /// Parameters, in the order in which they are shown.
    public var paramSpecs: [ParamSpec] {
        typealias P = ParamSpec
        let px = ParamKind.integer(0...99_999)
        let offset = ParamKind.integer(-9_999...9_999)
        let position = ParamKind.integer(-99_999...99_999)
        switch self {
        // MARK: Geometry
        case .resize:
            return [
                P("mode", .choice(["fit", "fill", "longestSide", "shortestSide", "megapixels", "width", "height"]), .text("fit")),
                P("unit", .choice(["pixels", "percent", "inches", "centimeters", "millimeters"]), .text("pixels"),
                  when: ("mode", ["fit", "fill", "longestSide", "shortestSide", "width", "height"])),
                P("width", .decimal(0...99_999, step: 1), .number(1920), when: ("mode", ["fit", "fill", "longestSide", "shortestSide", "width"])),
                P("height", .decimal(0...99_999, step: 1), .number(1080), when: ("mode", ["fit", "fill", "height"])),
                P("megapixels", .decimal(0.1...1_000, step: 0.1), .number(2), when: ("mode", ["megapixels"])),
                P("keepRatio", .toggle, .bool(true), when: ("mode", ["fit", "fill"])),
                P("followOrientation", .toggle, .bool(false), when: ("mode", ["fit"])),
                P("scaling", .choice(["always", "reduceOnly", "enlargeOnly"]), .text("always")),
                P("filter", .choice(["lanczos", "bicubic", "bilinear", "nearest"]), .text("lanczos")),
                P("linearLight", .toggle, .bool(false))
            ]
        case .crop:
            return [
                P("method", .choice(["rectangle", "edges"]), .text("rectangle")),
                P("anchor", .choice(anchors), .text("topLeft"), when: ("method", ["rectangle"])),
                P("x", position, .number(0), when: ("method", ["rectangle"])),
                P("y", position, .number(0), when: ("method", ["rectangle"])),
                P("width", px, .number(800), when: ("method", ["rectangle"])),
                P("height", px, .number(600), when: ("method", ["rectangle"])),
                P("top", px, .number(0), when: ("method", ["edges"])),
                P("bottom", px, .number(0), when: ("method", ["edges"])),
                P("left", px, .number(0), when: ("method", ["edges"])),
                P("right", px, .number(0), when: ("method", ["edges"]))
            ]
        case .autoCrop:
            return [
                P("reference", .choice(["topLeft", "topRight", "bottomLeft", "bottomRight", "color"]), .text("topLeft")),
                P("color", .color, .color(.white), when: ("reference", ["color"])),
                P("tolerance", .integer(0...255), .number(16))
            ]
        case .canvasResize:
            return [
                P("mode", .choice(["absolute", "relative", "squareLongest", "squareShortest"]), .text("relative")),
                P("unit", .choice(["pixels", "percent"]), .text("pixels"), when: ("mode", ["absolute", "relative"])),
                P("width", .integer(-99_999...99_999), .number(100), when: ("mode", ["absolute", "relative"])),
                P("height", .integer(-99_999...99_999), .number(100), when: ("mode", ["absolute", "relative"])),
                P("anchor", .choice(anchors), .text("center")),
                P("color", .color, .color(.white))
            ]
        case .rotate:
            return [
                P("angle", .decimal(-180...180, step: 0.1), .number(90)),
                P("apply", .choice(["all", "portraitOnly", "landscapeOnly"]), .text("all")),
                P("smooth", .toggle, .bool(true)),
                P("autoCrop", .toggle, .bool(false)),
                P("background", .color, .color(.white))
            ]
        case .mirror:
            return [P("direction", .choice(["horizontal", "vertical"]), .text("horizontal"))]
        case .autoOrient:
            return []
        case .losslessRotate:
            return [P("transform", .choice(["rotate90", "rotate180", "rotate270", "flipHorizontal", "flipVertical"]), .text("rotate90"))]
        case .addBorder:
            return [
                P("width", .integer(1...999), .number(10)),
                P("color", .color, .color(.white)),
                P("enlargeCanvas", .toggle, .bool(true))
            ]
        case .roundCorners:
            return [
                P("radius", .integer(1...9_999), .number(32)),
                P("fill", .choice(["transparent", "color"]), .text("transparent")),
                P("color", .color, .color(.white), when: ("fill", ["color"]))
            ]
        case .aspectPad:
            return [
                P("ratio", .text, .text("16:9")),
                P("orientation", .choice(["auto", "landscape", "portrait"]), .text("auto")),
                P("color", .color, .color(.white))
            ]
        case .deskew:
            return [
                P("maxAngle", .integer(1...45), .number(10)),
                P("background", .color, .color(.white))
            ]
        case .blurredFrame:
            return [
                P("canvas", .choice(["squareLongest", "sameAsImage", "custom"]), .text("squareLongest")),
                P("width", px, .number(1080), when: ("canvas", ["custom"])),
                P("height", px, .number(1080), when: ("canvas", ["custom"])),
                P("margin", .integer(0...40), .number(5)),
                P("blur", .integer(1...100), .number(40))
            ]
        // MARK: Color
        case .grayscale:
            return [
                P("red", .decimal(0...1, step: 0.001), .number(0.299)),
                P("green", .decimal(0...1, step: 0.001), .number(0.587)),
                P("blue", .decimal(0...1, step: 0.001), .number(0.114))
            ]
        case .reduceColors:
            return [
                P("colors", .integer(2...256), .number(256)),
                P("dither", .choice(["floydSteinberg", "none"]), .text("floydSteinberg"))
            ]
        case .bitDepth:
            return [P("depth", .choice(["8", "16"]), .text("8"))]
        case .replaceColor:
            return [
                P("source", .color, .color(.white)),
                P("target", .color, .color(.black)),
                P("tolerance", .integer(0...255), .number(32))
            ]
        case .colorToTransparent:
            return [
                P("color", .color, .color(.white)),
                P("tolerance", .integer(0...100), .number(10))
            ]
        case .swapChannels:
            return [P("order", .choice(["bgr", "rbg", "brg", "grb", "gbr"]), .text("bgr"))]
        case .invert:
            return []
        case .sepia:
            return [P("intensity", .integer(0...100), .number(100))]
        case .threshold:
            return [P("level", .integer(0...255), .number(128))]
        case .convertProfile, .assignProfile:
            var specs = [
                P("profile", .choice(["sRGB", "displayP3", "adobeRGB", "genericGray", "file"]), .text("sRGB")),
                P("path", .file, .text(""), when: ("profile", ["file"]))
            ]
            if self == .convertProfile {
                specs.append(P("intent", .choice(["perceptual", "relativeColorimetric", "saturation", "absoluteColorimetric"]), .text("perceptual")))
            }
            return specs
        case .desaturate, .removeAlpha, .clearTransparent:
            return self == .removeAlpha ? [P("color", .color, .color(.white))] : []
        case .extractChannel:
            return [P("channel", .choice(["red", "green", "blue", "alpha"]), .text("red"))]
        case .monoMixer:
            return [
                P("red", .integer(-200...200), .number(40)),
                P("green", .integer(-200...200), .number(40)),
                P("blue", .integer(-200...200), .number(20))
            ]
        // MARK: Adjustments
        case .brightnessContrast:
            return [
                P("brightness", .integer(-127...127), .number(0)),
                P("contrast", .integer(-127...127), .number(0))
            ]
        case .gamma:
            return [P("gamma", .decimal(0.01...5, step: 0.01), .number(1))]
        case .exposure:
            return [P("stops", .decimal(-5...5, step: 0.1), .number(0))]
        case .hueSaturationLightness:
            return [
                P("hue", .integer(-180...180), .number(0)),
                P("saturation", .integer(-100...100), .number(0)),
                P("lightness", .integer(-100...100), .number(0))
            ]
        case .vibrance:
            return [P("amount", .integer(-100...100), .number(30))]
        case .levels:
            return [
                P("channel", .choice(["rgb", "red", "green", "blue"]), .text("rgb")),
                P("inputBlack", .integer(0...255), .number(0)),
                P("inputWhite", .integer(0...255), .number(255)),
                P("gamma", .decimal(0.1...10, step: 0.01), .number(1)),
                P("outputBlack", .integer(0...255), .number(0)),
                P("outputWhite", .integer(0...255), .number(255))
            ]
        case .curves:
            return [
                P("channel", .choice(["rgb", "red", "green", "blue"]), .text("rgb")),
                P("points", .text, .text("0,0; 64,56; 192,200; 255,255"))
            ]
        case .autoLevels, .autoContrast:
            return [P("clip", .decimal(0...10, step: 0.1), .number(0.1))]
        case .equalize:
            return []
        case .colorBalance:
            return [
                P("red", .integer(-255...255), .number(0)),
                P("green", .integer(-255...255), .number(0)),
                P("blue", .integer(-255...255), .number(0))
            ]
        case .temperatureTint:
            return [
                P("temperature", .integer(-100...100), .number(0)),
                P("tint", .integer(-100...100), .number(0))
            ]
        case .shadowsHighlights:
            return [
                P("shadows", .integer(-100...100), .number(30)),
                P("highlights", .integer(0...100), .number(0))
            ]
        case .posterize:
            return [P("levels", .integer(2...256), .number(8))]
        case .solarize:
            return [P("threshold", .integer(0...255), .number(128))]
        case .normalize:
            return []
        case .blackWhitePoints:
            return [
                P("black", .integer(0...255), .number(0)),
                P("white", .integer(0...255), .number(255))
            ]
        case .autoWhiteBalance:
            return [P("strength", .integer(0...100), .number(100))]
        // MARK: Filters
        case .gaussianBlur:
            return [P("radius", .decimal(0.1...100, step: 0.1), .number(2))]
        case .boxBlur:
            return [P("size", .choice(["3", "5", "7", "9", "11", "13"]), .text("3"))]
        case .motionBlur:
            return [
                P("radius", .decimal(1...100, step: 0.5), .number(10)),
                P("angle", .integer(0...360), .number(0))
            ]
        case .sharpen:
            return [P("amount", .integer(0...100), .number(50))]
        case .unsharpMask:
            return [
                P("radius", .decimal(0.1...100, step: 0.1), .number(3)),
                P("amount", .integer(0...500), .number(50)),
                P("threshold", .integer(0...255), .number(0))
            ]
        case .median:
            return [P("size", .choice(["3", "5", "7"]), .text("3"))]
        case .noiseReduction:
            return [
                P("level", .integer(0...100), .number(20)),
                P("sharpness", .integer(0...100), .number(40))
            ]
        case .addNoise:
            return [
                P("amount", .integer(0...100), .number(10)),
                P("monochrome", .toggle, .bool(true))
            ]
        case .emboss:
            return [P("strength", .integer(1...100), .number(50))]
        case .edgeDetect:
            return [P("strength", .choice(["light", "medium", "heavy"]), .text("medium"))]
        case .erodeDilate:
            return [
                P("operation", .choice(["erode", "dilate"]), .text("erode")),
                P("radius", .integer(1...50), .number(1))
            ]
        case .customMatrix:
            return [
                P("size", .choice(["3", "5"]), .text("3")),
                P("weights", .text, .text("0,-1,0, -1,5,-1, 0,-1,0")),
                P("normalize", .toggle, .bool(true)),
                P("bias", .decimal(-1...1, step: 0.01), .number(0))
            ]
        case .soften, .enhanceDetails:
            return [P("amount", .integer(0...100), .number(50))]
        // MARK: Overlays
        case .qrCode:
            return [
                P("text", .text, .text("https://maps.apple.com/?ll={latitude},{longitude}")),
                P("anchor", .choice(anchors), .text("bottomRight")),
                P("margin", .integer(0...9_999), .number(16)),
                P("percent", .integer(1...100), .number(15)),
                P("correction", .choice(["L", "M", "Q", "H"]), .text("M")),
                P("color", .color, .color(.black)),
                P("background", .color, .color(.white))
            ]
        case .watermark:
            return [
                P("path", .file, .text("")),
                P("opacity", .integer(1...100), .number(50)),
                P("anchor", .choice(anchors), .text("bottomRight"), when: ("sizing", ["relative", "original"])),
                P("offsetX", offset, .number(-16), when: ("sizing", ["relative", "original"])),
                P("offsetY", offset, .number(-16), when: ("sizing", ["relative", "original"])),
                P("sizing", .choice(["relative", "original", "tile", "stretch"]), .text("relative")),
                P("percent", .integer(1...100), .number(20), when: ("sizing", ["relative"])),
                P("reference", .choice(["longestSide", "shortestSide", "width", "height"]), .text("longestSide"), when: ("sizing", ["relative"]))
            ]
        case .text:
            return [
                P("text", .text, .text("{name}")),
                P("anchor", .choice(anchors), .text("bottomRight")),
                P("marginX", offset, .number(16)),
                P("marginY", offset, .number(16)),
                P("angle", .integer(0...360), .number(0)),
                P("font", .font, .text("")),
                P("size", .decimal(1...9_999, step: 1), .number(32)),
                P("sizeUnit", .choice(["points", "percentHeight", "percentWidth", "percentShortest"]), .text("points")),
                P("bold", .toggle, .bool(false)),
                P("italic", .toggle, .bool(false)),
                P("color", .color, .color(.white)),
                P("opacity", .integer(0...100), .number(100)),
                P("shadow", .toggle, .bool(true)),
                P("shadowColor", .color, .color(RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.6)), when: ("shadow", ["true"])),
                P("shadowBlur", .integer(0...20), .number(4), when: ("shadow", ["true"])),
                P("background", .toggle, .bool(false)),
                P("backgroundColor", .color, .color(RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.5)), when: ("background", ["true"]))
            ]
        case .mask:
            return [
                P("shape", .choice(["ellipse", "roundedRectangle", "file"]), .text("ellipse")),
                P("path", .file, .text(""), when: ("shape", ["file"])),
                P("feather", .integer(0...500), .number(40)),
                P("invert", .toggle, .bool(false)),
                P("fill", .choice(["transparent", "color"]), .text("transparent")),
                P("color", .color, .color(.white), when: ("fill", ["color"]))
            ]
        // MARK: Metadata
        case .removeMetadata:
            return [
                P("exif", .toggle, .bool(true)),
                P("iptc", .toggle, .bool(true)),
                P("xmp", .toggle, .bool(true)),
                P("colorProfile", .toggle, .bool(false))
            ]
        case .removeGPS:
            return []
        case .editIPTC:
            return [
                P("title", .text, .text("")),
                P("description", .text, .text("")),
                P("author", .text, .text("")),
                P("copyright", .text, .text("")),
                P("keywords", .text, .text("")),
                P("keywordMode", .choice(["add", "replace"]), .text("add"))
            ]
        case .shiftDate:
            return [
                P("days", .integer(-36_500...36_500), .number(0)),
                P("hours", .integer(-23...23), .number(0)),
                P("minutes", .integer(-59...59), .number(0)),
                P("seconds", .integer(-59...59), .number(0))
            ]
        case .setResolution:
            return [
                P("dpi", .decimal(1...9_999, step: 1), .number(300)),
                P("keepPrintSize", .toggle, .bool(false))
            ]
        }
    }
}
