//
//  Toast.swift
//  Nami
//
//  Short confirmations at the bottom of the active window (theme or language changed), as in
//  Difform: a capsule with a symbol and one line of text that fades out on its own and lets
//  clicks through.
//

import Cocoa

@MainActor
final class Toast {
    static let shared = Toast()

    nonisolated static let visibleSeconds = 1.8

    private weak var current: NSView?
    private var hideWork: DispatchWorkItem?

    /// Shows `text` with the SF Symbol `symbol` in the key window (or the main one), replacing a
    /// toast that is still on screen.
    func show(_ text: String, symbol: String, seconds: Double = visibleSeconds) {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible }),
              let host = window.contentView else { return }
        current?.removeFromSuperview()
        hideWork?.cancel()

        let capsule = Self.makeCapsule(text: text, symbol: symbol)
        host.addSubview(capsule, positioned: .above, relativeTo: nil)
        NSLayoutConstraint.activate([
            capsule.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            capsule.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -52),
            capsule.widthAnchor.constraint(lessThanOrEqualTo: host.widthAnchor, constant: -32),
        ])
        capsule.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            capsule.animator().alphaValue = 1
        }
        current = capsule
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])

        let work = DispatchWorkItem { [weak capsule] in
            guard let capsule else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                capsule.animator().alphaValue = 0
            }, completionHandler: {
                capsule.removeFromSuperview()
            })
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private static func makeCapsule(text: String, symbol: String) -> NSView {
        let image = NSImageView()
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        image.contentTintColor = .controlAccentColor
        image.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail

        let stack = NSStackView(views: [image, label])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let capsule = PassThroughView()
        capsule.translatesAutoresizingMaskIntoConstraints = false
        capsule.wantsLayer = true
        capsule.shadow = NSShadow()
        capsule.layer?.shadowColor = NSColor.black.withAlphaComponent(0.22).cgColor
        capsule.layer?.shadowRadius = 14
        capsule.layer?.shadowOffset = CGSize(width: 0, height: -4)
        capsule.layer?.shadowOpacity = 1

        let background: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 18
            glass.contentView = stack
            background = glass
        } else {
            let effect = NSVisualEffectView()
            effect.material = .popover
            effect.blendingMode = .withinWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = 18
            effect.layer?.masksToBounds = true
            effect.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
                stack.topAnchor.constraint(equalTo: effect.topAnchor),
                stack.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
            ])
            background = effect
        }
        background.translatesAutoresizingMaskIntoConstraints = false
        capsule.addSubview(background)
        NSLayoutConstraint.activate([
            background.leadingAnchor.constraint(equalTo: capsule.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: capsule.trailingAnchor),
            background.topAnchor.constraint(equalTo: capsule.topAnchor),
            background.bottomAnchor.constraint(equalTo: capsule.bottomAnchor),
            background.heightAnchor.constraint(equalToConstant: 36),
        ])
        return capsule
    }
}

/// A view that never takes clicks, so the window under the toast stays usable.
private final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
