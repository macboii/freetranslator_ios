import SwiftUI
import NaturalLanguage
import TipKit
import FTCore

/// The original sentence split into tappable words; tapping one opens a dictionary popup (F7).
struct SourceWordsStrip: View {
    let text: String
    let source: Language
    let target: Language
    @Environment(AppEnvironment.self) private var environment
    @State private var popup: WordLookupModel?

    var body: some View {
        let words = Self.words(in: text, language: source)
        if words.count > 0 {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Label("translate.words.title", systemImage: "hand.tap")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                FlowLayout(spacing: Spacing.xs) {
                    ForEach(words, id: \.self) { word in
                        Button { open(word) } label: {
                            Text(word)
                                .font(.callout)
                                .padding(.horizontal, Spacing.s)
                                .frame(minHeight: 36)
                                .background(Color(.tertiarySystemFill), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text("translate.words.hint"))
                        .accessibilityIdentifier("word.\(word)")
                    }
                }
                .environment(\.layoutDirection, source.layoutDirection)
                TipView(WordTapTip())
            }
            .card()
            .sheet(item: $popup) { WordPopupSheet(model: $0) }
        }
    }

    private func open(_ word: String) {
        WordTapTip().invalidate(reason: .actionPerformed)
        let pair = (source: Optional(source), target: target)
        popup = WordLookupModel(term: word, registry: environment.registry, vocabulary: environment.vocabulary) { pair }
    }

    /// Distinct words in reading order; numbers and punctuation are skipped. Works for languages
    /// without spaces (Japanese, Chinese, Thai) through the system tokenizer.
    static func words(in text: String, language: Language, limit: Int = 40) -> [String] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        tokenizer.setLanguage(NLLanguage(rawValue: language.code))
        var seen = Set<String>()
        var result: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let word = String(text[range])
            let key = word.lowercased()
            if word.unicodeScalars.contains(where: CharacterSet.letters.contains), !seen.contains(key) {
                seen.insert(key)
                result.append(word)
            }
            return result.count < limit
        }
        return result
    }
}

/// Wraps children onto as many lines as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows.removeLast()
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows.append(row)
        }
        return rows
    }
}
