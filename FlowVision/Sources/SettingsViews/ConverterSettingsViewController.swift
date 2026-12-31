//
//  ConverterSettingsViewController.swift
//  Nami
//
//  Settings > File Conversion: the general settings of the conversion window and its profiles.
//  The pane shows the view that the NamiConvert package makes for them, the same one for every
//  app that hosts the package, so its rows and its texts are the package's.
//  Author: Rocco Casadei, a.k.a. Roccobot
//

import Cocoa
import Combine
import SwiftUI
import Settings
import NamiConvertUI

final class ConverterSettingsViewController: NSViewController, SettingsPane {
    let paneIdentifier = Settings.PaneIdentifier.converter
    let paneTitle = NSLocalizedString("File Conversion", comment: "Settings: title of the pane with the general settings and the profiles of the conversion window")
    let toolbarItemIcon = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "")!

    private var changes: AnyCancellable?

    override func loadView() {
        let store = BatchConvert.shared.store
        let host = NSHostingController(rootView: ConverterSettingsView(store: store, scrolls: false))
        addChild(host)
        let pane = HostedPane(host)
        view = pane
        // A profile more or less changes the height of the pane: the window follows it
        changes = store.objectWillChange.receive(on: DispatchQueue.main).sink { [weak pane] _ in
            guard let pane = pane, pane.window != nil else { return }
            pane.measure()
            (NSApp.delegate as? AppDelegate)?.settingsWindowController.fit?.fit()
        }
    }
}

/// A view as tall as its SwiftUI content is at the width it gets: the settings window asks a
/// pane how tall it is at a width, and scrolls it where the screen is lower.
private final class HostedPane<Content: View>: NSView, HoverOwner {
    private let host: NSHostingController<Content>
    private lazy var height = heightAnchor.constraint(equalToConstant: 0)
    private var measuredWidth: CGFloat = 0

    init(_ host: NSHostingController<Content>) {
        self.host = host
        super.init(frame: .zero)
        // The height comes from here, not from the constraints of the hosting view
        if #available(macOS 13.0, *) { host.sizingOptions = [] }
        host.view.autoresizingMask = [.width, .height]
        addSubview(host.view)
        height.isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Takes the height of the content at the width of the view.
    func measure() {
        guard bounds.width > 0 else { return }
        measuredWidth = bounds.width
        let fitting = ceil(host.sizeThatFits(in: NSSize(width: bounds.width, height: 10_000)).height)
        if abs(height.constant - fitting) > 0.5 { height.constant = fitting }
    }

    override func layout() {
        super.layout()
        host.view.frame = bounds
        // Once for each width: measuring asks the content for a layout of its own
        if abs(bounds.width - measuredWidth) > 0.5 { measure() }
    }
}
