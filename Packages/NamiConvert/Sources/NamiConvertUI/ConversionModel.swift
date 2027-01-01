import AppKit
import Combine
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
    static func group(_ g: ActionGroup) -> String { t("group.\(g.rawValue)") }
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

/// A file of the list.
public struct InputItem: Identifiable, Hashable {
    public enum Status: Hashable { case waiting, working, done, skipped(String), failed(String) }
    public var id: URL { url }
    public let url: URL
    public var status: Status = .waiting
    /// How far the work on the file is, from 0 to 1, while it is being converted.
    public var progress = 0.0
    public var output: URL?

    var statusText: String { Self.statusText(status) }

    static func statusText(_ status: Status) -> String {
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
    /// The time of the clock of the system from which the work has to stop.
    private var deadline = UInt64.max
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return DispatchTime.now().uptimeNanoseconds >= deadline }
    /// The work has to stop, now or later.
    var hasDeadline: Bool { lock.lock(); defer { lock.unlock() }; return deadline != .max }
    func set() { set(at: .now()) }
    /// The work may go on until then.
    func set(at time: DispatchTime) { lock.lock(); deadline = min(deadline, time.uptimeNanoseconds); lock.unlock() }
}

/// State of the window. It only uses the public API of NamiConvertCore.
public final class ConversionModel: ObservableObject {
    /// What the right part of the window shows: the options of the conversion, the originals, or the
    /// files the conversion writes.
    public enum Tab: Hashable { case options, origin, destination }
    /// What the left part of the window shows over the picture.
    public enum Panel: Hashable { case actions, resize, watermark }
    /// The files the Convert button takes.
    public enum Scope: Hashable { case all, selection }

    /// The picture of the selected file.
    struct Preview {
        var image: CGImage?
        /// The picture lets the ground through.
        var isTransparent = false
        /// It is the original, not the result.
        var isOriginal = false
        /// The file it comes from.
        var url: URL?
        /// Size in pixels of the original, or of the file the conversion would write.
        var pixelSize: CGSize?
        /// Why there is no picture.
        var message: String?
        /// The picture is being made, and it takes long enough to say so.
        var isLoading = false
    }

    /// What a picture is made from.
    private struct PictureRequest: Equatable {
        let url: URL
        let isOriginal: Bool
        let recipe: Recipe
        let index: Int
        /// The longest side to make it with. Nil is every pixel.
        let side: Int?
    }

    final class PictureZoom: ObservableObject {
        @Published var value: CGFloat?
    }

    /// Width of the columns of the list: each as wide as its longest text.
    struct ColumnWidths: Hashable {
        var name: CGFloat = 220
        var folder: CGFloat = 220
        var status: CGFloat = 130
    }

    @Published public private(set) var inputs: [InputItem] = []
    @Published public var recipe: Recipe
    @Published public var tab: Tab = .options
    @Published public var panel: Panel = .actions
    @Published public var scope: Scope = .all
    @Published public private(set) var selectedInputs = Set<URL>()
    @Published public private(set) var selectedSteps = Set<UUID>()
    /// The picture is the original: only for a file the person clicks in the Source list, until a
    /// parameter changes. In every other case it is the result.
    @Published private(set) var previewsOriginal = false
    /// The zoom of the picture. Nil shows the whole picture.
    public var zoom: CGFloat? {
        get { pictureZoom.value }
        set { if newValue != pictureZoom.value { pictureZoom.value = newValue } }
    }
    /// The zoom has an object of its own: it changes many times a second, and only the picture and its
    /// buttons follow it. Here each change would update the whole window.
    let pictureZoom = PictureZoom()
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

    /// Folder and name of the file each original becomes, as known before the work.
    @Published private(set) var planned: [URL: PlannedOutput] = [:] { didSet { plannedVersion += 1 } }
    /// Tells the list that the planned names have changed.
    private(set) var plannedVersion = 0
    @Published private(set) var preview = Preview()
    @Published private(set) var widths = ColumnWidths()
    /// The general settings are on screen, in the sheet of the window.
    @Published var showsSettings = false

    public let converter: NamiConverter
    /// The general settings and the profiles.
    public let store: ConverterStore
    /// Opens the general settings where the app shows them. Without it the window shows them itself.
    public var onOpenSettings: (() -> Void)?
    /// Window the questions and the panels are attached to. Without one they are shown on their own.
    public weak var window: NSWindow?

    /// Opens the folder of the results when a conversion ends.
    public var openFolder: (URL) -> Void = { NSWorkspace.shared.open($0) }
    /// The last conversion took the whole list.
    public private(set) var convertedWholeList = false

    /// The longest sides a picture is made with, in pixels. A picture shown larger has all its pixels.
    static let previewSides = [1_600, 3_200]
    /// The longest side the picture has on the screen, in pixels.
    private var shownSide = 0
    /// The longest side asked for the picture on screen, or for the one being made. Nil is every pixel.
    private var askedSide: Int?
    private var finerPicture: DispatchWorkItem?

    private var subscriptions = Set<AnyCancellable>()
    /// The originals of the pictures, decoded once.
    private let pictures: PreviewSession
    /// The original of another file can take long to decode: the picture asked now does not wait for it.
    private let previewQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "NamiConvert.preview"
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
        return queue
    }()
    /// The picture being made.
    private var making: (request: PictureRequest, stop: StopFlag, started: DispatchTime)?
    /// The last picture asked for while another one of the same file is being made.
    private var wanted: PictureRequest?
    private var previewScheduled = false
    private let planQueue = DispatchQueue(label: "NamiConvert.plan", qos: .utility)
    private var planStop = StopFlag()
    private var textWidths: [String: CGFloat] = [:]

    private var handle: ConversionHandle?
    /// The place in the list of the files being converted: the events count from the first of them.
    private var runningRows: [Int] = []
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

    public init(urls: [URL] = [], recipe: Recipe = Recipe(), converter: NamiConverter = NamiConverter(),
                store: ConverterStore = .shared) {
        self.recipe = recipe
        self.converter = converter
        self.store = store
        pictures = PreviewSession(converter: converter)
        observe()
        add(urls)
    }

    /// The recipe the converter gets: the one of the window with the general settings.
    public var effectiveRecipe: Recipe { recipe.applying(store.general) }

    /// Keeps the planned names, the picture and the widths of the columns up to date. The names and the
    /// widths wait for a pause in the changes; the picture follows a value while it moves.
    private func observe() {
        let files = $inputs.map { $0.map(\.url) }.removeDuplicates()
        files.combineLatest($recipe.map(\.output).removeDuplicates())
            .debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.plan() }
            .store(in: &subscriptions)
        // Whatever changes in the conversion, the picture goes back to the result.
        $recipe.removeDuplicates().dropFirst().map { _ in () }
            .merge(with: store.$general.removeDuplicates().dropFirst().map { _ in () }, $tab.removeDuplicates().dropFirst().map { _ in () })
            .sink { [weak self] in if self?.previewsOriginal == true { self?.previewsOriginal = false } }
            .store(in: &subscriptions)
        files.combineLatest($selectedInputs.removeDuplicates(), $previewsOriginal.removeDuplicates(), $recipe.removeDuplicates())
            .map { _ in () }
            .merge(with: store.$general.removeDuplicates().map { _ in () })
            .sink { [weak self] in self?.schedulePreview() }
            .store(in: &subscriptions)
        $inputs.map { _ in () }.merge(with: $planned.map { _ in () }, $tab.map { _ in () })
            .debounce(for: .milliseconds(50), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.measureColumns() }
            .store(in: &subscriptions)
        store.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &subscriptions)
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
                    // The first file of a new list is selected: its picture shows what the parameters do.
                    if self.inputs.isEmpty { self.selectedInputs = [fresh[0]] }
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

    /// Lets the person choose files and folders together.
    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.message = L10n.t("input.addMessage")
        // Folders stay available whatever the types.
        panel.allowedContentTypes = convertibleContentTypes()
        present(panel) { [weak self] in self?.addShowing(panel.urls) }
    }

    /// Adds what the person has chosen or dropped, and shows the list with it.
    public func addShowing(_ urls: [URL]) {
        guard !isRunning, !urls.isEmpty else { return }
        tab = .origin
        add(urls)
    }

    /// The files the person clicks in the list. In the Source list the picture becomes the original.
    func chooseInputs(_ urls: Set<URL>) {
        if selectedInputs != urls { selectedInputs = urls }
        let original = tab == .origin && !urls.isEmpty
        if previewsOriginal != original { previewsOriginal = original }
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
        releasePictures()
    }

    // MARK: Actions

    /// Selects an action of the chain, or none.
    public func selectStep(_ id: UUID?) { selectedSteps = id.map { [$0] } ?? [] }
    func selectSteps(_ ids: Set<UUID>) { if selectedSteps != ids { selectedSteps = ids } }

    /// The one action selected: the one whose values can be changed.
    var selectedStep: UUID? { selectedSteps.count == 1 ? selectedSteps.first : nil }
    private var selectedStepIndex: Int? { selectedStep.flatMap { id in recipe.actions.firstIndex { $0.id == id } } }

    func addAction(_ kind: ActionKind) {
        let step = ActionStep(kind)
        var next = recipe
        next.add(step)
        // An action is added to be applied.
        next.actionsEnabled = true
        recipe = next
        selectStep(step.id)
    }

    func removeSelectedActions() {
        guard let first = recipe.actions.firstIndex(where: { selectedSteps.contains($0.id) }) else { return }
        recipe.actions.removeAll { selectedSteps.contains($0.id) }
        selectStep(recipe.actions.indices.contains(first) ? recipe.actions[first].id : recipe.actions.last?.id)
    }

    func moveSelectedAction(by delta: Int) {
        guard let i = selectedStepIndex, recipe.actions.indices.contains(i + delta) else { return }
        recipe.actions.swapAt(i, i + delta)
    }

    func canMoveSelectedAction(by delta: Int) -> Bool {
        selectedStepIndex.map { recipe.actions.indices.contains($0 + delta) } ?? false
    }

    func toggleAction(_ id: UUID) {
        if let i = recipe.actions.firstIndex(where: { $0.id == id }) { recipe.actions[i].isEnabled.toggle() }
    }

    func resetSelectedAction() {
        guard let i = selectedStepIndex else { return }
        recipe.actions[i].params = recipe.actions[i].kind.defaultParams
    }

    /// The resize, for its panel: a value changed there is a value to apply.
    var resizeStep: Binding<ActionStep> {
        Binding(get: { [weak self] in self?.recipe.resize ?? Recipe.noResize }, set: { [weak self] step in
            guard let self = self else { return }
            var next = step
            if next.params != self.recipe.resize.params { next.isEnabled = true }
            if next != self.recipe.resize { self.recipe.resize = next }
        })
    }

    /// The watermark, for its panel: a value changed there is a value to apply.
    var watermarkStep: Binding<ActionStep> {
        Binding(get: { [weak self] in self?.recipe.watermark ?? Recipe.noWatermark }, set: { [weak self] step in
            guard let self = self else { return }
            var next = step
            if next.params != self.recipe.watermark.params { next.isEnabled = true }
            if next != self.recipe.watermark { self.recipe.watermark = next }
        })
    }

    /// What keeps the watermark from being drawn, when it is on: it has no file, or its file is not there.
    var watermarkProblem: String? {
        guard recipe.watermark.isEnabled else { return nil }
        let path = recipe.watermark.text("path")
        if path.isEmpty { return L10n.t("watermark.noFile") }
        let isThere = FileManager.default.fileExists(atPath: (path as NSString).expandingTildeInPath)
        return isThere ? nil : NamiConvertError.missingFile(path).localizedDescription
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
        present(panel) { [weak self] in if let url = panel.url { self?.recipe.output.folderPath = Recipe.portable(url.path) } }
    }

    // MARK: Questions and panels

    /// Shows a panel attached to the window, so that the rest of the app stays in use.
    func present(_ panel: NSSavePanel, then: @escaping () -> Void) {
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

    func present(_ alert: NSAlert, then: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window = windowForSheet() {
            alert.beginSheetModal(for: window, completionHandler: then)
        } else {
            then(alert.runModal())
        }
    }

    // MARK: Conversion

    /// The files the Convert button takes, in the order of the list.
    var filesToConvert: [URL] {
        let all = inputs.map(\.url)
        return scope == .all ? all : all.filter(selectedInputs.contains)
    }

    var canStart: Bool { !isRunning && !isScanning && !inputs.isEmpty && (scope == .all || !selectedInputs.isEmpty) }

    /// Starts the batch, after the questions that have to come first.
    public func start() {
        guard canStart else { return }
        begin(filesToConvert, askingConflicts: true)
    }

    /// Starts without questions (for the tests and the automatic mode): with the rule 'ask',
    /// the files that exist are skipped.
    public func start(askingConflicts: Bool) {
        guard canStart else { return }
        begin(filesToConvert, askingConflicts: askingConflicts)
    }

    func canConvert(only url: URL) -> Bool { !isRunning && !isScanning && inputs.contains { $0.url == url } }

    /// Converts one file of the list, whatever is selected.
    public func convert(only url: URL) {
        guard canConvert(only: url) else { return }
        begin([url], askingConflicts: true)
    }

    /// A watermark without its file: every conversion would fail. The person chooses the image and the
    /// conversion starts, or goes back to the window.
    private func askWatermark(then start: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = L10n.t("watermark.noFileToStart")
        // The file it had is not there any more.
        if !recipe.watermark.text("path").isEmpty, let why = watermarkProblem { alert.informativeText = why }
        alert.addButton(withTitle: L10n.t("watermark.select"))
        alert.addButton(withTitle: L10n.t("confirm.cancel"))
        present(alert) { [weak self] answer in
            guard answer == .alertFirstButtonReturn else { return }
            // The question goes away before the panel of macOS comes.
            DispatchQueue.main.async {
                self?.chooseFile { url in
                    guard let self = self else { return }
                    self.recipe.watermark.params["path"] = .text(Recipe.portable(url.path))
                    DispatchQueue.main.async(execute: start)
                }
            }
        }
    }

    private func begin(_ urls: [URL], askingConflicts: Bool) {
        let output = recipe.output
        if output.destination == .folder && output.folderPath.trimmingCharacters(in: .whitespaces).isEmpty {
            tab = .options
            let a = NSAlert()
            a.messageText = L10n.t("error.noFolder")
            present(a) { _ in }
            return
        }
        // The options say that this Mac can't write the format.
        guard output.format.isWritable else { tab = .options; return }
        if askingConflicts, watermarkProblem != nil {
            return askWatermark { [weak self] in
                guard let self = self, !self.isRunning, !self.isScanning else { return }
                self.begin(urls, askingConflicts: true)
            }
        }
        let wanted = Set(urls)
        // On a copy: every change of the published list updates the window.
        var items = inputs
        runningRows = items.indices.filter { wanted.contains(items[$0].url) }
        for i in runningRows { items[i].status = .waiting; items[i].output = nil; items[i].progress = 0 }
        inputs = items
        convertedWholeList = runningRows.count == items.count
        isRunning = true; isStopping = false; completed = 0; total = runningRows.count; summary = nil
        pendingEvents.removeAll()
        // Every file will fail: the panel says why.
        if watermarkProblem != nil { panel = .watermark }
        // The list shows the files being written, each with its progress.
        tab = .destination
        let ask: ((ConflictQuestion, @escaping (ConflictDecision) -> Void) -> Void)? = askingConflicts ? { [weak self] question, reply in
            guard let self = self else { reply(ConflictDecision(.skip)); return }
            self.askConflict(question, reply: reply)
        } : nil
        // A part of the list takes the names and the folders it has in the whole list.
        handle = converter.convert(runningRows.map { items[$0].url }, among: items.map(\.url), recipe: effectiveRecipe, conflictHandler: ask) { [weak self] event in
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
        func row(_ index: Int) -> Int? {
            guard runningRows.indices.contains(index), items.indices.contains(runningRows[index]) else { return nil }
            return runningRows[index]
        }
        for event in pendingEvents {
            switch event {
            case .started(let n):
                count = n
            case .fileStarted(let index, _):
                if let i = row(index) { items[i].status = .working; items[i].progress = 0 }
            case .fileProgress(let index, let fraction):
                if let i = row(index), items[i].status == .working { items[i].progress = min(max(fraction, 0), 1) }
            case .fileFinished(let r):
                done += 1
                guard let i = row(r.index) else { continue }
                switch r.status {
                case .converted: items[i].status = .done
                case .skipped(let why): items[i].status = .skipped(why)
                case .failed(let why): items[i].status = .failed(why)
                }
                items[i].output = r.outputs.first
                items[i].progress = 1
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
            if store.showsDestination, !s.cancelled,
               let folder = Self.folderToShow(s.results.flatMap(\.outputs).map { $0.deletingLastPathComponent() }) { openFolder(folder) }
        }
    }

    /// The folder that shows the results: the one they are in, or the nearest folder that holds them
    /// all. When that would be the whole home or the whole disk, the folder of the first result.
    static func folderToShow(_ folders: [URL], home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL? {
        guard let first = folders.first?.standardizedFileURL else { return nil }
        var common = first.pathComponents
        for folder in Set(folders) {
            let parts = folder.standardizedFileURL.pathComponents
            common = Array(zip(common, parts).prefix { $0 == $1 }.map(\.0))
        }
        let atHome = home.standardizedFileURL.pathComponents
        let isTooWide = common.count <= 2 || atHome.starts(with: common) || (common.count == 3 && common[1] == "Volumes" && common != first.pathComponents)
        return isTooWide ? first : URL(fileURLWithPath: NSString.path(withComponents: common), isDirectory: true)
    }

    private func askConflict(_ question: ConflictQuestion, reply: @escaping (ConflictDecision) -> Void) {
        // A question that arrives while the batch is being stopped is not shown: its file is skipped.
        guard isRunning, !isStopping else { return reply(ConflictDecision(.skip)) }
        let a = NSAlert()
        a.messageText = L10n.f("conflict.question", question.existing.lastPathComponent)
        a.informativeText = L10n.f("conflict.detail", (question.existing.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
        // The answer that loses nothing is the default one.
        a.addButton(withTitle: L10n.t("conflict.button.rename"))
        a.addButton(withTitle: L10n.t("conflict.button.skip"))
        a.addButton(withTitle: L10n.t("conflict.button.replace")).hasDestructiveAction = true
        a.showsSuppressionButton = true
        a.suppressionButton?.title = L10n.t("conflict.applyAll")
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

    /// Reads the first file of the list away from the main thread, once, when the name needs its content.
    private func readExample(_ url: URL) {
        guard exampleRequest != url, FileNamer.readsContent(recipe.output.filenamePattern) else { return }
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
        let formats = Set(extensions.map { ext -> OutputFormat in
            let type = VectorImages.extensions.contains(ext) ? VectorImages.typeIdentifier : UTType(filenameExtension: ext)?.identifier
            return OutputFormat.resolved(.sameAsSource, sourceType: type)
        })
        return OutputFormat.allCases.filter(formats.contains)
    }

    /// The name the first file of the list would get, with a made-up final size: the real one is known after the work.
    var exampleName: String {
        let url = inputs.first?.url ?? URL(fileURLWithPath: "/Users/me/Pictures/IMG_0001.HEIC")
        if !inputs.isEmpty { readExample(url) }
        let ctx = exampleFile.flatMap { $0.url == url ? $0 : nil } ?? FileContext(url: url, index: 0, sourceSize: CGSize(width: 4032, height: 3024))
        let type = VectorImages.handles(url) ? VectorImages.typeIdentifier : UTType(filenameExtension: url.pathExtension)?.identifier
        let format = OutputFormat.resolved(recipe.output.format, sourceType: type)
        // A file that keeps the format of its original keeps its extension as well.
        let ext = recipe.output.format == .sameAsSource ? format.fileExtension(keeping: url.pathExtension) : format.fileExtension
        return FileNamer(counterStart: recipe.output.counterStart).fileName(
            pattern: recipe.output.filenamePattern, file: ctx, outputSize: CGSize(width: 1920, height: 1440),
            ext: ext, letterCase: recipe.output.letterCase)
    }

    // MARK: Settings

    /// Shows the general settings: in the app when it has a place for them, in the window otherwise.
    public func openSettings() {
        if let open = onOpenSettings { open() } else { showsSettings = true }
    }

    // MARK: Names and folders of the output files

    /// Works out the folder and the name of every output file, away from the main thread.
    private func plan() {
        planStop.set()
        let stop = StopFlag()
        planStop = stop
        let urls = inputs.map(\.url)
        guard !urls.isEmpty else { planned = [:]; return }
        let recipe = effectiveRecipe
        let converter = self.converter
        planQueue.async { [weak self] in
            let list = converter.plannedOutputs(urls, recipe: recipe, isCancelled: { stop.isSet })
            guard !stop.isSet else { return }
            let map = Dictionary(list.map { ($0.source, $0) }, uniquingKeysWith: { first, _ in first })
            DispatchQueue.main.async {
                guard let self = self, !stop.isSet else { return }
                self.planned = map
            }
        }
    }

    // MARK: Picture

    /// The file the picture shows: the first of the selected ones.
    var previewURL: URL? { inputs.first { selectedInputs.contains($0.url) }?.url }

    /// The side to make the picture with, for the size it has on the screen.
    static func previewSide(shown: Int) -> Int? { previewSides.first { $0 >= shown } }

    /// The picture is on the screen with this longest side, in pixels: when that is more than the
    /// picture has, a finer one is made, as soon as the zoom pauses. Making it takes the graphics
    /// processor that the zoom needs to be smooth.
    func shows(side: Int) {
        shownSide = side
        finerPicture?.cancel()
        finerPicture = nil
        guard needsFinerPicture else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.needsFinerPicture else { return }
            self.refreshPreview()
        }
        finerPicture = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: work)
    }

    private var needsFinerPicture: Bool {
        guard let asked = askedSide, let image = preview.image, let whole = preview.pixelSize else { return false }
        return max(image.width, image.height) < Int(max(whole.width, whole.height)) && shownSide > asked
    }

    /// Makes the picture again in a moment: the changes that come together make one picture. A value
    /// being dragged does not wait for its last position.
    private func schedulePreview() {
        guard !previewScheduled else { return }
        previewScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self = self else { return }
            self.previewScheduled = false
            self.refreshPreview()
        }
    }

    /// How long the work on a picture goes on after a newer one is asked for: up to then it is finished
    /// and shown, so that the picture follows the values.
    private static let patience = DispatchTimeInterval.milliseconds(150)

    /// Asks for the picture: what the conversion makes of the file, or the original.
    private func refreshPreview() {
        guard let url = previewURL else {
            making?.stop.set()
            making = nil
            wanted = nil
            preview = Preview()
            zoom = nil
            return
        }
        // Another file starts from the whole picture.
        let side = Self.previewSide(shown: preview.url == url ? shownSide : 0)
        let request = PictureRequest(url: url, isOriginal: previewsOriginal, recipe: effectiveRecipe,
                                     index: inputs.firstIndex { $0.url == url } ?? 0, side: side)
        askedSide = side
        if let current = making {
            if current.request == request, !current.stop.hasDeadline { return }
            if current.request.url == url, current.request.isOriginal == request.isOriginal {
                current.stop.set(at: current.started + Self.patience)
                wanted = request
                return
            }
            current.stop.set()
        }
        make(request)
    }

    /// Makes a picture away from the main thread, also while a batch is running.
    private func make(_ request: PictureRequest) {
        let stop = StopFlag()
        making = (request, stop, .now())
        wanted = nil
        let pictures = self.pictures
        previewQueue.addOperation { [weak self] in
            let result = Result<(PreviewImage, Bool), Error> {
                let picture = try request.isOriginal
                    ? pictures.original(of: request.url, maxSide: request.side, isCancelled: { stop.isSet })
                    : pictures.result(of: request.url, recipe: request.recipe, index: request.index, maxSide: request.side, isCancelled: { stop.isSet })
                return (picture, picture.image.showsGround)
            }
            DispatchQueue.main.async { self?.show(result, of: request, stop: stop) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self, self.making?.stop === stop else { return }
            self.preview.isLoading = true
        }
    }

    private func show(_ result: Result<(PreviewImage, Bool), Error>, of request: PictureRequest, stop: StopFlag) {
        // Another file has been chosen meanwhile, or none.
        guard making?.stop === stop else { return }
        let next = wanted
        making = nil
        let url = request.url
        switch result {
        case .failure(NamiConvertError.cancelled):
            // The newer request follows.
            break
        case .success(let (picture, isTransparent)):
            if preview.url != url { zoom = nil }
            preview = Preview(image: picture.image, isTransparent: isTransparent, isOriginal: request.isOriginal, url: url, pixelSize: picture.pixelSize)
        case .failure(let error):
            if preview.url != url { zoom = nil }
            preview = Preview(isOriginal: request.isOriginal, url: url, message: error.localizedDescription)
        }
        if let next = next { make(next) }
    }

    /// Frees the memory of the originals of the pictures: the window closes, or its list is empty.
    func releasePictures() {
        making?.stop.set()
        making = nil
        wanted = nil
        pictures.removeAll()
    }

    // MARK: List

    /// What the list shows of a file.
    struct Row {
        let name: String
        let folder: String
    }

    static func shortPath(_ url: URL) -> String { (url.path as NSString).abbreviatingWithTildeInPath }

    /// The name and the folder of a file in the list on screen: the original in the Source list; in
    /// the Destination list the file written, or before the work the one planned.
    func row(_ item: InputItem) -> Row { row(item, original: tab == .origin) }

    func row(_ item: InputItem, original: Bool) -> Row {
        if original {
            return Row(name: item.url.lastPathComponent, folder: Self.shortPath(item.url.deletingLastPathComponent()))
        }
        if let written = item.output {
            return Row(name: written.lastPathComponent, folder: Self.shortPath(written.deletingLastPathComponent()))
        }
        guard let plan = planned[item.url] else { return Row(name: "", folder: "") }
        return Row(name: plan.name, folder: plan.folder.map(Self.shortPath) ?? "")
    }

    /// The file to show in the Finder for a row of the list: the original in the Source list, the file
    /// written in the Destination list. Nil when it does not exist.
    func fileToReveal(of url: URL) -> URL? {
        let file = tab == .origin ? url : inputs.first { $0.url == url }?.output
        return file.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }

    /// Width of the bar that shows the progress of a file.
    static let progressWidth: CGFloat = 110

    /// Gives every column the width of its longest text. Only the longest texts are measured: the
    /// width follows the number of characters closely enough to leave the others out.
    private func measureColumns() {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        func width(_ text: String) -> CGFloat {
            if let known = textWidths[text] { return known }
            let measured = ceil((text as NSString).size(withAttributes: [.font: font]).width)
            textWidths[text] = measured
            return measured
        }
        func longest(_ texts: [String]) -> CGFloat {
            let top = texts.map { $0.utf16.count }.max() ?? 0
            return texts.filter { $0.utf16.count * 10 >= top * 8 }.prefix(400).map(width).max() ?? 0
        }
        if textWidths.count > 20_000 { textWidths.removeAll() }
        let rows = inputs.map(row)
        // The icon and the space around the text of a cell.
        let name = max(width(L10n.t("input.name")), longest(rows.map(\.name)) + 24) + 24
        let folder = max(width(L10n.t("input.folder")), longest(rows.map(\.folder))) + 24
        let status = max(width(L10n.t("input.status")), longest(inputs.map(\.statusText)), Self.progressWidth) + 24
        let next = ColumnWidths(name: min(max(name, 140), 1_200), folder: min(max(folder, 120), 1_600), status: min(status, 520))
        if next != widths { widths = next }
    }
}
