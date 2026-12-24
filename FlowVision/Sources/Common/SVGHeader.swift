//
//  SVGHeader.swift
//  Nami
//
//  What the root tag of an SVG file says about its size. Shared by the app and by its Quick Look
//  extension.
//

import Foundation

enum SVGHeader {
    /// How much of a file is read to find its root tag.
    static let length = 65_536

    /// The size declared by the root tag, with the rule `NSImage` follows: `width` and `height` as
    /// plain numbers, `px` or `pt`, each one replaced by the side of `viewBox` when it is missing
    /// or a percentage. Nil for anything else (other units, entities, UTF-16).
    static func size(_ data: Data) -> NSSize? {
        guard let root = rootAttributes(data) else { return nil }
        let box = root["viewBox"].map { value in
            value.split(whereSeparator: { $0 == "," || $0.isWhitespace }).compactMap { Double($0) }
        }
        func side(_ name: String, _ boxIndex: Int) -> Double? {
            if let value = root[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.hasSuffix("%") {
                let number = value.hasSuffix("px") || value.hasSuffix("pt") ? String(value.dropLast(2)) : value
                return Double(number)
            }
            guard let box, box.count == 4 else { return nil }
            return box[boxIndex]
        }
        guard let width = side("width", 2), let height = side("height", 3) else { return nil }
        return NSSize(width: width, height: height)
    }

    /// `width`, `height` and `viewBox` of the root `<svg>` tag, or nil if the file starts with
    /// something else.
    private static func rootAttributes(_ data: Data) -> [String: String]? {
        let bytes = [UInt8](data.prefix(length))
        guard !bytes.prefix(4).contains(0) else { return nil }
        let quotes = [UInt8(ascii: "\""), UInt8(ascii: "'")]
        var i = 0
        func isSpace(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
        func starts(_ text: String) -> Bool { bytes[i...].starts(with: text.utf8) }
        func skip(past text: String) -> Bool {
            while i < bytes.count {
                if starts(text) { i += text.utf8.count; return true }
                i += 1
            }
            return false
        }
        // A document type may hold declarations between square brackets.
        func skipDocumentType() {
            var depth = 0, quote: UInt8 = 0
            while i < bytes.count {
                let byte = bytes[i]
                i += 1
                if quote != 0 {
                    if byte == quote { quote = 0 }
                } else if quotes.contains(byte) {
                    quote = byte
                } else if byte == UInt8(ascii: "[") {
                    depth += 1
                } else if byte == UInt8(ascii: "]") {
                    depth -= 1
                } else if byte == UInt8(ascii: ">"), depth == 0 {
                    return
                }
            }
        }
        while true {
            guard let open = bytes[i...].firstIndex(of: UInt8(ascii: "<")) else { return nil }
            i = open
            if starts("<?") {
                guard skip(past: "?>") else { return nil }
            } else if starts("<!--") {
                guard skip(past: "-->") else { return nil }
            } else if starts("<!") {
                skipDocumentType()
            } else {
                break
            }
        }
        i += 1
        func name() -> String {
            let start = i
            while i < bytes.count, !isSpace(bytes[i]), !"=>/".utf8.contains(bytes[i]) { i += 1 }
            return String(decoding: bytes[start..<i], as: UTF8.self)
        }
        guard name().split(separator: ":").last == "svg" else { return nil }
        var result: [String: String] = [:]
        while i < bytes.count {
            while i < bytes.count, isSpace(bytes[i]) { i += 1 }
            guard i < bytes.count else { return nil }
            if bytes[i] == UInt8(ascii: ">") || bytes[i] == UInt8(ascii: "/") { return result }
            let attribute = name()
            while i < bytes.count, isSpace(bytes[i]) || bytes[i] == UInt8(ascii: "=") { i += 1 }
            guard !attribute.isEmpty, i < bytes.count, quotes.contains(bytes[i]),
                  let end = bytes[(i + 1)...].firstIndex(of: bytes[i]) else { return nil }
            if ["width", "height", "viewBox"].contains(attribute) {
                let value = String(decoding: bytes[(i + 1)..<end], as: UTF8.self)
                guard !value.contains("&") else { return nil }
                result[attribute] = value
            }
            i = end + 1
        }
        return nil
    }

    /// The proportions of the first artboard, as WebKit shows it: `width` and `height` if both are
    /// lengths in the same unit, else `viewBox`. Nil if the root tag does not say.
    static func artboard(_ data: Data) -> CGSize? {
        guard let root = rootAttributes(data) else { return nil }
        func length(_ name: String) -> (value: Double, unit: Substring)? {
            guard let text = root[name]?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
            let digits = text.prefix { $0.isNumber || "+-.eE".contains($0) }
            // The e of `em` is not an exponent
            let number = digits.last.map { "eE".contains($0) } == true ? digits.dropLast() : digits
            guard let value = Double(number), value.isFinite, value > 0 else { return nil }
            return (value, text[number.endIndex...])
        }
        if let width = length("width"), let height = length("height"), width.unit == height.unit, width.unit != "%" {
            return CGSize(width: width.value, height: height.value)
        }
        let box = (root["viewBox"] ?? "").split(whereSeparator: { $0 == "," || $0.isWhitespace }).compactMap { Double($0) }
        guard box.count == 4, box[2].isFinite, box[3].isFinite, box[2] > 0, box[3] > 0 else { return nil }
        return CGSize(width: box[2], height: box[3])
    }
}
