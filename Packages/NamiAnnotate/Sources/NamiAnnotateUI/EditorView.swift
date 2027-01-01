import AppKit
import SwiftUI
import NamiAnnotateCore

/// What the window shows besides the picture and its marks.
final class EditorModel: ObservableObject {
    let session: AnnotateSession
    let stage: StageView
    /// The columns are out of sight, and the picture has the whole window.
    @Published var isWide = false
    @Published private(set) var ratio: CGFloat = 1

    /// The commands the window gives.
    var pick: (Tool) -> Void = { _ in }
    var save: () -> Void = {}
    var saveAnother: () -> Void = {}

    init(session: AnnotateSession) {
        self.session = session
        stage = StageView(session: session)
        stage.onZoom = { [weak self] in
            guard let self = self, self.ratio != self.stage.ratio else { return }
            // The zoom can change while the views are being laid out.
            DispatchQueue.main.async { self.ratio = self.stage.ratio }
        }
    }
}

struct EditorView: View {
    @ObservedObject var model: EditorModel
    @ObservedObject var session: AnnotateSession

    init(model: EditorModel) { self.model = model; session = model.session }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(model: model, session: session)
            Rectangle().fill(Skin.line).frame(height: 1)
            HStack(spacing: 0) {
                if let editor = session.editor, session.state == .ready, !model.isWide {
                    ToolsColumn(editor: editor, pick: model.pick)
                    Rectangle().fill(Skin.line).frame(width: 1)
                }
                VStack(spacing: 0) {
                    ZStack {
                        Color(nsColor: Skin.stage)
                        StageHost(stage: model.stage)
                        waiting
                    }
                    if let count = session.source?.frameCount, count > 1 {
                        Text(T.t("note.frames")).foregroundColor(Skin.soft).multilineTextAlignment(.center)
                            .padding(.vertical, 7).padding(.horizontal, 14)
                            .frame(maxWidth: .infinity)
                            .background(Skin.bar)
                    }
                }
                if let editor = session.editor, session.state == .ready, !model.isWide {
                    Rectangle().fill(Skin.line).frame(width: 1)
                    ParamsColumn(session: session, editor: editor)
                }
            }
        }
        .font(.system(size: Skin.bodySize))
        .foregroundColor(Skin.ink)
        .background(Skin.window)
        .ignoresSafeArea()
    }

    @ViewBuilder private var waiting: some View {
        switch session.state {
        case .opening: ProgressView().controlSize(.regular)
        case .failed(let reason):
            VStack(spacing: 6) {
                Text(T.f("open.failed", session.url.lastPathComponent)).font(.system(size: 15, weight: .semibold))
                Text(reason).foregroundColor(Skin.soft)
            }
            .multilineTextAlignment(.center)
            .padding(24)
        case .ready: EmptyView()
        }
    }
}

private struct StageHost: NSViewRepresentable {
    let stage: StageView
    func makeNSView(context: Context) -> StageView { stage }
    func updateNSView(_ view: StageView, context: Context) {}
}

// MARK: - The bar

private struct TopBar: View {
    @ObservedObject var model: EditorModel
    @ObservedObject var session: AnnotateSession
    static let height: CGFloat = 40
    /// How much the keys on the right take, with the margin of the bar.
    @State private var keysWidth: CGFloat = 340

    var body: some View {
        GeometryReader { bar in
            // In the middle of the window, as in the bar of any window; in a narrow one in the middle of what the keys leave.
            let isCentered = bar.size.width - 2 * keysWidth >= 220
            ZStack(alignment: .trailing) {
                Text(verbatim: session.url.lastPathComponent)
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.leading, isCentered ? keysWidth : 84).padding(.trailing, keysWidth)
                    .allowsHitTesting(false)
                keys.fixedSize().padding(.leading, 10).padding(.trailing, 10)
                    .background(GeometryReader { Color.clear.preference(key: KeysWidth.self, value: $0.size.width) })
            }
        }
        .onPreferenceChange(KeysWidth.self) { keysWidth = $0 }
        .frame(height: Self.height)
        .background(DragGround())
        .background(Skin.bar)
    }

    @ViewBuilder private var keys: some View {
        HStack(spacing: 10) {
            if let editor = session.editor, session.state == .ready {
                TravelKeys(editor: editor)
                ZoomKeys(model: model)
                if session.copy != nil {
                    Button(T.t("save.another"), action: model.saveAnother).buttonStyle(KeyStyle()).disabled(session.isSaving).help(T.t("save.another.hint"))
                }
                Button(action: model.save) { Text(T.t(session.isSaving ? "save.running" : session.copy == nil ? "save.copy" : "save.update")) }
                    .buttonStyle(KeyStyle(isMain: true))
                    .disabled(session.isSaving)
                    .help(T.t(session.copy == nil ? "save.copy.hint" : "save.update.hint"))
            }
        }
    }
}

private struct KeysWidth: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct TravelKeys: View {
    @ObservedObject var editor: Editor

    var body: some View {
        HStack(spacing: 4) {
            key("arrow.uturn.backward", "undo", editor.canUndo, editor.undo)
            key("arrow.uturn.forward", "redo", editor.canRedo, editor.redo)
        }
    }

    private func key(_ symbol: String, _ name: String, _ isOn: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: { editor.endTyping(); action() }) { Image(systemName: symbol).frame(width: 14) }
            .buttonStyle(KeyStyle(padding: 8))
            .disabled(!isOn)
            .help(T.t(name + ".hint"))
            .accessibilityLabel(T.t(name))
    }
}

private struct ZoomKeys: View {
    @ObservedObject var model: EditorModel
    private static let steps: [CGFloat] = [0.25, 0.5, 2, 4]

    var body: some View {
        HStack(spacing: 4) {
            Button { model.stage.step(isUp: false) } label: { Image(systemName: "minus").frame(width: 12, height: 12) }
                .buttonStyle(KeyStyle(padding: 7)).help(T.t("zoom.out")).accessibilityLabel(T.t("zoom.out"))
            Menu {
                Button(T.t("zoom.fit")) { model.stage.zoomToFit() }.keyboardShortcut("0")
                Button(T.t("zoom.actual")) { model.stage.zoom(to: 1) }.keyboardShortcut("1")
                Divider()
                ForEach(Self.steps, id: \.self) { k in Button(T.percent(Double(k))) { model.stage.zoom(to: k) } }
            } label: {
                Text(T.percent(Double(model.ratio), digits: model.ratio < 0.1 ? 1 : 0)).monospacedDigit()
            }
            .menuStyle(.borderlessButton)
            .frame(width: 66)
            .help(T.t("zoom.menu"))
            .accessibilityLabel(T.t("zoom.menu"))
            Button { model.stage.step(isUp: true) } label: { Image(systemName: "plus").frame(width: 12, height: 12) }
                .buttonStyle(KeyStyle(padding: 7)).help(T.t("zoom.in")).accessibilityLabel(T.t("zoom.in"))
        }
    }
}

/// The ground of the bar moves the window, as the bar of any window does.
private struct DragGround: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Ground() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Ground: NSView {
        override func mouseDown(with event: NSEvent) {
            guard let window = window else { return }
            guard event.clickCount == 2 else { return window.performDrag(with: event) }
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window.performMiniaturize(nil)
            case "None": break
            default: window.performZoom(nil)
            }
        }
    }
}
