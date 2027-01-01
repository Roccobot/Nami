import AppKit
import SwiftUI
import NamiAnnotateCore

/// The font in use, which opens the list of all of them.
struct FacePicker: View {
    let face: String
    let choose: (String) -> Void
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 6) {
                FaceName(face: face, size: 14)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundColor(Skin.soft)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(KeyStyle())
        .accessibilityLabel(T.t("param.face"))
        .accessibilityValue(face)
        .popover(isPresented: $isOpen, arrowEdge: .leading) {
            FaceList(face: face) { choose($0); isOpen = false }
        }
    }
}

/// The name of a font in its own letters, where it has them.
private struct FaceName: View {
    let face: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: NSFontManager.shared.localizedName(forFamily: face, face: nil))
            .font(Faces.writesLatin(face) ? Font(Faces.cut(face, bold: false, italic: false, size: size).font) : .system(size: size))
            .lineLimit(1)
            .truncationMode(.tail)
    }
}

/// The ten fonts of the module first, then those of this Mac. The names are drawn as they come into sight.
struct FaceList: View {
    let face: String
    let choose: (String) -> Void
    @State private var search = ""
    @State private var installed: [String] = []

    private static let row: CGFloat = 28

    private func found(_ list: [String]) -> [String] {
        search.isEmpty ? list : list.filter { $0.localizedCaseInsensitiveContains(search) || NSFontManager.shared.localizedName(forFamily: $0, face: nil).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        let own = found(Faces.own), others = found(installed)
        VStack(spacing: 0) {
            TextField(T.t("faces.search"), text: $search)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if let first = (own + others).first { choose(first) } }
                .padding(10)
            Divider()
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(own, id: \.self, content: line)
                        if !own.isEmpty, !others.isEmpty { Divider().padding(.vertical, 5).padding(.horizontal, 10) }
                        ForEach(others, id: \.self, content: line)
                        if own.isEmpty, others.isEmpty {
                            Text(T.t("faces.none")).foregroundColor(Skin.soft).padding(10)
                        }
                    }
                    .padding(.vertical, 5)
                }
                .onAppear {
                    installed = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") && !Faces.own.contains($0) }
                    DispatchQueue.main.async { reader.scrollTo(face, anchor: .center) }
                }
            }
        }
        .font(.system(size: Skin.bodySize))
        .frame(width: 260, height: 420)
    }

    private func line(_ name: String) -> some View {
        FaceLine(name: name, isOn: name == face) { choose(name) }.id(name)
    }

    private struct FaceLine: View {
        let name: String
        let isOn: Bool
        let choose: () -> Void
        @State private var isHovered = false

        var body: some View {
            Button(action: choose) {
                FaceName(face: name, size: 15)
                    .foregroundColor(isOn ? .white : .primary)
                    .frame(maxWidth: .infinity, minHeight: FaceList.row, maxHeight: FaceList.row, alignment: .leading)
                    .padding(.horizontal, 8)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isOn ? Color.accentColor : Color.primary.opacity(isHovered ? 0.11 : 0)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
            .onHover { isHovered = $0 }
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }
}
