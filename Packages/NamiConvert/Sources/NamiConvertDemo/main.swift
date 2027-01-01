// Small demo app: opens the NamiConvert window with a few generated images.
//   NamiConvertDemo [file...]              normal window
//   NamiConvertDemo --screenshot out.png   saves a picture of the window and quits; with it:
//       --panel actions|resize|watermark   the panel over the picture
//       --tab options|origin|destination   what the right part shows
//       --action <kind>|none               the action selected, added when the chain does not have it
//       --actions <kind>,<kind>...         the actions of the chain, or an empty list
//       --resize-first                     the resize comes before the actions
//       --watermark <file>                 the watermark, applied
//       --zoom 2                           the zoom of the picture
//       --text <text>                      the text of the action, over its background; \n starts a line
//       --dark, --light                    the appearance
//       --size 1440x900                    the size of the window
//       --settings                         the general settings alone, as an app shows them in a page of its own
//       --author <name>                    the name of the person, who has a profile in that page
//   NamiConvertDemo --self-test out.json   tests input, conversion and progress, then quits
import AppKit
import CoreGraphics
import ImageIO
import NamiConvertCore
import NamiConvertUI
import SwiftUI

final class DemoController: NSObject, NSApplicationDelegate {
    let args = Array(CommandLine.arguments.dropFirst())
    var window: NamiConvertWindowController?
    let workDir = FileManager.default.temporaryDirectory.appendingPathComponent("NamiConvertDemo-\(UUID().uuidString)", isDirectory: true)
    let launched = Date()

    func value(after flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    var screenshotPath: String? { value(after: "--screenshot") }
    var selfTestPath: String? { value(after: "--self-test") }
    var automated: Bool { screenshotPath != nil || selfTestPath != nil }

    func applicationDidFinishLaunching(_ note: Notification) {
        let values = Set(["--screenshot", "--self-test", "--panel", "--tab", "--size", "--action", "--actions", "--watermark", "--zoom", "--author", "--text"].compactMap { value(after: $0) })
        // An option of the system (-AppleLanguages "(it)") and its value are not files.
        let system = Set(args.indices.filter { args[$0].hasPrefix("-") && !args[$0].hasPrefix("--") }.flatMap { [$0, $0 + 1] })
        let files = args.enumerated().filter { !system.contains($0.offset) && !$0.element.hasPrefix("--") && !values.contains($0.element) }
            .map { URL(fileURLWithPath: $0.element) }
        let urls = files.isEmpty ? makeSamples() : files

        var recipe = Recipe(name: "Demo", actions: [
            ActionStep(.addBorder),
            ActionStep(.text, params: ["text": .text("{name}"), "size": .number(4), "sizeUnit": .text("percentShortest")])
        ], resize: ActionStep(.resize, params: ["mode": .text("longestSide"), "width": .number(800)]))
        if let kinds = value(after: "--actions") {
            recipe.actions = kinds.split(separator: ",").compactMap { ActionKind(rawValue: String($0)) }.map { ActionStep($0) }
        }
        if let text = value(after: "--text") {
            recipe.actions.removeAll { $0.kind == .text }
            recipe.add(ActionStep(.text, params: ["text": .text(text.replacingOccurrences(of: "\\n", with: "\n")), "anchor": .text("bottom"),
                                                  "sizePercent": .number(5), "background": .bool(true), "backgroundShape": .text("strips")]))
        }
        recipe.resizeFirst = args.contains("--resize-first")
        if let path = value(after: "--watermark") { recipe.watermark = ActionStep(.watermark, params: ["path": .text(path)]) }
        if automated {
            recipe.output.folderPath = workDir.appendingPathComponent("out").path
        }
        // An automatic run keeps its settings and its profiles to itself.
        let store: ConverterStore
        if automated {
            // Preferences named by a path are in that place, not among the ones of the person.
            let defaults = UserDefaults(suiteName: workDir.appendingPathComponent("preferences").path) ?? .standard
            if let author = value(after: "--author") { defaults.set(author, forKey: ConverterStore.userNameKey) }
            store = ConverterStore(defaults: defaults, directory: workDir.appendingPathComponent("profiles", isDirectory: true))
            if !store.userName.isEmpty { _ = try? store.add(recipe, named: recipe.name) }
        } else {
            store = .shared
        }
        if let kind = value(after: "--action").flatMap(ActionKind.init(rawValue:)), !recipe.actions.contains(where: { $0.kind == kind }) {
            recipe.add(ActionStep(kind))
        }
        if args.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if args.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
        let wc = NamiConvertWindowController(urls: urls, recipe: recipe, store: store)
        wc.model.selectStep(recipe.actions.first { $0.kind.rawValue == value(after: "--action") ?? "text" }?.id)
        if automated { wc.model.openFolder = { _ in } }
        wc.onClose = { if !self.automated { NSApp.terminate(nil) } }
        window = wc

        if automated {
            // The colors a text has on glass are made on the screen: a picture of the window has none.
            if #available(macOS 26.0, *), let glass = wc.window?.contentView as? NSGlassEffectView, let content = glass.contentView {
                glass.contentView = nil
                wc.window?.contentView = content
            }
            // Without taking the focus away from the user, and away from the screens: the window
            // is drawn for the picture only.
            wc.window?.orderFrontRegardless()
            wc.window?.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
        } else {
            wc.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        }

        if let path = selfTestPath {
            runSelfTest(path)
        } else if let path = screenshotPath {
            if let size = value(after: "--size")?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
                wc.window?.setContentSize(NSSize(width: size[0], height: size[1]))
            }
            switch value(after: "--panel") {
            case "actions": wc.model.panel = .actions
            case "resize": wc.model.panel = .resize
            case "watermark": wc.model.panel = .watermark
            default: break
            }
            switch value(after: "--tab") {
            case "origin": wc.model.tab = .origin
            case "destination": wc.model.tab = .destination
            default: break
            }
            if let zoom = value(after: "--zoom").flatMap(Double.init) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { wc.model.zoom = CGFloat(zoom) }
            }
            if args.contains("--settings"), let window = wc.window {
                let page = NSHostingView(rootView: ConverterSettingsView(store: store, scrolls: false).frame(width: 640))
                window.contentView = page
                window.contentMinSize = .zero
                window.setContentSize(page.fittingSize)
            }
            // The list and the picture are ready a moment after the window.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                self.finish(self.capture(to: path))
            }
        }
    }

    /// Ends an automatic run, which leaves nothing behind.
    func finish(_ passed: Bool) -> Never {
        try? FileManager.default.removeItem(at: workDir)
        exit(passed ? 0 : 1)
    }

    // MARK: Sample images

    func makeSamples() -> [URL] {
        try? FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        let palette: [(Double, Double, Double)] = [(0.95, 0.45, 0.2), (0.2, 0.55, 0.9), (0.3, 0.75, 0.45), (0.8, 0.3, 0.6), (0.95, 0.8, 0.25), (0.4, 0.4, 0.45)]
        return palette.enumerated().map { i, c in
            let w = 1600 + i * 120, h = 1200
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let colors = [CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1), CGColor(srgbRed: c.2, green: c.0 * 0.6, blue: c.1, alpha: 1)] as CFArray
            ctx.drawLinearGradient(CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1])!, start: .zero,
                                   end: CGPoint(x: w, y: h), options: [])
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.35))
            ctx.fillEllipse(in: CGRect(x: w / 4, y: h / 4, width: w / 2, height: h / 2))
            let url = workDir.appendingPathComponent(String(format: "Sample %02d.png", i + 1))
            let d = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(d, ctx.makeImage()!, nil)
            CGImageDestinationFinalize(d)
            return url
        }
    }

    // MARK: Screenshot

    @discardableResult
    func capture(to path: String) -> Bool {
        guard let view = window?.window?.contentView else { return false }
        view.layoutSubtreeIfNeeded()
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return false }
        // The colors of the texts follow the appearance of the window, not the one of the system.
        view.effectiveAppearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: bounds, to: rep) }
        // The glass is transparent: it is composed on a solid background, as a viewer would see it.
        guard let final = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide, pixelsHigh: rep.pixelsHigh,
                                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: final)
        let rect = NSRect(x: 0, y: 0, width: rep.pixelsWide, height: rep.pixelsHigh)
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            NSColor.windowBackgroundColor.setFill()
            rect.fill()
        }
        rep.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = final.representation(using: .png, properties: [:]) else { return false }
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? png.write(to: url)) != nil
    }

    // MARK: Automatic test

    func runSelfTest(_ path: String) {
        guard let model = window?.model else { finish(false) }
        // The list fills after the files are read, off the main thread.
        if model.isScanning && Date().timeIntervalSince(launched) < 30 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.runSelfTest(path) }
            return
        }
        var steps: [[String: Any]] = []
        let inputCount = model.inputs.count
        // 1. Input and actions: the files are there, the panel changes and an action is added.
        model.panel = .resize
        let before = model.recipe.actions.count
        model.recipe.add(ActionStep(.sharpen))
        let moved = inputCount > 0 && model.recipe.actions.count == before + 1 && model.panel == .resize && model.tab == .options
        steps.append(["step": "move", "passed": moved,
                      "detail": "\(inputCount) files in the list, resize panel open, actions \(before) -> \(model.recipe.actions.count)"])
        // 2. Conversion: the list moves to the files being written.
        model.panel = .actions
        let t0 = Date()
        model.start(askingConflicts: false)
        func poll() {
            if model.isRunning && Date().timeIntervalSince(t0) < 60 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: poll); return
            }
            let s = model.summary
            let outputs = model.inputs.compactMap(\.output).filter { FileManager.default.fileExists(atPath: $0.path) }
            let actOK = s?.converted == inputCount && outputs.count == inputCount && model.tab == .destination
            steps.append(["step": "act", "passed": actOK,
                          "detail": "converted \(s?.converted ?? 0) of \(inputCount) files in \(String(format: "%.2f", s?.seconds ?? 0)) s, \(s?.failed ?? -1) errors"])
            // 3. Progress on screen.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let text = model.progressText
                let shot = self.workDir.appendingPathComponent("selftest.png").path
                let drawn = self.capture(to: shot)
                let hudOK = drawn && text.contains("\(inputCount)") && model.inputs.allSatisfy { if case .done = $0.status { return true }; return false }
                steps.append(["step": "hud", "passed": hudOK, "detail": "status bar shows \"\(text)\"; every file marked converted; window drawn: \(drawn)"])
                let json: [String: Any] = ["version": 1, "steps": steps]
                let data = (try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])) ?? Data()
                let url = URL(fileURLWithPath: path)
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: url)
                self.finish(steps.allSatisfy { ($0["passed"] as? Bool) == true })
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: poll)
    }
}

let app = NSApplication.shared
let controller = DemoController()
app.setActivationPolicy(controller.automated ? .accessory : .regular)
app.delegate = controller
app.run()
