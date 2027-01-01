import SwiftUI
import NamiAnnotateCore

extension Tool {
    /// The letter that takes the tool.
    var key: String? {
        switch self {
        case .select: return "V"
        case .freehand: return "D"
        case .line: return "L"
        case .arrow: return "A"
        case .rectangle: return "R"
        case .ellipse: return "O"
        case .text: return "T"
        case .panel: return "B"
        case .pill: return "P"
        case .image: return "I"
        case .adjust: return nil
        }
    }

    var hint: String {
        let name = key.map { "\(T.tool(self)) (\($0))" } ?? T.tool(self)
        return self == .panel ? name + "\n" + T.t("tool.panel.hint") : name
    }
}

struct ToolsColumn: View {
    @ObservedObject var editor: Editor
    let pick: (Tool) -> Void
    static let width: CGFloat = 54

    var body: some View {
        VStack(spacing: 3) {
            ForEach(Tool.allCases.filter { $0 != .adjust }, id: \.self, content: key)
            Spacer(minLength: 12)
            key(.adjust)
        }
        .padding(.vertical, 10)
        .frame(width: Self.width)
    }

    private func key(_ tool: Tool) -> some View {
        Button { pick(tool) } label: {
            GlyphIcon(path: Icons.tool(tool.rawValue), size: 22, line: 1.7, isFilled: tool == .select)
        }
        .buttonStyle(ToolStyle(isOn: editor.tool == tool))
        .help(tool.hint)
        .accessibilityLabel(T.tool(tool))
        .accessibilityAddTraits(editor.tool == tool ? .isSelected : [])
    }
}
