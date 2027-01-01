import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NamiConvertCore

/// The window of macOS that asks where a copy goes, with its format.
final class SaveChoice: NSObject, NSOpenSavePanelDelegate, ObservableObject {
    private let session: AnnotateSession
    private let panel = NSSavePanel()

    @Published var isWebP: Bool { didSet { follow() } }
    @Published var isLossless: Bool
    @Published var quality: Double

    /// A copy in WebP can be as large as this picture.
    let fitsWebP: Bool
    static let standardQuality = 90

    init(session: AnnotateSession) {
        self.session = session
        fitsWebP = session.fits(.webp(lossless: true, quality: Self.standardQuality))
        let last = session.lastWebP
        isLossless = last.lossless
        quality = Double(last.quality)
        if case .webp = session.copy?.format ?? session.usualFormat { isWebP = true } else { isWebP = false }
        super.init()
        panel.delegate = self
        panel.title = T.t("save.title")
        panel.message = T.t("save.message")
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.directoryURL = session.usualFolder
        panel.nameFieldStringValue = session.usualName
        let view = NSHostingView(rootView: SaveOptions(choice: self))
        view.frame.size = view.fittingSize
        panel.accessoryView = view
        follow()
    }

    private func follow() { panel.allowedContentTypes = [isWebP ? .webP : .png] }

    var format: EditedFormat { isWebP ? .webp(lossless: isLossless, quality: Int(quality.rounded())) : .png }

    func ask(in window: NSWindow, completion: @escaping ((URL, EditedFormat)?) -> Void) {
        panel.beginSheetModal(for: window) { [self] answer in
            completion(answer == .OK ? panel.url.map { ($0, format) } : nil)
        }
    }

    /// The original can't be chosen.
    func panel(_ sender: Any, validate url: URL) throws {
        guard session.source?.isOriginal(url) == true else { return }
        throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [NSLocalizedDescriptionKey: T.t("save.original")])
    }
}

struct SaveOptions: View {
    @ObservedObject var choice: SaveChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            row("save.format") {
                Picker(T.t("save.format"), selection: $choice.isWebP) {
                    Text(verbatim: "PNG").tag(false)
                    Text(verbatim: "WebP").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 140).disabled(!choice.fitsWebP)
            }
            if !choice.fitsWebP {
                row(nil) { Text(T.f("save.tooLarge", T.number(Double(EditedFormat.webp(lossless: true, quality: 90).maxSide ?? 0), digits: 0))).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            // The options stay in place, so that the window keeps its size.
            row(nil) { Toggle(T.t("save.lossless"), isOn: $choice.isLossless).toggleStyle(.checkbox).disabled(!choice.isWebP) }
            row("save.quality") {
                HStack(spacing: 8) {
                    QualitySlider(value: $choice.quality, hint: T.f("slider.home", T.number(Double(SaveChoice.standardQuality), digits: 0)))
                        .frame(width: 160)
                    Text(T.number(choice.quality.rounded(), digits: 0)).monospacedDigit().foregroundColor(.secondary).frame(width: 28, alignment: .trailing)
                }
            }
            .disabled(!choice.isWebP || choice.isLossless)
            .opacity(choice.isWebP && !choice.isLossless ? 1 : 0.45)
        }
        .padding(.vertical, 14).padding(.horizontal, 20)
        .frame(width: 420)
    }

    private func row<Content: View>(_ name: String?, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name.map { T.t($0) } ?? "").frame(width: 110, alignment: .trailing)
            content()
            Spacer(minLength: 0)
        }
    }
}

private struct QualitySlider: NSViewRepresentable {
    @Binding var value: Double
    let hint: String

    func makeNSView(context: Context) -> TrackSlider {
        let slider = TrackSlider(value: value, minValue: 1, maxValue: 100, target: nil, action: nil)
        slider.controlSize = .small
        slider.target = slider
        slider.action = #selector(TrackSlider.changed)
        return slider
    }

    func updateNSView(_ slider: TrackSlider, context: Context) {
        slider.onChange = { value = $0 }
        slider.onHome = { value = Double(SaveChoice.standardQuality) }
        slider.toolTip = hint
        slider.isEnabled = context.environment.isEnabled
        slider.setAccessibilityLabel(T.t("save.quality"))
        if !slider.isDragged, slider.doubleValue != value { slider.doubleValue = value }
    }
}
