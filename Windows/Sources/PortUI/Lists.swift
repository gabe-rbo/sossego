import Foundation
import SwiftCrossUI

/// O SwiftCrossUI não tem pilhas preguiçosas. As listas dos jogos são curtas, e as comuns servem.
public struct LazyVStack<Content: View>: View {
    private let alignment: HorizontalAlignment
    private let spacing: CGFloat?
    private let content: Content

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        (self.alignment, self.spacing, self.content) = (alignment, spacing, content())
    }

    public var body: some View { VStack(alignment: alignment, spacing: spacing) { content } }
}

public struct LazyHStack<Content: View>: View {
    private let alignment: VerticalAlignment
    private let spacing: CGFloat?
    private let content: Content

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        (self.alignment, self.spacing, self.content) = (alignment, spacing, content())
    }

    public var body: some View { HStack(alignment: alignment, spacing: spacing) { content } }
}

/// Os jogos só rolam uma lista sozinhos para mostrar o fim dela.
@MainActor public final class ScrollViewProxy: SwiftCrossUI.ObservableObject {
    var scrollToEnd: (() -> Void)?
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) { scrollToEnd?() }
}

public struct ScrollViewReader<Content: View>: View {
    private let content: (ScrollViewProxy) -> Content
    @State private var proxy = ScrollViewProxy()

    public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content }

    public var body: some View { content(proxy).findsScroller(for: proxy) }
}

// MARK: Pilhas

extension VerticalAlignment {
    /// O SwiftCrossUI não sabe onde fica a linha de base; centrados, textos de tamanhos próximos quase coincidem.
    public static var firstTextBaseline: VerticalAlignment { .center }
}

// No SwiftCrossUI o espaço entre os itens é um inteiro; nos jogos ele costuma ser calculado.

public struct HStack<Content: View>: View {
    private let alignment: VerticalAlignment
    private let spacing: CGFloat?
    private let content: Content

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        (self.alignment, self.spacing, self.content) = (alignment, spacing, content())
    }

    public var body: some View {
        SwiftCrossUI.HStack(alignment: alignment, spacing: spacing.map { Int($0.rounded()) }) { content }
    }
}

public struct VStack<Content: View>: View {
    private let alignment: HorizontalAlignment
    private let spacing: CGFloat?
    private let content: Content

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        (self.alignment, self.spacing, self.content) = (alignment, spacing, content())
    }

    public var body: some View {
        SwiftCrossUI.VStack(alignment: alignment, spacing: spacing.map { Int($0.rounded()) }) { content }
    }
}

extension View {
    /// Quando `id` muda, a view recomeça do zero.
    public func id<ID: Hashable>(_ id: ID) -> some View {
        ForEach([id], id: \.self) { _ in self }
    }
}
