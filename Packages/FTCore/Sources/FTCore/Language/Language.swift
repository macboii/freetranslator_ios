import Foundation

/// A language identified by a BCP-47 code as used by Apple frameworks (e.g. "ko", "zh-Hans").
public struct Language: Hashable, Sendable, Codable, Identifiable, CustomStringConvertible {
    public let code: String

    public init(_ code: String) {
        self.code = code
    }

    public var id: String { code }
    public var description: String { code }

    /// ML Kit has a single Chinese model ("zh") and no script distinction.
    public var mlKitCode: String {
        code.hasPrefix("zh") ? "zh" : code
    }

    public static let korean = Language("ko")
    public static let english = Language("en")
}

public struct LanguagePair: Hashable, Sendable, Codable, CustomStringConvertible {
    public let source: Language
    public let target: Language

    public init(source: Language, target: Language) {
        self.source = source
        self.target = target
    }

    public var swapped: LanguagePair { LanguagePair(source: target, target: source) }
    public var isIdentity: Bool { source == target }
    public var description: String { "\(source)→\(target)" }
}
