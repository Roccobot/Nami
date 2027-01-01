//
//  AboutSettingsViewController.swift
//  Nami
//
//  Settings > Info, the last pane, as in Aomidori for macOS: from the top, centered, the app's
//  icon, its name and its version; the libraries and resources Nami is made with, each with its
//  license; who made it, with the address of the site; last the signature.
//  Author: Rocco Casadei, a.k.a. Roccobot
//

import Cocoa
import Settings

final class AboutSettingsViewController: NSViewController, SettingsPane {
    let paneIdentifier = Settings.PaneIdentifier.info
    let paneTitle = NSLocalizedString("Info", comment: "说明")
    let toolbarItemIcon = NSImage(systemSymbolName: "info.circle", accessibilityDescription: "")!

    /// The address that the link opens, and the text it shows.
    static let siteAddress = "roccobot.me"
    /// The width of the other panes, in their xibs.
    private static let paneWidth: CGFloat = 510
    private static let margin: CGFloat = 40
    private static let logoSide: CGFloat = 96
    private static let signatureSide: CGFloat = 84

    /// What Nami is made with: the project it comes from, then the libraries and the typefaces it ships.
    static let credits: [(title: String, license: String)] = [
        ("FlowVision, netdcy", "GPL-3.0"),
        ("FFmpeg", "GPL-2.0"),
        ("dav1d", "BSD-2-Clause"),
        ("Sparkle", "MIT"),
        ("SDWebImage", "MIT"),
        ("SDWebImageWebPCoder", "MIT"),
        ("libwebp", "BSD-3-Clause"),
        ("libjxl", "BSD-3-Clause"),
        ("Highway", "Apache-2.0"),
        ("Brotli", "MIT"),
        ("skcms", "BSD-3-Clause"),
        ("jpegli", "BSD-3-Clause"),
        ("libjpeg-turbo", "IJG"),
        ("libpng", "libpng-2.0"),
        ("libavif", "BSD-2-Clause"),
        ("libaom", "BSD-2-Clause"),
        ("libheif", "LGPL-3.0"),
        ("x265", "GPL-2.0"),
        ("BTree", "MIT"),
        ("Settings", "MIT"),
        // The typefaces of Edit/Annotate
        ("Anton", "OFL-1.1"),
        ("Archivo Narrow", "OFL-1.1"),
        ("Caveat", "OFL-1.1"),
        ("Comfortaa", "OFL-1.1"),
        ("DynaPuff", "OFL-1.1"),
        ("Grandstander", "OFL-1.1"),
        ("Literata", "OFL-1.1"),
        ("Lobster", "OFL-1.1"),
        ("Playfair Display", "OFL-1.1"),
        ("Roboto", "OFL-1.1"),
    ]

    /// A neutral grey with the lowest contrast that is still legible, 4.5:1 (WCAG AA for text),
    /// against the background of the window in each theme, which changes from one macOS to another.
    static let signatureColor = NSColor(name: nil) { appearance in
        var background = NSColor.windowBackgroundColor
        appearance.performAsCurrentDrawingAppearance {
            background = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) ?? background
        }
        return grey(contrast: 4.5, on: background)
    }

    /// The grey, darker than a light `background` or lighter than a dark one, that has at least
    /// this contrast with it, computed as WCAG does.
    static func grey(contrast: CGFloat, on background: NSColor) -> NSColor {
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        guard let color = background.usingColorSpace(.sRGB) else { return .secondaryLabelColor }
        let ground = 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        let levels = Array(0...255)
        // From the farthest grey towards the background, the last one that keeps the contrast
        let level = ground > 0.18
            ? levels.last { (ground + 0.05) / (linear(CGFloat($0) / 255) + 0.05) >= contrast } ?? 0
            : levels.first { (linear(CGFloat($0) / 255) + 0.05) / (ground + 0.05) >= contrast } ?? 255
        return NSColor(srgbRed: CGFloat(level) / 255, green: CGFloat(level) / 255, blue: CGFloat(level) / 255, alpha: 1)
    }

    override func loadView() {
        let logo = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        // A copy as a template: the asset is turquoise, and the pane shows it in grey
        let stamp = NSImage(named: "Signature")?.copy() as? NSImage ?? NSImage()
        stamp.isTemplate = true
        let signature = NSImageView(image: stamp)
        signature.contentTintColor = Self.signatureColor
        for (image, side) in [(logo, Self.logoSide), (signature, Self.signatureSide)] {
            image.imageScaling = .scaleProportionallyUpOrDown
            image.setAccessibilityElement(false)
            image.translatesAutoresizingMaskIntoConstraints = false
            image.widthAnchor.constraint(equalToConstant: side).isActive = true
            image.heightAnchor.constraint(equalToConstant: side).isActive = true
        }

        let appName = NSTextField(labelWithString: "Nami")
        appName.font = .systemFont(ofSize: 22, weight: .semibold)
        let number = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let version = NSTextField(labelWithString: String(format: NSLocalizedString("Version %@", comment: "Settings > Info: the version under the app's name"), number))
        version.textColor = .secondaryLabelColor

        let libraries = NSTextField(labelWithString: NSLocalizedString("Libraries and Resources", comment: "Settings > Info: title of the list of what Nami is made with"))
        libraries.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        let list = NSTextField(labelWithAttributedString: Self.creditsText)
        list.maximumNumberOfLines = 0

        let credit = NSTextField(labelWithString: NSLocalizedString("App by Rocco 'Roccobot' Casadei, 2026", comment: "Settings > Info: who made Nami, above the address of the site"))
        credit.alignment = .center
        // The site's address is a button drawn as a link: a label cannot be clicked.
        let link = NSButton(title: "", target: self, action: #selector(openSite(_:)))
        link.isBordered = false
        link.attributedTitle = NSAttributedString(string: Self.siteAddress, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize), .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ])
        link.setAccessibilityLabel(Self.siteAddress)

        let head = NSStackView(views: [logo, appName, version])
        let body = NSStackView(views: [libraries, list])
        let foot = NSStackView(views: [credit, link, signature])
        for stack in [head, body, foot] {
            stack.orientation = .vertical
            stack.alignment = stack === body ? .leading : .centerX
            stack.spacing = 0
        }
        head.setCustomSpacing(14, after: logo)
        head.setCustomSpacing(2, after: appName)
        body.setCustomSpacing(8, after: libraries)
        foot.setCustomSpacing(2, after: credit)
        foot.setCustomSpacing(18, after: link)

        let page = NSStackView(views: [head, body, foot])
        page.orientation = .vertical
        page.alignment = .centerX
        page.spacing = 34
        page.edgeInsets = NSEdgeInsets(top: 30, left: Self.margin, bottom: 30, right: Self.margin)
        page.translatesAutoresizingMaskIntoConstraints = false
        body.widthAnchor.constraint(equalToConstant: Self.paneWidth - 2 * Self.margin).isActive = true

        let container = NSView()
        container.addSubview(page)
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: container.topAnchor),
            page.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            page.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            container.widthAnchor.constraint(equalToConstant: Self.paneWidth),
        ])
        view = container
    }

    @objc private func openSite(_ sender: Any?) {
        if let url = URL(string: "https://" + Self.siteAddress) { NSWorkspace.shared.open(url) }
    }

    /// One line for each credit: the name, then the license at a tab stop.
    private static var creditsText: NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .left, location: 260)]
        style.lineHeightMultiple = 1.2
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let text = NSMutableAttributedString()
        for (index, credit) in credits.enumerated() {
            if index > 0 { text.append(NSAttributedString(string: "\n")) }
            text.append(NSAttributedString(string: credit.title, attributes: [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: style]))
            text.append(NSAttributedString(string: "\t" + credit.license, attributes: [.font: font, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style]))
        }
        return text
    }
}
