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
    private func inPlace(_ steps: [ActionStep] = [ActionStep(.invert)], format: OutputFormat = .jpeg, policy: ConflictPolicy) -> Recipe {
        var o = OutputSettings()
        o.format = format
        o.destination = .sourceFolder
        o.conflictPolicy = policy
        return Recipe(name: "test", actions: steps, output: o)
    }

    // MARK: Originals

    func testAnOriginalIsKeptWithEveryRule() async throws {
        for policy in ConflictPolicy.allCases {
            let dir = Fixture.tempDir()
            let input = jpeg(dir, "a.jpg")
            let before = try Data(contentsOf: input)
            let log = QuestionLog()
            let s = await convert([input], inPlace(policy: policy)) { q in
                await log.enter(q); await log.leave()
                return ConflictDecision(.replace, applyToAll: true)
            }
            XCTAssertEqual(s.converted, 1, "\(policy)")
            XCTAssertEqual(try Data(contentsOf: input), before, "\(policy): the original was written over")
            XCTAssertEqual(names(dir), ["a.jpg", "a_1.jpg"], "\(policy)")
            // The name of an original is not a choice: nobody is asked about it.
            let asked = await log.questions.count
            XCTAssertEqual(asked, 0, "\(policy)")
        }
    }

    func testOriginalWithOtherLetterCaseIsKept() async throws {
        // The output is `IMG.jpg`: on a disk that ignores letter case it is the name of the original.
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "IMG.JPG")
        let before = try Data(contentsOf: input)
        let s = await convert([input], inPlace(policy: .replace))
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(try Data(contentsOf: input), before, "the original was written over")
        XCTAssertEqual(names(dir), ["IMG.JPG", "IMG_1.jpg"])
        // A file that keeps the format of its original has its very name.
        let own = await convert([input], inPlace(format: .sameAsSource, policy: .replace))
        XCTAssertEqual(own.results.first?.outputs.first?.lastPathComponent, "IMG_2.JPG")
        XCTAssertEqual(try Data(contentsOf: input), before)
        XCTAssertEqual(names(dir), ["IMG.JPG", "IMG_1.jpg", "IMG_2.JPG"])
    }

    /// The choice to write over the originals, in a recipe that still has it.
    func testTheOldChoiceToWriteOverTheOriginalsIsIgnored() async throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "a.jpg")
        let before = try Data(contentsOf: input)
        let text = #"{"version":2,"actions":[{"kind":"invert"}],"output":{"format":"jpeg","destination":"sourceFolder","conflictPolicy":"replace","allowOverwritingOriginals":true}}"#
        let old = try Recipe(jsonData: Data(text.utf8))
        XCTAssertEqual(old.output.conflictPolicy, .replace)
        XCTAssertFalse(String(decoding: try old.jsonData(), as: UTF8.self).contains("allowOverwritingOriginals"))
        let s = await convert([input], old)
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(try Data(contentsOf: input), before)
        XCTAssertEqual(names(dir), ["a.jpg", "a_1.jpg"])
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

    /// Another name of the same file, and a link to it, are the original as well.
    func testOtherNamesOfAnOriginalAreKept() async throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "a.jpg"), second = jpeg(dir, "b.jpg")
        let before = try Data(contentsOf: input)
        let out = dir.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let hard = out.appendingPathComponent("a.jpg"), soft = out.appendingPathComponent("b.jpg")
        try FileManager.default.linkItem(at: input, to: hard)
        try FileManager.default.createSymbolicLink(at: soft, withDestinationURL: second)
        for policy in [ConflictPolicy.replace, .ask] {
            var r = recipe([ActionStep(.invert)], format: .jpeg, folder: out)
            r.output.conflictPolicy = policy
            let s = await convert([input, second], r) { _ in ConflictDecision(.replace, applyToAll: true) }
            XCTAssertEqual(s.converted, 2, "\(policy)")
            XCTAssertEqual(try Data(contentsOf: input), before, "\(policy)")
            XCTAssertEqual(try Data(contentsOf: hard), before, "\(policy)")
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: soft.path), second.path, "\(policy)")
        }
        XCTAssertEqual(names(out), ["a.jpg", "a_1.jpg", "a_2.jpg", "b.jpg", "b_1.jpg", "b_2.jpg"])
    }

    func testOutputNeverReplacesTheOriginalOfAnotherFile() async throws {
        let dir = Fixture.tempDir()
        let photo = jpeg(dir, "A.jpg")
        let drawing = Fixture.png(in: dir, name: "a")
        let photoBefore = try Data(contentsOf: photo), drawingBefore = try Data(contentsOf: drawing)
        // `a.png` becomes `a.jpg`, the name of the other original with another letter case.
        let s = await convert([drawing, photo], inPlace(policy: .replace))
        XCTAssertEqual(s.converted, 2)
        XCTAssertEqual(try Data(contentsOf: drawing), drawingBefore)
        XCTAssertEqual(try Data(contentsOf: photo), photoBefore)
        XCTAssertEqual(names(dir).count, 4, "\(names(dir))")
        // The same when only the drawing is converted: the photo is in the list all the same.
        let one = await NamiConverter().run([drawing], among: [drawing, photo], recipe: inPlace(policy: .replace))
        XCTAssertEqual(one.results.first?.outputs.first?.lastPathComponent, "a_3.jpg")
        XCTAssertEqual(try Data(contentsOf: photo), photoBefore)
    }

    /// A program that saves a file again gives it another identity on disk: the name still counts.
    func testAnOriginalSavedAgainDuringTheWorkIsKept() async throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "a.jpg")
        let registry = OutputRegistry(originals: [input], policy: .replace, handler: nil)
        try Data("saved again".utf8).write(to: input, options: .atomic)
        let claimed = await registry.claim(input, source: input)
        let claim = try XCTUnwrap(claimed)
        XCTAssertEqual(claim.url.lastPathComponent, "a_1.jpg")
        XCTAssertFalse(claim.replacesExisting)
        // An original that is gone for a moment comes back while its name is being used.
        let gone = dir.appendingPathComponent("b.jpg")
        let other = OutputRegistry(originals: [gone], policy: .replace, handler: nil)
        let asked = await other.claim(gone, source: input)
        let free = try XCTUnwrap(asked)
        XCTAssertEqual(free.url, gone)
        try Data("back".utf8).write(to: gone)
        let temp = await other.temporaryURL(in: dir, ext: "jpg")
        try Data("result".utf8).write(to: temp)
        let written = try await other.commit(temp: temp, claim: free)
        await other.finish()
        XCTAssertEqual(written.lastPathComponent, "b_1.jpg")
        XCTAssertEqual(try String(contentsOf: gone, encoding: .utf8), "back")
    }

    func testAReplacedFileTakesTheAskedSpelling() async {
        let dir = Fixture.tempDir()
        let out = dir.appendingPathComponent("out", isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        _ = jpeg(out, "SAMPLE.JPG")
        var r = recipe(format: .jpeg, folder: out)
        r.output.conflictPolicy = .replace
        let s = await convert([Fixture.png(in: dir)], r)
        XCTAssertEqual(s.converted, 1)
        XCTAssertEqual(s.results.first?.outputs.first?.lastPathComponent, "sample.jpg")
        XCTAssertEqual(names(out), ["sample.jpg"])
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
        XCTAssertEqual(asked.first?.existing.deletingLastPathComponent().lastPathComponent, "out")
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

    func testAnAnswerForAllLeavesTheOriginals() async throws {
        let dir = Fixture.tempDir()
        // Two files that fall on an original, two that find another file at their name.
        let originals = [jpeg(dir, "a.jpg"), jpeg(dir, "c.jpg")]
        let drawings = [Fixture.png(in: dir, name: "b"), Fixture.png(in: dir, name: "d")]
        let others = [dir.appendingPathComponent("b.jpg"), dir.appendingPathComponent("d.jpg")]
        for u in others { try Data("old".utf8).write(to: u) }
        let before = try originals.map { try Data(contentsOf: $0) }
        let log = QuestionLog()
        let s = await convert(originals + drawings, inPlace(policy: .ask)) { q in
            await log.enter(q)
            await log.leave()
            return ConflictDecision(.replace, applyToAll: true)
        }
        let asked = await log.questions
        XCTAssertEqual(asked.count, 1, "one question, for the files that are not originals")
        XCTAssertTrue(["b.jpg", "d.jpg"].contains(asked.first?.existing.lastPathComponent ?? ""))
        XCTAssertEqual(s.converted, 4)
        XCTAssertEqual(try originals.map { try Data(contentsOf: $0) }, before)
        for u in others { XCTAssertEqual(Fixture.pixels(u).width, 160) }
        XCTAssertEqual(names(dir), ["a.jpg", "a_1.jpg", "b.jpg", "b.png", "c.jpg", "c_1.jpg", "d.jpg", "d.png"])
    }

    // MARK: Dates

    func testFileDatesAreKept() async throws {
        let dir = Fixture.tempDir()
        let input = jpeg(dir, "a.jpg")
        let created = Date(timeIntervalSince1970: 1_000_000_000), modified = Date(timeIntervalSince1970: 1_100_000_000)
        try FileManager.default.setAttributes([.creationDate: created, .modificationDate: modified], ofItemAtPath: input.path)
        // In another folder, then in place of a file with dates of its own.
        var r = recipe([ActionStep(.invert)], format: .jpeg, folder: dir.appendingPathComponent("out"))
        r.output.keepFileDates = true
        r.output.conflictPolicy = .replace
        for _ in 0..<2 {
            let s = await convert([input], r)
            guard let out = s.results.first?.outputs.first else { XCTFail("no output"); continue }
            XCTAssertEqual(out.lastPathComponent, "a.jpg")
            let attrs = try FileManager.default.attributesOfItem(atPath: out.path)
            XCTAssertEqual((attrs[.creationDate] as? Date)?.timeIntervalSince1970 ?? 0, created.timeIntervalSince1970, accuracy: 1)
            XCTAssertEqual((attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0, modified.timeIntervalSince1970, accuracy: 1)
            try FileManager.default.setAttributes([.creationDate: Date(), .modificationDate: Date()], ofItemAtPath: out.path)
        }
    }

    // MARK: Edge cases

    func testASubfolderNameIsOneCleanPathComponent() async throws {
        // The system calls read a path up to its first NUL: `..` followed by one would be the folder above.
        XCTAssertEqual(OutputSettings.folderName("..\u{0}x"), "..x")
        XCTAssertEqual(OutputSettings.folderName("..\u{0}"), "")
        XCTAssertEqual(OutputSettings.folderName(" a\\b\u{1B}c\nd "), "a-bc d")
        let top = Fixture.tempDir()
        let dir = top.appendingPathComponent("photos", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let input = Fixture.png(in: dir)
        for name in ["..\u{0}", "..\u{0}x"] {
            var o = OutputSettings()
            o.destination = .subfolder
            o.subfolderName = name
            let s = await convert([input], Recipe(name: "test", actions: [], output: o))
            XCTAssertEqual(s.converted, 1, "\(s.results.map(\.status))")
        }
        XCTAssertEqual(names(top), ["photos"], "a file was written above the folder of the original")
        XCTAssertEqual(names(dir), ["..x", "sample.jpg", "sample.png"])
    }

    func testAQuestionNamesTheFileAsTheDiskSpellsIt() async throws {
        let dir = Fixture.tempDir()
        let input = Fixture.png(in: dir, name: "img")
        try Data("old".utf8).write(to: dir.appendingPathComponent("IMG.JPG"))
        var r = recipe([], format: .jpeg, folder: dir)
        r.output.conflictPolicy = .ask
        let log = QuestionLog()
        _ = await convert([input], r) { q in
            await log.enter(q)
            await log.leave()
            return ConflictDecision(.skip)
        }
        let asked = await log.questions.map(\.existing.lastPathComponent)
        // Where the disk tells letter case apart nothing is at the name, and nothing is asked.
        XCTAssertTrue(asked == ["IMG.JPG"] || asked.isEmpty, "\(asked)")
    }

    func testAFileLeftElsewhereByAFailedReplacementGoesBackToItsName() throws {
        let dir = Fixture.tempDir()
        let name = dir.appendingPathComponent("a.jpg"), parked = dir.appendingPathComponent("parked")
        func failure() -> NSError { NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError, userInfo: [OutputRegistry.originalLocationKey: parked]) }
        try Data("original".utf8).write(to: parked)
        XCTAssertNil(OutputRegistry.putBack(after: failure(), to: name))
        XCTAssertEqual(names(dir), ["a.jpg"])
        XCTAssertEqual(try String(contentsOf: name, encoding: .utf8), "original")
        // With something at the name, both files stay where they are.
        try Data("original".utf8).write(to: parked)
        try Data("new".utf8).write(to: name)
        XCTAssertEqual(OutputRegistry.putBack(after: failure(), to: name), parked)
        XCTAssertEqual(try String(contentsOf: name, encoding: .utf8), "new")
        XCTAssertEqual(try String(contentsOf: parked, encoding: .utf8), "original")
        // An error that names no place changes nothing.
        XCTAssertNil(OutputRegistry.putBack(after: NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError), to: name))
        XCTAssertEqual(names(dir), ["a.jpg", "parked"])
    }

    func testAFileFromAnotherDiskReachesItsNameWhole() throws {
        let dir = Fixture.tempDir(), staging = Fixture.tempDir()
        let temp = staging.appendingPathComponent("temp.jpg"), target = dir.appendingPathComponent("a.jpg")
        try Data("whole".utf8).write(to: temp)
        try OutputRegistry.move(temp, toFree: target, fromAnotherDisk: true)
        XCTAssertEqual(names(dir), ["a.jpg"], "the hidden copy is gone")
        XCTAssertEqual(names(staging), [])
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "whole")
        // A name taken in the meantime is not written over, and nothing is left next to it.
        try Data("other".utf8).write(to: temp)
        XCTAssertThrowsError(try OutputRegistry.move(temp, toFree: target, fromAnotherDisk: true))
        XCTAssertEqual(names(dir), ["a.jpg"])
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "whole")
    }
}
