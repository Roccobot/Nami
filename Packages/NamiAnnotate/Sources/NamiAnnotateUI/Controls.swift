import AppKit
import SwiftUI
import NamiAnnotateCore

// MARK: - Sections

struct ParamsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.system(size: Skin.bodySize, weight: .semibold)).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A box to check, with its words: a click is a step.
struct CheckRow: View {
    let label: String
    let isOn: Bool
    let set: (Bool) -> Void

    var body: some View {
        Toggle(label, isOn: Binding(get: { isOn }, set: { set($0) })).toggleStyle(.checkbox)
    }
}

// MARK: - Sliders

/// A slider with its name and its value. Dragging it is one step; a double click brings back the value it starts from.
struct SliderRow: View {
    let label: String
    let value: Double
    let range: ClosedRange<Double>
    let home: Double
    var step: Double?
    /// The sizes of the letters go from small to huge: each part of the slider multiplies them by as much.
    var isLogarithmic = false
    let show: (Double) -> String
    let editor: Editor
    let set: (Double) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(label).lineLimit(1).truncationMode(.tail).frame(width: 74, alignment: .leading)
            StepSlider(value: place(value), range: isLogarithmic ? 0...1 : range, label: label, text: show(value),
                       hint: T.f("slider.home", show(home)), editor: editor,
                       set: { set(rounded(back($0))) }, goHome: { set(home) })
                .frame(height: 16)
            Text(show(value)).monospacedDigit().foregroundColor(Skin.soft).fixedSize()
                .frame(width: 42, alignment: .trailing)
        }
    }

    private var ratio: Double { range.upperBound / range.lowerBound }
    private func place(_ v: Double) -> Double { isLogarithmic ? log(v / range.lowerBound) / log(ratio) : v }
    private func back(_ v: Double) -> Double { isLogarithmic ? range.lowerBound * pow(ratio, v) : v }
    private func rounded(_ v: Double) -> Double {
        let v = step.map { (v / $0).rounded() * $0 } ?? v
        return min(max(v, range.lowerBound), range.upperBound)
    }
}

/// The slider of the system, which tells where a drag starts and ends.
private struct StepSlider: NSViewRepresentable {
    let value: Double
    let range: ClosedRange<Double>
    let label: String
    let text: String
    let hint: String
    let editor: Editor
    let set: (Double) -> Void
    let goHome: () -> Void

    func makeNSView(context: Context) -> TrackSlider {
        let slider = TrackSlider(value: value, minValue: range.lowerBound, maxValue: range.upperBound, target: nil, action: nil)
        slider.controlSize = .small
        slider.isContinuous = true
        slider.target = slider
        slider.action = #selector(TrackSlider.changed)
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return slider
    }

    func updateNSView(_ slider: TrackSlider, context: Context) {
        slider.editor = editor
        slider.onChange = set
        slider.onHome = goHome
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.toolTip = hint
        slider.isEnabled = context.environment.isEnabled
        slider.setAccessibilityLabel(label)
        slider.setAccessibilityValueDescription(text)
        if !slider.isDragged, slider.doubleValue != value { slider.doubleValue = value }
    }
}

/// A slider whose drag is one step of an editor, where it has one.
final class TrackSlider: NSSlider {
    weak var editor: Editor?
    var onChange: ((Double) -> Void)?
    var onHome: (() -> Void)?
    private(set) var isDragged = false
    /// The first click of a double one has moved the value: the second is part of the same step.
    private var hasStepped = false

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        if event.clickCount > 1 {
            goHome()
            // macOS puts the knob under the pointer when the button comes up
            while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]), next.type != .leftMouseUp {}
            return
        }
        editor?.settle()
        editor?.begin()
        isDragged = true
        super.mouseDown(with: event)
        isDragged = false
        hasStepped = editor?.commit() ?? false
    }

    func goHome() {
        if hasStepped { editor?.reopen() }
        hasStepped = false
        editor?.begin()
        onHome?()
        editor?.commit()
    }

    @objc func changed() {
        guard !isDragged, let editor = editor else { onChange?(doubleValue); return }
        editor.step { onChange?(doubleValue) }
    }
}

// MARK: - Colors

/// A color of the looks a palette changes.
struct InkSlot {
    let ink: Ink?
    let setInk: (Ink?) -> Void
    /// Its lightness, where it has one.
    var light: Double?
    var setLight: ((Double) -> Void)?
}

/// The thirteenth color: the last one chosen in the window of the system. All the palettes share it.
final class OwnInk: ObservableObject {
    static let shared = OwnInk()
    private static let key = "Annotate.ownColor"
    var defaults = UserDefaults.standard { didSet { ink = defaults.string(forKey: Self.key).flatMap(Ink.init(hex:)) } }
    @Published var ink: Ink? { didSet { if ink != oldValue { defaults.set(ink?.hex, forKey: Self.key) } } }

    private init() { ink = defaults.string(forKey: Self.key).flatMap(Ink.init(hex:)) }
}

/// The colors on offer, with the window of the system for any other. Holding a color opens its lightness.
struct PaletteView: View {
    enum None { case no, none, automatic }

    let inks: [Ink]
    var none = None.no
    /// Any other color can be chosen in the window of the system.
    var hasOther = true
    let slot: InkSlot
    /// The colors that would not be seen, or read, are faded.
    var works: (Ink) -> Bool = { _ in true }
    let editor: Editor
    @ObservedObject private var own = OwnInk.shared
    @State private var glide: Glide?
    @State private var id = UUID()

    /// The lightness being changed: of a color, and whether the pointer that opened it is still down.
    struct Glide: Equatable { var ink: Ink; var isHeld: Bool; var hasMoved = false }

    private static let space = "palette"

    init(inks: [Ink], none: None = .no, hasOther: Bool = true, slot: InkSlot, editor: Editor, works: @escaping (Ink) -> Bool = { _ in true }) {
        self.inks = inks; self.none = none; self.hasOther = hasOther; self.slot = slot; self.editor = editor; self.works = works
    }

    /// A color that is not of the palette: the one in use, or the last chosen.
    private var extra: Ink? { [slot.ink, own.ink].compactMap { $0 }.first { !inks.contains($0) } }

    /// Full rows, as far as they go.
    private var perRow: Int {
        switch (inks.count, none == .no) {
        case (8, true): return 4
        case (8, false): return 5
        case (_, true): return 6
        case (_, false): return 7
        }
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: perRow)
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: columns, spacing: 6) {
                if none != .no { noneChip }
                ForEach(inks, id: \.self) { chip($0) }
            }
            .background(GeometryReader { geo in Color.clear.onAppear { width = geo.size.width }.onChange(of: geo.size.width) { width = $0 } })
            .overlay(Group { if let g = glide { glideView(g).padding(-5) } })
            .coordinateSpace(name: Self.space)
            .zIndex(1)
            if hasOther {
                HStack(spacing: 8) {
                    if let extra = extra { chip(extra).frame(width: 30) }
                    Button(T.t("color.other")) {
                        ColorWindow.shared.open(slot.ink ?? extra ?? inks[0], for: id, editor: editor) { own.ink = $0; slot.setInk($0); slot.setLight?(0) }
                    }
                    .buttonStyle(KeyStyle(padding: 9))
                }
            }
        }
        .onChange(of: slot.ink) { ink in if let ink = ink { ColorWindow.shared.follow(ink, for: id) } }
        .onDisappear { ColorWindow.shared.leave(palette: id) }
    }
    @State private var width: CGFloat = 200

    private var noneChip: some View {
        let isOn = slot.ink == nil, name = T.t(none == .automatic ? "color.automatic" : "color.none")
        return Button { editor.step { slot.setInk(nil) } } label: {
            ZStack {
                if none == .automatic { Text("A").font(.system(size: 12, weight: .semibold)) } else {
                    GeometryReader { geo in
                        Path { p in p.move(to: CGPoint(x: 0, y: geo.size.height)); p.addLine(to: CGPoint(x: geo.size.width, y: 0)) }
                            .stroke(Color(red: 0.9, green: 0.22, blue: 0.17), lineWidth: 2)
                    }
                }
            }
            .modifier(Chip(fill: Skin.field, isOn: isOn))
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder private func chip(_ ink: Ink) -> some View {
        let isOn = slot.ink == ink, hasLight = slot.setLight != nil
        Color.clear
            .modifier(Chip(fill: Color(cgColor: ink.color()), isOn: isOn))
            .opacity(works(ink) ? 1 : 0.3)
            .gesture(hold(ink, hasLight: hasLight))
            .help(hasLight ? T.f("color.hold", ink.hex) : ink.hex)
            .accessibilityElement()
            .accessibilityLabel(NSColor(cgColor: ink.color())?.accessibilityName ?? ink.hex)
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { pick(ink) }
    }

    private func pick(_ ink: Ink) {
        editor.step {
            slot.setInk(ink)
            slot.setLight?(0)
        }
    }

    // MARK: Lightness

    /// How long a color is held before its lightness opens, and how far it is dragged to open it at once.
    private static let patience = 0.45
    private static let slack: CGFloat = 4

    @State private var clock: DispatchWorkItem?

    private func hold(_ ink: Ink, hasLight: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { v in
                guard hasLight else { return }
                if glide?.isHeld == true { return follow(v.location.x) }
                guard glide == nil else { return }
                if abs(v.translation.width) > Self.slack {
                    openGlide(ink)
                    follow(v.location.x)
                } else if clock == nil {
                    let work = DispatchWorkItem { openGlide(ink) }
                    clock = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.patience, execute: work)
                }
            }
            .onEnded { _ in
                clock?.cancel()
                clock = nil
                guard let g = glide, g.isHeld else { return pick(ink) }
                editor.commit()
                // Released without a move it stays open.
                if g.hasMoved { glide = nil } else { glide?.isHeld = false }
            }
    }

    private func openGlide(_ ink: Ink) {
        clock?.cancel()
        clock = nil
        editor.settle()
        editor.begin()
        if slot.ink != ink {
            slot.setInk(ink)
            slot.setLight?(0)
        }
        glide = Glide(ink: ink, isHeld: true)
    }

    /// The thumb goes under the pointer.
    private func follow(_ x: CGFloat) {
        glide?.hasMoved = true
        editor.begin()
        slot.setLight?(LightGlide.light(at: x, width: width))
    }

    private func glideView(_ g: Glide) -> some View {
        LightGlide(ink: g.ink, light: slot.light ?? 0, width: width, drag: follow, end: { editor.commit() },
                   home: { editor.step { slot.setLight?(0) } }, close: { glide = nil })
    }
}

private struct Chip: ViewModifier {
    let fill: Color
    let isOn: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        content
            .frame(maxWidth: .infinity).frame(height: 24)
            .background(shape.fill(fill))
            .overlay(shape.fill(Color.primary.opacity(isHovered ? 0.11 : 0)))
            .overlay(shape.strokeBorder(Skin.rim, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2).padding(-4).opacity(isOn ? 1 : 0))
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

/// The tones of a color, from dark to light, over its palette. A click out of it, or Esc, closes it.
struct LightGlide: View {
    let ink: Ink
    let light: Double
    let width: CGFloat
    let drag: (CGFloat) -> Void
    let end: () -> Void
    let home: () -> Void
    let close: () -> Void

    private static let before: CGFloat = 11, sample: CGFloat = 34, gap: CGFloat = 10, after: CGFloat = 5
    private static func track(_ width: CGFloat) -> ClosedRange<CGFloat> { before...max(width - after - sample - gap, before + 1) }

    /// The lightness under a place of the palette. Near the middle it rests on the color itself.
    static func light(at x: CGFloat, width: CGFloat) -> Double {
        let t = track(width), v = Double(min(max((x - t.lowerBound) / (t.upperBound - t.lowerBound), 0), 1)) * 2 - 1
        return abs(v) < 0.04 ? 0 : v
    }

    @State private var lastTap = Date.distantPast

    /// The second click of a double one, or a click on the color beside the tones.
    private func goesHome(_ v: DragGesture.Value) -> Bool {
        v.startLocation.x - 5 > width - Self.after - Self.sample - Self.gap / 2
            || v.startLocation == v.location && Date().timeIntervalSince(lastTap) < NSEvent.doubleClickInterval
    }

    var body: some View {
        let t = Self.track(width), now = Color(cgColor: ink.lit(light).color())
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Skin.window)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Skin.line, lineWidth: 1))
                .shadow(color: Skin.shade, radius: 9, y: 6)
            Capsule().fill(LinearGradient(colors: (0...12).map { Color(cgColor: ink.lit(Double($0) / 6 - 1).color()) }, startPoint: .leading, endPoint: .trailing))
                .overlay(Capsule().strokeBorder(Skin.rim, lineWidth: 1))
                .frame(width: t.upperBound - t.lowerBound, height: 18)
                .offset(x: 5 + t.lowerBound)
            Circle().fill(now)
                .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                .overlay(Circle().inset(by: -0.5).stroke(Color.black.opacity(0.45), lineWidth: 1))
                .frame(width: 22, height: 22)
                .offset(x: 5 + t.lowerBound + CGFloat((light + 1) / 2) * (t.upperBound - t.lowerBound) - 11)
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(now)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Skin.rim, lineWidth: 1))
                .frame(width: Self.sample, height: 28)
                .offset(x: 5 + width - Self.after - Self.sample)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in if !goesHome(v) { drag(v.location.x - 5) } }
            .onEnded { v in
                end()
                if goesHome(v) { home() }
                lastTap = abs(v.translation.width) <= 2 ? Date() : .distantPast
            })
        .background(OutsideWatch(close: close))
        .accessibilityElement()
        .accessibilityLabel(T.t("param.light"))
        .accessibilityValue(T.signed(light))
    }
}

/// Closes what it is behind on a click out of it or on Esc.
private struct OutsideWatch: NSViewRepresentable {
    let close: () -> Void
    func makeNSView(context: Context) -> Watcher { Watcher() }
    func updateNSView(_ view: Watcher, context: Context) { view.close = close }
    static func dismantleNSView(_ view: Watcher, coordinator: ()) { view.stop() }

    final class Watcher: NSView {
        var close: (() -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
                guard let self = self else { return event }
                if event.type == .keyDown {
                    guard event.keyCode == 53, event.window === self.window else { return event }
                    self.close?()
                    return nil
                }
                if event.window !== self.window || !self.bounds.contains(self.convert(event.locationInWindow, from: nil)) { self.close?() }
                return event
            }
        }

        func stop() {
            monitor.map(NSEvent.removeMonitor)
            monitor = nil
        }
    }
}

// MARK: - The color window of the system

/// It works for the palette that opened it, whatever mark that is for: it closes when the palette goes.
final class ColorWindow: NSObject {
    static let shared = ColorWindow()
    private weak var editor: Editor?
    private var palette: UUID?
    private var change: ((Ink) -> Void)?
    private var last: Ink?
    private var rest: Timer?

    func open(_ ink: Ink, for palette: UUID, editor: Editor, isSeen: Bool = true, change: @escaping (Ink) -> Void) {
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        self.editor = editor
        self.palette = palette
        self.change = change
        last = ink
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = NSColor(cgColor: ink.color()) ?? .red
        panel.setTarget(self)
        panel.setAction(#selector(picked))
        if isSeen { panel.orderFront(nil) }
    }

    /// The palette shows the color of another mark, or another color of the same one.
    func follow(_ ink: Ink, for palette: UUID) {
        guard palette == self.palette, ink != last, NSColorPanel.sharedColorPanelExists else { return }
        last = ink
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.color = NSColor(cgColor: ink.color()) ?? panel.color
        panel.setTarget(self)
    }

    func leave(palette: UUID) {
        if palette == self.palette { leave() }
    }

    /// The window of the editor is closing, or what the colors were for is gone.
    func leave(_ editor: Editor? = nil) {
        guard editor == nil || editor === self.editor else { return }
        palette = nil
        rest?.invalidate()
        self.editor?.settle()
        self.editor = nil
        change = nil
        if NSColorPanel.sharedColorPanelExists {
            NSColorPanel.shared.setTarget(nil)
            NSColorPanel.shared.orderOut(nil)
        }
    }

    /// The colors that pass while the person looks for one are a step only.
    @objc private func picked() {
        guard let editor = editor, let c = NSColorPanel.shared.color.usingColorSpace(.sRGB) else { return }
        func byte(_ v: CGFloat) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
        let ink = Ink(red: byte(c.redComponent), green: byte(c.greenComponent), blue: byte(c.blueComponent))
        guard ink != last else { return }
        last = ink
        editor.begin()
        change?(ink)
        rest?.invalidate()
        rest = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in self?.editor?.settle() }
    }
}
