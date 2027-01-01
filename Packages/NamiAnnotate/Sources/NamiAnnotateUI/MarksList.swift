import AppKit
import SwiftUI
import NamiAnnotateCore

/// Everything that is on the picture, from the highest to the lowest. A row that is dragged changes the order.
struct MarksList: View {
    @ObservedObject var editor: Editor
    /// The row being dragged and the place it would take, counted from the top.
    @State private var carried: (id: UUID, slot: Int)?

    private static let row: CGFloat = 28
    private static let space = "marks"

    var body: some View {
        let rows = Array(editor.marks.reversed())
        VStack(spacing: 0) {
            HStack {
                Text(T.t("params.marks")).font(.system(size: Skin.bodySize, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if !rows.isEmpty { Text(verbatim: T.number(Double(rows.count), digits: 0)).foregroundColor(Skin.soft) }
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
            if rows.isEmpty {
                Text(T.t("marks.empty")).foregroundColor(Skin.soft).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 14)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(rows) { m in
                                MarkRow(mark: m, isOn: editor.selection.contains(m.id), editor: editor)
                                    .opacity(carried?.id == m.id ? 0.5 : 1)
                                    .gesture(carry(m, rows, reader))
                            }
                        }
                        .overlay(alignment: .top) {
                            if let slot = carried?.slot {
                                Capsule().fill(Color.accentColor).frame(height: 2).padding(.horizontal, 2).offset(y: CGFloat(slot) * Self.row - 1)
                            }
                        }
                        .coordinateSpace(name: Self.space)
                        .padding(.horizontal, 6).padding(.bottom, 8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .top) { Rectangle().fill(Skin.line).frame(height: 1) }
    }

    private func carry(_ m: Mark, _ rows: [Mark], _ reader: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { v in
                guard carried != nil || abs(v.translation.height) >= 4 else { return }
                let slot = min(max(Int((v.location.y / Self.row).rounded()), 0), rows.count)
                guard carried?.slot != slot else { return }
                carried = (m.id, slot)
                // The rows beside the place come into sight.
                for near in [slot, slot - 1] where rows.indices.contains(near) { reader.scrollTo(rows[near].id) }
            }
            .onEnded { _ in
                defer { carried = nil }
                guard let slot = carried?.slot, let from = rows.firstIndex(where: { $0.id == m.id }) else { return choose(m) }
                // Places are counted from the lowest mark, without the one that moves.
                let below = rows.count - slot, to = rows.count - 1 - from < below ? below - 1 : below
                if to != rows.count - 1 - from { editor.move(m.id, to: to) } else { editor.choose([m.id]) }
            }
    }

    private func choose(_ m: Mark) {
        editor.endTyping()
        let keys = NSEvent.modifierFlags
        if keys.contains(.shift) || keys.contains(.command) { editor.toggle(m.id) } else { editor.choose([m.id]) }
    }
}

extension Mark {
    /// What tells it from the others: its words, the name of its file or what it is.
    var title: String {
        if let line = words.split(whereSeparator: \.isNewline).first { return String(line) }
        return kind == .image && !pictureName.isEmpty ? pictureName : T.kind(kind)
    }
}

private struct MarkRow: View {
    let mark: Mark
    let isOn: Bool
    let editor: Editor
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            GlyphIcon(path: Icons.tool(mark.kind.rawValue), size: 16, line: 1.8).opacity(mark.isHidden ? 0.45 : 1)
            Text(verbatim: mark.title).lineLimit(1).truncationMode(.tail).opacity(mark.isHidden ? 0.45 : 1)
            Spacer(minLength: 0)
            MarkKey(icon: mark.isHidden ? Icons.noEye : Icons.eye, name: T.t(mark.isHidden ? "mark.show" : "mark.hide"), title: mark.title, isOn: mark.isHidden) {
                editor.setHidden(!mark.isHidden, [mark.id])
            }
            MarkKey(icon: mark.isLocked ? Icons.locked : Icons.unlocked, name: T.t(mark.isLocked ? "mark.unlock" : "mark.lock"), title: mark.title, isOn: mark.isLocked) {
                editor.setLocked(!mark.isLocked, [mark.id])
            }
        }
        .foregroundColor(isOn ? .white : Skin.ink)
        .padding(.leading, 8).padding(.trailing, 4)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isOn ? Color.accentColor : isHovered ? Skin.hover : .clear))
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(mark.title)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { editor.choose([mark.id]) }
    }

    private struct MarkKey: View {
        let icon: String
        let name: String
        let title: String
        let isOn: Bool
        let action: () -> Void
        @State private var isHovered = false

        var body: some View {
            Button(action: action) { GlyphIcon(path: icon).frame(width: 22, height: 24).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .opacity(isOn || isHovered ? 1 : 0.35)
                .onHover { isHovered = $0 }
                .help(name)
                .accessibilityLabel("\(name): \(title)")
        }
    }
}
