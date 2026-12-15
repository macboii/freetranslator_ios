import SwiftUI

/// Text shown in full when short; past `lineLimit` lines it is clamped and `isTruncated` turns on,
/// so the owner can offer "More". Measures the unclamped height off screen; nothing is cut silently.
struct ClampedText: View {
    let text: String
    let lineLimit: Int
    let expanded: Bool
    @Binding var isTruncated: Bool

    var body: some View {
        Text(text)
            .lineLimit(expanded ? nil : lineLimit)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // The same text without a limit, invisible, to compare heights.
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { full = $0 }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shown = $0 }
            .onChange(of: full) { update() }
            .onChange(of: shown) { update() }
    }

    @State private var full: CGFloat = 0
    @State private var shown: CGFloat = 0

    private func update() {
        // Once expanded the heights match; keep the flag so "Less" stays available.
        if !expanded { isTruncated = full > shown + 1 }
    }
}

/// "More" / "Less" for clamped list rows: its own 44 pt button, apart from the row's tap.
struct MoreLessButton: View {
    @Binding var expanded: Bool

    var body: some View {
        Button {
            withAnimation(.snappy) { expanded.toggle() }
        } label: {
            Text(expanded ? "action.less" : "action.more")
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier(expanded ? "row.less" : "row.more")
    }
}
