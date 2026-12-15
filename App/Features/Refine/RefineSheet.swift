import SwiftUI
import FTCore

/// Sheet with refine chips; results stream in and can replace the translation (F2).
struct RefineSheet: View {
    @State var model: RefineModel
    let onApply: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(SpeechSynthesizer.self) private var speech

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text(model.translation)
                        .font(.title3.weight(.semibold))
                        .environment(\.layoutDirection, model.target.layoutDirection)
                        .card()
                    chips
                    result
                    Label("refine.onDevice", systemImage: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(Spacing.m)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("refine.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.close") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var actions: [RefineModel.Action] {
        RefineModel.Action.allCases.filter { $0 != .fixMine || model.canFixMine }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                ForEach(actions) { action in
                    Button {
                        Task { await model.run(action) }
                    } label: {
                        Text(title(action))
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, Spacing.s)
                            .frame(minHeight: 40)
                            .background(isSelected(action) ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                                        in: Capsule())
                            .foregroundStyle(isSelected(action) ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRunning)
                    .accessibilityIdentifier("refine.\(action.rawValue)")
                }
            }
        }
    }

    @ViewBuilder
    private var result: some View {
        switch model.state {
        case .idle:
            Text("refine.hint").font(.subheadline).foregroundStyle(.secondary)
        case .running:
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(model.translation).redacted(reason: .placeholder)
                Text(model.translation).redacted(reason: .placeholder)
            }
            .card()
        case .rewrite(_, let text):
            candidate(text, label: nil)
        case .options(let options):
            ForEach(options) { candidate($0.text, label: $0.label) }
        case .explanation(let text):
            Text(text).font(.body).textSelection(.enabled).card()
        case .correction(let corrected, let reason):
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("refine.fixMine.result").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                Text(corrected).font(.body.weight(.semibold)).textSelection(.enabled)
                    .environment(\.layoutDirection, model.source.layoutDirection)
                Text(reason).font(.subheadline).foregroundStyle(.secondary)
                Button("action.copy") { UIPasteboard.general.string = corrected }
                    .font(.subheadline.weight(.semibold))
            }
            .card()
        case .failed:
            Label("refine.failed", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        }
    }

    private func candidate(_ text: String, label: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            if let label { Text(label).font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
            Text(text).font(.body.weight(.semibold)).textSelection(.enabled)
                .environment(\.layoutDirection, model.target.layoutDirection)
            HStack {
                if speech.canSpeak(model.target) {
                    IconButton(systemImage: "speaker.wave.2", label: "action.speak") {
                        speech.toggle(text, language: model.target)
                    }
                }
                IconButton(systemImage: "doc.on.doc", label: "action.copy") { UIPasteboard.general.string = text }
                Spacer()
                Button("refine.use") {
                    onApply(text)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("refine.use")
            }
            .padding(.horizontal, -Spacing.s)
        }
        .card()
    }

    private var isRunning: Bool {
        if case .running = model.state { return true }
        return false
    }

    private func isSelected(_ action: RefineModel.Action) -> Bool {
        switch model.state {
        case .running(let current), .rewrite(let current, _): current == action
        case .options: action == .alternatives
        case .explanation: action == .grammar
        case .correction: action == .fixMine
        default: false
        }
    }

    private func title(_ action: RefineModel.Action) -> LocalizedStringKey {
        switch action {
        case .polite: "refine.polite"
        case .casual: "refine.casual"
        case .natural: "refine.natural"
        case .alternatives: "refine.alternatives"
        case .grammar: "refine.grammar"
        case .fixMine: "refine.fixMine"
        }
    }
}

/// Lets the user correct the translation by hand; the engine output stays in history (F1).
struct EditResultSheet: View {
    @State var text: String
    let language: Language
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .font(.title3)
                .focused($focused)
                .environment(\.layoutDirection, language.layoutDirection)
                .padding(Spacing.s)
                .accessibilityIdentifier("edit.text")
                .navigationTitle("result.edit")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("action.cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("action.done") {
                            onSave(text)
                            dismiss()
                        }
                        .accessibilityIdentifier("edit.save")
                    }
                }
                .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }
}
