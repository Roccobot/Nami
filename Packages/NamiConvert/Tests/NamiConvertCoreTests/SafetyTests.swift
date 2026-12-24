import XCTest
import ImageIO
@testable import NamiConvertCore

/// Counts the questions and how many are open at the same time.
private actor QuestionLog {
    private(set) var questions: [ConflictQuestion] = []
    private(set) var open = 0
    private(set) var mostOpen = 0

    func enter(_ q: ConflictQuestion) { questions.append(q); open += 1; mostOpen = max(mostOpen, open) }
    func leave() { open -= 1 }
}

/// The originals are never lost and two files never end up at one name.
final class SafetyTests: XCTestCase {
    private func jpeg(_ dir: URL, _ name: String) -> URL {
        Fixture.write([Fixture.image()], to: dir.appendingPathComponent(name), type: "public.jpeg")
    }

    /// Every entry of a folder, hidden ones included.
    private func names(_ dir: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).sorted()
    }

    /// Recipe that writes next to the originals.
    private func inPlace(_ steps: [ActionStep] = [ActionStep(.invert)], format: OutputFormat = .jpeg,
                         policy: ConflictPolicy, allowOriginals: Bool) -> Recipe {
        var o = OutputSettings()
        o.format = format
        o.destination = .sourceFolder
        o.conflictPolicy = policy
        o.allowOverwritingOriginals = allowOriginals
        return Recipe(name: "test", actions: steps, output: o)
    }

    // MARK: Originals

    func testOriginalWithOtherLetterCaseIsKept() async throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "IMG.JPG")
        let before = try Data(contentsOf: input)
        // The output is `IMG.jpg`: on a disk that ignores letter case it is the name of the original.
        let s = await convert([input], inPlace(policy: .replace, allowOriginals: false))
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(try Data(contentsOf: input), before, "the original was written over")
        XCTAssertEqual(names(dir), ["IMG.JPG", "IMG_1.jpg"])
    }

    func testOriginalReachedThroughALinkIsKept() async throws {
        let dir = Fixture.tempDir()
        let real = dir.appendingPathComponent("real", isDirectory: true)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let link = dir.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let input = jpeg(real, "a.jpg")
        let before = try Data(contentsOf: input)
        var r = recipe([ActionStep(.invert)], format: .jpeg, folder: link)
        r.output.conflictPolicy = .replace
        let s = await convert([input], r)
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(try Data(contentsOf: input), before, "the original was written over through the link")
        XCTAssertEqual(names(real), ["a.jpg", "a_1.jpg"])
    }

    func testOutputNeverReplacesTheOriginalOfAnotherFile() async throws {
        for allow in [false, true] {
            let dir = Fixture.tempDir()
            let photo = jpeg(dir, "a.jpg")
            let drawing = Fixture.png(in: dir, name: "a")
            let photoBefore = try Data(contentsOf: photo), drawingBefore = try Data(contentsOf: drawing)
            // `a.png` becomes `a.jpg`, the name of the other original.
            let s = await convert([drawing, photo], inPlace(policy: .replace, allowOriginals: allow))
            XCTAssertEqual(s.converted, 2, "allow \(allow)")
            XCTAssertEqual(try Data(contentsOf: drawing), drawingBefore)
            if allow {
                // Each file may take the place of its own original, never of another one.
                XCTAssertEqual(names(dir), ["a.jpg", "a.png", "a_1.jpg"])
                XCTAssertNotEqual(try Data(contentsOf: photo), photoBefore)
                let fromDrawing = s.results.first { $0.input == drawing }?.outputs.first
                XCTAssertEqual(fromDrawing?.lastPathComponent, "a_1.jpg")
            } else {
                XCTAssertEqual(try Data(contentsOf: photo), photoBefore)
                XCTAssertEqual(names(dir), ["a.jpg", "a.png", "a_1.jpg", "a_2.jpg"])
            }
        }
    }

    func testReplacedOriginalTakesTheAskedSpelling() async {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "IMG.JPG")
        let s = await convert([input], inPlace(policy: .replace, allowOriginals: true))
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(s.results.first?.outputs.first?.lastPathComponent, "IMG.jpg")
        XCTAssertEqual(names(dir), ["IMG.jpg"])
    }

    func testSameAsSourceReplacesInPlaceWithItsOwnName() async {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "IMG.JPG")
        let s = await convert([input], inPlace(format: .sameAsSource, policy: .replace, allowOriginals: true))
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(names(dir), ["IMG.JPG"])
    }

    func testMayReplaceOriginals() throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "a.jpg")
        let converter = NamiConverter()
        XCTAssertTrue(converter.mayReplaceOriginals([input], recipe: inPlace(policy: .replace, allowOriginals: true)))
        XCTAssertFalse(converter.mayReplaceOriginals([input], recipe: inPlace(policy: .replace, allowOriginals: false)))
        XCTAssertFalse(converter.mayReplaceOriginals([input], recipe: inPlace(policy: .rename, allowOriginals: true)))
        XCTAssertFalse(converter.mayReplaceOriginals([input], recipe: inPlace(policy: .ask, allowOriginals: true)))
        // Another folder: nothing of the batch is there.
        var away = recipe(format: .jpeg, folder: dir.appendingPathComponent("out"))
        away.output.conflictPolicy = .replace; away.output.allowOverwritingOriginals = true
        XCTAssertFalse(converter.mayReplaceOriginals([input], recipe: away))
        // The folder of the originals, reached through a link.
        let link = Fixture.tempDir().appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: dir)
        var same = recipe(format: .jpeg, folder: link)
        same.output.conflictPolicy = .replace; same.output.allowOverwritingOriginals = true
        XCTAssertTrue(converter.mayReplaceOriginals([input], recipe: same))
    }

    // MARK: Names

    func testNamesThatDifferOnlyByLetterCaseDoNotCollide() async {
        let dir = Fixture.tempDir()
        let a = dir.appendingPathComponent("a", isDirectory: true), b = dir.appendingPathComponent("b", isDirectory: true)
        for d in [a, b] { try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        let inputs = [Fixture.png(in: a, name: "Photo"), Fixture.png(in: b, name: "photo")]
        let out = dir.appendingPathComponent("out", isDirectory: true)
        let s = await convert(inputs, recipe(format: .jpeg, folder: out))
        XCTAssertEqual(s.converted, 2)
        XCTAssertEqual(names(out).count, 2, "two files were written to one name: \(names(out))")
        XCTAssertEqual(Set(s.results.compactMap { $0.outputs.first?.path }).count, 2)
    }

    func testFolderAndLinkAreNeverReplaced() async throws {
        let dir = Fixture.tempDir()
        let out = dir.appendingPathComponent("out", isDirectory: true)
        // A folder and a link are at the names the files would take.
        try FileManager.default.createDirectory(at: out.appendingPathComponent("a.jpg"), withIntermediateDirectories: true)
        let target = dir.appendingPathComponent("target.txt")
        try Data("keep".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: out.appendingPathComponent("b.jpg"), withDestinationURL: target)
        var r = recipe(format: .jpeg, folder: out)
        r.output.conflictPolicy = .replace
        let s = await convert([Fixture.png(in: dir, name: "a"), Fixture.png(in: dir, name: "b")], r)
        XCTAssertEqual(s.converted, 2)
        XCTAssertEqual(names(out), ["a.jpg", "a_1.jpg", "b.jpg", "b_1.jpg"])
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: out.appendingPathComponent("a.jpg").path, isDirectory: &isDir) && isDir.boolValue)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: out.appendingPathComponent("b.jpg").path), target.path)
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "keep")
    }

    func testNothingIsLeftBehind() async {
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("TemporaryItems", isDirectory: true)
        func stagingFolders() -> Set<String> {
            Set(((try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? []).filter { $0.hasPrefix("NSIRD_") })
        }
        let before = stagingFolders()
        let dir = Fixture.tempDir()
        let out = dir.appendingPathComponent("out", isDirectory: true)
        let broken = dir.appendingPathComponent("broken.png")
        try? Data("not an image".utf8).write(to: broken)
        // One file cannot be written: WebP has a longest side.
        let wide = Fixture.write([Fixture.image(width: 16_400, height: 4)], to: dir.appendingPathComponent("wide.png"), type: "public.png")
        let s = await convert([Fixture.png(in: dir, name: "a"), broken, wide, Fixture.png(in: dir, name: "b")],
                              recipe(format: .webp, folder: out))
        XCTAssertEqual([s.converted, s.failed], [2, 2])
        XCTAssertEqual(names(out), ["a.webp", "b.webp"])
        XCTAssertTrue(stagingFolders().subtracting(before).isEmpty, "a staging folder was left: \(stagingFolders().subtracting(before))")
    }

    // MARK: Existing files

    func testSkipRuleSparesTheWork() async {
        let dir = Fixture.tempDir()
        let out = dir.appendingPathComponent("out", isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let existing = jpeg(out, "sample.jpg")
        let before = try? Data(contentsOf: existing)
        // The watermark file does not exist: the action would fail if it ran.
        var r = recipe([ActionStep(.watermark, params: ["path": .text("/nonexistent/mark.png")])], format: .jpeg, folder: out)
        r.output.conflictPolicy = .skip
        let s = await convert([Fixture.png(in: dir)], r)
        XCTAssertEqual([s.skipped, s.failed, s.converted], [1, 0, 0])
        XCTAssertEqual(try? Data(contentsOf: existing), before)
    }

    func testApplyToAllAsksOnce() async {
        let dir = Fixture.tempDir()
        let out = dir.appendingPathComponent("out", isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let inputs = (0..<8).map { Fixture.png(in: dir, name: "f\($0)") }
        for i in 0..<8 { try? Data("old".utf8).write(to: out.appendingPathComponent("f\(i).jpg")) }
        var r = recipe(format: .jpeg, folder: out)
        r.output.conflictPolicy = .ask
        let log = QuestionLog()
        let s = await convert(inputs, r) { q in
            await log.enter(q)
            await log.leave()
            return ConflictDecision(.replace, applyToAll: true)
        }
        let asked = await log.questions
        XCTAssertEqual(asked.count, 1, "one answer for all the files")
        XCTAssertEqual(asked.first?.replacesSource, false)
        XCTAssertEqual(s.converted, 8)
        XCTAssertEqual(names(out).count, 8)
        for i in 0..<8 { XCTAssertGreaterThan(Fixture.pixels(out.appendingPathComponent("f\(i).jpg")).width, 0) }
    }

    func testQuestionsNeverOverlap() async {
        let dir = Fixture.tempDir()
        let out = dir.appendingPathComponent("out", isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let inputs = (0..<8).map { Fixture.png(in: dir, name: "f\($0)") }
        for i in 0..<8 { try? Data("old".utf8).write(to: out.appendingPathComponent("f\(i).jpg")) }
        var r = recipe(format: .jpeg, folder: out)
        r.output.conflictPolicy = .ask
        let log = QuestionLog()
        let s = await convert(inputs, r) { q in
            await log.enter(q)
            try? await Task.sleep(nanoseconds: 20_000_000)
            await log.leave()
            // Every other file is kept next to the existing one.
            return ConflictDecision(q.existing.lastPathComponent.hasSuffix("0.jpg") ? .skip : .rename)
        }
        let asked = await log.questions.count, most = await log.mostOpen
        XCTAssertEqual(asked, 8, "one question per file")
        XCTAssertEqual(most, 1, "two questions were open together")
        XCTAssertEqual([s.converted, s.skipped], [7, 1])
        XCTAssertEqual(names(out).count, 15)
    }

    func testAnswerForOrdinaryFilesDoesNotCoverOriginals() async throws {
        let dir = Fixture.tempDir()
        // Two files that would replace their own original, two that find another file at their name.
        let originals = [jpeg(dir, "a.jpg"), jpeg(dir, "c.jpg")]
        let drawings = [Fixture.png(in: dir, name: "b"), Fixture.png(in: dir, name: "d")]
        let others = [dir.appendingPathComponent("b.jpg"), dir.appendingPathComponent("d.jpg")]
        for u in others { try Data("old".utf8).write(to: u) }
        let before = try originals.map { try Data(contentsOf: $0) }
        let log = QuestionLog()
        let s = await convert(originals + drawings, inPlace(policy: .ask, allowOriginals: true)) { q in
            await log.enter(q)
            await log.leave()
            return ConflictDecision(q.replacesSource ? .skip : .replace, applyToAll: true)
        }
        let asked = await log.questions
        XCTAssertEqual(asked.count, 2, "one question for the originals and one for the other files")
        XCTAssertEqual(Set(asked.map(\.replacesSource)), [true, false])
        for q in asked where q.replacesSource { XCTAssertEqual(q.existing.lastPathComponent, q.source.lastPathComponent) }
        XCTAssertEqual([s.converted, s.skipped], [2, 2])
        XCTAssertEqual(try originals.map { try Data(contentsOf: $0) }, before)
        for u in others { XCTAssertEqual(Fixture.pixels(u).width, 160) }
    }

    func testWithoutTheOptionAnOriginalIsNotEvenAskedAbout() async throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "a.jpg")
        let before = try Data(contentsOf: input)
        let log = QuestionLog()
        let s = await convert([input], inPlace(policy: .ask, allowOriginals: false)) { q in
            await log.enter(q); await log.leave()
            return ConflictDecision(.replace)
        }
        let asked = await log.questions.count
        XCTAssertEqual(asked, 0)
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(try Data(contentsOf: input), before)
        XCTAssertEqual(names(dir), ["a.jpg", "a_1.jpg"])
    }

    // MARK: Dates

    func testFileDatesAreKept() async throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "a.jpg")
        let created = Date(timeIntervalSince1970: 1_000_000_000), modified = Date(timeIntervalSince1970: 1_100_000_000)
        try FileManager.default.setAttributes([.creationDate: created, .modificationDate: modified], ofItemAtPath: input.path)
        // In another folder, then in place of the original.
        var away = recipe([ActionStep(.invert)], format: .jpeg, folder: dir.appendingPathComponent("out"))
        away.output.keepFileDates = true
        var here = inPlace(policy: .replace, allowOriginals: true)
        here.output.keepFileDates = true
        for r in [away, here] {
            let s = await convert([input], r)
            guard let out = s.results.first?.outputs.first else { XCTFail("no output"); continue }
            let attrs = try FileManager.default.attributesOfItem(atPath: out.path)
            XCTAssertEqual((attrs[.creationDate] as? Date)?.timeIntervalSince1970 ?? 0, created.timeIntervalSince1970, accuracy: 1)
            XCTAssertEqual((attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0, modified.timeIntervalSince1970, accuracy: 1)
        }
    }
}
