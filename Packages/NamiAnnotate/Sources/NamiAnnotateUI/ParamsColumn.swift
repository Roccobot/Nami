import SwiftUI
import NamiAnnotateCore

/// The values of the marks chosen or, without a choice, those of the next mark the tool draws. Below
/// them the list of the marks takes what is left.
struct ParamsColumn: View {
    let session: AnnotateSession
    @ObservedObject var editor: Editor
    static let width: CGFloat = 252

    var body: some View {
        GeometryReader { geo in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    Group {
                        if editor.selection.isEmpty, editor.tool == .adjust {
                            AdjustSections(session: session, editor: editor)
                        } else if let family = editor.family, let look = editor.look {
                            LookSections(shelf: session.shelf, editor: editor, family: family, look: look)
                                .disabled(isStuck).opacity(isStuck ? 0.45 : 1)
                        } else {
                            ParamsSection(title: T.t("params.title")) {
                                Text(T.t("params.empty")).foregroundColor(Skin.soft).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    MarksList(editor: editor).frame(minHeight: 150, maxHeight: .infinity)
                }
                .padding(.top, 14)
                .frame(minHeight: geo.size.height, alignment: .top)
            }
        }
        .frame(width: Self.width)
    }

    /// The marks chosen are locked or out of sight: their values are only to be read.
    private var isStuck: Bool { !editor.selection.isEmpty && !editor.canChange }
}

/// Everything that can be changed of a look.
private struct LookSections: View {
    @ObservedObject var shelf: StyleShelf
    /// Observed, and not only kept: the tool or the mark can change with the same family and the same look.
    @ObservedObject var editor: Editor
    let family: Look.Family
    let look: Look

    private var mark: Mark? { editor.chosen.first }
    private var kind: Mark.Kind? { mark?.kind ?? editor.tool.kind }
    private var home: Look { .standard(family) }
    private var hasWords: Bool { mark.map { !$0.words.isEmpty || editor.typing == $0.id } ?? false }

    var body: some View {
        if family.hasStyles { styles }
        switch family {
        case .shape:
            line
            if kind == .rectangle || kind == .ellipse {
                fill
                if hasWords { letters; lettersColor }
            }
        case .text:
            letters
            lettersColor
            ground
        case .pill:
            ParamsSection(title: T.t("params.color")) {
                PaletteView(inks: Palette.pills, hasOther: false, slot: InkSlot(ink: look.tint, setInk: { ink in change { $0.tint = ink } }), editor: editor)
            }
            letters
            lettersColor
        case .panel:
            blur
            letters
            lettersColor
        case .image: image
        }
        if !editor.selection.isEmpty { place }
    }

    private func change(refits: Bool = false, _ change: @escaping (inout Look) -> Void) { editor.setLook(refits: refits, change) }
    private func once(refits: Bool = false, _ change: @escaping (inout Look) -> Void) { editor.step { editor.setLook(refits: refits, change) } }

    // MARK: Styles

    private var styles: some View {
        ParamsSection(title: T.t("params.styles")) {
            let list = shelf.styles(family)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(Array(list.enumerated()), id: \.offset) { n, style in
                    let name = n == 0 ? T.t("style.standard") : T.f("style.number", n)
                    Button { editor.apply(style) } label: { StyleSample(family: family, look: style) }
                        .buttonStyle(.plain)
                        .help(name)
                        .accessibilityLabel(name)
                        .contextMenu { if n > 0 { Button(T.t("style.remove")) { shelf.remove(at: n, from: family) } } }
                }
                Button { shelf.add(look, to: family) } label: {
                    Image(systemName: "plus").font(.system(size: 13))
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Skin.line, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(T.t("style.add"))
                .accessibilityLabel(T.t("style.add"))
            }
        }
    }

    // MARK: Line and fill

    private var line: some View {
        ParamsSection(title: T.t("params.line")) {
            linePalette
            light(look.light, home.light) { v in change { $0.light = v } }
            alpha(look.alpha, home.alpha, Look.alphas) { v in change { $0.alpha = v } }
            lineWidth
            dashes
        }
    }

    private var linePalette: some View {
        PaletteView(inks: Palette.inks, slot: InkSlot(ink: look.ink, setInk: { ink in if let ink = ink { change { $0.ink = ink } } },
                                                      light: look.light, setLight: { v in change { $0.light = v } }), editor: editor)
    }

    private var lineWidth: some View {
        SliderRow(label: T.t("param.width"), value: Double(look.width), range: range(Look.widths), home: Double(home.width),
                  show: { T.percent($0, digits: 1) }, editor: editor) { v in change { $0.width = CGFloat(v) } }
    }

    private var dashes: some View { CheckRow(label: T.t("param.dashed"), isOn: look.isDashed) { on in once { $0.isDashed = on } } }

    private func light(_ now: Double, _ home: Double, _ set: @escaping (Double) -> Void) -> some View {
        SliderRow(label: T.t("param.light"), value: now, range: -1...1, home: home, step: 0.01, show: T.signed, editor: editor, set: set)
    }

    private func alpha(_ now: Double, _ home: Double, _ range: ClosedRange<Double>, _ set: @escaping (Double) -> Void) -> some View {
        SliderRow(label: T.t("param.alpha"), value: now, range: range, home: home, step: 0.01, show: { T.percent($0) }, editor: editor, set: set)
    }

    private func range(_ r: ClosedRange<CGFloat>) -> ClosedRange<Double> { Double(r.lowerBound)...Double(r.upperBound) }

    private var fill: some View {
        ParamsSection(title: T.t("params.fill")) {
            PaletteView(inks: Palette.inks, none: .none,
                        slot: InkSlot(ink: look.fill, setInk: { ink in change { $0.fill = ink } },
                                      light: look.fillLight, setLight: { v in change { $0.fillLight = v } }), editor: editor)
            if look.fill != nil {
                light(look.fillLight, home.fillLight) { v in change { $0.fillLight = v } }
                alpha(look.fillAlpha, home.fillAlpha, Look.fillAlphas) { v in change { $0.fillAlpha = v } }
            }
        }
    }

    // MARK: Words

    private var letters: some View {
        ParamsSection(title: T.t("params.letters")) {
            FacePicker(face: look.face) { face in once(refits: true) { $0.face = face } }
            HStack(spacing: 4) {
                letter("B", "param.bold", look.isBold) { Text(T.t("param.bold.letter")).bold() } set: { on in once(refits: true) { $0.isBold = on } }
                letter("I", "param.italic", look.isItalic) { Text(T.t("param.italic.letter")).italic() } set: { on in once(refits: true) { $0.isItalic = on } }
                letter("S", "param.struck", look.isStruck) { Text("S").strikethrough() } set: { on in once { $0.isStruck = on } }
                Spacer(minLength: 2)
                side(.left, "param.left", Icons.linesLeft)
                side(.center, "param.center", Icons.linesCenter)
                side(.right, "param.right", Icons.linesRight)
            }
            if family == .text {
                SliderRow(label: T.t("param.size"), value: Double(look.size), range: range(Look.sizes), home: Double(home.size), isLogarithmic: true,
                          show: { T.percent($0, digits: $0 < 0.1 ? 1 : 0) }, editor: editor) { v in change { $0.size = CGFloat(v) } }
            }
        }
    }

    private func letter<Label: View>(_ id: String, _ name: String, _ isOn: Bool, @ViewBuilder label: () -> Label, set: @escaping (Bool) -> Void) -> some View {
        Button { set(!isOn) } label: { label().frame(width: 12) }
            .buttonStyle(KeyStyle(isOn: isOn, padding: 9))
            .help(T.t(name)).accessibilityLabel(T.t(name)).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func side(_ side: Look.Alignment, _ name: String, _ icon: String) -> some View {
        Button { once { $0.alignment = side } } label: { GlyphIcon(path: icon, size: 13, line: 2.4).frame(width: 12) }
            .buttonStyle(KeyStyle(isOn: look.alignment == side, padding: 9))
            .help(T.t(name)).accessibilityLabel(T.t(name)).accessibilityAddTraits(look.alignment == side ? .isSelected : [])
    }

    private var lettersColor: some View {
        ParamsSection(title: T.t("params.lettersColor")) {
            PaletteView(inks: Palette.inks, none: family == .shape ? .automatic : .no,
                        slot: InkSlot(ink: look.letters, setInk: { ink in change { $0.letters = ink } },
                                      light: look.lettersLight, setLight: { v in change { $0.lettersLight = v } }), editor: editor)
            if look.letters != nil { light(look.lettersLight, home.lettersLight) { v in change { $0.lettersLight = v } } }
            alpha(look.lettersAlpha, home.lettersAlpha, Look.alphas) { v in change { $0.lettersAlpha = v } }
        }
    }

    private var ground: some View {
        ParamsSection(title: T.t("params.ground")) {
            CheckRow(label: T.t("param.ground"), isOn: look.hasGround) { on in editor.step { editor.setGround(on) } }
            if look.hasGround {
                let words = look.lettering ?? .white, under = mark.map(editor.tone)
                PaletteView(inks: Palette.grounds, hasOther: false,
                            slot: InkSlot(ink: look.ground, setInk: { ink in if let ink = ink { change { $0.ground = ink } } }), editor: editor) { ink in
                    under.map { ink.works(under: words, over: $0) } ?? (ink.contrast(with: words) >= Ink.readableContrast)
                }
            }
        }
    }

    // MARK: Panels and images

    private var blur: some View {
        ParamsSection(title: T.t("params.blur")) {
            SliderRow(label: T.t("param.radius"), value: Double(look.blur), range: range(Look.blurs), home: Double(home.blur),
                      show: { T.percent($0, digits: 1) }, editor: editor) { v in change { $0.blur = CGFloat(v) } }
            PaletteView(inks: Palette.pills, none: .none, hasOther: false, slot: InkSlot(ink: look.tint, setInk: { ink in change { $0.tint = ink } }), editor: editor)
        }
    }

    @ViewBuilder private var image: some View {
        ParamsSection(title: T.t("params.image")) {
            alpha(look.alpha, home.alpha, Look.alphas) { v in change { $0.alpha = v } }
        }
        ParamsSection(title: T.t("params.tint")) {
            PaletteView(inks: Palette.inks, none: .none, slot: InkSlot(ink: look.tint, setInk: { ink in change { $0.tint = ink } }), editor: editor)
            if look.tint != nil { alpha(look.tintAlpha, home.tintAlpha, Look.tintAlphas) { v in change { $0.tintAlpha = v } } }
        }
        ParamsSection(title: T.t("params.edge")) {
            CheckRow(label: T.t("param.edge"), isOn: look.hasEdge) { on in once { $0.hasEdge = on } }
            if look.hasEdge {
                linePalette
                light(look.light, home.light) { v in change { $0.light = v } }
                lineWidth
                dashes
            }
        }
    }

    // MARK: Place

    private var place: some View {
        ParamsSection(title: T.t("params.place")) {
            let isOne = editor.selection.count == 1
            HStack(spacing: 4) {
                edge(.left, "align.left", Icons.left, isOne)
                edge(.middle, "align.center", Icons.center, isOne)
                edge(.right, "align.right", Icons.right, isOne)
                edge(.top, "align.top", Icons.top, isOne)
                edge(.center, "align.middle", Icons.middle, isOne)
                edge(.bottom, "align.bottom", Icons.bottom, isOne)
            }
            if isOne, let m = mark, m.canTurn {
                SliderRow(label: T.t("param.angle"), value: Double(m.angle), range: -180...180, home: 0, step: 1, show: T.degrees, editor: editor) { editor.setAngle(CGFloat($0)) }
            }
        }
    }

    private func edge(_ edge: NamiAnnotateCore.Edge, _ name: String, _ icon: String, _ isOne: Bool) -> some View {
        let hint = T.f(isOne ? "align.toPicture" : "align.together", T.t(name))
        return Button { editor.align(edge) } label: { GlyphIcon(path: icon).frame(maxWidth: .infinity) }
            .buttonStyle(KeyStyle(padding: 0))
            .help(hint).accessibilityLabel(hint)
    }
}

/// A saved style, as small as a key.
private struct StyleSample: View {
    let family: Look.Family
    let look: Look
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            switch family {
            case .shape:
                let width = min(max(look.width * 300, 1.2), 6), box = RoundedRectangle(cornerRadius: 5, style: .continuous)
                if let fill = look.fill { box.fill(color(fill.lit(look.fillLight), look.fillAlpha)) }
                box.stroke(color(look.line, look.alpha), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: look.isDashed ? [6, 8.2] : []))
            default:
                if let back = back { RoundedRectangle(cornerRadius: family == .pill ? 7 : 4, style: .continuous).fill(back).padding(-1) }
                let cut = Faces.cut(look.face, bold: look.isBold, italic: look.isItalic, size: 17)
                Text(verbatim: "Aa").font(Font(cut.font as CTFont)).foregroundColor(color(look.lettering ?? .white, 1)).fixedSize()
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 7)
        .frame(maxWidth: .infinity).frame(height: 34)
        .background(Skin.sample)
        .clipShape(shape)
        .overlay(shape.strokeBorder(isHovered ? Color.accentColor : Skin.line, lineWidth: isHovered ? 2 : 1))
        .contentShape(shape)
        .onHover { isHovered = $0 }
    }

    private var back: Color? {
        switch family {
        case .pill: return look.tint.map { color($0, 1) }
        case .text: return look.hasGround ? color(look.ground, 1) : nil
        case .panel: return color(look.tint ?? .white, 0.35)
        default: return nil
        }
    }
    private func color(_ ink: Ink, _ alpha: Double) -> Color { Color(cgColor: ink.color(alpha: alpha)) }
}
