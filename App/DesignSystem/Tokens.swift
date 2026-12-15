import SwiftUI
import FTCore

enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
}

enum Radius {
    static let card: CGFloat = 20
    static let control: CGFloat = 14
}

extension Language {
    /// The language name in the user's UI language, from the system (never hand-translated).
    var displayName: String {
        let name = Locale.current.localizedString(forIdentifier: code) ?? code
        // Some languages (e.g. French "coréen") lowercase language names; labels start capitalized.
        return name.prefix(1).uppercased(with: .current) + name.dropFirst()
    }

    var layoutDirection: LayoutDirection {
        LanguageCatalog.planned.entry(for: self)?.isRightToLeft == true ? .rightToLeft : .leftToRight
    }
}

extension Engine {
    /// Text names only: no company logos next to results (Google attribution rule).
    var displayName: LocalizedStringResource {
        switch self {
        case .appleHighFidelity: "engine.appleHighFidelity"
        case .appleStandard: "engine.appleStandard"
        case .mlKit: "engine.mlKit"
        case .foundationModels: "engine.foundationModels"
        case .localModel(let id): "engine.localModel \(id)"
        }
    }

    var accessibilityID: String {
        switch self {
        case .appleHighFidelity: "appleHighFidelity"
        case .appleStandard: "appleStandard"
        case .mlKit: "mlKit"
        case .foundationModels: "foundationModels"
        case .localModel(let id): "local-\(id)"
        }
    }
}

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

/// Icon-only button with a 44pt target and a spoken label.
struct IconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var tint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(Text(label))
    }
}
