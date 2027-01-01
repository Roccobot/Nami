import AppKit
import NamiAnnotateCore
import NamiConvertCore

/// What the app that hosts the editor lends it, so that the picture behaves as in the rest of the app.
public enum AnnotateHost {
    /// Above its actual size a picture has sharp pixels.
    public static var sharpensPixels: () -> Bool = { false }
    /// The actual size is one pixel for each point, and not for each pixel of the screen.
    public static var usesLogicalPixels: () -> Bool = { false }
    /// A scroll with its axes as the person wants them, for a wheel (`true`) or a Magic Mouse.
    public static var directed: (_ delta: CGVector, _ isWheel: Bool) -> CGVector = { delta, _ in delta }
    /// Shows a short notice, with a symbol of the system.
    public static var notify: (_ text: String, _ symbol: String) -> Void = { _, _ in }
}

/// A value read and written by more than one thread.
final class Shared<Value> {
    private var value: Value
    private let lock = NSLock()
    init(_ value: Value) { self.value = value }
    var now: Value {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); defer { lock.unlock() }; value = newValue }
    }
}

/// A picture being edited: its original, what is drawn on it and its copies.
public final class AnnotateSession: ObservableObject {
    public enum State: Equatable { case opening, ready, failed(String) }

    public let url: URL
    public let shelf: StyleShelf
    @Published public private(set) var state = State.opening
    @Published public private(set) var isSaving = false
    /// The modules are being applied to every pixel.
    @Published private(set) var isAdjusting = false
    public private(set) var source: EditSource?
    public private(set) var editor: Editor?
    /// The picture on the screen, with its modules.
    private(set) var photo: Photo?
    private(set) var scene: Scene?
    /// The copy `Save` updates.
    public private(set) var copy: (url: URL, format: EditedFormat)?
    var onPhoto: (() -> Void)?

    private let converter: NamiConverter
    private let general: () -> GeneralSettings
    private let defaults: UserDefaults
    private let work = DispatchQueue(label: "com.roccobot.nami.annotate", qos: .userInitiated)
    private var originalPhoto: Photo?
    private let round = Shared(0)
    /// Longest side of the quick previews, in pixels.
    private static let quickSide = 1_800
    /// How long the values have to rest before the modules work on every pixel.
    private static let rest = 0.35

    public init(url: URL, converter: NamiConverter, general: @escaping () -> GeneralSettings, shelf: StyleShelf? = nil, defaults: UserDefaults = .standard) {
        self.url = url; self.converter = converter; self.general = general; self.defaults = defaults
        self.shelf = shelf ?? StyleShelf(defaults: defaults)
    }

    // MARK: Opening

    public func open(completion: (() -> Void)? = nil) {
        let url = self.url, converter = self.converter
        work.async { [weak self] in
            let result = Result { () -> (EditSource, Photo) in
                let source = try EditSource(url: url, converter: converter)
                return (source, Photo(try source.original()))
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let (source, photo)): self.opened(source, photo)
                case .failure(let error): self.state = .failed(error.localizedDescription)
                }
                completion?()
            }
        }
    }

    private func opened(_ source: EditSource, _ photo: Photo) {
        self.source = source
        originalPhoto = photo
        let editor = Editor(frame: photo.frame)
        editor.onAdjust = { [weak self] in self?.adjust() }
        self.editor = editor
        show(photo)
        state = .ready
    }

    /// Stops what is being made: the window is closing.
    public func close() {
        round.now += 1
        source?.releasePixels()
    }

    private func show(_ photo: Photo) {
        guard let editor = editor else { return }
        self.photo = photo
        scene = Scene(photo: photo, pictures: editor.pictures)
        editor.tone = { [tones = photo.tones] in tones.average(in: $0.extent) }
        onPhoto?()
    }

    // MARK: Modules

    /// Follows a change of the modules: a fast likeness first, then, when the values rest, the picture as the copy has it.
    private func adjust() {
        guard let source = source, let editor = editor, let original = originalPhoto else { return }
        round.now += 1
        let turn = round.now, round = self.round, steps = editor.drawing.adjustments.active
        guard !steps.isEmpty else {
            isAdjusting = false
            return show(original)
        }
        isAdjusting = true
        work.async { [weak self] in
            guard round.now == turn else { return }
            let side = min(Self.quickSide, Int(max(source.pixelSize.width, source.pixelSize.height)))
            let quick = (try? source.quickAdjusted(steps, maxSide: side, isCancelled: { round.now != turn })).map { Photo($0) }
            DispatchQueue.main.async {
                guard let self = self, round.now == turn else { return }
                if let quick = quick { self.show(quick) }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.rest) { [weak self] in self?.adjustExactly(steps, turn) }
            }
        }
    }

    private func adjustExactly(_ steps: [ActionStep], _ turn: Int) {
        guard let source = source, round.now == turn else { return }
        let round = self.round
        work.async { [weak self] in
            guard round.now == turn else { return }
            let exact = (try? source.adjusted(steps, isCancelled: { round.now != turn })).map { Photo($0) }
            DispatchQueue.main.async {
                guard let self = self, round.now == turn else { return }
                if let exact = exact { self.show(exact) }
                self.isAdjusting = false
            }
        }
    }

    // MARK: Copies

    public var isDirty: Bool { editor?.isDirty ?? false }

    private enum Key {
        static let folder = "Annotate.folder"
        static let format = "Annotate.format"
        static let lossless = "Annotate.webpLossless"
        static let quality = "Annotate.webpQuality"
    }

    /// The format chosen last; the first is PNG. WebP can't have sides longer than its limit.
    public var usualFormat: EditedFormat {
        let last = lastWebP, webp = EditedFormat.webp(lossless: last.lossless, quality: last.quality)
        return defaults.string(forKey: Key.format) == "webp" && fits(webp) ? webp : .png
    }

    /// How the last copy in WebP was made.
    var lastWebP: (lossless: Bool, quality: Int) {
        let quality = defaults.object(forKey: Key.quality) as? Int ?? SaveChoice.standardQuality
        return (defaults.object(forKey: Key.lossless) as? Bool ?? true, min(max(quality, 1), 100))
    }

    public func fits(_ format: EditedFormat) -> Bool {
        guard let side = format.maxSide, let size = source?.pixelSize else { return true }
        return Int(max(size.width, size.height)) <= side
    }

    /// The folder of the last copy or, the first time, that of the original.
    public var usualFolder: URL {
        var isFolder: ObjCBool = false
        if let path = defaults.string(forKey: Key.folder), FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return url.deletingLastPathComponent()
    }

    /// Name of a new copy, without its extension.
    public var usualName: String { url.deletingPathExtension().lastPathComponent + T.t("copy.suffix") }

    /// Writes a copy away from the main thread.
    public func save(to destination: URL, format: EditedFormat, completion: @escaping (Error?) -> Void) {
        guard let source = source, let editor = editor, let photo = photo, !isSaving else { return completion(nil) }
        editor.endTyping()
        isSaving = true
        let drawing = editor.drawing, general = self.general(), overlay = Finish.overlay(drawing.marks, pictures: editor.pictures, tones: photo.tones)
        work.async {
            let result = Result { try source.write(drawing.adjustments.active, general: general, format: format, to: destination, overlay: overlay) }
            DispatchQueue.main.async {
                self.isSaving = false
                switch result {
                case .success:
                    self.copy = (destination, format)
                    self.remember(destination.deletingLastPathComponent(), format)
                    editor.markSaved(drawing)
                    completion(nil)
                case .failure(let error): completion(error)
                }
            }
        }
    }

    private func remember(_ folder: URL, _ format: EditedFormat) {
        defaults.set(folder.path, forKey: Key.folder)
        defaults.set(format.fileExtension, forKey: Key.format)
        if case .webp(let lossless, let quality) = format {
            defaults.set(lossless, forKey: Key.lossless)
            defaults.set(quality, forKey: Key.quality)
        }
    }

    // MARK: Images on top

    /// Lays the images of these files over the picture. It answers with the names of those that can't be opened.
    func lay(_ urls: [URL], completion: @escaping ([String]) -> Void) {
        guard let source = source else { return completion([]) }
        let converter = self.converter, pixels = max(source.pixelSize.width, source.pixelSize.height)
        work.async { [weak self] in
            let images = urls.map { url in (url, try? EditSource(url: url, converter: converter).original()) }
            DispatchQueue.main.async {
                for (url, image) in images { if let image = image { self?.editor?.lay(image, name: url.lastPathComponent, pixels: pixels) } }
                completion(images.filter { $0.1 == nil }.map { $0.0.lastPathComponent })
            }
        }
    }

    /// Lays an image that has no file.
    func lay(_ image: CGImage) {
        guard let size = source?.pixelSize else { return }
        editor?.lay(image, name: "", pixels: max(size.width, size.height))
    }

    /// The whole picture with its marks, as PNG data.
    func finished(_ completion: @escaping (Data?) -> Void) {
        guard let source = source, let editor = editor, let photo = photo else { return completion(nil) }
        editor.endTyping()
        let drawing = editor.drawing, general = self.general(), overlay = Finish.overlay(drawing.marks, pictures: editor.pictures, tones: photo.tones)
        work.async {
            let data = (try? source.rendered(drawing.adjustments.active, general: general, overlay: overlay)).flatMap(Editor.png)
            DispatchQueue.main.async { completion(data) }
        }
    }
}
