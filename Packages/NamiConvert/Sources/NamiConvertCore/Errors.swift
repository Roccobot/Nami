import Foundation

/// Errors of the module. The texts are localized (English and Italian).
public enum NamiConvertError: Error, Equatable, LocalizedError, Sendable {
    case unreadableImage
    /// The file is an image, but the module does not convert its format (the name of the format).
    case inputNotSupported(String)
    case formatNotAvailable(String)
    case writeFailed
    case renderFailed
    case emptyResult
    /// The image, or the frames of the animation together, would not fit in the memory of this Mac.
    case imageTooLarge
    /// The output format has a maximum side (name of the format, limit in pixels).
    case sideTooLong(String, Int)
    /// The output format has a maximum number of pixels (name of the format, limit in millions).
    case tooManyPixels(String, Int)
    case textTooLarge
    case missingFile(String)
    /// A watermark or a mask that takes its picture from a file, and no file has been chosen yet.
    case noFileChosen(ActionKind)
    case invalidProfile(String)
    case invalidParameter(String)
    /// The custom matrix has a wrong number of weights (the number it needs).
    case matrixWeights(Int)
    case outputExists
    case unsupportedPresetVersion(Int)
    case destinationNotSet
    case cancelled

    /// The bundle with the texts of the errors.
    static let texts = Bundle.module

    public var errorDescription: String? {
        func t(_ key: String) -> String { NSLocalizedString(key, bundle: Self.texts, comment: "") }
        func n(_ value: Int) -> String { NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal) }
        switch self {
        case .unreadableImage: return t("error.unreadableImage")
        case .inputNotSupported(let f): return String(format: t("error.inputNotSupported"), f)
        case .formatNotAvailable(let f): return String(format: t("error.formatNotAvailable"), f)
        case .writeFailed: return t("error.writeFailed")
        case .renderFailed: return t("error.renderFailed")
        case .emptyResult: return t("error.emptyResult")
        case .imageTooLarge: return t("error.imageTooLarge")
        case .sideTooLong(let f, let limit): return String(format: t("error.sideTooLong"), f, n(limit))
        case .tooManyPixels(let f, let limit): return String(format: t("error.tooManyPixels"), f, n(limit))
        case .textTooLarge: return t("error.textTooLarge")
        case .missingFile(let p): return String(format: t("error.missingFile"), p)
        case .noFileChosen(let kind): return t(kind == .mask ? "error.noFile.mask" : "error.noFile.watermark")
        case .invalidProfile(let p): return String(format: t("error.invalidProfile"), p)
        case .invalidParameter(let k): return String(format: t("error.invalidParameter"), k)
        case .matrixWeights(let count): return String(format: t("error.matrixWeights"), n(count))
        case .outputExists: return t("error.outputExists")
        case .unsupportedPresetVersion(let v): return String(format: t("error.unsupportedPresetVersion"), String(v))
        case .destinationNotSet: return t("error.destinationNotSet")
        case .cancelled: return t("error.cancelled")
        }
    }
}
