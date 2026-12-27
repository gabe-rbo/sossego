import SwiftUI

/// O nome de quem está à mesa, do jeito mais comprido que couber em uma linha: "Maria Fernanda Sá", "Maria S." ou
/// "Maria". Com menos do que isso, corta com reticências.
public struct PersonName: View {
    private let name: String

    public init(_ name: String) { self.name = name }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Self.forms(of: name), id: \.self) { Text($0).fixedSize() }
            Text(name)
        }
        .lineLimit(1)
    }

    /// Do mais comprido ao mais curto. O número que distingue dois nomes iguais, como em "Ana 2", nunca sai.
    nonisolated static func forms(of name: String) -> [String] {
        let words = name.split(separator: " ")
        guard words.count > 1, let first = words.first, let last = words.last, let initial = last.first else { return [name] }
        guard !last.allSatisfy(\.isNumber) else { return words.count > 2 ? [name, "\(first) \(last)"] : [name] }
        let short = "\(first) \(initial)."
        return short.count < name.count ? [name, short, String(first)] : [name, String(first)]
    }
}
