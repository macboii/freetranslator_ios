import SwiftUI
import FTCore

/// A photo with numbered markers on each text block, and the same numbers in the list below.
struct PhotoTranslateView: View {
    @State var model: PhotoTranslateModel
    @Environment(\.dismiss) private var dismiss
    @Environment(TranslateModel.self) private var translate
    @Environment(SpeechSynthesizer.self) private var speech
    @State private var selected: Int?
    @State private var picked: PickedText?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                imageWithMarkers
                    .frame(maxHeight: 340)
                    .padding(Spacing.s)
                Divider()
                list
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("camera.photo.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("action.close") { dismiss() }
                }
            }
            .task { await model.run() }
            .sheet(item: $picked) { CameraWordPicker(text: $0.text) }
        }
    }

    private var imageWithMarkers: some View {
        Image(uiImage: model.image)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { geometry in
                    ForEach(model.blocks) { block in
                        Text(verbatim: "\(block.id)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(selected == block.id ? Color.orange : Color.accentColor, in: Circle())
                            .position(x: block.rect.minX * geometry.size.width,
                                      y: block.rect.minY * geometry.size.height)
                            .accessibilityHidden(true)
                    }
                }
            }
            .accessibilityLabel(Text("camera.photo.title"))
    }

    @ViewBuilder
    private var list: some View {
        switch model.phase {
        case .recognizing:
            ProgressView("camera.photo.reading").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .noText:
            ContentUnavailableView("camera.photo.noText", systemImage: "text.viewfinder")
        case .translating, .done:
            List(model.blocks) { block in
                Button { selected = block.id } label: { row(block) }
                    .buttonStyle(.plain)
            }
            .listStyle(.plain)
        }
    }

    private func row(_ block: PhotoTranslateModel.Block) -> some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Text(verbatim: "\(block.id)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(selected == block.id ? Color.orange : Color.accentColor, in: Circle())
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Button { picked = PickedText(text: block.original) } label: {
                    HStack(spacing: Spacing.xxs) {
                        Text(block.original)
                        Image(systemName: "character.book.closed").font(.caption2)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                if let translation = block.translation {
                    Text(translation)
                        .font(.body.weight(.semibold))
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, translate.target.layoutDirection)
                    if block.engine == .mlKit { EngineLabel(engine: .mlKit) }
                } else if block.failed {
                    Text("compare.failed").foregroundStyle(.secondary)
                } else {
                    Text(block.original).redacted(reason: .placeholder)
                }
            }
            Spacer(minLength: 0)
            if let translation = block.translation {
                IconButton(systemImage: "doc.on.doc", label: "action.copy") {
                    UIPasteboard.general.string = translation
                }
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
