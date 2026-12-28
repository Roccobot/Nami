//
//  InAppInterfaceChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks the windows and the texts Nami shows, with windows that nobody
//  sees, and with the option --pictures it saves a picture of each.
//

import Cocoa

extension InAppChecks {
    /// Set by the option --pictures of run_in_app_checks.py: the folder for the pictures.
    private static let interfacePictures = environment["NAMI_CHECKS_PICTURES"].map { URL(fileURLWithPath: $0) }

    static func interface(_ pane: ViewController) async {
        renameWindow()
    }

    // MARK: Tools

    private static func every(_ view: NSView?) -> [NSView] {
        guard let view = view else { return [] }
        return [view] + view.subviews.flatMap(every)
    }

    /// A picture of a view on the background of a window, in the light theme and in the dark one.
    private static func picture(_ view: NSView?, _ name: String, themes: [NSAppearance.Name] = [.aqua, .darkAqua]) {
        guard let directory = interfacePictures, let view = view else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let kept = view.window?.appearance
        defer { view.window?.appearance = kept }
        for theme in themes {
            view.window?.appearance = NSAppearance(named: theme)
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds),
                  let pixels = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide, pixelsHigh: rep.pixelsHigh, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            else { return check(false, "picture \(name)") }
            view.cacheDisplay(in: view.bounds, to: rep)
            // The size in points comes first: the context takes its scale from it
            pixels.size = view.bounds.size
            guard let context = NSGraphicsContext(bitmapImageRep: pixels) else { return check(false, "picture \(name)") }
            let area = NSRect(origin: .zero, size: view.bounds.size)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSAppearance(named: theme)?.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                area.fill()
            }
            // Over the background: drawn as it is, a picture replaces what is under its clear parts
            rep.draw(in: area, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            let png = pixels.representation(using: .png, properties: [:])
            let file = directory.appendingPathComponent("\(name)-\(theme == .aqua ? "light" : "dark").png")
            check((try? png?.write(to: file)) != nil, "picture \(file.lastPathComponent)")
        }
    }

    // MARK: Rename

    /// The window of Rename: a centered title and the fields, with no icon and no other text.
    private static func renameWindow() {
        let panel = RenameDialog(original: "Photo 1.jpg", subject: .file).makePanel()
        panel.alphaValue = 0
        let views = every(panel.contentView), fields = panel.fields
        check(!views.contains { $0 is NSImageView }, "rename: the window has no icon")
        let labels = views.compactMap { $0 as? NSTextField }.filter { !$0.isEditable && !$0.isHidden && $0 !== fields.extensionField }.map(\.stringValue)
        check(labels == [NSLocalizedString("Rename", comment: ""), "."], "rename: the title is the only text above the fields", labels.joined(separator: " / "))
        let title = panel.titleLabel
        check(abs(title.frame.midX - (panel.contentView?.bounds.midX ?? 0)) < 0.6 && title.alignment == .center, "rename: the title is centered")
        check((title.font?.pointSize ?? 0) > NSFont.systemFontSize, "rename: the title is larger than the text of the system", "\(title.font?.pointSize ?? 0) pt")
        check(fields.nameField.stringValue == "Photo 1" && fields.extensionField.stringValue == "jpg" && !fields.extensionField.isEnabled,
              "rename: the name alone is edited, the extension is locked on its right",
              "\(fields.nameField.stringValue) + \(fields.extensionField.stringValue)")
        check(panel.okButton.keyEquivalent == "\r" && panel.cancelButton.keyEquivalent == "\u{1b}"
                && panel.okButton.frame.minX > panel.cancelButton.frame.maxX && panel.okButton.frame.minY == panel.cancelButton.frame.minY,
              "rename: OK on the right with Return, Cancel on the left with Esc")
        picture(panel.contentView, "rename-locked")

        let top = panel.frame.maxY, height = panel.frame.height
        fields.toggleLock()
        let note = every(fields).compactMap { $0 as? NSTextField }.first { !$0.isEditable && $0.stringValue.count > 3 }
        check(fields.isUnlocked && fields.extensionField.isEnabled && note?.isHidden == false, "rename: the lock makes the extension a field and shows the note")
        check(panel.frame.maxY == top && panel.frame.height > height, "rename: the note makes the window grow downward", "\(height) then \(panel.frame.height)")
        check((note?.frame.minY ?? 0) + fields.frame.minY > panel.okButton.frame.maxY, "rename: the note is above the buttons")
        picture(panel.contentView, "rename-unlocked")
        fields.toggleLock()
        check(!fields.isUnlocked && fields.extensionField.stringValue == "jpg" && panel.frame.height == height, "rename: locked again, the window is as before")

        let folder = RenameDialog(original: "Holidays.2026", subject: .folder).makePanel()
        check(folder.fields.nameField.stringValue == "Holidays.2026" && !every(folder.contentView).contains { $0 === folder.fields.extensionField },
              "rename: a folder has its whole name in one field")
        let batch = RenameDialog(original: "Photo 1.jpg", subject: .batch).makePanel()
        check(every(batch.contentView).compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Photo 1.jpg") && !$0.isEditable },
              "rename: a batch says which item the name is of")
        picture(batch.contentView, "rename-batch", themes: [.aqua])
        for window in [panel, folder, batch] { window.close() }
    }
}
