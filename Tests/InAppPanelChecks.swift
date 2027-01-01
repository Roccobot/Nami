//
//  InAppPanelChecks.swift
//  Not part of Nami: Tests/run_in_app_checks.py adds it to the throwaway copy of the app, next to
//  InAppChecks.swift. It checks the tabs at the bottom of the window and the order they take, the path
//  that is there with a tab alone and on each tab, the
//  fields of the two bars that give way, what the one under the thumbnails says, the letters for the layouts and for the two sizes of the
//  zoom, an item held down, the volume above 100%, the question about a watermark without its file, and the images
//  without transparency, which stay so at every size.
//

import Cocoa
import NamiConvertCore
import NamiConvertUI

extension InAppChecks {

    /// The checks of this file, by the name that the option --only gives them.
    static let panelParts: [(name: String, run: (ViewController) async -> Void)] = [
        ("panels", panels), ("foot", foot), ("status", statusBar), ("facts", facts), ("letters", letters), ("hold", hold), ("volume", volume), ("watermark", watermark), ("solid", solid)
    ]

    // MARK: The tabs

    /// Another tab of a window, with its thumbnails listed.
    private static func addTab(to window: NSWindow, showing folder: URL, files: Int) async -> WindowController? {
        window.makeKeyAndOrderFront(nil)
        guard let controller = (NSApp.delegate as? AppDelegate)?.createNewWindow(folder.absoluteString), let made = controller.window else { return nil }
        if made.tabGroup == nil || made.tabGroup !== window.tabGroup {
            check(false, "a new tab is in the group of the window in front", "\(LastUsedWindow.shared.windowController?.window?.title ?? "none") in front")
            window.addTabbedWindow(made, ordered: .above)
        }
        await wait(6) { controller.mainViewController.map { names($0).count } == files }
        await wait(0.6)
        return controller
    }

    private static func panels(_ pane: ViewController) async {
        guard let window = pane.view.window, let controller = window.windowController as? WindowController, let container = controller.paneContainer
        else { return check(false, "panels: the window is there") }
        let frame = window.frame, putBack = keeping([ToolbarHiding.key, ToolbarHiding.oldKey]), chosen = ToolbarHiding.isOn
        ToolbarHiding.isOn = false
        keepOffPointer(window)
        let first = makeFolder("Alpha", photos: ["A.jpg", "B.jpg"]), second = makeFolder("Beta", photos: ["A.jpg"]), third = makeFolder("Gamma", photos: ["A.jpg", "B.jpg", "C.jpg"])
        await show(first, in: pane, files: 2)
        func order() -> [String] { PanelOrder.panels(of: window).map { $0.title.components(separatedBy: " ").first ?? "" } }
        func strip(_ controller: WindowController) -> PanelStrip? { controller.panelStrip }
        check(container.panelBar != nil && strip(controller) == nil && controller.pathLine?.isHidden == false, "panels: a tab alone shows none, and the path is there")
        let room = window.contentLayoutRect.height, size = window.frame.size

        guard let beta = await addTab(to: window, showing: second, files: 1), let gamma = await addTab(to: window, showing: third, files: 3), let its = gamma.mainViewController, let behind = gamma.window
        else { return check(false, "panels: two more tabs open") }
        func all() -> [WindowController] { [controller, beta, gamma] }
        check(window.tabGroup?.windows.count == 3 && window.tabGroup === beta.window?.tabGroup && window.tabGroup === behind.tabGroup, "panels: they are in one group", "\(window.tabGroup?.windows.count ?? 0)")
        check(all().allSatisfy { strip($0)?.tabs.count == 3 && $0.paneContainer?.panelBar != nil }, "panels: over the thumbnails each has the bar with the three", all().map { "\(strip($0)?.tabs.count ?? 0)" }.joined(separator: ", "))
        check(all().allSatisfy { one in strip(one)?.tabs.filter(\.isChosen).map(\.panel) == [one.window] }, "panels: in each window its own tab is the one on show")
        check(strip(gamma)?.tabs.map(\.title) == PanelOrder.panels(of: window).map(\.title), "panels: with the names of the windows", strip(gamma)?.tabs.map(\.title).joined(separator: ", ") ?? "none")
        check(abs(behind.contentLayoutRect.height - room) <= 1 && behind.frame.size == size, "panels: the bar of macOS for the tabs takes no room", "\(behind.contentLayoutRect.height), before \(room)")
        if let bar = gamma.paneContainer?.panelBar, let content = behind.contentView {
            let place = bar.convert(bar.bounds, to: content), grid = its.view.convert(its.view.bounds, to: content)
            check(place.minY == 0 && place.width == content.bounds.width && place.height == FootBar.height && grid.minY == FootBar.height, "panels: the bar is at the bottom, as wide as the window, and the thumbnails above it", "\(place), \(grid)")
            check(gamma.isPointOnPanels(NSPoint(x: 200, y: 10)) && !gamma.isPointOnPanels(NSPoint(x: 200, y: 80)), "panels: a click on the bar is not for the thumbnails")
        }
        picture(root(of: behind), "panels-grid")
        checkMarksOfPanels(strip(gamma))

        // On an image they are in the status bar, in the same place
        func places(_ bar: FootBar?) -> [NSRect] {
            guard let bar = bar, let root = bar.window?.contentView else { return [] }
            return [bar.convert(bar.bounds, to: root), bar.panelStrip.map { $0.convert($0.bounds, to: root) } ?? .zero, bar.plus.convert(bar.plus.bounds, to: root)] + (bar.panelStrip?.tabs.map { $0.convert($0.bounds, to: root) } ?? [])
        }
        let under = places(gamma.footBar), others = [controller, beta].map { places($0.footBar) }
        await open("A.jpg", in: its)
        check(under.count == 6 && places(gamma.footBar) == under && others.allSatisfy { $0 == under }, "panels: the bar, the tabs and the button for a new one are in the same places over an image and over the thumbnails", "\(places(gamma.footBar)), before \(under)")
        if let status = its.imageStatusBar, let pill = status.panelStrip {
            check(gamma.paneContainer?.panelBar == nil && pill.tabs.count == 3, "panels: over an image they are in the status bar, and the bar goes away")
            check(abs(pill.frame.midX - status.bounds.midX) <= 1, "panels: the pill is at the center", "\(pill.frame) of \(status.bounds.width)")
            check(gamma.isPointOnPanels(pill.convert(NSPoint(x: pill.bounds.midX, y: pill.bounds.midY), to: nil)), "panels: a click on the pill is not for the image")
            picture(root(of: behind), "panels-viewer")
        } else {
            check(false, "panels: over an image they are in the status bar")
        }
        ViewerOptions.showsStatusBar = false
        await wait(0.2)
        check(its.imageStatusBar?.isHidden == true && !gamma.isPointOnPanels(NSPoint(x: behind.frame.width / 2, y: 12)), "panels: with the status bar hidden the image has the whole window")
        ViewerOptions.showsStatusBar = true
        await closeImage(its)
        check(gamma.paneContainer?.panelBar?.panelStrip?.tabs.count == 3 && its.imageStatusBar?.panelStrip == nil, "panels: back to the thumbnails, back to the bar")

        // The order: macOS loses a tab on the way if it goes from one place to another in one step
        if let group = window.tabGroup {
            let start = group.windows
            group.selectedWindow = behind
            await wait(0.4)
            for turn in [[2, 0, 1], [1, 0, 2], [0, 2, 1], [2, 1, 0]] {
                let wanted = turn.map { start[$0] }
                PanelOrder.arrange(group, as: wanted)
                await wait(0.3)
                check(group.windows == wanted && group.selectedWindow === behind && behind.isVisible, "panels: they take the order \(turn), and the one on show stays",
                      "\(order().joined(separator: ", ")); on show \(group.selectedWindow?.title ?? "none"); visible \(group.windows.map(\.isVisible))")
                check(all().allSatisfy { strip($0)?.tabs.compactMap(\.panel) == wanted }, "panels: every window draws the order \(turn)")
            }
            PanelOrder.arrange(group, as: start)
        }

        // Out of the group, where it is dropped, and back in at a place
        if let window = beta.window, let area = window.screen?.visibleFrame {
            let drop = NSPoint(x: area.midX, y: area.minY + 90)
            PanelOrder.detach(window, at: drop)
            await wait(0.6)
            check((window.tabGroup?.windows.count ?? 1) == 1 && behind.tabGroup?.windows.count == 2 && window.isVisible, "panels: one leaves the group and is a window", "\(window.tabGroup?.windows.count ?? 1), \(behind.tabGroup?.windows.count ?? 0)")
            check(area.contains(window.frame) && window.frame.size == size && window.tabbingMode == .preferred, "panels: it is on the screen, as large as it was", "\(window.frame) in \(area)")
            check(strip(beta) == nil && strip(gamma)?.tabs.count == 2, "panels: alone it has no tabs, and the others have theirs")
            PanelOrder.bring(window, to: behind, at: 1)
            await wait(0.6)
            check(behind.tabGroup?.windows.count == 3 && behind.tabGroup?.windows[1] === window && behind.tabGroup?.selectedWindow === window && strip(gamma)?.tabs.count == 3,
                  "panels: dropped on the bar of another window it goes back in, at that place", order().joined(separator: ", "))
        }

        // The menu of a tab
        if let strip = strip(beta), let tab = strip.tabs.first {
            let menu = strip.menu(of: tab)
            check(menu.items.filter { !$0.isSeparatorItem }.count == 3 && menu.items.allSatisfy { $0.isSeparatorItem || $0.isEnabled }, "panels: a tab has a menu", menu.items.map(\.title).joined(separator: " | "))
        }
        beta.window?.close()
        await wait(0.5)
        check(strip(gamma)?.tabs.count == 2, "panels: one that closes leaves the bar")
        behind.close()
        await wait(0.6)
        check(container.panelBar?.panelStrip == nil && container.panelBar?.pathLine != nil && window.isVisible && container.splitView.frame.minY == FootBar.height, "panels: with one left the path is back in place of the tabs", "\(container.splitView.frame)")
        ToolbarHiding.isOn = chosen
        putBack()
        window.setFrame(frame, display: true)
        await wait(0.3)
    }

    /// The tabs answer to the pointer by themselves, all in one view.
    private static func checkMarksOfPanels(_ strip: PanelStrip?) {
        guard let strip = strip, let last = strip.tabs.last else { return check(false, "panels: there is a strip") }
        check(strip.hitTest(strip.superview?.convert(NSPoint(x: last.frame.midX, y: last.frame.midY), from: strip) ?? .zero) === strip, "panels: a click goes to the strip")
        // Each name is dark on the light theme and light on the dark one, whatever the theme was when the tab was made
        let names = strip.tabs.compactMap { $0.subviews.compactMap { $0 as? NSTextField }.first?.textColor }
        for (look, isLight) in [(NSAppearance.Name.aqua, false), (.darkAqua, true)] {
            var shades: [CGFloat] = []
            NSAppearance(named: look)?.performAsCurrentDrawingAppearance { shades = names.compactMap { $0.usingColorSpace(.sRGB)?.brightnessComponent } }
            check(shades.count == strip.tabs.count && shades.allSatisfy { ($0 > 0.5) == isLight }, "panels: the names can be read on \(look.rawValue)", "\(shades)")
        }
        check(strip.tabs.allSatisfy { $0.frame.minX >= 0 && $0.frame.maxX <= strip.bounds.maxX + 0.5 } && Set(strip.tabs.map { $0.frame.width.rounded() }).count == 1, "panels: the tabs fill it, all of one width", "\(strip.tabs.map(\.frame))")
    }

    // MARK: The path at the bottom

    private static func foot(_ pane: ViewController) async {
        guard let window = pane.view.window, let controller = window.windowController as? WindowController, let container = controller.paneContainer
        else { return check(false, "foot: the window is there") }
        let frame = window.frame, putBack = keeping([ToolbarHiding.key, ToolbarHiding.oldKey, GoToHistory.key]), chosen = ToolbarHiding.isOn
        ToolbarHiding.isOn = false
        keepOffPointer(window)
        // Two folders with the same name: the name of the window is the same
        let outer = makeFolder("Viaggi", photos: ["A.jpg"], folders: ["Roma"]), inner = outer.appendingPathComponent("Roma/Viaggi")
        try? FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: outer.appendingPathComponent("A.jpg"), to: inner.appendingPathComponent("B.jpg"))
        func text(_ line: PathLine?) -> String { line?.pieces.map(\.piece.text).joined() ?? "none" }
        func folder(_ name: String, of line: PathLine?) -> PathLine.Part? { line?.pieces.lastIndex { $0.piece.text == name }.map { .piece($0) } }
        func middle(_ part: PathLine.Part?, of line: PathLine?) -> NSPoint {
            guard let line = line, let part = part else { return NSPoint(x: -1, y: -1) }
            if case .piece(let index) = part { return NSPoint(x: line.pieces[index].area.midX, y: line.bounds.midY) }
            return NSPoint(x: line.pencilArea.midX, y: line.pencilArea.midY)
        }

        // The thumbnails, with a tab alone
        await show(inner, in: pane, files: 1)
        guard let line = controller.pathLine, let bar = container.panelBar else { return check(false, "foot: the path is under the thumbnails") }
        check(line.place?.trail.last.path == inner.path && line.place?.file == nil, "foot: it is the one of the folder on show", line.fullText)
        check(line.superview === bar && bar.frame.height == FootBar.height && bar.frame.minY == 0 && container.splitView.frame.minY == FootBar.height, "foot: on a bar under the thumbnails", "\(bar.frame), \(container.splitView.frame)")
        check(abs(line.frame.midX - bar.bounds.midX) <= 1, "foot: at the center", "\(line.frame) of \(bar.bounds.width)")
        check(line.part(at: middle(folder("Roma", of: line), of: line)) == folder("Roma", of: line) && line.part(at: middle(folder("Viaggi", of: line), of: line)) == nil, "foot: a folder above takes a click, the one on show doesn't")
        check(line.part(at: middle(.pencil, of: line)) == .pencil && line.pencilArea.minX >= (line.pieces.last?.area.maxX ?? .infinity), "foot: the pencil comes after the path")
        check(controller.isPointOnPanels(line.convert(middle(.pencil, of: line), to: nil)), "foot: a click on it is not for the thumbnails")
        check(!line.showsPencil && (line.pieces.last.map { abs(line.convert(NSPoint(x: (line.pieces[0].area.minX + $0.area.maxX) / 2, y: 0), to: bar).x - bar.bounds.midX) <= 1 } ?? false), "foot: without the pointer there is no pencil, and the path is at the center")
        line.isPointerOver = true
        check(line.showsPencil, "foot: under the pointer there is")
        picture(root(of: window), "foot-grid-pencil")
        line.isPointerOver = false
        picture(root(of: window), "foot-grid")
        line.perform(folder("Roma", of: line) ?? .pencil)
        await wait(6) { names(pane) == ["Viaggi"] }
        check(line.place?.trail.last.name == "Roma" && names(pane) == ["Viaggi"], "foot: a click on a folder opens it", line.fullText)
        await show(outer, in: pane, files: 2)
        await show(inner, in: pane, files: 1)
        check(line.place?.trail.last.path == inner.path, "foot: it follows a folder with the same name as the one before", line.fullText)

        // Narrower and narrower
        let whole = line.fullText
        window.setContentSize(NSSize(width: 1500, height: 600))
        await wait(0.3)
        check(text(line) == whole && !line.isCut, "foot: it is whole when there is room", text(line))
        let natural = line.naturalWidth
        line.setFrameSize(NSSize(width: natural - 30, height: line.frame.height))
        check(text(line).hasPrefix("…/") && text(line).hasSuffix("/Roma/Viaggi") && line.isCut && line.tip(at: middle(folder("Roma", of: line), of: line)) == whole, "foot: with less room it begins with dots, and the tooltip has it whole", text(line))
        if case .dots(let hidden)? = line.pieces.first?.piece.kind {
            let menu = line.menu(of: hidden)
            check(menu.items.count == hidden.count && menu.items.last?.title == hidden.first?.name && hidden.count >= 1, "foot: the dots have a menu with the folders left out", menu.items.map(\.title).joined(separator: ", "))
        }
        picture(line, "foot-dots")
        line.setFrameSize(NSSize(width: 60, height: line.frame.height))
        check(text(line) == "Viaggi" && line.pieces.allSatisfy { $0.area.maxX <= line.pencilArea.minX }, "foot: at last it is the name alone", text(line))
        bar.placeParts()
        window.setFrame(frame, display: true)
        await wait(0.3)

        // The pencil: the field is over the path, its list goes up
        controller.editPathBelow()
        await wait(0.5)
        if let field = GoToPanel.open, let place = controller.pathBelowOnScreen {
            let bottom = field.frame.minY
            let room = window.screen?.visibleFrame ?? .zero
            check(place.height <= FootBar.height && (abs(field.frame.midX - place.midX) <= 2 || abs(field.frame.minX - room.minX - 8) <= 1) && abs(field.frame.minY + GoToPanel.fieldHeight / 2 - max(place.midY, room.minY + 2 + GoToPanel.fieldHeight / 2)) <= 1, "foot: the field is over the path", "\(field.frame) over \(place)")
            if let editor = field.field.currentEditor() as? NSTextView {
                editor.selectAll(nil)
                editor.insertText(outer.path + "/", replacementRange: editor.selectedRange())
            }
            await wait(3) { !field.paths.isEmpty }
            let list = field.list.enclosingScrollView?.frame ?? .zero
            check(field.frame.minY == bottom && field.frame.height > GoToPanel.fieldHeight && list.minY >= GoToPanel.fieldHeight && field.field.frame.maxY <= GoToPanel.fieldHeight && field.caption.frame.minY >= list.maxY, "foot: the list goes up, and the field stays where it is",
                  "\(field.frame), the list \(list), the field \(field.field.frame)")
            picture(field.contentView, "foot-field")
            field.close()
        } else {
            check(false, "foot: the pencil opens the field")
        }

        // An image, with a tab alone
        let under = controller.pathLine.map { [$0.frame, bar.plus.frame] }
        await open("B.jpg", in: pane)
        check(under != nil && controller.pathLine.map { [$0.frame, pane.imageStatusBar?.plus.frame ?? .zero] } == under, "foot: the path and the button for a new tab are in the same places over an image", "\(controller.pathLine?.frame ?? .zero), before \(under ?? [])")
        if let status = pane.imageStatusBar, let line = status.pathLine {
            check(container.panelBar == nil && controller.pathLine === line && status.panelStrip == nil, "foot: over an image it is in the status bar")
            check(line.place?.trail.last.path == inner.path && !line.fullText.contains("B.jpg"), "foot: with the folder of the image", line.fullText)
            check(line.part(at: middle(folder("Viaggi", of: line), of: line)) == folder("Viaggi", of: line), "foot: there the last folder takes a click too")
            picture(root(of: window), "foot-viewer")
            line.perform(folder("Viaggi", of: line) ?? .pencil)
            await wait(3) { !pane.publicVar.isInLargeView }
            check(!pane.publicVar.isInLargeView && names(pane) == ["B.jpg"] && container.panelBar?.panelStrip == nil, "foot: and goes back to the thumbnails")
        } else {
            check(false, "foot: over an image it is in the status bar")
        }
        await open("B.jpg", in: pane)
        if let line = pane.imageStatusBar?.pathLine { line.perform(folder("Roma", of: line) ?? .pencil) }
        await wait(6) { names(pane) == ["Viaggi"] }
        check(!pane.publicVar.isInLargeView && names(pane) == ["Viaggi"], "foot: another folder closes the image and opens", names(pane).joined(separator: ", "))

        // Two tabs over the thumbnails: each has its path
        await show(inner, in: pane, files: 1)
        guard let tab = await addTab(to: window, showing: outer, files: 2), let its = tab.mainViewController, let strip = tab.panelStrip, let front = tab.window else { return check(false, "foot: a second tab opens") }
        check(strip.tabs.allSatisfy { $0.line != nil && $0.hasCard == $0.line?.isCut } && strip.tabs.compactMap { $0.line?.place?.trail.last.path } == PanelOrder.panels(of: front).map { $0 === front ? outer.path : inner.path }, "foot: each tab has the path of its folder",
              strip.tabs.map { $0.line?.fullText ?? "none" }.joined(separator: " | "))
        let mine = strip.tabs.first(where: \.isChosen), other = strip.tabs.first { !$0.isChosen }
        let above = outer.deletingLastPathComponent().lastPathComponent
        check(mine?.line.flatMap { $0.part(at: middle(folder(above, of: $0), of: $0)) } != nil && other?.line.map { line in line.pieces.indices.allSatisfy { line.part(at: middle(.piece($0), of: line)) == nil } } == true,
              "foot: the folders of the tab on show take a click, those of another don't")
        check(strip.tabs.allSatisfy { one in one.line.map { $0.part(at: middle(.pencil, of: $0)) == .pencil && $0.frame.maxX <= one.bounds.maxX } == true }, "foot: every tab has room for its pencil")
        check(strip.tabs.allSatisfy { $0.line?.showsPencil == false }, "foot: without the pointer no tab shows it")
        picture(root(of: front), "foot-tabs")
        mine?.isHovered = true
        check(mine?.line?.showsPencil == true && other?.line?.showsPencil == false, "foot: the tab under the pointer does")
        picture(root(of: front), "foot-tabs-pencil")
        mine?.isHovered = false

        // Two tabs over an image: the names, and the path on a card
        await open("A.jpg", in: its)
        if let pill = tab.panelStrip, let mine = pill.tabs.first(where: \.isChosen), let root = front.contentView {
            check(pill.tabs.allSatisfy { ($0.line == nil) == $0.isChosen } && mine.hasCard, "foot: on the status bar the tab with the image has its name, and a card, and the other its path")
            pill.showCard(of: mine)
            if let card = pill.card {
                let edge = mine.convert(mine.bounds, to: root)
                check(card.line.fullText.hasSuffix("/Viaggi/A.jpg") && card.superview === root && card.line.showsPencil, "foot: the card has the whole path of the file", card.line.fullText)
                check(card.frame.minY >= edge.maxY && card.frame.minX >= 0 && card.frame.maxX <= root.bounds.maxX, "foot: it is over the tab, within the window", "\(card.frame) over \(edge)")
                check(tab.isPointOnPanels(NSPoint(x: card.frame.midX, y: card.frame.midY)) && !tab.isPointOnPanels(NSPoint(x: card.frame.midX, y: card.frame.maxY + 40)), "foot: a click on it is not for the image")
                picture(self.root(of: front), "foot-card")
                card.line.perform(folder("Viaggi", of: card.line) ?? .pencil)
                await wait(3) { !its.publicVar.isInLargeView }
                check(pill.card == nil && !its.publicVar.isInLargeView && names(its).count == 2, "foot: a click on its folder goes back to the thumbnails")
            } else {
                check(false, "foot: the card opens")
            }
        } else {
            check(false, "foot: on the status bar there are the tabs")
        }
        front.close()
        await wait(0.6)
        ToolbarHiding.isOn = chosen
        putBack()
        window.setFrame(frame, display: true)
        await wait(0.3)
    }

    // MARK: The status bar

    /// Narrower and narrower, one thing at a time gives way, in the same order under an image and under
    /// the thumbnails; nothing is ever over something else.
    private static func statusBar(_ pane: ViewController) async {
        guard let window = pane.view.window else { return check(false, "status: the window is there") }
        let frame = window.frame, name = "A photo with a name of some length.jpg", place = makeFolder("Status", photos: [name, "B.jpg", "C.jpg"])
        await show(place, in: pane, files: 3)
        guard let tab = await addTab(to: window, showing: place, files: 3), let its = tab.mainViewController, let front = tab.window, let grid = tab.paneContainer?.panelBar else { return check(false, "status: a second tab opens") }

        /// The widths at which each thing is gone, from the widest.
        func squeeze(_ bar: FootBar, _ what: String) -> [String: Int] {
            guard let strip = bar.panelStrip else { check(false, "status: \(what) has the tabs"); return [:] }
            let texts: [(String, NSTextField)] = [("position", bar.positionLabel), ("name", bar.nameLabel), ("format", bar.formatLabel), ("weight", bar.sizeLabel), ("size", bar.dimensionsLabel)], pill = bar.countPill.texts.first
            var gone: [String: Int] = [:], wrong: [String] = []
            func lose(_ part: String, _ isLost: Bool, _ width: Int) {
                if isLost { gone[part] = gone[part] ?? width } else if gone[part] != nil { wrong.append("\(width): \(part) comes back") }
            }
            for width in stride(from: 1700, through: 480, by: -4) {
                bar.setFrameSize(NSSize(width: CGFloat(width), height: FootBar.height))
                let parts = bar.subviews.filter { !$0.isHidden && !($0 is NSBox) && ($0 as? NSTextField)?.stringValue.isEmpty != true && $0 !== bar.amountIcon }.sorted { $0.frame.minX < $1.frame.minX }
                for (one, next) in zip(parts, parts.dropFirst()) where one.frame.maxX > next.frame.minX + 0.5 { wrong.append("\(width): \(one.frame) and \(next.frame)") }
                if let last = parts.last, last.frame.maxX > CGFloat(width) || parts[0].frame.minX < 0 { wrong.append("\(width): past the edge") }
                if strip.isHidden || abs(strip.frame.midX - CGFloat(width) / 2) > 1 { wrong.append("\(width): the tabs aren't at the center") }
                for (part, label) in texts where !label.stringValue.isEmpty { lose(part, label.isHidden, width) }
                if bar.coordinatesWidth > 0 { lose("coordinates", bar.coordinatesLabel.isHidden, width) }
                if pill != nil { lose("words", bar.countPill.text != pill, width) }
                // Narrower, the size in pixels leaves it its room again
                if width > 800 { lose("slider", bar.slider.frame.width < 119, width) }
                lose("plus", bar.plus.isHidden, width)
                lose("paths", strip.frame.width < strip.askedWidth * CGFloat(strip.tabs.count) - 1, width)
            }
            bar.setFrameSize(NSSize(width: 2400, height: FootBar.height))
            bar.layoutSubtreeIfNeeded()
            let lines = strip.tabs.compactMap(\.line)
            check(strip.wholeWidth > PanelTab.widest && lines.allSatisfy { !$0.isCut }, "status: with room to spare the long paths of \(what) are whole", "\(strip.wholeWidth): \(lines.map { line in line.pieces.map(\.piece.text).joined() })")
            bar.setFrameSize(NSSize(width: bar.superview?.bounds.width ?? 1000, height: FootBar.height))
            check(wrong.isEmpty, "status: at every width nothing of \(what) is over something else, and the tabs are at the center", wrong.prefix(4).joined(separator: "; "))
            note("\(what) loses " + gone.sorted { $0.value > $1.value }.map { "\($0.key) at \($0.value)" }.joined(separator: ", "))
            return gone
        }
        func inOrder(_ gone: [String: Int], _ parts: [String]) -> Bool {
            let widths = parts.map { gone[$0] ?? 0 }
            return !widths.contains(0) && zip(widths, widths.dropFirst()).allSatisfy { $0 > $1 }
        }
        func choose(_ places: [Int]) async {
            its.collectionView.selectionIndexPaths = Set(places.map { IndexPath(item: $0, section: 0) })
            await wait(0.4)
        }

        await choose([names(its).firstIndex(of: name) ?? 0])
        await wait(3) { !grid.dimensionsLabel.stringValue.isEmpty }
        let one = squeeze(grid, "the bar with an item selected")
        check(inOrder(one, ["format", "slider", "plus", "paths", "size"]), "status: under the thumbnails the format goes first, then half of the slider, the button for a new tab, the paths, and the rest", "\(one)")
        await choose([0, 1, 2])
        let more = squeeze(grid, "the bar with more items selected")
        check(more["words"] != nil && more["plus"] == one["plus"] && more["paths"] == one["paths"] && more["slider"] == one["slider"], "status: with more items the word goes, and nothing else changes", "\(more)")

        await open(name, in: its)
        guard let bar = its.imageStatusBar else { return check(false, "status: the bar is there") }
        let large = squeeze(bar, "the status bar")
        check(inOrder(large, ["coordinates", "format", "slider", "plus", "paths", "size"]), "status: under an image the coordinates go before the format, and the rest as under the thumbnails", "\(large)")
        check(large["plus"] == one["plus"] && large["paths"] == one["paths"] && large["slider"] == one["slider"], "status: in the two bars the same things go at the same widths", "\(large), \(one)")
        check([grid, bar].allSatisfy { $0.subviews.compactMap { $0 as? NSButton }.filter { !($0 === ($0.superview as? FootBar)?.plus) }.isEmpty }, "status: no button but the one for a new tab")
        await closeImage(its)
        front.close()
        await wait(0.6)
        window.setFrame(frame, display: true)
    }

    // MARK: The bar under the thumbnails

    /// What it says of the items selected, and the size of the thumbnails.
    private static func facts(_ pane: ViewController) async {
        guard let window = pane.view.window, let controller = window.windowController as? WindowController, let container = controller.paneContainer else { return check(false, "facts: the window is there") }
        let isItalian = Bundle.main.preferredLocalizations.first == "it", files = FileManager.default
        let place = makeFolder("Facts", photos: ["A.jpg", "B.jpg", "C.jpg"], folders: ["Inside"], videos: ["Clip.mp4"]), frame = window.frame
        window.setContentSize(NSSize(width: 1500, height: 700))
        await show(place, in: pane, files: 5)
        guard let bar = container.panelBar else { return check(false, "facts: the bar is there") }
        func weight(_ wanted: [String]) -> Int { wanted.reduce(0) { $0 + (((try? files.attributesOfItem(atPath: place.appendingPathComponent($1).path))?[.size] as? Int) ?? 0) } }
        func choose(_ wanted: [String]) async {
            pane.collectionView.selectionIndexPaths = Set(wanted.compactMap { names(pane).firstIndex(of: $0) }.map { IndexPath(item: $0, section: 0) })
            await wait(0.5)
        }
        func said() -> String { [bar.positionLabel, bar.nameLabel, bar.formatLabel, bar.sizeLabel, bar.dimensionsLabel].map(\.stringValue).joined(separator: " | ") + " | " + (bar.countPill.isHidden ? "" : bar.countPill.text) }

        await choose([])
        let all = readableFileSize(weight(["A.jpg", "B.jpg", "C.jpg", "Clip.mp4"]))
        check(said() == " | \(isItalian ? "5 elementi" : "5 items") |  | \(all) |  | ", "facts: with nothing selected, the items of the folder and their size", said())
        picture(root(of: window), "facts-none")
        await choose(["B.jpg"])
        await wait(3) { !bar.dimensionsLabel.stringValue.isEmpty }
        let index = names(pane).filter { $0 != "Inside" }.firstIndex(of: "B.jpg").map { $0 + 1 } ?? 0
        check(said().hasPrefix("\(index)/4 | B.jpg | JPG | \(readableFileSize(weight(["B.jpg"]))) | ") && bar.dimensionsLabel.stringValue.contains("px (") && bar.countPill.isHidden, "facts: with one selected, its facts", said())
        picture(root(of: window), "facts-one")
        let shown = said()
        await open("B.jpg", in: pane)
        if let status = pane.imageStatusBar {
            check([status.positionLabel, status.nameLabel, status.formatLabel, status.sizeLabel, status.dimensionsLabel].map(\.stringValue).joined(separator: " | ") + " | " == shown, "facts: the same as under the image", status.nameLabel.stringValue)
            check(zip([status.positionLabel, status.nameLabel, status.formatLabel, status.sizeLabel, status.dimensionsLabel, status.slider], [bar.positionLabel, bar.nameLabel, bar.formatLabel, bar.sizeLabel, bar.dimensionsLabel, bar.slider]).allSatisfy { $0.frame == $1.frame }, "facts: in the same places",
                  "\(status.subviews.filter { !$0.isHidden }.map(\.frame)), \(bar.subviews.filter { !$0.isHidden }.map(\.frame))")
        }
        await closeImage(pane)
        guard let bar = container.panelBar else { return check(false, "facts: the bar is back") }
        await choose(["Inside"])
        check(bar.nameLabel.stringValue == "Inside" && bar.formatLabel.stringValue == (isItalian ? "Cartella" : "Folder") && bar.sizeLabel.stringValue.isEmpty, "facts: a folder has its name", bar.nameLabel.stringValue)
        await choose(["A.jpg", "C.jpg", "Clip.mp4"])
        let heavy = readableFileSize(weight(["A.jpg", "C.jpg", "Clip.mp4"]))
        check(!bar.countPill.isHidden && bar.countPill.text == (isItalian ? "3 di 5 selezionati · " : "3 of 5 selected · ") + heavy && bar.nameLabel.isHidden && bar.sizeLabel.isHidden, "facts: with more, how many they are and what they weigh together", bar.countPill.text)
        picture(root(of: window), "facts-more")
        bar.setFrameSize(NSSize(width: 540, height: FootBar.height))
        check(bar.countPill.text == "3/5 · " + heavy && bar.countPill.toolTip?.contains("3") == true, "facts: in fewer words where there is little room", bar.countPill.text)
        bar.setFrameSize(NSSize(width: container.view.bounds.width, height: FootBar.height))

        // The mouse, whose clicks change the selection on their own way
        func click(_ wanted: String, _ keys: NSEvent.ModifierFlags) async {
            guard let place = names(pane).firstIndex(of: wanted), let item = pane.collectionView.item(at: IndexPath(item: place, section: 0)) else { return check(false, "facts: there is a thumbnail to click") }
            let point = item.view.convert(NSPoint(x: item.view.bounds.midX, y: item.view.bounds.midY), to: nil)
            let events = [NSEvent.EventType.leftMouseDown, .leftMouseUp].compactMap {
                NSEvent.mouseEvent(with: $0, location: point, modifierFlags: keys, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            }
            guard events.count == 2 else { return }
            NSApp.postEvent(events[1], atStart: false)
            window.sendEvent(events[0])
            await wait(0.6)
        }
        // With Command: AppKit selects nothing on a plain click that is made up here
        await choose([])
        await click("B.jpg", .command)
        check(bar.nameLabel.stringValue == "B.jpg" && pane.collectionView.selectionIndexPaths.count == 1, "facts: it follows a click with Command", bar.nameLabel.stringValue)
        await click("C.jpg", .command)
        check(bar.countPill.text.hasPrefix("2"), "facts: and a second one", bar.countPill.text)
        await choose(["A.jpg", "C.jpg", "Clip.mp4"])

        // The slider
        let size = pane.publicVar.profile.thumbSize, cell = pane.collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame.width ?? 0
        check(!bar.slider.isHidden && !bar.amountIcon.isHidden && abs(bar.slider.doubleValue - log2(Double(size))) < 0.1 || size < 128 || size > 2048, "facts: the slider is at the size of the thumbnails", "\(bar.slider.doubleValue) for \(size)")
        bar.slider.doubleValue = size < 500 ? 9.4 : 7.6
        bar.slide(bar.slider)
        await wait(0.8)
        let now = pane.publicVar.profile.thumbSize, wide = pane.collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame.width ?? 0
        check(now == (size < 500 ? 672 : 192) && (pane.publicVar.profile.layoutType != .grid || (wide > cell) == (now > size)), "facts: it makes them larger or smaller", "from \(size) to \(now); the first from \(cell) to \(wide)")
        check(bar.countPill.text.hasPrefix("3"), "facts: the selection stays", bar.countPill.text)
        pane.changeThumbSize(thumbSize: size)
        await wait(0.5)
        check(abs(bar.slider.doubleValue - log2(Double(size))) < 0.1, "facts: and it follows a size chosen elsewhere", "\(bar.slider.doubleValue) for \(size)")

        // A split view: it is about the pane in use
        if let other = container.addPane(direction: .right, folder: makeFolder("Facts 2", photos: ["A.jpg"]).absoluteString) {
            await wait(3) { names(other).count == 1 }
            container.setActivePane(other)
            await wait(0.6)
            check(container.panelBar?.nameLabel.stringValue == (isItalian ? "1 elemento" : "1 item"), "facts: under a split view it is about the pane in use", container.panelBar?.nameLabel.stringValue ?? "no bar")
            await open("A.jpg", in: other)
            check(container.panelBar?.nameLabel.stringValue == "" && container.panelBar?.slider.isHidden == true && other.imageStatusBar?.nameLabel.stringValue == "A.jpg", "facts: and it is empty while that one shows an image", container.panelBar?.nameLabel.stringValue ?? "no bar")
            picture(root(of: window), "facts-split")
            await closeImage(other)
            container.closePane(other)
            await wait(0.6)
        } else {
            check(false, "facts: the window is split")
        }
        check(container.panelBar?.nameLabel.stringValue.isEmpty == true && container.panelBar?.countPill.text.hasPrefix("3") == true, "facts: back to one pane, back to its selection", container.panelBar?.countPill.text ?? "no bar")

        // Edit/Annotate and the information are in the menus
        let items = BatchConvert.everyItem(of: NSApp.mainMenu), edit = items.first { $0.action == #selector(Annotate.editSelection(_:)) }
        let info = edit.flatMap { found in found.menu.flatMap { $0.items.indices.contains($0.index(of: found) + 1) ? $0.item(at: $0.index(of: found) + 1) : nil } }
        func isOffered() -> Bool { info.map { InfoMenuItem.shared.validateMenuItem($0) } ?? false }
        withFrontWindow(window) {
            check(isOffered() && info?.title == (isItalian ? "Ottieni informazioni" : "Get Info") && info?.keyEquivalent == "i", "facts: the information is in the File menu, after Edit/Annotate", info?.title ?? "no item")
        }
        await choose([])
        withFrontWindow(window) { check(!isOffered(), "facts: not with nothing selected") }
        await open("A.jpg", in: pane)
        let wasOn = pane.publicVar.isShowExif
        withFrontWindow(window) {
            check(isOffered() && info?.title == (isItalian ? "Mostra i dati EXIF" : "Show Exif") && info?.state == (wasOn ? .on : .off), "facts: over an image it has the name of the context menu", info?.title ?? "no item")
            if let info = info { NSApp.sendAction(info.action!, to: info.target, from: info) }
            check(pane.publicVar.isShowExif == !wasOn && isOffered() && info?.state == (wasOn ? .off : .on), "facts: and it shows the panel")
            if let info = info { NSApp.sendAction(info.action!, to: info.target, from: info) }
        }
        check(pane.publicVar.isShowExif == wasOn, "facts: and hides it")
        await closeImage(pane)
        window.setFrame(frame, display: true)
        await wait(0.3)
    }

    // MARK: Letters

    private static func letters(_ pane: ViewController) async {
        guard let window = pane.view.window else { return check(false, "letters: the window is there") }
        func press(_ character: String, _ modifiers: NSEvent.ModifierFlags = []) async {
            await wait(0.2)
            if let event = key(0, character, modifiers, in: window) { _ = pane.KeyShortcutManager(event: event) }
            await wait(0.5)
        }
        await show(makeFolder("Letters", photos: ["A.jpg", "B.jpg"]), in: pane, files: 2)
        let layout = pane.publicVar.profile.layoutType
        for (character, wanted) in [("g", LayoutType.grid), ("j", .justified), ("c", .waterfall), ("g", .grid)] {
            await press(character)
            check(pane.publicVar.profile.layoutType == wanted, "letters: \(character.uppercased()) over the thumbnails", "\(pane.publicVar.profile.layoutType)")
        }
        pane.switchLayout(to: layout)
        await wait(0.5)

        await open("A.jpg", in: pane)
        let large = pane.largeImageView!
        func percent() -> CGFloat { large.imageView.frame.width / large.customZoomSize().width * 100 }
        func isFitted() -> Bool { abs(large.imageView.frame.width - large.bounds.width) < 2 || abs(large.imageView.frame.height - large.bounds.height) < 2 }
        for (whole, real) in [("x", "z"), ("9", "0")] {
            await press(real)
            check(abs(percent() - 100) < 0.5, "letters: \(real.uppercased()) over an image is 100%", "\(percent())")
            large.zoom(direction: 1)
            await press(whole)
            check(isFitted(), "letters: \(whole.uppercased()) over an image fits it to the window", "\(large.imageView.frame) in \(large.bounds)")
        }
        await press("g")
        check(pane.publicVar.profile.layoutType == layout, "letters: G over an image leaves the layout of the thumbnails")
        await press("g")
        check(!pane.showsHDRImage, "letters: a photo without HDR has nothing for H")
        await closeImage(pane)
    }

    // MARK: An item held down

    private static func hold(_ pane: ViewController) async {
        await show(makeFolder("Hold", photos: ["A.jpg", "B.jpg", "C.jpg"], folders: ["Inside"]), in: pane, files: 4)
        guard let view = pane.collectionView, let item = view.item(at: IndexPath(item: 1, section: 0)) as? CustomCollectionViewItem else { return check(false, "hold: the thumbnails are there") }
        let start = NSPoint(x: 200, y: 200)
        func chosen() -> Int { view.selectionIndexPaths.count }
        view.deselectAll(nil)
        view.selectAll(nil)
        let whole = chosen()
        view.deselectAll(nil)
        view.selectionIndexPaths = [IndexPath(item: 1, section: 0)]
        item.selectAll(heldFrom: start, to: NSPoint(x: 212, y: 200))
        check(chosen() == 1, "hold: one that is being dragged selects nothing more", "\(chosen())")
        item.selectAll(heldFrom: start, to: NSPoint(x: 201, y: 201))
        check(chosen() == whole && whole >= 3, "hold: one held for a second selects what Command-A does", "\(chosen()) of \(whole)")
        // The collection view takes the item out of the selection at the release, when it was the selected one
        view.deselectItems(at: [IndexPath(item: 1, section: 0)])
        if let window = view.window, let up = NSEvent.mouseEvent(with: .leftMouseUp, location: start, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                                 windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0) {
            item.mouseUp(with: up)
            check(chosen() == whole, "hold: the release leaves everything selected", "\(chosen()) of \(whole)")
        }
        check(CustomCollectionViewItem.holdDelay == 1, "hold: the wait is one second")
        view.deselectAll(nil)
    }

    // MARK: The volume of a video

    private static func volume(_ pane: ViewController) async {
        let large = pane.largeImageView!, putBack = keeping(["videoVolume", "videoVolumeBeforeMute"]), kept = globalVar.videoVolume
        await show(makeFolder("Loud", videos: ["Clip.mp4"]), in: pane, files: 1)
        await open("Clip.mp4", in: pane)
        for (wanted, got, player) in [(0.5, 0.5, 0.5), (1, 1, 1), (1.5, 1.5, 1), (2, 2, 1), (3, 2, 1), (-1, 0, 0), (1.25, 1.25, 1)] as [(Float, Float, Float)] {
            large.videoVolume = wanted
            check(abs(large.videoVolume - got) < 0.001 && abs((large.queuePlayer?.volume ?? -1) - player) < 0.001 && abs(globalVar.videoVolume - got) < 0.001, "volume: \(Int(wanted * 100))% asked for",
                  "\(large.videoVolume), the player at \(large.queuePlayer?.volume ?? -1), kept \(globalVar.videoVolume)")
        }
        large.adjustVolume(by: 0.1)
        check(abs(large.videoVolume - 1.35) < 0.001, "volume: the keys go on above 100%", "\(large.videoVolume)")
        let slider = every(large.videoControlsView).compactMap { $0 as? NSSlider }.first { $0.maxValue == 2 }
        check(slider.map { abs($0.doubleValue - 1.35) < 0.001 } == true, "volume: its slider goes to 200% and follows", "\(slider?.doubleValue ?? -1)")
        large.queuePlayer?.volume = 0.4
        await wait(0.2)
        check(abs(large.videoVolume - 0.4) < 0.001, "volume: turned down by someone else, it is not louder than the file", "\(large.videoVolume)")
        await closeImage(pane)
        globalVar.videoVolume = kept
        putBack()
    }

    // MARK: A watermark without its file

    /// The question is a sheet of the conversion window; Cancel goes back to it and converts nothing.
    private static func watermark(_ pane: ViewController) async {
        let putBack = keeping([BatchConvert.recipeKey])
        BatchConvert.shared.show()
        await wait(0.6)
        guard let controller = NSApp.windows.filter(\.isVisible).compactMap({ $0.windowController as? NamiConvertWindowController }).first, let window = controller.window
        else { return check(false, "watermark: the converter opens") }
        let model = controller.model, output = folder.deletingLastPathComponent().appendingPathComponent("Marked")
        model.recipe.output.destination = .folder
        model.recipe.output.folderPath = output.path
        model.recipe.watermark = ActionStep(.watermark, params: ["path": .text("")])
        model.add([folder.appendingPathComponent("Photo 1.jpg")])
        await wait(4) { !model.inputs.isEmpty && !model.isScanning }
        for path in ["", folder.path + "/Gone.png"] {
            model.recipe.watermark.params["path"] = .text(path)
            model.start()
            await wait(3) { window.attachedSheet != nil }
            guard let sheet = window.attachedSheet else { check(false, "watermark: a question comes before the conversion"); continue }
            sheet.alphaValue = 0
            let texts = every(sheet.contentView).compactMap { ($0 as? NSTextField)?.stringValue }.filter { !$0.isEmpty }, buttons = every(sheet.contentView).compactMap { $0 as? NSButton }.filter { !$0.title.isEmpty }
            check(buttons.count == 2 && !model.isRunning, "watermark: \(path.isEmpty ? "without a file" : "with one that is gone") the question comes before the conversion", "\(texts.joined(separator: " / ")) [\(buttons.map(\.title).joined(separator: ", "))]")
            check(texts.count == (path.isEmpty ? 1 : 2), "watermark: \(path.isEmpty ? "it is one line" : "it says which file is gone")")
            window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
            await wait(0.6)
            check(window.attachedSheet == nil && !model.isRunning && !FileManager.default.fileExists(atPath: output.path), "watermark: Cancel goes back to the window and converts nothing")
        }
        window.close()
        await wait(0.4)
        putBack()
    }

    // MARK: Images without transparency

    /// Those with more than 8 bits per channel go through Core Image, which leaves the edges half empty
    /// if nobody tells it otherwise: then an image without transparency would get the checkerboard.
    private static func solid(_ pane: ViewController) async {
        let place = makeFolder("Solid"), space = CGColorSpace(name: CGColorSpace.displayP3)!, width = 1237, height = 831
        func draw(hole: Bool) -> CGImage? {
            let alpha = hole ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
            let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
            context?.setFillColor(CGColor(colorSpace: space, components: [0.1, 0.1, 0.1, 1])!)
            context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
            // A light corner, the top left one: where it is after a turn says if the turn is right
            context?.setFillColor(CGColor(colorSpace: space, components: [0.9, 0.9, 0.9, 1])!)
            context?.fill(CGRect(x: 0, y: height / 2, width: width / 2, height: height - height / 2))
            if hole { context?.clear(CGRect(x: 300, y: 200, width: 400, height: 300)) }
            return context?.makeImage()
        }
        /// The corner that is light: 0 top left, then clockwise. In the middle of each quarter.
        func lightCorner(_ image: CGImage) -> Int? {
            var pixels = [UInt8](repeating: 0, count: 16)
            guard let context = CGContext(data: &pixels, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: 2, height: 2))
            let corners = [pixels[0], pixels[4], pixels[12], pixels[8]].map(Int.init)
            return corners.indices.max { corners[$0] < corners[$1] }
        }
        let kinds = [("public.png", "png"), ("public.tiff", "tif"), ("public.heic", "heic"), ("public.avif", "avif")]
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        for (type, ending) in kinds where writable.contains(type) {
            for hole in [false, true] where !hole || ending == "png" || ending == "tif" {
                let file = place.appendingPathComponent(hole ? "Hole.\(ending)" : "Whole.\(ending)")
                guard let image = draw(hole: hole), let target = CGImageDestinationCreateWithURL(file as CFURL, type as CFString, 1, nil) else { check(false, "solid: \(file.lastPathComponent) is made"); continue }
                CGImageDestinationAddImage(target, image, nil)
                guard CGImageDestinationFinalize(target) else { check(false, "solid: \(file.lastPathComponent) is written"); continue }
                var seen: [String] = []
                for turn in 0..<4 {
                    for size in [nil, NSSize(width: 233.4, height: 156.8), NSSize(width: 403, height: 271)] as [NSSize?] {
                        guard let made = getResizedImageUsingCI(url: file, size: size, rotate: turn)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { seen.append("none"); continue }
                        if lightCorner(made) != turn { seen.append("turn \(turn), \(size.map { "\($0)" } ?? "whole"): the light corner is \(lightCorner(made) ?? -1)") }
                        if TransparencyFacts.hasTransparentPixel(made) != hole { seen.append("turn \(turn), \(size.map { "\($0)" } ?? "whole")") }
                    }
                }
                check(seen.isEmpty, "solid: \(file.lastPathComponent) \(hole ? "keeps its transparency" : "has none") at every size and turn", seen.joined(separator: "; "))
            }
        }
    }
}
