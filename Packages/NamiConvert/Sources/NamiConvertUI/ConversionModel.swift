import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NamiConvertCore

/// Localized texts of the interface.
enum L10n {
    /// The bundle with the texts of the interface.
    static let bundle = Bundle.module
    static func t(_ key: String) -> String { NSLocalizedString(key, bundle: bundle, comment: "") }
    static func f(_ key: String, _ args: CVarArg...) -> String { String(format: t(key), arguments: args) }
    /// A text with a count in it, in its singular or plural form.
    static func n(_ key: String, _ count: Int) -> String { f(count == 1 ? "\(key).one" : "\(key).other", count) }
    static func action(_ k: ActionKind) -> String { t("action.\(k.rawValue)") }
    static func category(_ c: ActionCategory) -> String { t("category.\(c.rawValue)") }
    static func param(_ key: String) -> String { t("param.\(key)") }
    static func choice(_ value: String) -> String {
        if Int(value) != nil { return value.count <= 2 && ["3", "5", "7", "9", "11", "13"].contains(value) ? "\(value) × \(value)" : value }
        if value.count == 1 { return value }
        return t("choice.\(value)")
    }

    /// Locale of the language the texts are written in: the numbers next to them follow it.
    static let locale = Locale(identifier: bundle.preferredLocalizations.first ?? "en")

    static func decimal(_ value: Double, digits: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: value)) ?? String(format: "%.\(digits)f", value)
    }
}

/// A file in the Input tab.
public struct InputItem: Identifiable, Hashable {
    public enum Status: Hashable { case waiting, working, done, skipped(String), failed(String) }
    public var id: URL { url }
    public let url: URL
    public var status: Status = .waiting
    public var output: URL?

    var statusText: String {
        switch status {
        case .waiting: return L10n.t("status.waiting")
        case .working: return L10n.t("status.working")
        case .done: return L10n.t("status.done")
        case .skipped(let why): return L10n.t("status.skipped") + ": " + why
        case .failed(let why): return L10n.t("status.failed") + ": " + why
        }
    }
}

/// A request to stop, set on one thread and read on another.
final class StopFlag {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func set() { lock.lock(); value = true; lock.unlock() }
}

/// State of the window. It only uses the public API of NamiConvertCore.
public final class ConversionModel: ObservableObject {
    public enum Tab: Hashable { case input, actions, output }

    @Published public private(set) var inputs: [InputItem] = []
    @Published public var recipe: Recipe
    @Published public var tab: Tab = .input
    @Published var selectedInputs = Set<URL>()
    @Published var selectedStep: UUID?
    @Published public private(set) var isRunning = false
    /// Files and folders are being read: the list is not complete yet.
    @Published public private(set) var isScanning = false
    /// A stop was asked: the files in progress are being finished.
    @Published public private(set) var isStopping = false
    @Published public private(set) var completed = 0
    @Published public private(set) var total = 0
    @Published public private(set) var summary: BatchSummary?
    /// Files left out the last time something was added, because the module does not convert them.
    @Published public private(set) var ignoredCount = 0

    public let converter: NamiConverter
    /// Window the questions and the panels are attached to. Without one they are shown on their own.
    public weak var window: NSWindow?

    private var handle: ConversionHandle?
    private let scanQueue = DispatchQueue(label: "NamiConvert.scan", qos: .userInitiated)
    private var scansInFlight = 0
    private var scanStop = StopFlag()
    /// The first file of the list as its name is made from, for the example of the Output tab.
    @Published private var exampleFile: FileContext?
    private var exampleRequest: URL?
    private var pendingEvents: [ConversionEvent] = []
    private var flushScheduled = false
    /// The question about a file that exists, while it is on screen: the alert and its answer.
    private var openQuestion: (alert: NSAlert, answer: (ConflictDecision) -> Void)?

    public init(urls: [URL] = [], recipe: Recipe = Recipe(), converter: NamiConverter = NamiConverter()) {
        self.recipe = recipe
        self.converter = converter
        add(urls)
    }

    // MARK: Input

    /// Adds files and folders to the list. They are read away from the main thread: `isScanning` is true
    /// until the list is complete, and `completion` is called on the main thread at that point.
    public func add(_ urls: [URL], completion: (() -> Void)? = nil) {
        guard !urls.isEmpty else { completion?(); return }
        scansInFlight += 1
        isScanning = true
        let stop = scanStop
        scanQueue.async { [weak self] in
            let found = Self.scan(urls, stop: stop)
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard !stop.isSet else {
                    self.scansInFlight -= 1
                    self.isScanning = self.scansInFlight > 0
                    completion?()
                    return
                }
                var known = Set(self.inputs.map(\.url))
                let fresh = found.images.filter { known.insert($0).inserted }
                if !fresh.isEmpty {
                    self.inputs.append(contentsOf: fresh.map { InputItem(url: $0) })
                    self.summary = nil
                }
                self.ignoredCount = found.ignored
                self.scansInFlight -= 1
                self.isScanning = self.scansInFlight > 0
                completion?()
            }
        }
    }

    /// Stops reading files and folders: what was being read does not enter the list.
    public func stopScan() {
        guard isScanning else { return }
        scanStop.set()
        scanStop = StopFlag()
    }

    struct ScanResult {
        var images: [URL] = []
        var ignored = 0
    }

    /// A folder becomes the list of the images it contains, subfolders included. Hidden files and the
    /// content of packages (an app, a photo library) are left out; the other files that are not
    /// images the module converts are counted.
    static func scan(_ urls: [URL], stop: StopFlag? = nil) -> ScanResult {
        var result = ScanResult()
        let fm = FileManager.default
        for url in urls {
            if stop?.isSet == true { return result }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { result.ignored += 1; continue }
            guard isDir.boolValue else {
                if isConvertibleImage(url) { result.images.append(url.standardizedFileURL) } else { result.ignored += 1 }
                continue
            }
            // A package (an app, a photo library) is one item to the user, not a folder of images.
            if (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true { result.ignored += 1; continue }
            var found: [URL] = []
            let files = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                      options: [.skipsHiddenFiles, .skipsPackageDescendants])
            while let file = files?.nextObject() as? URL {
                if stop?.isSet == true { return result }
                guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                if isConvertibleImage(file) { found.append(file.standardizedFileURL) } else { result.ignored += 1 }
            }
            result.images += found.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }
        return result
    }

    func chooseFiles(folders: Bool) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = folders
        panel.canChooseFiles = !folders
        if !folders { panel.allowedContentTypes = convertibleContentTypes() }
        present(panel) { [weak self] in self?.add(panel.urls) }
    }

    func removeSelectedInputs() {
        guard !isRunning, !isScanning, !selectedInputs.isEmpty else { return }
        inputs.removeAll { selectedInputs.contains($0.url) }
        selectedInputs.removeAll()
        ignoredCount = 0
        summary = nil
    }

    /// Empties the list. It does nothing while a batch is running.
    public func removeAllInputs() {
        guard !isRunning else { return }
        inputs.removeAll()
        selectedInputs.removeAll()
        ignoredCount = 0
        summary = nil
    }

    // MARK: Actions

    /// Selects an action in the Actions tab.
    public func selectStep(_ id: UUID?) { selectedStep = id }

    func addAction(_ kind: ActionKind) {
        let step = ActionStep(kind)
        if let id = selectedStep, let i = recipe.actions.firstIndex(where: { $0.id == id }) {
            recipe.actions.insert(step, at: i + 1)
        } else {
            recipe.actions.append(step)
        }
        selectedStep = step.id
    }

    func removeSelectedAction() {
        guard let id = selectedStep, let i = recipe.actions.firstIndex(where: { $0.id == id }) else { return }
        recipe.actions.remove(at: i)
        selectedStep = recipe.actions.indices.contains(i) ? recipe.actions[i].id : recipe.actions.last?.id
    }

    func moveSelectedAction(by delta: Int) {
        guard let id = selectedStep, let i = recipe.actions.firstIndex(where: { $0.id == id }) else { return }
        let j = i + delta
        guard recipe.actions.indices.contains(j) else { return }
        recipe.actions.swapAt(i, j)
    }

    func canMoveSelectedAction(by delta: Int) -> Bool {
        guard let id = selectedStep, let i = recipe.actions.firstIndex(where: { $0.id == id }) else { return false }
        return recipe.actions.indices.contains(i + delta)
    }

    func toggleAction(_ id: UUID) {
        if let i = recipe.actions.firstIndex(where: { $0.id == id }) { recipe.actions[i].isEnabled.toggle() }
    }

    func resetSelectedAction() {
        guard let id = selectedStep, let i = recipe.actions.firstIndex(where: { $0.id == id }) else { return }
        recipe.actions[i].params = recipe.actions[i].kind.defaultParams
    }

    /// Lets the person choose a file for a parameter of an action.
    func chooseFile(_ done: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        present(panel) { if let url = panel.url { done(url) } }
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        present(panel) { [weak self] in if let url = panel.url { self?.recipe.output.folderPath = url.path } }
    }

    // MARK: Preset

    func savePreset() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = (recipe.name.isEmpty ? "NamiConvert" : recipe.name) + ".json"
        present(panel) { [weak self] in
            guard let self = self, let url = panel.url else { return }
            self.recipe.name = url.deletingPathExtension().lastPathComponent
            do { try self.recipe.save(to: url) } catch { self.present(NSAlert(error: error)) { _ in } }
        }
    }

    func loadPreset() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        present(panel) { [weak self] in
            guard let self = self, let url = panel.url else { return }
            do {
                self.recipe = try Recipe(contentsOf: url)
                self.recipe.name = url.deletingPathExtension().lastPathComponent
                self.selectedStep = self.recipe.actions.first?.id
            } catch {
                let a = NSAlert()
                a.messageText = L10n.t("error.presetTitle")
                a.informativeText = error.localizedDescription
                self.present(a) { _ in }
            }
        }
    }

    // MARK: Questions and panels

    /// Shows a panel attached to the window, so that the rest of the app stays in use.
    private func present(_ panel: NSSavePanel, then: @escaping () -> Void) {
        let done: (NSApplication.ModalResponse) -> Void = { if $0 == .OK { then() } }
        if let window = windowForSheet() {
            panel.beginSheetModal(for: window, completionHandler: done)
        } else {
            panel.begin(completionHandler: done)
        }
    }

    /// The window on screen. In the Dock it comes back first: a question shown on its own would
    /// stop the whole app until its answer.
    private func windowForSheet() -> NSWindow? {
        guard let window = window else { return nil }
        if window.isMiniaturized { window.deminiaturize(nil) }
        return window.isVisible ? window : nil
    }

    private func present(_ alert: NSAlert, then: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window = windowForSheet() {
            alert.beginSheetModal(for: window, completionHandler: then)
        } else {
            then(alert.runModal())
        }
    }

    // MARK: Conversion

    var canStart: Bool { !isRunning && !isScanning && !inputs.isEmpty }

    /// Starts the batch, after the questions that have to come first.
    public func start() {
        guard canStart else { return }
        let output = recipe.output
        if output.destination == .folder && output.folderPath.trimmingCharacters(in: .whitespaces).isEmpty {
            tab = .output
            let a = NSAlert()
            a.messageText = L10n.t("error.noFolder")
            present(a) { _ in }
            return
        }
        // The Output tab says that this Mac can't write the format.
        guard output.format.isWritable else { tab = .output; return }
        // The confirmation comes only when an original can really be replaced without a question.
        guard converter.mayReplaceOriginals(inputs.map(\.url), recipe: recipe) else {
            start(askingConflicts: true)
            return
        }
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = L10n.t("confirm.originals")
        a.informativeText = L10n.t("confirm.originalsDetail")
        // The safe answer is the default one.
        a.addButton(withTitle: L10n.t("confirm.cancel"))
        a.addButton(withTitle: L10n.t("confirm.overwrite")).hasDestructiveAction = true
        present(a) { [weak self] response in
            if response == .alertSecondButtonReturn { self?.start(askingConflicts: true) }
        }
    }

    /// Starts without questions (for the tests and the automatic mode): with the rule 'ask',
    /// the files that exist are skipped.
    public func start(askingConflicts: Bool) {
        guard canStart else { return }
        // On a copy: every change of the published list updates the window.
        var items = inputs
        for i in items.indices { items[i].status = .waiting; items[i].output = nil }
        inputs = items
        isRunning = true; isStopping = false; completed = 0; total = inputs.count; summary = nil
        pendingEvents.removeAll()
        let urls = inputs.map(\.url)
        let ask: ((ConflictQuestion, @escaping (ConflictDecision) -> Void) -> Void)? = askingConflicts ? { [weak self] question, reply in
            guard let self = self else { reply(ConflictDecision(.skip)); return }
            self.askConflict(question, reply: reply)
        } : nil
        handle = converter.convert(urls, recipe: recipe, conflictHandler: ask) { [weak self] event in
            self?.enqueue(event)
        }
    }

    /// Stops the batch: the files in progress are finished, the others do not start.
    public func stop() {
        guard isRunning else { return }
        handle?.cancel()
        isStopping = true
        // A question left on screen would keep the batch from ending: its file is skipped.
        if let question = openQuestion {
            openQuestion = nil
            question.answer(ConflictDecision(.skip))
            let sheet = question.alert.window
            sheet.sheetParent?.endSheet(sheet, returnCode: .cancel)
        }
    }

    /// The events are applied together several times a second: with many small files, one update of
    /// the list for each event would keep the window busy.
    private func enqueue(_ event: ConversionEvent) {
        pendingEvents.append(event)
        if case .finished = event { flushEvents(); return }
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.flushEvents() }
    }

    private func flushEvents() {
        flushScheduled = false
        guard !pendingEvents.isEmpty else { return }
        var items = inputs
        var done = completed
        var count = total
        var finished: BatchSummary?
        for event in pendingEvents {
            switch event {
            case .started(let n):
                count = n
            case .fileStarted(let index, _):
                if items.indices.contains(index) { items[index].status = .working }
            case .fileFinished(let r):
                done += 1
                guard items.indices.contains(r.index) else { continue }
                switch r.status {
                case .converted: items[r.index].status = .done
                case .skipped(let why): items[r.index].status = .skipped(why)
                case .failed(let why): items[r.index].status = .failed(why)
                }
                items[r.index].output = r.outputs.first
            case .finished(let s):
                finished = s
            }
        }
        pendingEvents.removeAll()
        inputs = items
        completed = done
        total = count
        if let s = finished {
            summary = s
            isRunning = false
            isStopping = false
            handle = nil
        }
    }

    private func askConflict(_ question: ConflictQuestion, reply: @escaping (ConflictDecision) -> Void) {
        // A question that arrives while the batch is being stopped is not shown: its file is skipped.
        guard isRunning, !isStopping else { return reply(ConflictDecision(.skip)) }
        let a = NSAlert()
        a.messageText = L10n.f("conflict.question", question.existing.lastPathComponent)
        a.informativeText = question.replacesSource
            ? L10n.t("conflict.detailOriginal")
            : L10n.f("conflict.detail", (question.existing.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
        if question.replacesSource { a.alertStyle = .warning }
        // The answer that loses nothing is the default one.
        a.addButton(withTitle: L10n.t("conflict.button.rename"))
        a.addButton(withTitle: L10n.t("conflict.button.skip"))
        a.addButton(withTitle: L10n.t("conflict.button.replace")).hasDestructiveAction = true
        a.showsSuppressionButton = true
        a.suppressionButton?.title = L10n.t(question.replacesSource ? "conflict.applyAllOriginals" : "conflict.applyAll")
        // The engine takes one answer: the one a stop gives comes before the alert is closed.
        var answered = false
        let answer: (ConflictDecision) -> Void = { decision in
            guard !answered else { return }
            answered = true
            reply(decision)
        }
        openQuestion = (a, answer)
        present(a) { [weak self] response in
            if self?.openQuestion?.alert === a { self?.openQuestion = nil }
            let all = a.suppressionButton?.state == .on
            switch response {
            case .alertFirstButtonReturn: answer(ConflictDecision(.rename, applyToAll: all))
            case .alertThirdButtonReturn: answer(ConflictDecision(.replace, applyToAll: all))
            default: answer(ConflictDecision(.skip, applyToAll: all))
            }
        }
    }

    // MARK: Helpers for the views

    public var progressText: String {
        if isScanning { return L10n.t("input.scanning") }
        if let s = summary {
            return L10n.f(s.cancelled ? "bar.summaryStopped" : "bar.summary",
                          s.converted, s.skipped, s.failed, L10n.decimal(s.seconds, digits: 1))
        }
        if isRunning { return isStopping ? L10n.t("bar.stopping") : L10n.f("bar.progress", completed, total) }
        return L10n.n("input.count", inputs.count)
    }

    func stepBinding(_ id: UUID) -> Binding<ActionStep>? {
        guard let initial = recipe.actions.first(where: { $0.id == id }) else { return nil }
        return Binding(get: { [weak self] in
            self?.recipe.actions.first(where: { $0.id == id }) ?? initial
        }, set: { [weak self] v in
            guard let self = self, let i = self.recipe.actions.firstIndex(where: { $0.id == id }) else { return }
            self.recipe.actions[i] = v
        })
    }

    /// What the pattern of the name takes from inside the original, and not from its name.
    private static let namesFromContent = ["{width", "{height", "{taken", "{make", "{model", "{lens", "{iso", "{title",
                                           "{author", "{copyright", "{keywords", "{latitude", "{longitude"]

    /// Reads the first file of the list away from the main thread, once, when the name needs its content.
    private func readExample(_ url: URL) {
        guard exampleRequest != url, Self.namesFromContent.contains(where: recipe.output.filenamePattern.contains) else { return }
        exampleRequest = url
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let file = FileContext(reading: url)
            DispatchQueue.main.async {
                guard let self = self, self.exampleRequest == url else { return }
                self.exampleFile = file
            }
        }
    }

    /// The formats a batch that keeps the format of the originals writes, in the order of the menu.
    var formatsOfInputs: [OutputFormat] {
        let extensions = Set(inputs.map { $0.url.pathExtension.lowercased() })
        let formats = Set(extensions.map { OutputFormat.resolved(.sameAsSource, sourceType: UTType(filenameExtension: $0)?.identifier) })
        return OutputFormat.allCases.filter(formats.contains)
    }

    /// The name the first file of the list would get, with a made-up final size: the real one is known after the work.
    var exampleName: String {
        let url = inputs.first?.url ?? URL(fileURLWithPath: "/Users/me/Pictures/IMG_0001.HEIC")
        if !inputs.isEmpty { readExample(url) }
        let ctx = exampleFile.flatMap { $0.url == url ? $0 : nil } ?? FileContext(url: url, index: 0, sourceSize: CGSize(width: 4032, height: 3024))
        let format = OutputFormat.resolved(recipe.output.format, sourceType: UTType(filenameExtension: url.pathExtension)?.identifier)
        // A file that keeps the format of its original keeps its extension as well.
        let ext = recipe.output.format == .sameAsSource ? format.fileExtension(keeping: url.pathExtension) : format.fileExtension
        return FileNamer(counterStart: recipe.output.counterStart).fileName(
            pattern: recipe.output.filenamePattern, file: ctx, outputSize: CGSize(width: 1920, height: 1440),
            ext: ext, letterCase: recipe.output.letterCase)
    }
}
