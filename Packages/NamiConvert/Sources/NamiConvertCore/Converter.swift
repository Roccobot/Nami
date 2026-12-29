import Foundation
import CoreImage
import ImageIO

// MARK: - Public progress types

public enum FileStatus: Equatable, Sendable {
    case converted
    case skipped(String)
    case failed(String)
}

/// Outcome of a file.
public struct FileResult: Equatable, Sendable {
    public let index: Int
    public let input: URL
    public let outputs: [URL]
    public let status: FileStatus
    public let inputBytes: Int64
    public let outputBytes: Int64
    public let seconds: Double
}

/// Summary of the batch.
public struct BatchSummary: Equatable, Sendable {
    public var total = 0
    public var converted = 0
    public var skipped = 0
    public var failed = 0
    public var cancelled = false
    public var seconds = 0.0
    public var inputBytes: Int64 = 0
    public var outputBytes: Int64 = 0
    public var results: [FileResult] = []
}

public enum ConversionEvent: Sendable {
    case started(total: Int)
    case fileStarted(index: Int, url: URL)
    /// How far the work on a file is, from 0 to 1: after its pixels are ready and after it is encoded.
    /// A file with several frames reports each of them.
    case fileProgress(index: Int, fraction: Double)
    case fileFinished(FileResult)
    case finished(BatchSummary)
}

/// Answer to the question about an existing file.
public struct ConflictDecision: Sendable {
    public enum Action: Sendable { case replace, skip, rename }
    public var action: Action
    /// Also applies to the files that follow.
    public var applyToAll: Bool
    public init(_ action: Action, applyToAll: Bool = false) { self.action = action; self.applyToAll = applyToAll }
}

/// What the handler is asked when a file is already at the name of an output file and the rule is `ask`.
public struct ConflictQuestion: Sendable {
    /// The file that is there.
    public let existing: URL
    /// The original being converted.
    public let source: URL
    /// The file that is there is the original itself: replacing it loses the original.
    public let replacesSource: Bool

    public init(existing: URL, source: URL, replacesSource: Bool) {
        self.existing = existing; self.source = source; self.replacesSource = replacesSource
    }
}

/// Asked when the output file exists and the rule is `ask`. One question is open at a time.
public typealias ConflictHandler = @Sendable (ConflictQuestion) async -> ConflictDecision

/// Stops a batch started with `convert(_:recipe:onEvent:)`.
public final class ConversionHandle: @unchecked Sendable {
    private let task: Task<Void, Never>
    init(task: Task<Void, Never>) { self.task = task }
    public func cancel() { task.cancel() }
    public var isCancelled: Bool { task.isCancelled }
}

// MARK: - Converter

/// The entry point of the module. Create an instance and call it as often as needed: there is no global state.
public final class NamiConverter: @unchecked Sendable {
    public struct Options: Sendable {
        /// Files processed at the same time. Default: the number of performance cores.
        public var maxConcurrentFiles: Int
        /// Estimated memory limit for the files in progress, in bytes.
        public var memoryBudget: UInt64
        /// Largest image the converter works on, in pixels. Nil: what the memory of this Mac allows.
        public var maxImagePixels: Double?
        /// Most memory for the frames of one animation, in bytes. Nil: a quarter of the memory of this Mac.
        public var maxFrameBytes: UInt64?
        /// How vector files (SVG) are drawn, as originals and as the files of the actions. Nil: AppKit.
        public var vectorRasterizer: VectorRasterizer?

        public init(maxConcurrentFiles: Int? = nil, memoryBudget: UInt64? = nil,
                    maxImagePixels: Double? = nil, maxFrameBytes: UInt64? = nil, vectorRasterizer: VectorRasterizer? = nil) {
            self.vectorRasterizer = vectorRasterizer
            self.maxConcurrentFiles = max(1, maxConcurrentFiles ?? NamiConverter.performanceCores())
            let physical = ProcessInfo.processInfo.physicalMemory
            self.memoryBudget = memoryBudget ?? min(physical / 4, 8 << 30)
            self.maxImagePixels = maxImagePixels
            self.maxFrameBytes = maxFrameBytes
        }
    }

    public let options: Options
    let kit: ImageToolkit

    public init(options: Options = Options()) {
        self.options = options
        let ctx = CIContext(options: [.cacheIntermediates: false, .workingFormat: CIFormat.RGBAh, .name: "NamiConvert"])
        kit = ImageToolkit(context: ctx, limits: ImageLimits(maxPixels: options.maxImagePixels, maxFrameBytes: options.maxFrameBytes),
                           vector: options.vectorRasterizer)
    }

    static func performanceCores() -> Int {
        var n: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.perflevel0.physicalcpu", &n, &size, nil, 0) == 0, n > 0 { return Int(n) }
        return ProcessInfo.processInfo.activeProcessorCount
    }

    /// Converts the files and returns the summary. Cancelling the Task stops the batch:
    /// files in progress finish, the others do not start. An error on a file does not stop the others.
    ///
    /// `list` is the whole list the files are taken from, when only some of it is converted: the counter
    /// of a name and the folders kept from the originals are then the ones of the whole list.
    public func run(_ urls: [URL], among list: [URL]? = nil, recipe unchecked: Recipe, conflictHandler: ConflictHandler? = nil,
                    onEvent: (@Sendable (ConversionEvent) -> Void)? = nil) async -> BatchSummary {
        let start = Date()
        // A preset can hold anything: the batch works on a copy with every value inside its range.
        let recipe = unchecked.sanitized()
        onEvent?(.started(total: urls.count))
        let registry = OutputRegistry(inputs: urls, policy: recipe.output.conflictPolicy,
                                      allowOriginals: recipe.output.allowOverwritingOriginals, handler: conflictHandler)
        let gate = MemoryGate(budget: options.memoryBudget)
        let commonBase = Self.commonDirectory(list ?? urls)
        let places = list.map { Dictionary($0.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first }) }
        var summary = BatchSummary(total: urls.count)
        let limit = min(options.maxConcurrentFiles, max(urls.count, 1))
        // The JPEG XL encoder gets the cores the other files leave free.
        let threads = max(2, ProcessInfo.processInfo.activeProcessorCount / limit)

        await withTaskGroup(of: FileResult.self) { group in
            var next = 0
            while next < limit && next < urls.count {
                let i = next; next += 1
                group.addTask { await self.processFile(index: i, place: places?[urls[i]] ?? i, url: urls[i], recipe: recipe, base: commonBase, batchDate: start,
                                                       threads: threads, registry: registry, gate: gate, onEvent: onEvent) }
            }
            while let result = await group.next() {
                summary.results.append(result)
                onEvent?(.fileFinished(result))
                if !Task.isCancelled && next < urls.count {
                    let i = next; next += 1
                    group.addTask { await self.processFile(index: i, place: places?[urls[i]] ?? i, url: urls[i], recipe: recipe, base: commonBase, batchDate: start,
                                                           threads: threads, registry: registry, gate: gate, onEvent: onEvent) }
                }
            }
        }
        await registry.finish()
        summary.results.sort { $0.index < $1.index }
        for r in summary.results {
            switch r.status {
            case .converted: summary.converted += 1
            case .skipped: summary.skipped += 1
            case .failed: summary.failed += 1
            }
            summary.inputBytes += r.inputBytes
            summary.outputBytes += r.outputBytes
        }
        summary.cancelled = Task.isCancelled || summary.results.count < urls.count
        summary.seconds = Date().timeIntervalSince(start)
        onEvent?(.finished(summary))
        return summary
    }

    /// Version with the events as an asynchronous stream.
    public func events(_ urls: [URL], recipe: Recipe, conflictHandler: ConflictHandler? = nil) -> AsyncStream<ConversionEvent> {
        AsyncStream { continuation in
            let task = Task {
                _ = await self.run(urls, recipe: recipe, conflictHandler: conflictHandler) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Version for AppKit: the events arrive on the main thread. Returns an object to cancel with.
    @discardableResult
    public func convert(_ urls: [URL], among list: [URL]? = nil, recipe: Recipe,
                        conflictHandler: ((ConflictQuestion, @escaping (ConflictDecision) -> Void) -> Void)? = nil,
                        onEvent: @escaping (ConversionEvent) -> Void) -> ConversionHandle {
        let box = MainCallbacks(onEvent: onEvent, conflict: conflictHandler)
        var handler: ConflictHandler?
        if conflictHandler != nil {
            handler = { @Sendable (question: ConflictQuestion) async -> ConflictDecision in await box.ask(question) }
        }
        let finalHandler = handler
        let task = Task.detached {
            _ = await self.run(urls, among: list, recipe: recipe, conflictHandler: finalHandler) { event in box.send(event) }
        }
        return ConversionHandle(task: task)
    }

    /// True when the batch could write over its own originals without a question for each file: the
    /// option is on, the rule replaces the files that exist and at least one file is written to the
    /// folder it comes from. An interface asks for a confirmation only in that case.
    public func mayReplaceOriginals(_ urls: [URL], recipe unchecked: Recipe) -> Bool {
        let output = unchecked.sanitized().output
        guard output.allowOverwritingOriginals, output.conflictPolicy == .replace else { return false }
        let base = Self.commonDirectory(urls)
        var seen = Set<String>()
        for url in urls {
            let parent = url.deletingLastPathComponent()
            guard seen.insert(parent.path).inserted,
                  let dir = try? destinationDirectory(for: url, output: output, base: base) else { continue }
            if FolderKey(dir) == FolderKey(parent) { return true }
        }
        return false
    }

    // MARK: Single file

    /// `index` is the place of the file in the batch, `place` the one in the whole list.
    private func processFile(index: Int, place: Int, url: URL, recipe: Recipe, base: URL?, batchDate: Date, threads: Int,
                             registry: OutputRegistry, gate: MemoryGate,
                             onEvent: (@Sendable (ConversionEvent) -> Void)?) async -> FileResult {
        let t0 = Date()
        let inBytes = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        func result(_ status: FileStatus, _ outs: [URL] = [], _ outBytes: Int64 = 0) -> FileResult {
            FileResult(index: index, input: url, outputs: outs, status: status, inputBytes: inBytes, outputBytes: outBytes,
                       seconds: Date().timeIntervalSince(t0))
        }
        let cancelled = FileStatus.skipped(NamiConvertError.cancelled.localizedDescription)
        if Task.isCancelled { return result(cancelled) }

        let output = recipe.output
        let src: SourceImage
        let dir: URL
        do {
            src = try SourceImage(url: url, vector: kit.vector)
            dir = try destinationDirectory(for: url, output: output, base: base)
        } catch {
            return result(.failed(error.localizedDescription))
        }
        let format = OutputFormat.resolved(output.format, sourceType: src.typeIdentifier)
        // A file that keeps the format of its original keeps its extension as well (`.jpeg`, `.JPG`, `.heif`).
        let ext = output.format == .sameAsSource ? format.fileExtension(keeping: url.pathExtension) : format.fileExtension
        let file = FileContext(url: url, index: place, sourceSize: src.displaySize, metadata: src.metadata, batchDate: batchDate)
        let namer = FileNamer(counterStart: output.counterStart)
        func name(_ size: CGSize) -> String {
            namer.fileName(pattern: output.filenamePattern, file: file, outputSize: size, ext: ext, letterCase: output.letterCase)
        }

        // With the rule 'skip', a name that does not depend on the result is checked before the work is done.
        if output.conflictPolicy == .skip, !Self.nameDependsOnResult(output.filenamePattern),
           await registry.wouldSkip(dir.appendingPathComponent(name(.zero)), source: url) {
            return result(.skipped(NamiConvertError.outputExists.localizedDescription))
        }

        let frames = output.keepAnimation && format.supportsMultipleFrames ? src.frameCount : 1
        let estimate = MemoryEstimate.bytes(source: src.displaySize, dpi: src.dpi, frames: frames, deep: src.bitDepth > 8,
                                            steps: recipe.steps, format: format)
        await gate.acquire(estimate)
        let outcome: FileResult
        if Task.isCancelled {
            outcome = result(cancelled)
        } else {
            // Only now does the work begin. From here a file is finished even when the batch is stopped:
            // a file that was only waiting for memory has not started.
            onEvent?(.fileStarted(index: index, url: url))
            do {
                let report: @Sendable (Double) -> Void = { onEvent?(.fileProgress(index: index, fraction: $0)) }
                let (target, bytes) = try await convert(src, file: file, recipe: recipe, dir: dir, name: name, threads: threads,
                                                        registry: registry, progress: report)
                if let target = target {
                    outcome = result(.converted, [target], bytes)
                } else {
                    let reason: NamiConvertError = Task.isCancelled ? .cancelled : .outputExists
                    outcome = result(.skipped(reason.localizedDescription))
                }
            } catch {
                outcome = result(.failed(error.localizedDescription))
            }
        }
        await gate.release(estimate)
        return outcome
    }

    /// Does the work on one file. Returns the file written and its size, or nil when the file is skipped.
    private func convert(_ src: SourceImage, file: FileContext, recipe: Recipe, dir: URL, name: (CGSize) -> String,
                         threads: Int, registry: OutputRegistry, progress: @escaping @Sendable (Double) -> Void) async throws -> (URL?, Int64) {
        let output = recipe.output
        let url = src.url
        // The dates are read before anything is written: the output may take the place of the original.
        let dates = output.keepFileDates ? Self.dates(of: url) : [:]
        let job = FileJob(kit: kit, recipe: recipe, encoderThreads: threads)
        // The pixels are the first part of the work, the encoding the second.
        let rendered = try autoreleasepool { try job.process(src, file: file) { progress($0 * FileJob.renderShare) } }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let claim = await registry.claim(dir.appendingPathComponent(name(rendered.outputSize)), source: url) else {
            return (nil, 0)
        }
        let temp = await registry.temporaryURL(in: dir, ext: rendered.format.fileExtension)
        do {
            try autoreleasepool { try job.write(rendered, to: temp) }
            progress(0.95)
            // The file gets its dates before it appears in the folder, and again after: replacing a file
            // keeps the creation date of the one that was there.
            Self.setDates(dates, on: temp)
            let target = try await registry.commit(temp: temp, claim: claim, source: url)
            Self.setDates(dates, on: target)
            let bytes = Int64((try? target.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            return (target, bytes)
        } catch {
            try? FileManager.default.removeItem(at: temp)
            await registry.release(claim)
            throw error
        }
    }

    private static func dates(of url: URL) -> [FileAttributeKey: Any] {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return [:] }
        var dates: [FileAttributeKey: Any] = [:]
        if let created = attrs[.creationDate] { dates[.creationDate] = created }
        if let modified = attrs[.modificationDate] { dates[.modificationDate] = modified }
        return dates
    }

    private static func setDates(_ dates: [FileAttributeKey: Any], on url: URL) {
        guard !dates.isEmpty else { return }
        try? FileManager.default.setAttributes(dates, ofItemAtPath: url.path)
    }

    /// The name of the output file is known only after the work, because it holds the size of the result.
    static func nameDependsOnResult(_ pattern: String) -> Bool {
        let p = pattern.lowercased().filter { !$0.isWhitespace }
        return p.contains("{outwidth") || p.contains("{outheight")
    }

    func destinationDirectory(for url: URL, output: OutputSettings, base: URL?) throws -> URL {
        let parent = url.deletingLastPathComponent()
        switch output.destination {
        case .sourceFolder:
            return parent
        case .subfolder:
            let name = output.subfolderName.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? parent : parent.appendingPathComponent(name, isDirectory: true)
        case .folder:
            let path = (output.folderPath as NSString).expandingTildeInPath
            guard !path.isEmpty else { throw NamiConvertError.destinationNotSet }
            var dir = URL(fileURLWithPath: path, isDirectory: true)
            if output.keepFolderStructure, let base = base {
                let rel = parent.standardizedFileURL.pathComponents.dropFirst(base.standardizedFileURL.pathComponents.count)
                for c in rel { dir.appendPathComponent(c, isDirectory: true) }
            }
            return dir
        }
    }

    /// Deepest folder shared by the originals.
    static func commonDirectory(_ urls: [URL]) -> URL? {
        let dirs = urls.map { $0.deletingLastPathComponent().standardizedFileURL.pathComponents }
        guard var common = dirs.first else { return nil }
        for d in dirs.dropFirst() {
            var n = 0
            while n < common.count && n < d.count && common[n] == d[n] { n += 1 }
            common = Array(common.prefix(n))
        }
        guard !common.isEmpty else { return nil }
        return URL(fileURLWithPath: NSString.path(withComponents: common), isDirectory: true)
    }
}

// MARK: - Support

/// Forwards events and questions to the main thread.
final class MainCallbacks: @unchecked Sendable {
    let onEvent: (ConversionEvent) -> Void
    let conflict: ((ConflictQuestion, @escaping (ConflictDecision) -> Void) -> Void)?

    init(onEvent: @escaping (ConversionEvent) -> Void,
         conflict: ((ConflictQuestion, @escaping (ConflictDecision) -> Void) -> Void)?) {
        self.onEvent = onEvent; self.conflict = conflict
    }

    func send(_ e: ConversionEvent) { DispatchQueue.main.async { self.onEvent(e) } }

    func ask(_ question: ConflictQuestion) async -> ConflictDecision {
        await withCheckedContinuation { (c: CheckedContinuation<ConflictDecision, Never>) in
            DispatchQueue.main.async {
                guard let conflict = self.conflict else { c.resume(returning: ConflictDecision(.skip)); return }
                conflict(question) { c.resume(returning: $0) }
            }
        }
    }
}

/// A file on disk, whatever the spelling of its path: the same file reached through a link, or written
/// with other letter case, has the same identity.
struct FileIdentity: Hashable, Sendable {
    let device: dev_t
    let inode: ino_t

    init(_ s: stat) { device = s.st_dev; inode = s.st_ino }

    /// The file a path leads to, links followed.
    static func following(_ path: String) -> FileIdentity? {
        var s = stat()
        return stat(path, &s) == 0 ? FileIdentity(s) : nil
    }
}

/// A folder as the place of output names: its identity on disk, or its path while it does not exist.
enum FolderKey: Hashable, Sendable {
    case identity(FileIdentity)
    case path(String)

    init(_ dir: URL) {
        if let id = FileIdentity.following(dir.path) { self = .identity(id) } else { self = .path(dir.standardizedFileURL.path) }
    }
}

/// A name in a folder, as a disk that ignores letter case and the way accents are composed sees it.
struct NameKey: Hashable, Sendable {
    let folder: FolderKey
    let name: String

    init(_ url: URL) {
        folder = FolderKey(url.deletingLastPathComponent())
        name = url.lastPathComponent.precomposedStringWithCanonicalMapping.folding(options: .caseInsensitive, locale: nil)
    }
}

/// Gives every output file its name and moves it there. It knows the originals of the batch and the files
/// the batch has written, by their identity on disk: an output never takes the place of the original of
/// another file, of a file written in the same batch, of a folder or of a link. Those names get `_1`, `_2`...
/// whatever the rule for existing files says.
actor OutputRegistry {
    struct Claim: Sendable {
        /// The name the file is written to.
        let url: URL
        /// The name that was asked for, before any `_1`.
        let wanted: URL
        let key: NameKey
        /// A file is at that name, and the rule says it is replaced.
        let replacesExisting: Bool
    }

    private enum State { case free, taken, ownOriginal, existing }

    private let originals: Set<FileIdentity>
    private let policy: ConflictPolicy
    private let allowOriginals: Bool
    private let handler: ConflictHandler?
    /// Names given to a file of the batch.
    private var promised = Set<NameKey>()
    /// Files written by the batch.
    private var written = Set<FileIdentity>()
    /// Next number to try after a name, so that a long run of `_1`, `_2`... is not walked again every time.
    private var nextIndex: [NameKey: Int] = [:]
    /// Answers that hold for the files that follow. An answer given for an ordinary file does not
    /// extend to the originals, and the other way round: the key says which of the two it was given for.
    private var remembered: [Bool: ConflictDecision.Action] = [:]
    private var asking = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    /// Folders where the files are written before they move to their destination, one per destination.
    private var staging: [FolderKey: URL] = [:]
    private var withoutStaging = Set<FolderKey>()
    /// Staging folders that hold a file the batch did not write (see `putBack`): they are not removed.
    private var spared = Set<FolderKey>()

    init(inputs: [URL], policy: ConflictPolicy, allowOriginals: Bool, handler: ConflictHandler?) {
        originals = Set(inputs.compactMap { FileIdentity.following($0.path) })
        self.policy = policy; self.handler = handler
        // Only a rule that can replace a file makes use of the option.
        self.allowOriginals = allowOriginals && (policy == .replace || policy == .ask)
    }

    // MARK: Names

    /// What is at a path now, seen as the place of an output file.
    private func diskState(_ url: URL, source: FileIdentity?) -> State {
        var s = stat()
        guard lstat(url.path, &s) == 0 else { return .free }
        // A folder, a link or anything else that is not a plain file is never replaced.
        guard s.st_mode & S_IFMT == S_IFREG else { return .taken }
        let id = FileIdentity(s)
        if written.contains(id) { return .taken }
        if let source = source, id == source { return .ownOriginal }
        if originals.contains(id) { return .taken }
        return .existing
    }

    private func state(_ url: URL, key: NameKey, source: FileIdentity?) -> State {
        promised.contains(key) ? .taken : diskState(url, source: source)
    }

    private func exists(_ url: URL) -> Bool {
        var s = stat()
        return lstat(url.path, &s) == 0
    }

    /// With the rule 'skip': the file at this name would be left as it is, so the work can be spared.
    func wouldSkip(_ wanted: URL, source: URL) -> Bool {
        guard policy == .skip else { return false }
        switch state(wanted, key: NameKey(wanted), source: FileIdentity.following(source.path)) {
        case .existing: return true
        case .ownOriginal, .free, .taken: return false
        }
    }

    /// Returns the name to write to, or nil when the file is skipped.
    func claim(_ wanted: URL, source: URL) async -> Claim? {
        let sourceID = FileIdentity.following(source.path)
        var decided: ConflictDecision.Action?
        while true {
            let key = NameKey(wanted)
            let found = state(wanted, key: key, source: sourceID)
            switch found {
            case .free: return reserve(wanted, wanted: wanted, key: key, replaces: false)
            case .taken: return reserveUnique(wanted)
            case .ownOriginal where !allowOriginals: return reserveUnique(wanted)
            case .ownOriginal, .existing: break
            }
            let isSource = found == .ownOriginal
            // A file is there, and the rule for existing files applies to it.
            var action = decided
            if action == nil {
                switch policy {
                case .rename: action = .rename
                case .skip: action = .skip
                case .replace: action = .replace
                case .ask:
                    if let all = remembered[isSource] {
                        action = all
                    } else if let handler = handler {
                        if Task.isCancelled { return nil }
                        let question = ConflictQuestion(existing: Self.asOnDisk(wanted), source: source, replacesSource: isSource)
                        decided = await ask(question, handler)
                        // The answer took time: the name is looked at again before it is used.
                        continue
                    } else {
                        action = .skip
                    }
                }
            }
            switch action ?? .skip {
            case .skip: return nil
            case .rename: return reserveUnique(wanted)
            case .replace: return reserve(wanted, wanted: wanted, key: key, replaces: true)
            }
        }
    }

    /// One question is open at a time. A file that finds one open waits for its answer and returns nil:
    /// the answer may hold for every file, or the name may have been taken meanwhile.
    private func ask(_ question: ConflictQuestion, _ handler: ConflictHandler) async -> ConflictDecision.Action? {
        if asking {
            await withCheckedContinuation { waiting.append($0) }
            return nil
        }
        asking = true
        let decision = await handler(question)
        asking = false
        if decision.applyToAll { remembered[question.replacesSource] = decision.action }
        let woken = waiting
        waiting.removeAll()
        for c in woken { c.resume() }
        return decision.action
    }

    private func reserve(_ url: URL, wanted: URL, key: NameKey, replaces: Bool) -> Claim {
        promised.insert(key)
        return Claim(url: url, wanted: wanted, key: key, replacesExisting: replaces)
    }

    /// name_1.ext, name_2.ext...
    private func reserveUnique(_ wanted: URL) -> Claim {
        let dir = wanted.deletingLastPathComponent(), ext = wanted.pathExtension
        let base = wanted.deletingPathExtension().lastPathComponent
        let baseKey = NameKey(wanted)
        var n = nextIndex[baseKey] ?? 1
        while true {
            let candidate = dir.appendingPathComponent(ext.isEmpty ? "\(base)_\(n)" : "\(base)_\(n).\(ext)")
            let key = NameKey(candidate)
            n += 1
            if !promised.contains(key) && !exists(candidate) {
                nextIndex[baseKey] = n
                return reserve(candidate, wanted: wanted, key: key, replaces: false)
            }
        }
    }

    func release(_ claim: Claim) { promised.remove(claim.key) }

    // MARK: Files

    /// A place for the file while it is written: a folder of the system on the same disk as the
    /// destination, so that the destination only ever sees finished files. Where the system gives none,
    /// a hidden file next to the destination.
    func temporaryURL(in dir: URL, ext: String) -> URL {
        let key = FolderKey(dir)
        let name = ext.isEmpty ? UUID().uuidString : "\(UUID().uuidString).\(ext)"
        if staging[key] == nil && !withoutStaging.contains(key) {
            if let folder = try? FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                         appropriateFor: dir, create: true) {
                staging[key] = folder
            } else {
                withoutStaging.insert(key)
            }
        }
        if let folder = staging[key] { return folder.appendingPathComponent(name) }
        return dir.appendingPathComponent(".namiconvert-\(name)")
    }

    /// Moves the finished file to its name. Returns the name it has in the end: another one when
    /// something appeared there after the name was given.
    func commit(temp: URL, claim first: Claim, source: URL) throws -> URL {
        let sourceID = FileIdentity.following(source.path)
        var claim = first
        var replaces = first.replacesExisting
        do {
            while true {
                if replaces {
                    // The file to replace is looked at again: only a plain file that the batch did not
                    // write, and that is not the original of another file, gives way.
                    switch diskState(claim.url, source: sourceID) {
                    case .free:
                        replaces = false
                        continue
                    case .existing:
                        break
                    case .ownOriginal where allowOriginals:
                        break
                    default:
                        claim = renamed(claim)
                        replaces = false
                        continue
                    }
                    let done: URL
                    do {
                        done = try FileManager.default.replaceItemAt(claim.url, withItemAt: temp) ?? claim.url
                    } catch {
                        if let parked = Self.putBack(after: error, to: claim.url) { spared.insert(FolderKey(parked.deletingLastPathComponent())) }
                        throw error
                    }
                    respell(done, as: claim.url)
                    record(claim.url)
                    return claim.url
                }
                // The move fails when something is at the name: nothing is ever overwritten by chance.
                if renamex_np(temp.path, claim.url.path, UInt32(RENAME_EXCL)) == 0 {
                    record(claim.url)
                    return claim.url
                }
                let code = errno
                switch code {
                case EEXIST:
                    claim = renamed(claim)
                case ENOTSUP, EINVAL, EXDEV:
                    // A disk without an exclusive move, or a staging folder on another disk.
                    if exists(claim.url) {
                        claim = renamed(claim)
                    } else {
                        try Self.move(temp, toFree: claim.url, fromAnotherDisk: code == EXDEV)
                        record(claim.url)
                        return claim.url
                    }
                default:
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
                }
            }
        } catch {
            promised.remove(claim.key)
            throw error
        }
    }

    /// The file at a name with the spelling the disk has for it: `IMG.JPG` for `IMG.jpg` where letter
    /// case is ignored. A question names the file the person sees in the folder.
    static func asOnDisk(_ url: URL) -> URL {
        guard let name = try? url.resourceValues(forKeys: [.nameKey]).name else { return url }
        return url.deletingLastPathComponent().appendingPathComponent(name)
    }

    /// The key under which a failed `replaceItemAt` names the place of the file it moved away
    /// (NSFileManager.h documents the string; Foundation exports no constant for it).
    static let originalLocationKey = "NSFileOriginalItemLocationKey"

    /// A replacement that fails halfway can leave the file that was at the name somewhere else, and
    /// the error says where. The file goes back to its name when that is free. Returns the place of
    /// a file that could not go back, so that it is left there.
    static func putBack(after error: Error, to url: URL) -> URL? {
        guard let parked = (error as NSError).userInfo[originalLocationKey] as? URL,
              parked.standardizedFileURL != url.standardizedFileURL else { return nil }
        var s = stat()
        guard lstat(parked.path, &s) == 0 else { return nil }
        if renamex_np(parked.path, url.path, UInt32(RENAME_EXCL)) == 0 { return nil }
        // A disk without an exclusive move: the plain one, and only to a name that is free.
        if errno != EEXIST, lstat(url.path, &s) != 0, rename(parked.path, url.path) == 0 { return nil }
        return parked
    }

    /// Moves a finished file to a free name where an exclusive move is not possible. From another
    /// disk the move is a copy: the file is copied next to its name first, hidden, so that the name
    /// only ever gets a whole file.
    static func move(_ temp: URL, toFree url: URL, fromAnotherDisk: Bool) throws {
        guard fromAnotherDisk else { return try FileManager.default.moveItem(at: temp, to: url) }
        let near = url.deletingLastPathComponent().appendingPathComponent(".namiconvert-\(UUID().uuidString)")
        do {
            try FileManager.default.copyItem(at: temp, to: near)
            try FileManager.default.moveItem(at: near, to: url)
        } catch {
            try? FileManager.default.removeItem(at: near)
            throw error
        }
        try? FileManager.default.removeItem(at: temp)
    }

    /// A replaced file keeps the spelling of the name it had (`IMG.JPG`): it gets the one that was asked
    /// for (`IMG.jpg`). Only the letter case or the composition of the accents can differ here.
    private func respell(_ url: URL, as wanted: URL) {
        guard let name = try? url.resourceValues(forKeys: [.nameKey]).name, name != wanted.lastPathComponent,
              NameKey(url.deletingLastPathComponent().appendingPathComponent(name)) == NameKey(wanted) else { return }
        _ = rename(url.deletingLastPathComponent().appendingPathComponent(name).path, wanted.path)
    }

    private func renamed(_ claim: Claim) -> Claim {
        promised.remove(claim.key)
        return reserveUnique(claim.wanted)
    }

    private func record(_ url: URL) {
        var s = stat()
        if lstat(url.path, &s) == 0 { written.insert(FileIdentity(s)) }
    }

    /// Removes the staging folders. Called when the batch is over.
    func finish() {
        for folder in staging.values where !spared.contains(FolderKey(folder)) { try? FileManager.default.removeItem(at: folder) }
        staging.removeAll()
    }
}

/// Limits the memory used by the files in progress. A file on its own always goes through, even above the limit.
actor MemoryGate {
    private let budget: UInt64
    private var used: UInt64 = 0
    private var inFlight = 0
    private var waiters: [(UInt64, CheckedContinuation<Void, Never>)] = []

    init(budget: UInt64) { self.budget = budget }

    private func fits(_ amount: UInt64) -> Bool {
        let (sum, overflow) = used.addingReportingOverflow(amount)
        return inFlight == 0 || (!overflow && sum <= budget)
    }

    private func take(_ amount: UInt64) {
        let (sum, overflow) = used.addingReportingOverflow(amount)
        used = overflow ? .max : sum
        inFlight += 1
    }

    func acquire(_ amount: UInt64) async {
        if fits(amount) { take(amount); return }
        await withCheckedContinuation { c in waiters.append((amount, c)) }
    }

    func release(_ amount: UInt64) {
        inFlight = max(0, inFlight - 1)
        used = inFlight == 0 ? 0 : used - min(used, amount)
        while let first = waiters.first, fits(first.0) {
            waiters.removeFirst()
            take(first.0)
            first.1.resume()
        }
    }
}
